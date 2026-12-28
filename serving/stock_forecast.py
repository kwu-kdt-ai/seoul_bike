"""
대여소의 "다음 정시 예상 재고"를 계산하는 공용 로직.

대여소 상세 시트 API, 가까운 대여소 API(routers/station.py), 예측 기록 배치
(serving/stock_prediction_log.py)가 같은 함수를 쓴다 - 앞으로 챗봇 도구, 출근길 알림도
이 함수를 그대로 가져다 쓴다.

계산식
    예상 대수 = max(0, 지금 대수 + 남은 시간 예측 반납 - 남은 시간 예측 대여)

모델 버킷과 시각 맞추기
    수요 모델의 datetime_hr는 "그 시각부터 1시간 동안"의 대여/반납 건수다
    (data/collect_rent_history_2024.py에서 대여 시각을 floor('h')로 묶음). 그래서 14:05에
    15:00 재고를 내다볼 때 필요한 흐름은 15시 버킷이 아니라 지금 진행 중인 14시 버킷이다.
    지금 대수는 마지막 스냅샷 시각의 값이므로, 14시 버킷 예측치에 "스냅샷부터 다음 정시까지
    남은 분 / 60"을 곱해 남은 구간의 흐름만 더한다 (버킷 안에서는 고르게 일어난다고 근사).

재고 기준(basis)
    rt  : 서울시 공공 API 실시간 거치 대수(rt_bike_status). 모델이 실제 따릉이 기록으로
          학습했고, 한 시간 뒤 실제 값과 비교하려면 실제로 움직이는 숫자가 필요해 기본값으로 쓴다.
    app : 우리 앱이 직접 관리하는 station_stock. rt 스냅샷이 없거나 오래됐을 때 API는 이 값으로
          대신 계산하고 응답의 basis에 "app"이라고 표시한다 (예측 기록 배치는 대신하지 않고 건너뜀).

DB 시계
    rt_bike_status.created_at은 DB 서버의 now()로 찍힌다. 서버 컨테이너는 KST(Dockerfile의 TZ)지만
    DB 시간대는 다를 수 있어, 스냅샷 나이는 항상 DB의 now()와 비교해 계산한다 (db_clock_offset).
"""
import logging
import threading
from dataclasses import dataclass
from datetime import datetime, timedelta
from typing import Any, Iterable
from zoneinfo import ZoneInfo

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from models.models import RtBikeStatus, StationLoc, StationStock
from serving.feature import StationNotFoundError, build_feature_row
from serving.station_stock import classify_stock_level
from serving.target_encoding import TargetEncodingCache

logger = logging.getLogger(__name__)

_KST = ZoneInfo("Asia/Seoul")

BASIS_RT = "rt"
BASIS_APP = "app"

RENT_TARGETS = ("general_rent_cnt", "sprout_rent_cnt")
RETURN_TARGETS = ("general_rtn_cnt", "sprout_rtn_cnt")

# 서버 판정(고갈/부족/적정/과포화) ⇒ 화면 상태 이름. 디자인 가이드의 네 가지 배지와 맞춘다.
LEVEL_TO_DISPLAY = {"고갈": "혼잡", "부족": "보통", "적정": "여유", "과포화": "가득"}

# 실시간 수집 주기(30분)의 1.5배 - serving/rt_flow.py MAX_SNAPSHOT_GAP과 같은 기준.
# 이보다 오래된 rt 스냅샷은 "지금 대수"로 믿지 않는다.
RT_MAX_AGE = timedelta(minutes=45)

# 남은 구간 비율 상한. 스냅샷이 RT_MAX_AGE 안이면 남은 구간은 최대 60 + 45분이다.
_MAX_REMAINING_FRACTION = 1.75


class ForecastUnavailableError(Exception):
    """모델이 없거나 지금 대수를 알 수 없어 예상 재고를 계산할 수 없을 때."""


@dataclass(frozen=True)
class CurrentStock:
    bikes: int
    capacity: int
    basis: str
    snapshot_at: datetime  # KST 기준 시각 (DB 시계 차이 보정 후)


@dataclass(frozen=True)
class StockForecast:
    station_id: str
    basis: str
    current_bikes: int
    capacity: int
    current_status: str
    current_snapshot_at: datetime
    target_datetime: datetime
    predicted_rent: int
    predicted_return: int
    predicted_bikes: int
    predicted_status: str
    computed_at: datetime


# ── 순수 계산 ──────────────────────────────────────────────────────────────────────

def now_kst() -> datetime:
    return datetime.now(_KST).replace(tzinfo=None)


def next_target_hour(now: datetime) -> datetime:
    """예측 대상 정시 (14:05 ⇒ 15:00, 14:00 ⇒ 15:00)."""
    return now.replace(minute=0, second=0, microsecond=0) + timedelta(hours=1)


