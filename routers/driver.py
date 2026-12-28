from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from auth.deps import require_role
from database.db_connection import get_session
from models.models import Account, Dispatch, Report, StationLoc, StationStock
from schema.request import DispatchBatchStatusUpdateRequest, DispatchStatusUpdateRequest, DriverRouteRequest
from schema.response import DispatchOut, DriverRouteOut, DriverTodaySummaryOut, FaultReportBriefOut, RouteStopOut
from serving.driver_summary import CompletedOrder, summarize
from serving.photo_store import photo_url
from serving.report_matching import reports_by_dispatch
from serving.route_plan import plan_route, stops_for_order
from serving.station_lookup import get_station_names

router = APIRouter(prefix="/driver", tags=["driver"])

_KST = ZoneInfo("Asia/Seoul")


def _day_range(day: date) -> tuple[datetime, datetime]:
    """그 날 0시부터 다음 날 0시까지. 완료 시각(dropoff_completed_at)은 서버 컨테이너 시계
    (Dockerfile TZ=Asia/Seoul)의 datetime.now()로 찍히므로 KST 날짜 그대로 비교한다."""
    start = datetime.combine(day, datetime.min.time())
    return start, start + timedelta(days=1)


def _fault_report_out(r: Report) -> FaultReportBriefOut:
    return FaultReportBriefOut(
        report_id=r.id,
        bike_id=r.bike_id,
        issue=r.issue,
        photo_url=photo_url(r.photo_url),
        final_label=r.final_label,
        ai_label=r.ai_label,
        ai_confidence=r.ai_confidence,
        label_source=r.label_source,
    )


def _dispatch_out(order: Dispatch, names: dict, driver_name: str | None, reports: list[Report] | None = None) -> DispatchOut:
    reports = reports or []
    return DispatchOut(
        id=order.id,
        from_station_id=order.from_station_id,
        from_station_name=names.get(order.from_station_id),
        to_station_id=order.to_station_id,
        to_station_name=names.get(order.to_station_id),
        general_qty=order.general_qty,
        sprout_qty=order.sprout_qty,
        driver_id=order.driver_id,
        driver_name=driver_name,
        ordered_by=order.ordered_by,
        ordered_at=order.ordered_at,
        pickup_completed_at=order.pickup_completed_at,
        dropoff_completed_at=order.dropoff_completed_at,
        status=order.status,
        is_emergency=order.is_emergency,
        order_type=order.order_type,
        report_id=order.report_id,
        bike_ids=[r.bike_id for r in reports],
        fault_reports=[_fault_report_out(r) for r in reports],
    )


@router.get("/orders", response_model=list[DispatchOut])
def my_orders(
    status: str | None = None,
    completed_on: date | None = None,
    session: Session = Depends(get_session),
    driver: Account = Depends(require_role("driver")),
) -> list[DispatchOut]:
    """내 지시서 목록. completed_on(YYYY-MM-DD)을 주면 그 날 완료한 지시서만
    (오늘 작업 요약을 눌렀을 때의 오늘 처리 목록)."""
    stmt = select(Dispatch).where(Dispatch.driver_id == driver.id)
    if status:
        stmt = stmt.where(Dispatch.status.in_(status.split(",")))
    if completed_on:
        start, end = _day_range(completed_on)
        stmt = stmt.where(
            Dispatch.status == "완료",
            Dispatch.dropoff_completed_at >= start,
            Dispatch.dropoff_completed_at < end,
        )
    orders = session.execute(stmt.order_by(Dispatch.ordered_at.desc())).scalars().all()

    station_ids = set()
    for o in orders:
        station_ids.update([o.from_station_id, o.to_station_id])
    names = get_station_names(session, station_ids)
    reports_map = reports_by_dispatch(session, orders)
    return [_dispatch_out(o, names, driver.name, reports_map.get(o.id)) for o in orders]


