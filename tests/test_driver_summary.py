"""
serving/driver_summary.py 오늘 작업 요약 단위 테스트 (DB, 서버 없이 실행)

실행: python -m pytest tests/test_driver_summary.py
"""
from datetime import datetime

from serving.driver_summary import CompletedOrder, moved_bikes, summarize, travel_distance_m

A = (37.5600, 126.9000)
B = (37.5700, 126.9000)  # A에서 북쪽으로 약 1.11km
C = (37.5800, 126.9000)  # B에서 북쪽으로 약 1.11km


def _order(hour, order_type="일반", general=0, sprout=0, frm=A, to=B):
    return CompletedOrder(order_type, general, sprout, datetime(2026, 12, 28, hour), frm, to)


def test_moved_bikes_by_type():
    assert moved_bikes(_order(9, general=3, sprout=2)) == 5
    # 고장 수거는 general_qty가 수거한 고장 자전거 수
    assert moved_bikes(_order(9, "고장수거", general=2, sprout=0, frm=A, to=A)) == 2


def test_travel_distance_follows_completion_order():
    first = _order(9, frm=A, to=B)   # A ⇒ B
    second = _order(10, frm=B, to=C)  # B ⇒ C (직전 도착과 같은 곳에서 출발)
    # 입력 순서와 상관없이 완료 시각 순서로 이어 붙인다
    assert 2200 <= travel_distance_m([second, first]) <= 2240


def test_travel_distance_includes_gap_between_orders():
    first = _order(9, frm=A, to=B)
    second = _order(10, frm=A, to=B)  # B에서 다시 A로 돌아가 출발
    assert 3300 <= travel_distance_m([first, second]) <= 3360


def test_fault_pickup_same_station_has_no_leg():
    assert travel_distance_m([_order(9, "고장수거", general=1, frm=A, to=A)]) == 0


def test_unknown_coords_count_as_zero():
    assert travel_distance_m([_order(9, frm=None, to=B), _order(10, frm=B, to=None)]) == 0


def test_summarize_empty_and_rounding():
    empty = summarize([])
    assert (empty.completed_orders, empty.moved_bikes, empty.distance_km) == (0, 0, 0.0)
    s = summarize([_order(9, general=4, frm=A, to=B), _order(11, "고장수거", general=1, frm=C, to=C)])
    assert s.completed_orders == 2
    assert s.moved_bikes == 5
    assert s.distance_km == 2.2  # A ⇒ B 1.11km + B ⇒ C 1.11km