def display_status(bikes: int, capacity: int) -> str:
    """정원 대비 비율로 화면 상태 이름(여유/보통/혼잡/가득)을 정한다.

    목록 API(_station_out)는 2024년 시간대별 순감소량(hourly_net_outflow_by_station)까지
    반영하지만, 그 값은 첫 계산에 큰 테이블 전체 스캔이 필요하다. 예상 재고는 이미 예측 흐름을
    반영한 숫자라 그 보정 없이 순수 비율로만 판정한다."""
    return LEVEL_TO_DISPLAY[classify_stock_level(bikes, capacity)]


def remaining_fraction(snapshot_at: datetime, target: datetime) -> float:
    """스냅샷 시각부터 대상 정시까지 남은 구간을 1시간 버킷 대비 비율로."""
    minutes = (target - snapshot_at).total_seconds() / 60
    return min(max(minutes / 60, 0.0), _MAX_REMAINING_FRACTION)


def project_bikes(current: int, hourly_rent: float, hourly_return: float, fraction: float) -> tuple[int, int, int]:
    """(남은 구간 예측 대여, 남은 구간 예측 반납, 예상 대수)."""
    rent = round(hourly_rent * fraction)
    ret = round(hourly_return * fraction)
    return rent, ret, max(0, current + ret - rent)


# ── DB 조회 ────────────────────────────────────────────────────────────────────────

def db_clock_offset(session: Session) -> timedelta:
    """DB now() - 서버 KST now(). created_at(DB 시계)을 KST로 바꿀 때 뺀다.
    시간대 차이는 15분 단위이므로 그 단위로 반올림해 쿼리 지연에 따른 오차를 없앤다."""
    db_now = session.execute(select(func.now())).scalar_one()
    if db_now.tzinfo is not None:
        db_now = db_now.astimezone(_KST).replace(tzinfo=None)
    raw = (db_now - now_kst()).total_seconds()
    quarter = 15 * 60
    return timedelta(seconds=round(raw / quarter) * quarter)


def latest_rt_snapshots(
    session: Session, station_ids: Iterable[str], now: datetime, offset: timedelta
) -> dict[str, CurrentStock]:
    """대여소별 마지막 rt 스냅샷 중 RT_MAX_AGE 안의 것만 돌려준다 (한 번의 조회)."""
    ids = list(station_ids)
    if not ids:
        return {}
    since_db = now - RT_MAX_AGE + offset
    latest_ids = (
        select(func.max(RtBikeStatus.id).label("max_id"))
        .where(RtBikeStatus.station_id.in_(ids), RtBikeStatus.created_at >= since_db)
        .group_by(RtBikeStatus.station_id)
        .subquery()
    )
    rows = session.execute(
        select(RtBikeStatus).join(latest_ids, RtBikeStatus.id == latest_ids.c.max_id)
    ).scalars().all()

    capacity_fallback: dict[str, int] = {}
    if any(not r.rack_tot_cnt for r in rows):
        capacity_fallback = dict(
            session.execute(
                select(StationStock.station_id, StationStock.capacity).where(StationStock.station_id.in_(ids))
            ).all()
        )

    result: dict[str, CurrentStock] = {}
    for r in rows:
        result[r.station_id] = CurrentStock(
            bikes=int(r.parked_bike_cnt or 0),
            capacity=int(r.rack_tot_cnt or capacity_fallback.get(r.station_id, 0) or 0),
            basis=BASIS_RT,
            snapshot_at=r.created_at - offset,
        )
    return result


def app_stocks(session: Session, station_ids: Iterable[str], now: datetime) -> dict[str, CurrentStock]:
    ids = list(station_ids)
    if not ids:
        return {}
    rows = session.execute(select(StationStock).where(StationStock.station_id.in_(ids))).scalars().all()
    return {
        r.station_id: CurrentStock(
            bikes=r.general_bike_cnt + r.sprout_bike_cnt,
            capacity=r.capacity,
            basis=BASIS_APP,
            snapshot_at=now,  # 앱 재고는 거래가 일어날 때마다 바로 바뀌므로 "지금" 값
        )
        for r in rows
    }


def current_stocks(
    session: Session, station_ids: Iterable[str], now: datetime | None = None, allow_app_fallback: bool = True
) -> dict[str, CurrentStock]:
    """대여소별 "지금 대수". 상세 시트와 같은 기준: rt 스냅샷이 있으면 rt, 없으면 앱 재고.
    가까운 대여소 목록(/station/nearby)처럼 예측 없이 지금 대수만 필요한 곳에서도 쓴다."""
    ids = list(dict.fromkeys(station_ids))
    now = now or now_kst()
    currents = latest_rt_snapshots(session, ids, now, db_clock_offset(session))
    if allow_app_fallback:
        missing = [sid for sid in ids if sid not in currents]
        currents.update(app_stocks(session, missing, now))
    return currents