@router.get("/summary/today", response_model=DriverTodaySummaryOut)
def today_summary(
    session: Session = Depends(get_session),
    driver: Account = Depends(require_role("driver")),
) -> DriverTodaySummaryOut:
    """지시서 목록 위 오늘 작업 요약 한 줄: 처리한 지시서 수, 옮긴 자전거 대수, 이동 거리.
    대기와 진행중 수는 날짜와 상관없이 지금 남아 있는 지시서 기준 (목록 필터 숫자용)."""
    today = datetime.now(_KST).date()
    start, end = _day_range(today)
    done = session.execute(
        select(Dispatch).where(
            Dispatch.driver_id == driver.id,
            Dispatch.status == "완료",
            Dispatch.dropoff_completed_at >= start,
            Dispatch.dropoff_completed_at < end,
        )
    ).scalars().all()

    station_ids = {o.from_station_id for o in done} | {o.to_station_id for o in done}
    coords = {
        sid: (float(lat), float(lon))
        for sid, lat, lon in session.execute(
            select(StationLoc.station_id, StationLoc.lat, StationLoc.lon).where(StationLoc.station_id.in_(station_ids))
        ).all()
        if lat is not None and lon is not None
    } if station_ids else {}

    summary = summarize(
        CompletedOrder(
            order_type=o.order_type,
            general_qty=o.general_qty,
            sprout_qty=o.sprout_qty,
            completed_at=o.dropoff_completed_at,
            from_coord=coords.get(o.from_station_id),
            to_coord=coords.get(o.to_station_id),
        )
        for o in done
    )

    open_counts = dict(
        session.execute(
            select(Dispatch.status, func.count())
            .where(Dispatch.driver_id == driver.id, Dispatch.status.in_(["대기", "진행중"]))
            .group_by(Dispatch.status)
        ).all()
    )
    return DriverTodaySummaryOut(
        work_date=today,
        completed_orders=summary.completed_orders,
        moved_bikes=summary.moved_bikes,
        distance_km=summary.distance_km,
        waiting_orders=int(open_counts.get("대기", 0)),
        in_progress_orders=int(open_counts.get("진행중", 0)),
    )


@router.post("/route", response_model=DriverRouteOut)
def plan_driver_route(
    req: DriverRouteRequest,
    session: Session = Depends(get_session),
    driver: Account = Depends(require_role("driver")),
) -> DriverRouteOut:
    """일괄 시작할 지시서들을 지금 위치에서 도는 최단 방문 순서.
    재배치는 출발 대여소 수거가 도착 대여소 배치보다 먼저 오도록 계산한다.
    "경로 다시 계산"이나 처리 중 새 긴급 지시서를 넣을 때도 남은 지시서로 다시 부르면 된다."""
    if (req.lat is None) != (req.lon is None):
        raise HTTPException(400, "lat과 lon은 함께 보내거나 함께 비워 주세요.")
    ids = list(dict.fromkeys(req.order_ids))
    orders = session.execute(
        select(Dispatch).where(Dispatch.id.in_(ids), Dispatch.driver_id == driver.id)
    ).scalars().all()
    if len(orders) != len(ids):
        raise HTTPException(404, "지시서를 찾을 수 없습니다.")
    if any(o.status == "완료" for o in orders):
        raise HTTPException(409, "완료한 지시서는 경로에 넣을 수 없습니다.")

    station_ids = {o.from_station_id for o in orders} | {o.to_station_id for o in orders}
    coords = {
        sid: (float(lat), float(lon))
        for sid, lat, lon in session.execute(
            select(StationLoc.station_id, StationLoc.lat, StationLoc.lon).where(StationLoc.station_id.in_(station_ids))
        ).all()
        if lat is not None and lon is not None
    }
    missing = sorted(station_ids - coords.keys())
    if missing:
        raise HTTPException(422, f"위치를 모르는 대여소가 있어 경로를 계산할 수 없습니다: {', '.join(missing)}")

    stops = [
        stop
        for o in sorted(orders, key=lambda o: ids.index(o.id))
        for stop in stops_for_order(
            o.id, o.order_type, o.from_station_id, o.to_station_id,
            coords[o.from_station_id], coords[o.to_station_id],
        )
    ]
    start = (req.lat, req.lon) if req.lat is not None else None
    plan = plan_route(stops, start)
    names = get_station_names(session, station_ids)
    return DriverRouteOut(
        stops=[
            RouteStopOut(
                seq=i + 1,
                order_id=s.order_id,
                station_id=s.station_id,
                station_name=names.get(s.station_id),
                action=s.action,
                lat=s.coord[0],
                lon=s.coord[1],
                leg_m=leg,
            )
            for i, (s, leg) in enumerate(zip(plan.stops, plan.legs_m))
        ],
        total_m=plan.total_m,
        estimated_min=plan.estimated_min,
        started_from_location=start is not None,
        exact=plan.exact,
    )


def _clamp(value: int, low: int, high: int) -> int:
    return max(low, min(high, value))


def _apply_start(order: Dispatch) -> None:
    order.status = "진행중"
    order.pickup_completed_at = datetime.now()


