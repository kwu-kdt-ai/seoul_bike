"""
공개 고장 사진 정리 스크립트 테스트 (사진은 그 자리에서 만들어 씀)

실행: python -m pytest tests/test_fault_public.py
"""
import csv
import json
import re
from types import SimpleNamespace

from PIL import Image

from ml.fault.prepare_public import (
    cmd_delft,
    cmd_labels,
    cmd_rf,
    crop_part,
    iter_delft_parts,
    license_for,
    part_to_code,
    state_kind,
    wanted,
)
from ml.fault.split import group_key

BUNDLE = re.compile(r"^[A-Za-z]+\d+_.+")  # download_train.has_bundle과 같은 모양


def test_part_names_map_to_fault_codes():
    assert part_to_code("front_wheel") == "tire"
    assert part_to_code("back_hand_break") == "brake"
    assert part_to_code("front_pedal") == "pedal"
    assert part_to_code("saddle") == "saddle"
    assert part_to_code("chain") == "chain"
    assert part_to_code("gear_case") == "chain"
    assert part_to_code("steer") == "basket"
    assert part_to_code("lock") == "lock"
    assert part_to_code("bell") is None


def test_states_and_what_is_picked():
    assert state_kind("damaged") == "damaged"
    assert state_kind("absent") == "absent"
    assert state_kind("intact") == "intact"
    assert state_kind("occluded") == "occluded"
    assert wanted("tire", "damaged", with_lock=False)
    assert not wanted("tire", "absent", with_lock=False)
    assert wanted("pedal", "absent", with_lock=False)  # 페달 빠짐
    assert not wanted("lock", "damaged", with_lock=False)
    assert wanted("lock", "damaged", with_lock=True)
    assert not wanted("saddle", "intact", with_lock=False)


def test_reads_per_image_and_coco_annotations():
    per_image = {"1.jpg": {"parts": {"front_wheel": {
        "object_state": "damaged",
        "absolute_bounding_box": {"left": 1, "top": 2, "width": 3, "height": 4}}}}}
    assert iter_delft_parts(per_image) == [("1.jpg", "front_wheel", (1.0, 2.0, 3.0, 4.0), "damaged")]
    coco = {"images": [{"id": 7, "file_name": "7.jpg"}], "categories": [{"id": 1, "name": "saddle"}],
            "annotations": [{"image_id": 7, "category_id": 1, "bbox": [5, 6, 7, 8], "attributes": {"state": "damaged"}}]}
    assert iter_delft_parts(coco) == [("7.jpg", "saddle", (5.0, 6.0, 7.0, 8.0), "damaged")]


def test_crop_skips_tiny_boxes_and_stays_inside_image():
    img = Image.new("RGB", (200, 100))
    assert crop_part(img, (0, 0, 10, 10)) is None
    crop = crop_part(img, (150, 50, 60, 60))
    assert crop is not None and crop.width <= 200 and crop.height <= 100


def test_delft_crops_into_label_folders(tmp_path):
    imgs = tmp_path / "imgs"
    imgs.mkdir()
    Image.new("RGB", (800, 600)).save(imgs / "0012.jpg")
    ann = {"0012.jpg": {"parts": {
        "front_wheel": {"object_state": "damaged", "absolute_bounding_box": {"left": 50, "top": 300, "width": 250, "height": 250}},
        "front_pedal": {"object_state": "absent", "absolute_bounding_box": {"left": 400, "top": 450, "width": 60, "height": 50}},
        "saddle": {"object_state": "intact", "absolute_bounding_box": {"left": 300, "top": 100, "width": 80, "height": 60}},
    }}}
    ann_path = tmp_path / "ann.json"
    ann_path.write_text(json.dumps(ann))
    out = tmp_path / "out"
    cmd_delft(SimpleNamespace(images=str(imgs), annotations=str(ann_path), out=str(out), limit=200,
                              with_lock=False, inspect=False, dry_run=False))
    tire = [p.name for p in (out / "tire").iterdir()]
    pedal = [p.name for p in (out / "pedal").iterdir()]
    assert tire == ["publicdelft0012_front-wheel-damaged.jpg"]
    assert pedal == ["publicdelft0012_front-pedal-absent.jpg"]
    assert not (out / "saddle").exists()
    # download_train이 이름을 바꾸지 않고, split.py가 같은 자전거로 묶음
    assert BUNDLE.match(tire[0])
    assert group_key(out / "tire" / tire[0]) == group_key(out / "pedal" / pedal[0]) == "publicdelft0012"


def test_rf_keeps_only_broken_class_and_shrinks(tmp_path):
    export = tmp_path / "export"
    (export / "train" / "images").mkdir(parents=True)
    (export / "train" / "labels").mkdir(parents=True)
    (export / "data.yaml").write_text("nc: 2\nnames: ['bike', 'broken-bike']\n")
    for i in range(4):
        Image.new("RGB", (1600, 1200)).save(export / "train" / "images" / f"{i}.jpg")
        (export / "train" / "labels" / f"{i}.txt").write_text(f"{i % 2} 0.5 0.5 0.2 0.2\n")
    out = tmp_path / "sort"
    cmd_rf(SimpleNamespace(export=str(export), project="broken-bike-detection", out=str(out), dry_run=False))
    files = sorted((out / "brokenbikedetection").iterdir())
    assert [f.name for f in files] == ["publicrfbrokenbikedetection0001_1.jpg", "publicrfbrokenbikedetection0002_1.jpg"]
    assert max(Image.open(files[0]).size) == 1024
    assert BUNDLE.match(files[0].name)


def test_labels_fill_only_public_rows(tmp_path):
    path = tmp_path / "labels.csv"
    path.write_text(
        "file,label,source,license,taken_by,note\n"
        "publicdelft0012_front-wheel-damaged.jpg,tire,public,,,\n"
        "publicrfbrokenbicycle0001_1.jpg,other,public,,,\n"
        "b001_1.jpg,tire,self,,장수연,\n",
        encoding="utf-8",
    )
    cmd_labels(SimpleNamespace(labels=str(path), dry_run=False))
    rows = list(csv.DictReader(path.open(encoding="utf-8")))
    assert rows[0]["license"].startswith("CC BY-SA 4.0")
    assert "broken-bicycle-2" in rows[1]["license"]
    assert rows[2]["license"] == "" and rows[2]["source"] == "self"
    assert license_for("publicrfbrokenbikedetection0001_1.jpg").endswith("broken-bike-detection)")
    # 이름이 겹치는 두 프로젝트도 긴 쪽부터 맞춰 서로 섞이지 않음
    assert "ksj-l1zan" in license_for("publicrfbrokenbicycleksj0001_1.jpg")
    assert "broken-bicycle-2" in license_for("publicrfbrokenbicycle0001_1.jpg")
