"""
지금 위치에서 가까운 대여소를 고르는 공용 로직 (DB, 서버 패키지 없이 테스트 가능).

쓰는 곳
    - 이용 중 화면의 "가까운 반납 가능 대여소" (mode=return: 빈 거치대가 있는 곳)
    - 챗봇 에이전트의 "근처에 자전거 많은 곳" (mode=rent: 자전거가 있는 곳)

DB 조회와 예상 재고 계산은 routers/station.py의 /station/nearby가 하고,
여기서는 거리 계산, 후보 고르기, 대여 또는 반납 가능 여부만 판단한다.
"""
import math
from dataclasses import dataclass
from typing import Iterable

MODE_RENT = "rent"
MODE_RETURN = "return"
MODES = (MODE_RENT, MODE_RETURN)

_EARTH_RADIUS_M = 6_371_000.0


@dataclass(frozen=True)
class StationPoint:
    station_id: str
    lat: float
    lon: float


@dataclass(frozen=True)
class NearbyPick:
    station_id: str
    distance_m: int
    bikes: int
    capacity: int
    empty_docks: int


def distance_m(lat1: float, lon1: float, lat2: float, lon2: float) -> int:
    """두 지점 사이 직선거리(m). serving/mapping.haversine_km는 0.01km 단위로 반올림해
    가까운 대여소끼리 순서가 뒤바뀔 수 있어 미터 단위로 따로 계산한다."""
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dphi = math.radians(lat2 - lat1)
    dlambda = math.radians(lon2 - lon1)
    a = math.sin(dphi / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dlambda / 2) ** 2
    return round(_EARTH_RADIUS_M * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a)))


def nearest_points(
    points: Iterable[StationPoint], lat: float, lon: float, k: int, radius_m: int | None = None
) -> list[tuple[StationPoint, int]]:
    """가까운 순서로 k곳 (radius_m 밖은 제외). 거리가 같으면 대여소 ID 순서."""
    scored = []
    for p in points:
        d = distance_m(lat, lon, p.lat, p.lon)
        if radius_m is not None and d > radius_m:
            continue
        scored.append((p, d))
    scored.sort(key=lambda item: (item[1], item[0].station_id))
    return scored[: max(0, k)]


def empty_docks(bikes: int, capacity: int) -> int:
    return max(0, capacity - bikes)


def is_available(mode: str, bikes: int, capacity: int) -> bool:
    """대여: 자전거가 한 대 이상 / 반납: 빈 거치대가 한 칸 이상."""
    if mode == MODE_RENT:
        return bikes > 0
    if mode == MODE_RETURN:
        return empty_docks(bikes, capacity) > 0
    raise ValueError(f"mode는 rent 또는 return: {mode}")


def pick_available(
    candidates: list[tuple[StationPoint, int]],
    stocks: dict[str, tuple[int, int]],
    mode: str,
    limit: int,
) -> list[NearbyPick]:
    """거리순 후보 중 대여(또는 반납)할 수 있는 곳을 limit개까지.
    stocks는 대여소별 (지금 대수, 거치대 수). 대수를 모르는 대여소는 건너뛴다."""
    picked: list[NearbyPick] = []
    for point, dist in candidates:
        stock = stocks.get(point.station_id)
        if stock is None:
            continue
        bikes, capacity = stock
        if not is_available(mode, bikes, capacity):
            continue
        picked.append(NearbyPick(point.station_id, dist, bikes, capacity, empty_docks(bikes, capacity)))
        if len(picked) >= limit:
            break
    return picked
