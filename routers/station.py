from dataclasses import asdict
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, File, HTTPException, Query, UploadFile
from sqlalchemy import func, select, update
from sqlalchemy.orm import Session
from starlette.concurrency import run_in_threadpool

from auth.deps import get_current_user, require_role
from auth.jwt import SECRET_KEY
from database.db_connection import get_session
from models.models import Account, Report, FavoriteStation, Rental, StationStock, StationLoc
from schema.request import (
    ReportCreateRequest,
    FavoriteCreateRequest,
    RentalCreateRequest,
    ReturnRequest,
)
from schema.response import (
    DistrictOut,
    StockForecastOut,
    FaultCandidateOut,
    FavoriteOut,
    NearbyStationOut,
    PublicSummaryOut,
    ReportPhotoOut,
    RentalOut,
    StationDetailOut,
    StationOut,
)
from serving.deps import get_champion_models, get_target_encoding_cache
from serving.district import DISTRICTS, district_id as district_name_to_id, district_name
from serving.fault_classifier import STATUS_OK, classify
from serving.fault_label import AI_CONFIDENCE_MIN, FAULT_NAMES
from serving.mapping import haversine_km, project_latlon_to_canvas
from serving.nearby import MODE_RETURN, MODES, StationPoint, empty_docks, nearest_points, pick_available
from serving.photo_store import (
    MAX_PHOTO_BYTES,
    PhotoError,
    PhotoStoreUnavailable,
    new_photo_key,
    photo_url,
    upload_photo,
    validate_photo,
)
from serving.photo_token import (
    PhotoClaim,
    PhotoTokenError,
    create_photo_token,
    decode_photo_token,
    final_label_and_source,
)
from serving.rt_flow import estimated_rentals
from serving.station_lookup import get_station_names, resolve_neighborhood
from serving.station_stock import classify_stock_level, hourly_net_outflow_by_station
from serving.stock_forecast import current_stocks, display_status, forecast_stations, now_kst, station_exists

router = APIRouter(prefix="/station", tags=["station"])

_KST = ZoneInfo("Asia/Seoul")

_CARBON_KG_PER_KM = 0.21  # 승용차 대비 km당 평균 CO2 절감량 근사치

_FORECAST_MAX_IDS = 20  # /station/forecast 한 번에 받는 대여소 수 (예측 한 곳당 모델 네 개 호출)

_NEARBY_MAX_LIMIT = 10  # /station/nearby 결과 수 상한 (결과마다 예측을 계산하므로)
_NEARBY_POOL = 30  # 지금 대수를 확인할 가까운 후보 수 (빈 곳, 꽉 찬 곳을 건너뛰고도 limit을 채우도록)


def _station_out(
    station: StationLoc, inv: StationStock | None, name: str | None, expected_net_outflow: float = 0.0
) -> StationOut:
    capacity = inv.capacity if inv else 0
    general = inv.general_bike_cnt if inv else 0
    sprout = inv.sprout_bike_cnt if inv else 0
    broken = inv.broken_bike_cnt if inv else 0
    total = general + sprout
    map_x, map_y = project_latlon_to_canvas(
        float(station.lat) if station.lat else None, float(station.lon) if station.lon else None
    )
    return StationOut(
        station_id=station.station_id,
        name=name or station.station_id,
        district_id=district_name_to_id(station.district),
        district_name=station.district,
        neighborhood_name=resolve_neighborhood(station),
        lat=float(station.lat) if station.lat else None,
        lon=float(station.lon) if station.lon else None,
        map_x=map_x,
        map_y=map_y,
        capacity=capacity,
        general_bike_cnt=general,
        sprout_bike_cnt=sprout,
        broken_bike_cnt=broken,
        total_bikes=total,
        stock_level=classify_stock_level(total, capacity, expected_net_outflow),
    )