def _apply_complete(session: Session, order: Dispatch) -> None:
    order.status = "완료"
    order.dropoff_completed_at = datetime.now()

    if order.order_type == "고장수거":
        # 고장수거는 from==to station이며, 현장에서 고장 자전거를 수거해 가는 것이므로
        # 일반/새싹 재고가 아니라 broken_bike_cnt만 감소시킨다.
        inv = session.get(StationStock, order.from_station_id)
        if inv:
            inv.broken_bike_cnt = _clamp(inv.broken_bike_cnt - order.general_qty, 0, 10_000)
    else:
        from_inv = session.get(StationStock, order.from_station_id)
        to_inv = session.get(StationStock, order.to_station_id)
        if from_inv:
            from_inv.general_bike_cnt = _clamp(from_inv.general_bike_cnt - order.general_qty, 0, 10_000)
            from_inv.sprout_bike_cnt = _clamp(from_inv.sprout_bike_cnt - order.sprout_qty, 0, 10_000)
        if to_inv:
            to_inv.general_bike_cnt = _clamp(to_inv.general_bike_cnt + order.general_qty, 0, to_inv.capacity or 10_000)
            to_inv.sprout_bike_cnt = _clamp(to_inv.sprout_bike_cnt + order.sprout_qty, 0, to_inv.capacity or 10_000)


# 같은 대여소로 겹치는 고장 수거 지시서들을 화면에서 하나로 묶어 보여주기 때문에(driver-dashboard.js
# getMyTasks 참고), 그 묶음을 시작/완료할 때도 한 번에 처리할 수 있어야 한다. /orders/{order_id}는
# 경로 매칭상 이 라우트보다 뒤에 있어야 "batch"가 order_id로 잘못 파싱되지 않는다.
@router.patch("/orders/batch", response_model=list[DispatchOut])
def update_orders_batch(
    req: DispatchBatchStatusUpdateRequest,
    session: Session = Depends(get_session),
    driver: Account = Depends(require_role("driver")),
) -> list[DispatchOut]:
    ids = req.order_ids
    orders = session.execute(
        select(Dispatch).where(Dispatch.id.in_(ids), Dispatch.driver_id == driver.id)
    ).scalars().all()
    if len(orders) != len(set(ids)):
        raise HTTPException(404, "지시서를 찾을 수 없습니다.")

    if len(orders) > 1:
        station_ids = {o.from_station_id for o in orders}
        if len(station_ids) != 1 or any(o.order_type != "고장수거" for o in orders):
            raise HTTPException(400, "같은 대여소의 고장 수거 지시서만 함께 처리할 수 있습니다.")

    if req.action == "start":
        if any(o.status != "대기" for o in orders):
            raise HTTPException(409, "대기 상태의 지시서만 시작할 수 있습니다.")
        active = session.execute(
            select(Dispatch).where(
                Dispatch.driver_id == driver.id, Dispatch.status == "진행중", Dispatch.id.notin_(ids)
            )
        ).scalars().first()
        if active is not None:
            raise HTTPException(400, "이미 진행 중인 지시서가 있습니다.")
        for o in orders:
            _apply_start(o)

    elif req.action == "complete":
        if any(o.status != "진행중" for o in orders):
            raise HTTPException(409, "진행 중인 지시서만 완료 처리할 수 있습니다.")
        for o in orders:
            _apply_complete(session, o)

    session.commit()
    for o in orders:
        session.refresh(o)

    station_ids = set()
    for o in orders:
        station_ids.update([o.from_station_id, o.to_station_id])
    names = get_station_names(session, station_ids)
    reports_map = reports_by_dispatch(session, orders)
    return [_dispatch_out(o, names, driver.name, reports_map.get(o.id)) for o in orders]


@router.patch("/orders/{order_id}", response_model=DispatchOut)
def update_order(
    order_id: int,
    req: DispatchStatusUpdateRequest,
    session: Session = Depends(get_session),
    driver: Account = Depends(require_role("driver")),
) -> DispatchOut:
    order = session.get(Dispatch, order_id)
    if order is None or order.driver_id != driver.id:
        raise HTTPException(404, "지시서를 찾을 수 없습니다.")

    if req.action == "start":
        if order.status != "대기":
            raise HTTPException(409, "대기 상태의 지시서만 시작할 수 있습니다.")
        active = session.execute(
            select(Dispatch).where(Dispatch.driver_id == driver.id, Dispatch.status == "진행중")
        ).scalars().first()
        if active is not None:
            raise HTTPException(400, "이미 진행 중인 지시서가 있습니다.")
        _apply_start(order)

    elif req.action == "complete":
        if order.status != "진행중":
            raise HTTPException(409, "진행 중인 지시서만 완료 처리할 수 있습니다.")
        _apply_complete(session, order)

    session.commit()
    session.refresh(order)
    names = get_station_names(session, [order.from_station_id, order.to_station_id])
    reports = reports_by_dispatch(session, [order]).get(order.id)
    return _dispatch_out(order, names, driver.name, reports)
