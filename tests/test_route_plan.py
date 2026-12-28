"""
serving/route_plan.py 최단 방문 순서 단위 테스트 (DB, 서버 없이 실행)

실행: python -m pytest tests/test_route_plan.py
"""
import itertools
import random

from serving.route_plan import (
    DROPOFF,
    EXACT_MAX_STOPS,
    FAULT,
    PICKUP,
    Stop,
    is_feasible,
    plan_route,
    route_length,
    stops_for_order,
)

# 동서로 늘어선 대여소 (경도 0.01도 ≈ 880m)
W = (37.56, 126.90)
M = (37.56, 126.91)
E = (37.56, 126.92)


def test_stops_for_order_shapes():
    fault = stops_for_order(1, "고장수거", "S1", "S1", W, W)
    assert [s.action for s in fault] == [FAULT]
    move = stops_for_order(2, "일반", "S1", "S2", W, E)
    assert [(s.station_id, s.action) for s in move] == [("S1", PICKUP), ("S2", DROPOFF)]


def test_pickup_before_dropoff_even_if_longer():
    # 지금 위치가 동쪽 끝이라 도착 대여소(E)가 가장 가깝지만, 수거(W)를 먼저 해야 함
    stops = stops_for_order(1, "일반", "SW", "SE", W, E)
    plan = plan_route(stops, start=E)
    assert [s.action for s in plan.stops] == [PICKUP, DROPOFF]
    assert plan.exact


def test_visits_nearest_first_on_a_line():
    stops = [Stop(1, "SE", FAULT, E), Stop(2, "SW", FAULT, W), Stop(3, "SM", FAULT, M)]
    plan = plan_route(stops, start=W)
    assert [s.station_id for s in plan.stops] == ["SW", "SM", "SE"]
    assert plan.legs_m[0] == 0
    assert plan.total_m == sum(plan.legs_m)


def test_without_location_first_leg_is_zero():
    stops = [Stop(1, "SE", FAULT, E), Stop(2, "SW", FAULT, W)]
    plan = plan_route(stops, start=None)
    assert plan.legs_m[0] == 0
    assert 1700 <= plan.total_m <= 1800  # W와 E 사이 한 번만


def test_estimate_minutes_counts_same_station_once():
    stops = [Stop(1, "S", FAULT, W), Stop(2, "S", FAULT, W)]
    plan = plan_route(stops, start=W)
    assert plan.total_m == 0
    assert plan.estimated_min == 5  # 처리 시간 한 번


def _random_stops(rng, n_orders):
    stops = []
    for oid in range(n_orders):
        a = (37.5 + rng.random() * 0.1, 126.9 + rng.random() * 0.1)
        if rng.random() < 0.4:
            stops += stops_for_order(oid, "고장수거", f"F{oid}", f"F{oid}", a, a)
        else:
            b = (37.5 + rng.random() * 0.1, 126.9 + rng.random() * 0.1)
            stops += stops_for_order(oid, "일반", f"A{oid}", f"B{oid}", a, b)
    return stops


def test_exact_matches_brute_force():
    rng = random.Random(7)
    for _ in range(15):
        stops = _random_stops(rng, 4)[:7]
        start = (37.55, 126.95)
        best = min(
            route_length(stops, p, start)
            for p in itertools.permutations(range(len(stops)))
            if is_feasible(stops, p)
        )
        plan = plan_route(stops, start)
        assert plan.exact
        assert plan.total_m == best


def test_large_route_is_feasible_and_not_worse_than_input_order():
    rng = random.Random(11)
    stops = _random_stops(rng, 10)
    assert len(stops) > EXACT_MAX_STOPS
    start = (37.55, 126.95)
    plan = plan_route(stops, start)
    assert not plan.exact
    index = {id(s): i for i, s in enumerate(stops)}
    order = [index[id(s)] for s in plan.stops]
    assert sorted(order) == list(range(len(stops)))
    assert is_feasible(stops, order)
    assert plan.total_m <= route_length(stops, list(range(len(stops))), start)


def test_empty_route():
    plan = plan_route([], start=W)
    assert plan.stops == [] and plan.total_m == 0 and plan.estimated_min == 0