@router.get("/public/summary", response_model=PublicSummaryOut)
def public_summary(session: Session = Depends(get_session)) -> PublicSummaryOut:
    station_count = session.execute(select(func.count()).select_from(StationLoc)).scalar_one()
    total_bikes = session.execute(
        select(func.coalesce(func.sum(StationStock.general_bike_cnt + StationStock.sprout_bike_cnt), 0))
    ).scalar_one()

    # 관리자 데이터 분석 페이지의 "금일 총 대여량"(routers/analytics.py today_summary)과
    # 같은 rt_bike_status 기반 실시간 추정치를 써야 랜딩 페이지 "일일 대여" 수치와
    # 어긋나지 않는다 - 예전엔 여기만 demand_prediction_master_2024의 최근 가용
    # 날짜(2024년 데이터)를 썼는데, 그 값은 실제 오늘(KST)과 무관해 두 화면의 숫자가
    # 서로 맞지 않는 문제가 있었다.
    today = datetime.now(_KST).date()
    day_start = datetime.combine(today, datetime.min.time())
    day_end = day_start + timedelta(days=1)
    today_rentals = sum(cnt for _sid, _t0, cnt in estimated_rentals(session, None, start=day_start, end=day_end))

    return PublicSummaryOut(
        station_count=station_count,
        total_bikes=int(total_bikes),
        today_rentals=today_rentals,
        as_of_label=today.isoformat(),
    )


@router.get("/stations", response_model=list[StationOut])
def list_stations(
    district_id: int | None = None,
    stock_level: str | None = None,
    session: Session = Depends(get_session),
    _user: Account = Depends(get_current_user),
) -> list[StationOut]:
    stmt = select(StationLoc)
    if district_id is not None:
        name = district_name(district_id)
        if name:
            stmt = stmt.where(StationLoc.district == name)
    stations = session.execute(stmt).scalars().all()

    inv_rows = session.execute(select(StationStock)).scalars().all()
    inv_by_id = {row.station_id: row for row in inv_rows}
    names = get_station_names(session, [s.station_id for s in stations])
    net_outflow_by_id = hourly_net_outflow_by_station(session)

    result = [
        _station_out(s, inv_by_id.get(s.station_id), names.get(s.station_id), net_outflow_by_id.get(s.station_id, 0.0))
        for s in stations
    ]
    if stock_level:
        wanted = set(stock_level.split(","))
        result = [r for r in result if r.stock_level in wanted]
    return result


@router.get("/stations/{station_id}", response_model=StationDetailOut)
def get_station(
    station_id: str,
    session: Session = Depends(get_session),
    _user: Account = Depends(get_current_user),
) -> StationDetailOut:
    station = session.get(StationLoc, station_id)
    if station is None:
        raise HTTPException(404, f"Unknown station_id: {station_id}")
    inv = session.get(StationStock, station_id)
    names = get_station_names(session, [station_id])
    net_outflow = hourly_net_outflow_by_station(session, station_ids=[station_id]).get(station_id, 0.0)
    base = _station_out(station, inv, names.get(station_id), net_outflow)
    # neighborhood_name은 이제 address_1에서 뽑아낸 값이라(serving/station_lookup.extract_neighborhood)
    # 다시 이어붙이면 중복된다 - address_1 자체가 이미 완전한 주소.
    return StationDetailOut(**base.model_dump(), address=station.address_1)


@router.get("/stations/{station_id}/forecast", response_model=StockForecastOut)
def get_station_forecast(
    station_id: str,
    session: Session = Depends(get_session),
    models: dict = Depends(get_champion_models),
    encoding_cache=Depends(get_target_encoding_cache),
    _user: Account = Depends(get_current_user),
) -> StockForecastOut:
    """대여소 상세 시트의 "1시간 뒤 예상 재고". 다음 정시 기준.
    예측에 실패하면 503 - 화면은 지금 대수만 보여 주는 빈 상태로 처리한다."""
    if not station_exists(session, station_id):
        raise HTTPException(404, f"Unknown station_id: {station_id}")
    results, failures = forecast_stations(session, [station_id], models, encoding_cache)
    if station_id not in results:
        raise HTTPException(503, failures.get(station_id, "예상 재고를 계산하지 못했습니다"))
    return StockForecastOut(**asdict(results[station_id]))