# ── 모델 예측 (시간 단위 캐시) ──────────────────────────────────────────────────────

_cache_lock = threading.Lock()
_flow_cache: dict[tuple[str, datetime], tuple[float, float]] = {}


def _hourly_flow(
    session: Session,
    station_id: str,
    bucket: datetime,
    models: dict[str, Any],
    encoding_cache: TargetEncodingCache,
) -> tuple[float, float]:
    """bucket 시각부터 1시간 동안의 (예측 대여 합, 예측 반납 합). 일반 + 새싹.
    같은 대여소, 같은 버킷은 한 번만 계산한다 - 상세 시트를 여러 번 열거나 기록 배치와
    API가 같은 시간대에 겹쳐도 모델 네 개를 다시 부르지 않는다."""
    key = (station_id, bucket)
    with _cache_lock:
        cached = _flow_cache.get(key)
    if cached is not None:
        return cached

    missing = [t for t in RENT_TARGETS + RETURN_TARGETS if t not in models]
    if missing:
        raise ForecastUnavailableError(f"수요 모델이 없습니다: {', '.join(missing)}")

    feature_row = build_feature_row(session, station_id, bucket, encoding_cache)
    preds = {t: max(0.0, float(models[t].predict(feature_row)[0])) for t in RENT_TARGETS + RETURN_TARGETS}
    flow = (sum(preds[t] for t in RENT_TARGETS), sum(preds[t] for t in RETURN_TARGETS))

    with _cache_lock:
        # 지난 버킷은 다시 쓰일 일이 없으므로 새 값을 넣을 때 같이 정리한다.
        for old_key in [k for k in _flow_cache if k[1] < bucket]:
            del _flow_cache[old_key]
        _flow_cache[key] = flow
    return flow


# ── 진입점 ─────────────────────────────────────────────────────────────────────────

def forecast_stations(
    session: Session,
    station_ids: Iterable[str],
    models: dict[str, Any],
    encoding_cache: TargetEncodingCache,
    basis: str = BASIS_RT,
    allow_app_fallback: bool = True,
    now: datetime | None = None,
) -> tuple[dict[str, StockForecast], dict[str, str]]:
    """여러 대여소의 다음 정시 예상 재고를 계산한다.

    돌려주는 값: (대여소별 결과, 대여소별 실패 사유). 한 대여소가 실패해도 나머지는 계속한다.
    basis="rt"인데 쓸 만한 rt 스냅샷이 없으면 allow_app_fallback일 때만 station_stock으로 대신한다."""
    if basis not in (BASIS_RT, BASIS_APP):
        raise ValueError(f"basis는 rt 또는 app: {basis}")

    ids = list(dict.fromkeys(station_ids))
    now = now or now_kst()
    target = next_target_hour(now)
    bucket = target - timedelta(hours=1)

    if basis == BASIS_RT:
        currents = current_stocks(session, ids, now, allow_app_fallback)
    else:
        currents = app_stocks(session, ids, now)

    results: dict[str, StockForecast] = {}
    failures: dict[str, str] = {}
    for sid in ids:
        current = currents.get(sid)
        if current is None:
            failures[sid] = "지금 대수를 알 수 없습니다"
            continue
        try:
            hourly_rent, hourly_return = _hourly_flow(session, sid, bucket, models, encoding_cache)
        except StationNotFoundError:
            failures[sid] = "대여소 정보를 찾을 수 없습니다"
            continue
        except ForecastUnavailableError as e:
            failures[sid] = str(e)
            continue
        except Exception:
            logger.exception("[예상 재고] %s 예측 실패", sid)
            failures[sid] = "수요 예측에 실패했습니다"
            continue

        rent, ret, predicted = project_bikes(
            current.bikes, hourly_rent, hourly_return, remaining_fraction(current.snapshot_at, target)
        )
        results[sid] = StockForecast(
            station_id=sid,
            basis=current.basis,
            current_bikes=current.bikes,
            capacity=current.capacity,
            current_status=display_status(current.bikes, current.capacity),
            current_snapshot_at=current.snapshot_at,
            target_datetime=target,
            predicted_rent=rent,
            predicted_return=ret,
            predicted_bikes=predicted,
            predicted_status=display_status(predicted, current.capacity),
            computed_at=now,
        )
    return results, failures


def station_exists(session: Session, station_id: str) -> bool:
    return session.get(StationLoc, station_id) is not None
