"""
기사 앱 지시서 목록 위 "오늘 작업 요약" 계산 (DB, 서버 패키지 없이 테스트 가능).

    - 처리한 지시서 수: 오늘(KST) 완료한 지시서
    - 옮긴 자전거 대수: 재배치는 일반 + 새싹, 고장 수거는 수거한 대수(general_qty)
    - 이동 거리: 완료 순서대로 "직전 지시서 도착 대여소 ⇒ 출발 대여소 ⇒ 도착 대여소"를 이은
      직선거리 합. 실제 도로 거리가 아닌 근사값이고, 출근 위치에서 첫 대여소까지는 빼고 센다.

DB 조회는 routers/driver.py의 /driver/summary/today가 하고, 여기서는 숫자만 계산한다.
"""
from dataclasses import dataclass
from datetime import datetime
from typing import Iterable

from serving.mapping import haversine_km

ORDER_TYPE_FAULT = "고장수거"

Coord = tuple[float, float]


@dataclass(frozen=True)
class CompletedOrder:
    order_type: str
    general_qty: int
    sprout_qty: int
    completed_at: datetime
    from_coord: Coord | None
    to_coord: Coord | None


@dataclass(frozen=True)
class TodaySummary:
    completed_orders: int
    moved_bikes: int
    distance_km: float


def moved_bikes(order: CompletedOrder) -> int:
    if order.order_type == ORDER_TYPE_FAULT:
        # 고장 수거 지시서는 수거할 고장 자전거 수를 general_qty에 담는다 (routers/admin.py)
        return order.general_qty
    return order.general_qty + order.sprout_qty


def _leg_m(a: Coord | None, b: Coord | None) -> int:
    if a is None or b is None:
        return 0
    return round(haversine_km(a[0], a[1], b[0], b[1]) * 1000)


def travel_distance_m(orders: Iterable[CompletedOrder]) -> int:
    """완료 순서대로 대여소를 이은 직선거리 합(m). 좌표를 모르는 구간은 0으로 센다."""
    total = 0
    prev_end: Coord | None = None
    for order in sorted(orders, key=lambda o: o.completed_at):
        total += _leg_m(prev_end, order.from_coord)
        total += _leg_m(order.from_coord, order.to_coord)
        prev_end = order.to_coord or order.from_coord or prev_end
    return total


def summarize(orders: Iterable[CompletedOrder]) -> TodaySummary:
    orders = list(orders)
    return TodaySummary(
        completed_orders=len(orders),
        moved_bikes=sum(moved_bikes(o) for o in orders),
        distance_km=round(travel_distance_m(orders) / 1000, 1),
    )