@router.get("/forecast", response_model=list[StockForecastOut])
def list_station_forecasts(
    ids: str,
    session: Session = Depends(get_session),
    models: dict = Depends(get_champion_models),
    encoding_cache=Depends(get_target_encoding_cache),
    _user: Account = Depends(get_current_user),
) -> list[StockForecastOut]:
    """여러 대여소의 다음 정시 예상 재고 (이용 중 화면의 가까운 반납 대여소, 챗봇 카드용).
    ids는 쉼표로 구분, 최대 20곳. 계산에 실패한 대여소는 결과에서 빠진다 (요청 순서 유지)."""
    station_ids = list(dict.fromkeys(i.strip() for i in ids.split(",") if i.strip()))
    if not station_ids:
        raise HTTPException(400, "ids에 대여소를 하나 이상 넣어 주세요.")
    if len(station_ids) > _FORECAST_MAX_IDS:
        raise HTTPException(400, f"한 번에 최대 {_FORECAST_MAX_IDS}곳까지 조회할 수 있습니다.")
    results, _failures = forecast_stations(session, station_ids, models, encoding_cache)
    return [StockForecastOut(**asdict(results[sid])) for sid in station_ids if sid in results]


@router.get("/nearby", response_model=list[NearbyStationOut])
def nearby_stations(
    lat: float = Query(..., ge=-90, le=90),
    lon: float = Query(..., ge=-180, le=180),
    mode: str = MODE_RETURN,
    limit: int = Query(5, ge=1, le=_NEARBY_MAX_LIMIT),
    radius_m: int = Query(3000, ge=100, le=10_000),
    session: Session = Depends(get_session),
    models: dict = Depends(get_champion_models),
    encoding_cache=Depends(get_target_encoding_cache),
    _user: Account = Depends(get_current_user),
) -> list[NearbyStationOut]:
    """지금 위치에서 가까운 대여소를 거리순으로 (이용 중 화면, 챗봇 에이전트 도구).
    mode=return은 빈 거치대가 있는 곳, mode=rent는 자전거가 있는 곳만.
    1시간 뒤 예상은 상세 시트와 같은 계산이며, 실패한 대여소는 예상 칸만 비운다."""
    if mode not in MODES:
        raise HTTPException(400, "mode는 rent 또는 return만 쓸 수 있습니다.")

    rows = session.execute(
        select(StationLoc.station_id, StationLoc.lat, StationLoc.lon).where(
            StationLoc.lat.is_not(None), StationLoc.lon.is_not(None)
        )
    ).all()
    points = [StationPoint(sid, float(la), float(lo)) for sid, la, lo in rows]
    candidates = nearest_points(points, lat, lon, _NEARBY_POOL, radius_m)
    if not candidates:
        return []

    now = now_kst()
    currents = current_stocks(session, [p.station_id for p, _ in candidates], now)
    picks = pick_available(
        candidates, {sid: (c.bikes, c.capacity) for sid, c in currents.items()}, mode, limit
    )
    if not picks:
        return []

    pick_ids = [p.station_id for p in picks]
    forecasts, _failures = forecast_stations(session, pick_ids, models, encoding_cache, now=now)
    names = get_station_names(session, pick_ids)
    point_by_id = {p.station_id: p for p, _ in candidates}

    result = []
    for pick in picks:
        current = currents[pick.station_id]
        fc = forecasts.get(pick.station_id)
        point = point_by_id[pick.station_id]
        result.append(NearbyStationOut(
            station_id=pick.station_id,
            name=names.get(pick.station_id),
            lat=point.lat,
            lon=point.lon,
            distance_m=pick.distance_m,
            basis=current.basis,
            current_bikes=pick.bikes,
            capacity=pick.capacity,
            empty_docks=pick.empty_docks,
            current_status=display_status(pick.bikes, pick.capacity),
            target_datetime=fc.target_datetime if fc else None,
            predicted_bikes=fc.predicted_bikes if fc else None,
            predicted_empty_docks=empty_docks(fc.predicted_bikes, fc.capacity) if fc else None,
            predicted_status=fc.predicted_status if fc else None,
        ))
    return result


@router.get("/districts", response_model=list[DistrictOut])
def list_districts(session: Session = Depends(get_session), _user: Account = Depends(get_current_user)) -> list[DistrictOut]:
    totals = dict(
        session.execute(
            select(StationLoc.district, func.coalesce(func.sum(StationStock.general_bike_cnt + StationStock.sprout_bike_cnt), 0))
            .join(StationStock, StationStock.station_id == StationLoc.station_id, isouter=True)
            .group_by(StationLoc.district)
        ).all()
    )
    return [DistrictOut(id=d["id"], name=d["name"], total_bikes=int(totals.get(d["name"], 0))) for d in DISTRICTS]


