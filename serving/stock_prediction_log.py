"""
대여소 예상 재고 예측 기록 배치 두 개 (serving/scheduler.py가 등록).

1) run_stock_prediction_log (매시 5분)
   기록 범위 대여소의 다음 정시 예상 재고를 계산해 stock_prediction_log에 저장한다.
   기준은 항상 rt(공공 API 실시간 거치 대수) - 나중에 같은 rt 스냅샷과 비교해야 오차가 의미 있어서,
   쓸 만한 rt 스냅샷이 없는 대여소는 앱 재고로 대신하지 않고 그 시간은 건너뛴다.

2) run_stock_actual_fill (매시 20분)
   대상 정시가 지났고 실제 값이 빈 행에, 정시 앞뒤 20분 안에서 가장 가까운 rt 스냅샷을 채운다.

기록 범위 (1주차 결정)
   자치구별 최근 이용이 많은 대여소 20곳 + 사용자가 즐겨찾기한 대여소.
   대여소 하나 예측에 DB 조회 여러 번과 모델 네 개 호출이 필요해 전체 대여소를 매시간 돌리기 전에
   이 범위로 시작하고, 로그의 소요 시간을 보고 넓힌다.
   "이용이 많은"은 최근 3일 rt 스냅샷 감소분과 앱 대여(serving/rt_flow.estimated_rentals) 합계 기준이며,
   하루에 한 번만 다시 고른다.
"""
import logging
import time
from collections import defaultdict
from datetime import date, datetime, timedelta
from typing import Any

from sqlalchemy import select
from sqlalchemy.orm import Session

from database.db_connection import engine
from models.models import FavoriteStation, RtBikeStatus, StockPredictionLog
from serving.district import DISTRICTS
from serving.rt_flow import estimated_rentals
from serving.stock_forecast import (
    BASIS_RT,
    db_clock_offset,
    display_status,
    forecast_stations,
    next_target_hour,
    now_kst,
)
from serving.target_encoding import TargetEncodingCache

logger = logging.getLogger(__name__)

SAMPLE_STATIONS_PER_DISTRICT = 20
_SAMPLE_LOOKBACK = timedelta(days=3)

# 정시 앞뒤 이 범위 안의 스냅샷만 실제 값으로 인정한다 (수집이 매시 0분, 30분이라 보통 정시 직후 1개).
ACTUAL_WINDOW = timedelta(minutes=20)
# 이보다 오래된 빈 행은 더 이상 채우려 하지 않는다 (그사이 수집이 멈췄던 시간).
_ACTUAL_GIVE_UP_AFTER = timedelta(days=2)

_sample_cache: tuple[date, list[str]] | None = None


def _top_stations_by_district(session: Session, now: datetime) -> list[str]:
    global _sample_cache
    today = now.date()
    if _sample_cache is not None and _sample_cache[0] == today:
        return _sample_cache[1]

    start_db = now - _SAMPLE_LOOKBACK + db_clock_offset(session)
    picked: list[str] = []
    for district in DISTRICTS:
        totals: dict[str, int] = defaultdict(int)
        for station_id, _t0, cnt in estimated_rentals(session, district["name"], start=start_db):
            totals[station_id] += cnt
        ranked = sorted(totals.items(), key=lambda kv: kv[1], reverse=True)
        picked.extend(sid for sid, _ in ranked[:SAMPLE_STATIONS_PER_DISTRICT])

    # rt 수집이 막 시작돼 표본이 비면 캐시하지 않고 다음 시간에 다시 고른다.
    if picked:
        _sample_cache = (today, picked)
    return picked


def log_station_ids(session: Session, now: datetime) -> list[str]:
    favorites = session.execute(select(FavoriteStation.station_id).distinct()).scalars().all()
    return list(dict.fromkeys([*_top_stations_by_district(session, now), *favorites]))


def run_stock_prediction_log(champion_models: dict[str, Any], encoding_cache: TargetEncodingCache) -> None:
    """매시 5분 실행. 같은 정시에 이미 저장한 대여소는 건너뛴다 (재시작 후 다시 돌아도 안전)."""
    started = time.monotonic()
    try:
        with Session(engine) as session:
            now = now_kst()
            target = next_target_hour(now)
            station_ids = log_station_ids(session, now)
            done = set(
                session.execute(
                    select(StockPredictionLog.station_id).where(StockPredictionLog.target_hour == target)
                ).scalars().all()
            )
            todo = [sid for sid in station_ids if sid not in done]

            results, failures = forecast_stations(
                session, todo, champion_models, encoding_cache,
                basis=BASIS_RT, allow_app_fallback=False, now=now,
            )
            for f in results.values():
                session.merge(StockPredictionLog(
                    station_id=f.station_id,
                    target_hour=f.target_datetime,
                    predicted_at=f.computed_at,
                    basis=f.basis,
                    current_bikes=f.current_bikes,
                    capacity=f.capacity,
                    predicted_rent=f.predicted_rent,
                    predicted_return=f.predicted_return,
                    predicted_bikes=f.predicted_bikes,
                    predicted_status=f.predicted_status,
                ))
            session.commit()
            logger.info(
                "[예측 기록] %s 대상 %d곳 저장, %d곳 실패, %d곳은 이미 있음 (%.1f초)",
                target, len(results), len(failures), len(done), time.monotonic() - started,
            )
    except Exception:
        logger.exception("[예측 기록] 저장 실패")


def run_stock_actual_fill() -> None:
    """매시 20분 실행. 실제 값이 빈 지난 행을 rt 스냅샷으로 채운다."""
    try:
        with Session(engine) as session:
            now = now_kst()
            offset = db_clock_offset(session)
            pending = session.execute(
                select(StockPredictionLog).where(
                    StockPredictionLog.actual_bikes.is_(None),
                    StockPredictionLog.target_hour <= now - ACTUAL_WINDOW,
                    StockPredictionLog.target_hour >= now - _ACTUAL_GIVE_UP_AFTER,
                )
            ).scalars().all()

            by_hour: dict[datetime, list[StockPredictionLog]] = defaultdict(list)
            for row in pending:
                by_hour[row.target_hour].append(row)

            filled = 0
            for target, rows in by_hour.items():
                snapshots = session.execute(
                    select(RtBikeStatus.station_id, RtBikeStatus.created_at, RtBikeStatus.parked_bike_cnt).where(
                        RtBikeStatus.station_id.in_([r.station_id for r in rows]),
                        RtBikeStatus.created_at >= target - ACTUAL_WINDOW + offset,
                        RtBikeStatus.created_at <= target + ACTUAL_WINDOW + offset,
                    )
                ).all()
                closest: dict[str, tuple[datetime, int]] = {}
                for station_id, created_at, parked in snapshots:
                    at = created_at - offset
                    prev = closest.get(station_id)
                    if prev is None or abs(at - target) < abs(prev[0] - target):
                        closest[station_id] = (at, int(parked or 0))

                for row in rows:
                    match = closest.get(row.station_id)
                    if match is None:
                        continue
                    row.actual_snapshot_at, row.actual_bikes = match
                    row.actual_status = display_status(row.actual_bikes, row.capacity)
                    filled += 1

            session.commit()
            logger.info("[예측 기록] 실제 값 %d/%d행 채움", filled, len(pending))
    except Exception:
        logger.exception("[예측 기록] 실제 값 채우기 실패")
