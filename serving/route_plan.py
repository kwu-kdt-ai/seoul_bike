"""
기사 일괄 시작 때의 최단 방문 순서 계산 (DB, 서버 패키지 없이 테스트 가능).

방문지(Stop)
    - 재배치 지시서: 출발 대여소에서 수거(pickup) ⇒ 도착 대여소에 배치(dropoff).
      같은 지시서의 수거가 배치보다 먼저 와야 한다 (순서 제약).
    - 고장 수거 지시서: 그 대여소 한 곳 (fault).

계산 방법
    - 방문지가 EXACT_MAX_STOPS 이하: 순서 제약을 지키는 모든 순서를 가지치기하며 비교해 정확한 최단
    - 그보다 많으면: 지금 갈 수 있는 곳 중 가장 가까운 곳부터 고른 뒤, 순서 제약을 지키는
      2-opt(구간 뒤집기)와 한 곳 옮기기로 더 짧아지지 않을 때까지 다듬기 (근사)

거리는 직선거리(m)다. 도로 거리와 시간은 카카오 길찾기 연결 전까지 평균 속도로 어림한다.
"""
import math
from dataclasses import dataclass
from typing import Sequence

PICKUP = "pickup"
DROPOFF = "dropoff"
FAULT = "fault"

EXACT_MAX_STOPS = 9

# 예상 시간 어림값: 도심 화물차 평균 속도와 대여소 한 곳 처리 시간 (QR 처리, 싣고 내리기)
AVG_SPEED_KMH = 20.0
SERVICE_MIN_PER_STATION = 5

_EARTH_RADIUS_M = 6_371_000.0

Coord = tuple[float, float]


@dataclass(frozen=True)
class Stop:
    order_id: int
    station_id: str
    action: str  # pickup, dropoff, fault
    coord: Coord


@dataclass(frozen=True)
class RoutePlan:
    stops: list[Stop]
    legs_m: list[int]  # legs_m[i]: 직전 지점(첫 곳은 출발 위치)에서 stops[i]까지
    total_m: int
    estimated_min: int
    exact: bool


def distance_m(a: Coord, b: Coord) -> int:
    p1, p2 = math.radians(a[0]), math.radians(b[0])
    dphi = math.radians(b[0] - a[0])
    dlambda = math.radians(b[1] - a[1])
    h = math.sin(dphi / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dlambda / 2) ** 2
    return round(_EARTH_RADIUS_M * 2 * math.atan2(math.sqrt(h), math.sqrt(1 - h)))


def _required_before(stops: Sequence[Stop]) -> list[int | None]:
    """각 방문지보다 먼저 와야 하는 방문지 번호 (배치 ⇒ 같은 지시서의 수거)."""
    pickup_index = {s.order_id: i for i, s in enumerate(stops) if s.action == PICKUP}
    return [pickup_index.get(s.order_id) if s.action == DROPOFF else None for s in stops]


def is_feasible(stops: Sequence[Stop], order: Sequence[int]) -> bool:
    req = _required_before(stops)
    seen: set[int] = set()
    for i in order:
        if req[i] is not None and req[i] not in seen:
            return False
        seen.add(i)
    return True


def _legs(stops: Sequence[Stop], order: Sequence[int], start: Coord | None) -> list[int]:
    legs = []
    prev = start
    for i in order:
        legs.append(distance_m(prev, stops[i].coord) if prev is not None else 0)
        prev = stops[i].coord
    return legs


def route_length(stops: Sequence[Stop], order: Sequence[int], start: Coord | None) -> int:
    return sum(_legs(stops, order, start))