@router.post("/rentals", response_model=RentalOut)
def create_rental(
    req: RentalCreateRequest,
    session: Session = Depends(get_session),
    user: Account = Depends(require_role("user")),
) -> RentalOut:
    inv = session.get(StationStock, req.station_id)
    if inv is None:
        raise HTTPException(404, f"Unknown station_id: {req.station_id}")

    # 일반 회원은 동시에 하나의 자전거만 대여할 수 있다.
    user_active_rental = session.execute(
        select(Rental.id).where(Rental.user_id == user.id, Rental.status == "대여중")
    ).scalar_one_or_none()
    if user_active_rental is not None:
        raise HTTPException(409, "이미 대여 중인 자전거가 있습니다. 반납 후 다시 대여해 주세요.")

    # 같은 자전거가 이미 대여중이면 거부 (동시 요청 사이의 잔여 경합은 아래 재고 원자적 업데이트가 좁혀준다).
    already_rented = session.execute(
        select(Rental.id).where(Rental.bike_id == req.bike_id, Rental.status == "대여중")
    ).scalar_one_or_none()
    if already_rented is not None:
        raise HTTPException(409, "이미 대여 중인 자전거입니다.")

    field = "general_bike_cnt" if req.bike_type == "general" else "sprout_bike_cnt"
    column = StationStock.general_bike_cnt if req.bike_type == "general" else StationStock.sprout_bike_cnt
    # 파이썬에서 읽은 값으로 감산하는 대신, DB에서 "재고 >= 1"을 조건으로 원자적으로 감산해
    # 동시 요청이 같은 재고를 동시에 통과해 음수로 내려가는 경쟁 조건을 막는다.
    result = session.execute(
        update(StationStock)
        .where(StationStock.station_id == req.station_id, column >= 1)
        .values({field: column - 1})
    )
    if result.rowcount == 0:
        raise HTTPException(409, "해당 대여소에 대여 가능한 자전거가 없습니다.")

    rental = Rental(
        user_id=user.id,
        bike_id=req.bike_id,
        bike_type=req.bike_type,
        rent_station_id=req.station_id,
        status="대여중",
    )
    session.add(rental)
    session.commit()
    session.refresh(rental)
    names = get_station_names(session, [rental.rent_station_id])
    return _rental_out(rental, names)


