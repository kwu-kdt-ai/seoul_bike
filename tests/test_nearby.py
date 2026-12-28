"""
serving/nearby.py 가까운 대여소 고르기 단위 테스트 (DB, 서버 없이 실행)

실행: python -m pytest tests/test_nearby.py
"""
from serving.nearby import (
    MODE_RENT,
    MODE_RETURN,
    StationPoint,
    distance_m,
    empty_docks,
    is_available,
    nearest_points,
    pick_available,
)

# 마포구청 근처 기준점
HERE = (37.5663, 126.9019)

POINTS = [
    StationPoint("ST-FAR", 37.5800, 126.9200),  # 약 2.2km
    StationPoint("ST-NEAR", 37.5665, 126.9020),  # 약 24m
    StationPoint("ST-MID", 37.5700, 126.9050),  # 약 490m
    StationPoint("ST-OUT", 37.6500, 127.0500),  # 15km 넘게 떨어짐
]


def test_distance_m_known_value():
    # 위도 0.01도 차이는 약 1.11km
    assert 1100 <= distance_m(37.56, 126.9, 37.57, 126.9) <= 1120
    assert distance_m(*HERE, *HERE) == 0


def test_nearest_points_sorted_and_radius():
    result = nearest_points(POINTS, *HERE, k=10, radius_m=3000)
    assert [p.station_id for p, _ in result] == ["ST-NEAR", "ST-MID", "ST-FAR"]
    distances = [d for _, d in result]
    assert distances == sorted(distances)


def test_nearest_points_k_limit_and_no_radius():
    assert [p.station_id for p, _ in nearest_points(POINTS, *HERE, k=2)] == ["ST-NEAR", "ST-MID"]
    assert len(nearest_points(POINTS, *HERE, k=10)) == 4
    assert nearest_points(POINTS, *HERE, k=0) == []


def test_nearest_points_tie_breaks_by_id():
    same = [StationPoint("B", 37.0, 127.0), StationPoint("A", 37.0, 127.0)]
    assert [p.station_id for p, _ in nearest_points(same, 37.0, 127.0, k=2)] == ["A", "B"]


def test_empty_docks_never_negative():
    assert empty_docks(3, 10) == 7
    assert empty_docks(12, 10) == 0  # 공공 API 대수가 거치대 수보다 많을 때


def test_is_available_by_mode():
    assert is_available(MODE_RENT, 1, 10)
    assert not is_available(MODE_RENT, 0, 10)
    assert is_available(MODE_RETURN, 9, 10)
    assert not is_available(MODE_RETURN, 10, 10)
    assert not is_available(MODE_RETURN, 0, 0)  # 거치대 수를 모르면 반납 대상에서 제외


def test_is_available_unknown_mode():
    try:
        is_available("park", 1, 10)
    except ValueError:
        return
    raise AssertionError("모르는 mode는 ValueError")


def test_pick_available_return_skips_full_and_unknown():
    candidates = nearest_points(POINTS, *HERE, k=10, radius_m=3000)
    stocks = {"ST-NEAR": (10, 10), "ST-FAR": (2, 10)}  # ST-NEAR는 가득, ST-MID는 대수 모름
    picks = pick_available(candidates, stocks, MODE_RETURN, limit=5)
    assert [p.station_id for p in picks] == ["ST-FAR"]
    assert picks[0].empty_docks == 8


def test_pick_available_rent_respects_limit():
    candidates = nearest_points(POINTS, *HERE, k=10)
    stocks = {"ST-NEAR": (3, 10), "ST-MID": (0, 10), "ST-FAR": (5, 10), "ST-OUT": (7, 10)}
    picks = pick_available(candidates, stocks, MODE_RENT, limit=2)
    assert [p.station_id for p in picks] == ["ST-NEAR", "ST-FAR"]
    assert picks[0].bikes == 3 and picks[0].capacity == 10
