"""
고장 학습 사진 내려받기 스크립트의 순수 함수 테스트 (Supabase 접속 없이 실행)

실행: python -m pytest tests/test_fault_download.py
"""
from collections import Counter
from datetime import datetime, timedelta

from ml.fault.download_train import (
    TrainObject,
    group_by_time,
    has_bundle,
    merge_label_rows,
    parse_train_key,
    safe_local_name,
    summary_lines,
)
from ml.fault.split import group_key


def test_parse_train_key_accepts_label_folders():
    assert parse_train_key("train/tire/20261229_153012.jpg") == TrainObject(
        key="train/tire/20261229_153012.jpg", label="tire", name="20261229_153012.jpg"
    )
    assert parse_train_key("train/other/b001_1.PNG").label == "other"


def test_parse_train_key_skips_with_reason():
    assert parse_train_key("reports/2026/12/abc.jpg") == "train/ 밖"
    assert "목록에 없는" in parse_train_key("train/bell/a.jpg")
    assert parse_train_key("train/tire/notes.txt") == "사진 파일이 아님"
    assert "폴더 구조" in parse_train_key("train/tire/sub/a.jpg")
    assert "폴더 구조" in parse_train_key("train/a.jpg")


def test_phone_names_do_not_become_one_bundle():
    # 같은 날 찍은 사진이 날짜 하나로 묶이지 않도록 "_"를 "-"로
    a = safe_local_name("20261229_153012.jpg")
    b = safe_local_name("20261229_160455.jpg")
    assert "_" not in a
    assert group_key_of(a) != group_key_of(b)
    assert safe_local_name("IMG_1234.JPEG") == "IMG-1234.jpeg"


def test_bundle_names_are_kept():
    assert has_bundle("b012_1.jpg")
    assert safe_local_name("b012_1.jpg") == "b012_1.jpg"
    assert not has_bundle("20261229_153012.jpg")
    assert not has_bundle("IMG_1234.jpg")


def test_unsafe_characters_are_replaced():
    assert safe_local_name("사진 (1).jpg") == "사진-1.jpg"


def test_group_by_time_joins_close_shots():
    t0 = datetime(2026, 12, 29, 15, 30, 0)
    items = [
        ("a.jpg", t0),
        ("b.jpg", t0 + timedelta(seconds=40)),
        ("c.jpg", t0 + timedelta(seconds=100)),  # b와 60초 차이 ⇒ 같은 묶음
        ("d.jpg", t0 + timedelta(minutes=10)),  # 다른 자전거
        ("e.jpg", None),  # 촬영 시각 없음 ⇒ 혼자 한 묶음
    ]
    g = group_by_time(items, gap_seconds=90)
    assert g["a.jpg"] == g["b.jpg"] == g["c.jpg"] == "t20261229153000"
    assert g["d.jpg"] == "t20261229154000"
    assert g["e.jpg"] not in {g["a.jpg"], g["d.jpg"]}


def test_grouped_names_split_by_bundle():
    names = [f"{bundle}_{name}" for name, bundle in group_by_time([("x-1.jpg", datetime(2026, 1, 1)), ("x-2.jpg", None)]).items()]
    assert len({group_key(_P(n)) for n in names}) == 2


def test_merge_label_rows_keeps_existing_and_skips_duplicates():
    existing = [{"file": "b001_1.jpg", "label": "tire", "source": "self", "license": "", "taken_by": "장수연", "note": "흐림"}]
    new = [
        {"file": "b001_1.jpg", "label": "tire", "source": "self", "taken_by": "x"},
        {"file": "t1_a.jpg", "label": "chain", "source": "public", "taken_by": ""},
    ]
    merged = merge_label_rows(existing, new)
    assert merged[0]["note"] == "흐림"
    assert len(merged) == 2
    assert merged[1] == {"file": "t1_a.jpg", "label": "chain", "source": "public", "license": "", "taken_by": "", "note": ""}


def test_summary_lines_cover_every_label():
    lines = summary_lines(Counter({"tire": 200, "chain": 120, "brake": 30}))
    assert len(lines) == 8
    assert "목표 달성" in lines[0]
    assert "최소 충족" in lines[1]
    assert "90장 부족" in lines[2]
    assert "120장 부족" in lines[-1]


class _P:
    """split.group_key가 쓰는 stem만 흉내"""

    def __init__(self, name: str):
        self.stem = name.rsplit(".", 1)[0]


def group_key_of(name: str) -> str:
    return group_key(_P(name))