def _exact(stops: Sequence[Stop], start: Coord | None) -> list[int]:
    n = len(stops)
    req = _required_before(stops)
    dist = [[distance_m(a.coord, b.coord) for b in stops] for a in stops]
    from_start = [distance_m(start, s.coord) if start is not None else 0 for s in stops]

    best_len = math.inf
    best: list[int] = []
    path: list[int] = []
    visited = [False] * n

    def dfs(length: int) -> None:
        nonlocal best_len, best
        if length >= best_len:
            return
        if len(path) == n:
            best_len, best = length, path.copy()
            return
        last = path[-1] if path else None
        for i in range(n):
            if visited[i] or (req[i] is not None and not visited[req[i]]):
                continue
            step = from_start[i] if last is None else dist[last][i]
            visited[i] = True
            path.append(i)
            dfs(length + step)
            path.pop()
            visited[i] = False

    dfs(0)
    return best


def _greedy(stops: Sequence[Stop], start: Coord | None) -> list[int]:
    req = _required_before(stops)
    remaining = set(range(len(stops)))
    order: list[int] = []
    prev = start
    while remaining:
        ready = [i for i in remaining if req[i] is None or req[i] not in remaining]
        nxt = min(ready, key=lambda i: (distance_m(prev, stops[i].coord) if prev is not None else 0, i))
        order.append(nxt)
        remaining.remove(nxt)
        prev = stops[nxt].coord
    return order


def _improve(stops: Sequence[Stop], order: list[int], start: Coord | None, max_rounds: int = 50) -> list[int]:
    best = order
    best_len = route_length(stops, best, start)
    n = len(best)
    for _ in range(max_rounds):
        improved = False
        # 2-opt: i..j 구간 뒤집기
        for i in range(n - 1):
            for j in range(i + 1, n):
                cand = best[:i] + best[i:j + 1][::-1] + best[j + 1:]
                if is_feasible(stops, cand):
                    cand_len = route_length(stops, cand, start)
                    if cand_len < best_len:
                        best, best_len, improved = cand, cand_len, True
        # 한 곳 옮기기
        for i in range(n):
            for j in range(n):
                if i == j:
                    continue
                cand = best[:i] + best[i + 1:]
                cand.insert(j, best[i])
                if is_feasible(stops, cand):
                    cand_len = route_length(stops, cand, start)
                    if cand_len < best_len:
                        best, best_len, improved = cand, cand_len, True
        if not improved:
            break
    return best


def estimate_minutes(total_m: int, stops: Sequence[Stop]) -> int:
    """이동 시간(평균 속도) + 들르는 대여소마다 처리 시간. 연달아 같은 대여소는 한 번으로 센다."""
    visits = 0
    prev_station = None
    for s in stops:
        if s.station_id != prev_station:
            visits += 1
        prev_station = s.station_id
    drive_min = total_m / 1000 / AVG_SPEED_KMH * 60
    return round(drive_min) + visits * SERVICE_MIN_PER_STATION


def plan_route(stops: Sequence[Stop], start: Coord | None = None) -> RoutePlan:
    """start(지금 위치)를 모르면 첫 방문지에서 출발한다고 보고 계산한다."""
    stops = list(stops)
    if not stops:
        return RoutePlan([], [], 0, 0, True)
    exact = len(stops) <= EXACT_MAX_STOPS
    order = _exact(stops, start) if exact else _improve(stops, _greedy(stops, start), start)
    ordered = [stops[i] for i in order]
    legs = _legs(stops, order, start)
    total = sum(legs)
    return RoutePlan(ordered, legs, total, estimate_minutes(total, ordered), exact)


def stops_for_order(
    order_id: int, order_type: str, from_station: str, to_station: str, from_coord: Coord, to_coord: Coord
) -> list[Stop]:
    """지시서 하나를 방문지로 펼친다. 고장 수거는 한 곳, 재배치는 수거와 배치 두 곳."""
    if order_type == "고장수거" or from_station == to_station:
        return [Stop(order_id, from_station, FAULT if order_type == "고장수거" else PICKUP, from_coord)]
    return [Stop(order_id, from_station, PICKUP, from_coord), Stop(order_id, to_station, DROPOFF, to_coord)]