@router.patch("/rentals/{rental_id}/return", response_model=RentalOut)
def return_rental(
    rental_id: int,
    req: ReturnRequest,
    session: Session = Depends(get_session),
    user: Account = Depends(require_role("user")),
) -> RentalOut:
    rental = session.get(Rental, rental_id)
    if rental is None or rental.user_id != user.id:
        raise HTTPException(404, "대여 기록을 찾을 수 없습니다.")
    if rental.status != "대여중":
        raise HTTPException(409, "이미 반납된 대여입니다.")
    if req.bike_id != rental.bike_id:
        raise HTTPException(400, "대여 중인 자전거 ID와 일치하지 않습니다.")

    return_inv = session.get(StationStock, req.return_station_id)
    if return_inv is None:
        raise HTTPException(404, f"Unknown station_id: {req.return_station_id}")

    rent_station = session.get(StationLoc, rental.rent_station_id)
    return_station = session.get(StationLoc, req.return_station_id)

    now = datetime.now()
    rental.return_station_id = req.return_station_id
    rental.return_time = now
    rental.status = "완료"
    rental.duration_min = max(0, int((now - rental.rent_time).total_seconds() // 60))

    if rent_station and return_station and rent_station.lat and rent_station.lon and return_station.lat and return_station.lon:
        rental.distance_km = haversine_km(
            float(rent_station.lat), float(rent_station.lon), float(return_station.lat), float(return_station.lon)
        )
    else:
        rental.distance_km = 0.0
    rental.carbon_reduction = round(rental.distance_km * _CARBON_KG_PER_KM, 2)

    field = "general_bike_cnt" if rental.bike_type == "general" else "sprout_bike_cnt"
    setattr(return_inv, field, getattr(return_inv, field) + 1)

    session.commit()
    session.refresh(rental)
    names = get_station_names(session, [rental.rent_station_id, rental.return_station_id])
    return _rental_out(rental, names)


@router.get("/rentals/active", response_model=RentalOut | None)
def active_rental(
    session: Session = Depends(get_session),
    user: Account = Depends(require_role("user")),
) -> RentalOut | None:
    rental = session.execute(
        select(Rental).where(Rental.user_id == user.id, Rental.status == "대여중")
    ).scalar_one_or_none()
    if rental is None:
        return None
    names = get_station_names(session, [rental.rent_station_id])
    return _rental_out(rental, names)


@router.get("/rentals/me", response_model=list[RentalOut])
def my_rentals(
    year: int | None = None,
    month: int | None = None,
    session: Session = Depends(get_session),
    user: Account = Depends(require_role("user")),
) -> list[RentalOut]:
    stmt = select(Rental).where(Rental.user_id == user.id).order_by(Rental.rent_time.desc())
    if year:
        stmt = stmt.where(func.year(Rental.rent_time) == year)
    if month:
        stmt = stmt.where(func.month(Rental.rent_time) == month)
    rentals = session.execute(stmt).scalars().all()

    station_ids = set()
    for r in rentals:
        station_ids.add(r.rent_station_id)
        if r.return_station_id:
            station_ids.add(r.return_station_id)
    names = get_station_names(session, station_ids)
    return [_rental_out(r, names) for r in rentals]


def _rental_out(rental: Rental, names: dict[str, str | None]) -> RentalOut:
    return RentalOut(
        id=rental.id,
        user_id=rental.user_id,
        bike_id=rental.bike_id,
        bike_type=rental.bike_type,
        rent_station_id=rental.rent_station_id,
        rent_station_name=names.get(rental.rent_station_id),
        return_station_id=rental.return_station_id,
        return_station_name=names.get(rental.return_station_id) if rental.return_station_id else None,
        status=rental.status,
        rent_time=rental.rent_time,
        return_time=rental.return_time,
        distance_km=rental.distance_km,
        duration_min=rental.duration_min,
        carbon_reduction=rental.carbon_reduction,
    )


@router.get("/favorites", response_model=list[FavoriteOut])
def list_favorites(
    session: Session = Depends(get_session),
    user: Account = Depends(require_role("user")),
) -> list[FavoriteOut]:
    favs = session.execute(select(FavoriteStation).where(FavoriteStation.user_id == user.id)).scalars().all()
    names = get_station_names(session, [f.station_id for f in favs])
    inv_by_id = {
        row.station_id: row
        for row in session.execute(
            select(StationStock).where(StationStock.station_id.in_([f.station_id for f in favs]))
        ).scalars().all()
    }
    result = []
    for f in favs:
        inv = inv_by_id.get(f.station_id)
        result.append(FavoriteOut(
            id=f.id,
            station_id=f.station_id,
            station_name=names.get(f.station_id),
            general_bike_cnt=inv.general_bike_cnt if inv else 0,
            sprout_bike_cnt=inv.sprout_bike_cnt if inv else 0,
            capacity=inv.capacity if inv else 0,
        ))
    return result


@router.post("/favorites", response_model=FavoriteOut)
def add_favorite(
    req: FavoriteCreateRequest,
    session: Session = Depends(get_session),
    user: Account = Depends(require_role("user")),
) -> FavoriteOut:
    station = session.get(StationLoc, req.station_id)
    if station is None:
        raise HTTPException(404, f"Unknown station_id: {req.station_id}")

    existing = session.execute(
        select(FavoriteStation).where(FavoriteStation.user_id == user.id, FavoriteStation.station_id == req.station_id)
    ).scalar_one_or_none()
    if existing:
        raise HTTPException(409, "이미 즐겨찾기에 추가된 대여소입니다.")

    fav = FavoriteStation(user_id=user.id, station_id=req.station_id)
    session.add(fav)
    session.commit()
    session.refresh(fav)

    inv = session.get(StationStock, req.station_id)
    names = get_station_names(session, [req.station_id])
    return FavoriteOut(
        id=fav.id,
        station_id=fav.station_id,
        station_name=names.get(req.station_id),
        general_bike_cnt=inv.general_bike_cnt if inv else 0,
        sprout_bike_cnt=inv.sprout_bike_cnt if inv else 0,
        capacity=inv.capacity if inv else 0,
    )


@router.delete("/favorites/{station_id}", status_code=204)
def remove_favorite(
    station_id: str,
    session: Session = Depends(get_session),
    user: Account = Depends(require_role("user")),
) -> None:
    fav = session.execute(
        select(FavoriteStation).where(FavoriteStation.user_id == user.id, FavoriteStation.station_id == station_id)
    ).scalar_one_or_none()
    if fav is None:
        raise HTTPException(404, "즐겨찾기를 찾을 수 없습니다.")
    session.delete(fav)
    session.commit()


@router.post("/reports/photo", response_model=ReportPhotoOut)
async def upload_report_photo(
    photo: UploadFile = File(...),
    user: Account = Depends(require_role("user")),
) -> ReportPhotoOut:
    """고장 신고 사진을 저장하고 AI로 고장 종류를 판별한다.
    판별 모델이 없거나 확률이 낮아도 사진은 저장되고, 신고는 칩을 직접 골라 그대로 진행한다.
    돌려준 photo_token을 30분 안에 POST /station/reports에 함께 보내면 사진과 판별 결과가 신고에 붙는다."""
    data = await photo.read(MAX_PHOTO_BYTES + 1)
    try:
        ext = validate_photo(data)
    except PhotoError as e:
        raise HTTPException(400, str(e))

    key = new_photo_key(datetime.now(_KST), ext)
    try:
        await run_in_threadpool(upload_photo, key, data)
    except PhotoStoreUnavailable:
        raise HTTPException(503, "사진을 저장하지 못했어요. 사진 없이 신고하거나 잠시 뒤 다시 시도해 주세요.")

    prediction = await run_in_threadpool(classify, data)
    token = create_photo_token(
        SECRET_KEY,
        # 추천이 없어도(low_confidence) 가장 높은 확률의 종류는 기록해 관리자 확인과 재학습에 쓴다
        PhotoClaim(
            user.id,
            key,
            prediction.top[0][0] if prediction.top else None,
            prediction.confidence,
        ),
    )
    return ReportPhotoOut(
        photo_token=token,
        photo_url=photo_url(key),
        ai_status=prediction.status,
        ai_label=prediction.label if prediction.status == STATUS_OK else None,
        ai_label_name=FAULT_NAMES.get(prediction.label) if prediction.label else None,
        ai_confidence=prediction.confidence,
        candidates=[FaultCandidateOut(code=c, name=FAULT_NAMES[c], probability=p) for c, p in prediction.top],
    )


@router.post("/reports", status_code=201)
def create_report(
    req: ReportCreateRequest,
    session: Session = Depends(get_session),
    user: Account = Depends(require_role("user")),
) -> dict:
    station = session.get(StationLoc, req.station_id)
    if station is None:
        raise HTTPException(404, f"Unknown station_id: {req.station_id}")

    claim = None
    if req.photo_token:
        try:
            claim = decode_photo_token(SECRET_KEY, req.photo_token, user.id)
        except PhotoTokenError as e:
            raise HTTPException(400, str(e))

    # AI 추천 칩을 그대로 보내면 ai, 다른 칩이면 user (serving/photo_token.final_label_and_source)
    recommended = claim.ai_label if claim and _is_recommended(claim) else None
    final_label, label_source = final_label_and_source(req.fault_label, recommended)
    report = Report(
        bike_id=req.bike_id,
        station_id=req.station_id,
        reported_by=user.id,
        issue=req.issue,
        photo_url=claim.photo_key if claim else None,
        ai_label=claim.ai_label if claim else None,
        ai_confidence=claim.ai_confidence if claim else None,
        final_label=final_label,
        label_source=label_source,
    )
    session.add(report)
    session.commit()
    session.refresh(report)
    return {"id": report.id, "status": report.status, "reported_at": report.reported_at}


def _is_recommended(claim: PhotoClaim) -> bool:
    """업로드 때 화면에 "AI 추천" 칩으로 보였던 판별인지 (확률이 기준 이상)."""
    return claim.ai_confidence is not None and claim.ai_confidence >= AI_CONFIDENCE_MIN
