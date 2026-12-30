"""
공개 고장 사진(DelftBikes, Roboflow)을 고장 종류 폴더로 정리하기 (이슈 #80).

- delft: DelftBikes 부품 상자 중 "손상" 상태(페달은 "없음"도)를 잘라 종류 폴더에 넣는다.
- rf: Roboflow 내보내기(YOLO 형식) 중 고장 클래스가 있는 사진을 손 분류용 폴더에 모은다.
- labels: labels.csv의 공개 사진 줄에 출처와 사용 조건(license)을 채운다.

파일 이름
- DelftBikes: publicdelft<사진 번호>_<부품>-<상태>.jpg
- Roboflow: publicrf<프로젝트>0001_1.jpg
- "글자+숫자_" 모양이라 download_train.py가 이름을 바꾸지 않고, split.py가 같은 자전거 사진을 한 묶음으로 나눔
- download_train.py는 이름이 public으로 시작하면 source를 public으로 기록함

실행 예
  python ml/fault/prepare_public.py delft --images DelftBikes/train --annotations DelftBikes/train_annotations.json --inspect
  python ml/fault/prepare_public.py delft --images DelftBikes/train --annotations DelftBikes/train_annotations.json --out ml/fault/data/public/delft --dry-run
  python ml/fault/prepare_public.py rf --export ml/fault/data/public_src/rf/broken-bike-detection --project broken-bike-detection --out ml/fault/data/public/sort
  python ml/fault/prepare_public.py labels --labels ml/fault/data/labels.csv
"""
import argparse
import csv
import json
import re
import shutil
import sys
from collections import Counter, defaultdict
from pathlib import Path

from PIL import Image, ImageOps

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from serving.fault_label import FAULT_CODES  # noqa: E402

IMAGE_SUFFIXES = {".jpg", ".jpeg", ".png", ".webp"}
MAX_SIDE = 1024          # README 규칙: 긴 변 1024px 정도로 줄여서 올리기
MIN_CROP_SIDE = 48       # 이보다 작은 부품 상자는 판별에 쓸모가 없어 건너뜀
CROP_MARGIN = 0.25       # 부품 상자 둘레로 넓혀 자르는 비율 (주변이 조금 보여야 부위를 알아봄)

LICENSES = {
    "publicdelft": "CC BY-SA 4.0 (DelftBikes, 4TU.ResearchData, doi:10.4121/14866116)",
    "publicrfbrokenbikedetection": "CC BY 4.0 (Roboflow Universe: project-2nc9g/broken-bike-detection)",
    "publicrfbrokenbicycleksj": "CC BY 4.0 (Roboflow Universe: ksj-l1zan/-qjk4k)",
    "publicrfbrokenbicycle": "CC BY 4.0 (Roboflow Universe: university-g5jnl/broken-bicycle-2)",
}

# 부품 이름(소문자) 안의 낱말 ⇒ 고장 종류. 위에서부터 먼저 맞는 것.
PART_RULES: list[tuple[str, tuple[str, ...]]] = [
    ("brake", ("brake", "break")),      # back_hand_break 같은 철자도 잡기
    ("pedal", ("pedal",)),
    ("saddle", ("saddle", "seat")),
    ("chain", ("chain", "gear")),
    ("tire", ("wheel", "tire", "tyre")),
    ("basket", ("basket", "handle", "steer")),
    ("lock", ("lock",)),
]
DAMAGED_WORDS = ("damage", "broken", "defect")
ABSENT_WORDS = ("absent", "missing")


# ---------- 공통 ----------

def part_to_code(part: str) -> str | None:
    name = part.lower()
    for code, words in PART_RULES:
        if any(w in name for w in words):
            return code
    return None


def state_kind(state) -> str:
    """상태 값 ⇒ damaged / absent / intact / occluded / unknown."""
    if state is None:
        return "unknown"
    s = str(state).lower()
    if any(w in s for w in DAMAGED_WORDS):
        return "damaged"
    if any(w in s for w in ABSENT_WORDS):
        return "absent"
    if "occlu" in s:
        return "occluded"
    if "intact" in s or "normal" in s or "present" in s:
        return "intact"
    return "unknown"


def wanted(code: str | None, kind: str, with_lock: bool) -> bool:
    if code is None:
        return False
    if code == "lock" and not with_lock:
        return False  # DelftBikes 잠금은 네덜란드식 바퀴 잠금이라 따릉이 단말기와 다름
    if kind == "damaged":
        return True
    return kind == "absent" and code == "pedal"  # 페달 빠짐


def safe(text: str) -> str:
    return re.sub(r"[^0-9A-Za-z\-]+", "-", text).strip("-").lower() or "x"


def letters(text: str) -> str:
    return re.sub(r"[^a-z]+", "", text.lower()) or "x"


def bike_number(stem: str, seen: dict[str, int]) -> str:
    """사진 이름에서 숫자만 (묶음 번호로 쓰려면 글자+숫자 모양이어야 함). 숫자가 없으면 차례 번호."""
    digits = re.sub(r"\D+", "", stem)
    if digits:
        return digits
    return f"9{seen.setdefault(stem, len(seen)):06d}"


def shrink(img: Image.Image) -> Image.Image:
    img = ImageOps.exif_transpose(img).convert("RGB")
    if max(img.size) > MAX_SIDE:
        img.thumbnail((MAX_SIDE, MAX_SIDE))
    return img


# ---------- DelftBikes 주석 읽기 ----------

def _first(d: dict, keys: tuple[str, ...]):
    for k in keys:
        if isinstance(d, dict) and k in d and d[k] is not None:
            return d[k]
    return None


def _bbox(entry: dict) -> tuple[float, float, float, float] | None:
    """여러 모양의 상자를 (x, y, w, h)로."""
    box = _first(entry, ("absolute_bounding_box", "bbox", "bounding_box", "box"))
    if box is None:
        return None
    if isinstance(box, (list, tuple)) and len(box) == 4:
        return tuple(float(v) for v in box)  # COCO: x, y, w, h
    if isinstance(box, dict):
        if {"left", "top", "width", "height"} <= box.keys():
            return float(box["left"]), float(box["top"]), float(box["width"]), float(box["height"])
        if {"x", "y", "width", "height"} <= box.keys():
            return float(box["x"]), float(box["y"]), float(box["width"]), float(box["height"])
        if {"xmin", "ymin", "xmax", "ymax"} <= box.keys():
            return (float(box["xmin"]), float(box["ymin"]),
                    float(box["xmax"]) - float(box["xmin"]), float(box["ymax"]) - float(box["ymin"]))
    return None


def _state(entry: dict):
    s = _first(entry, ("object_state", "state", "status"))
    if s is None and isinstance(entry.get("attributes"), dict):
        s = _first(entry["attributes"], ("object_state", "state", "status"))
    return s


def iter_delft_parts(data) -> list[tuple[str, str, tuple, object]]:
    """(사진 파일 이름, 부품 이름, 상자, 상태) 목록. 사진별 사전 형식과 COCO 형식 모두 읽음."""
    out = []
    if isinstance(data, dict) and "annotations" in data and "images" in data:  # COCO
        images = {im["id"]: im["file_name"] for im in data["images"]}
        cats = {c["id"]: c["name"] for c in data.get("categories", [])}
        for ann in data["annotations"]:
            box = _bbox(ann)
            if box is None:
                continue
            out.append((images.get(ann["image_id"], ""), cats.get(ann.get("category_id"), str(ann.get("category_id"))),
                        box, _state(ann)))
        return out
    if isinstance(data, dict):  # { "123.jpg": {"parts": {부품: {...}}} }
        for fname, rec in data.items():
            parts = rec.get("parts", rec) if isinstance(rec, dict) else {}
            if isinstance(parts, dict):
                items = parts.items()
            elif isinstance(parts, list):
                items = ((_first(p, ("part_name", "name", "label")) or str(i), p) for i, p in enumerate(parts))
            else:
                continue
            for pname, p in items:
                if not isinstance(p, dict):
                    continue
                box = _bbox(p)
                if box is None:
                    continue
                pname = _first(p, ("part_name",)) or pname
                out.append((fname, str(pname), box, _state(p)))
    return out


def crop_part(img: Image.Image, box: tuple) -> Image.Image | None:
    x, y, w, h = box
    if w < MIN_CROP_SIDE or h < MIN_CROP_SIDE:
        return None
    mx, my = w * CROP_MARGIN, h * CROP_MARGIN
    left, top = max(0, int(x - mx)), max(0, int(y - my))
    right, bottom = min(img.width, int(x + w + mx)), min(img.height, int(y + h + my))
    if right - left < MIN_CROP_SIDE or bottom - top < MIN_CROP_SIDE:
        return None
    return img.crop((left, top, right, bottom))


def cmd_delft(args) -> None:
    data = json.loads(Path(args.annotations).read_text(encoding="utf-8"))
    parts = iter_delft_parts(data)
    if args.inspect:
        sample = next(iter(data.items())) if isinstance(data, dict) and "annotations" not in data else None
        print("읽은 부품 상자:", len(parts))
        if sample:
            print("첫 사진 주석:", json.dumps(sample, ensure_ascii=False)[:1500])
        print("부품 이름:", sorted({p[1] for p in parts}))
        print("상태 값:", Counter(str(p[3]) for p in parts).most_common())
        print("부품 ⇒ 종류:", {n: part_to_code(n) for n in sorted({p[1] for p in parts})})
        return

    picked: dict[str, list] = defaultdict(list)
    for fname, pname, box, state in parts:
        code = part_to_code(pname)
        kind = state_kind(state)
        if wanted(code, kind, args.with_lock):
            picked[code].append((fname, pname, box, kind))

    print("고를 수 있는 부품 상자 (자르기 전):")
    for code in FAULT_CODES:
        print(f"  {code}: {len(picked.get(code, []))}")
    if args.dry_run:
        return

    out = Path(args.out)
    images_dir = Path(args.images)
    made = Counter()
    skipped = Counter()
    numbers: dict[str, int] = {}
    for code, rows in picked.items():
        (out / code).mkdir(parents=True, exist_ok=True)
        for fname, pname, box, kind in rows:
            if made[code] >= args.limit:
                skipped["종류별 상한"] += 1
                continue
            src = images_dir / Path(fname).name
            if not src.exists():
                skipped["사진 파일 없음"] += 1
                continue
            with Image.open(src) as im:
                im = ImageOps.exif_transpose(im)  # 상자 좌표는 원본 기준이라 회전만 맞춤
                crop = crop_part(im, box)
                if crop is None:
                    skipped["상자가 너무 작음"] += 1
                    continue
                name = f"publicdelft{bike_number(Path(fname).stem, numbers)}_{safe(pname)}-{kind}.jpg"
                shrink(crop).save(out / code / name, quality=90)
                made[code] += 1
    print("만든 사진:", dict(made))
    print("건너뜀:", dict(skipped))
    print(f"결과: {out}/<종류>/ ⇒ 눈으로 훑어보고 이상한 사진은 지운 뒤 올리기")


# ---------- Roboflow (YOLO 내보내기) ----------

def _yolo_names(export: Path) -> list[str]:
    yaml_path = next(export.glob("data.yaml"), None)
    if yaml_path is None:
        return []
    text = yaml_path.read_text(encoding="utf-8")
    m = re.search(r"names:\s*\[(.*?)\]", text, re.S)
    if m:
        return [n.strip().strip("'\"") for n in m.group(1).split(",") if n.strip()]
    names = re.findall(r"^\s*-\s*['\"]?(.+?)['\"]?\s*$", text.split("names:", 1)[-1], re.M)
    return names


def cmd_rf(args) -> None:
    export = Path(args.export)
    names = _yolo_names(export)
    broken_ids = {i for i, n in enumerate(names) if "broken" in n.lower() or "damage" in n.lower()}
    if not names:
        print("data.yaml을 못 찾아 모든 사진을 고장 사진으로 봄")
    else:
        print("클래스:", names, "⇒ 고장으로 볼 클래스 번호:", sorted(broken_ids))

    out = Path(args.out) / letters(args.project)
    out.mkdir(parents=True, exist_ok=True)
    seen = 0
    kept = 0
    for img_path in sorted(export.rglob("*")):
        if img_path.suffix.lower() not in IMAGE_SUFFIXES or "images" not in img_path.parts:
            continue
        seen += 1
        if names:
            label_path = Path(*["labels" if p == "images" else p for p in img_path.parts]).with_suffix(".txt")
            if not label_path.exists():
                continue
            ids = {int(line.split()[0]) for line in label_path.read_text().splitlines() if line.strip()}
            if not ids & broken_ids:
                continue
        kept += 1
        name = f"publicrf{letters(args.project)}{kept:04d}_1.jpg"
        if not args.dry_run:
            with Image.open(img_path) as im:
                shrink(im).save(out / name, quality=90)
    print(f"사진 {seen}장 중 고장 사진 {kept}장" + ("" if args.dry_run else f" ⇒ {out}/"))
    print("Roboflow 내보내기는 증강 사진이 섞일 수 있음 ⇒ 비슷한 사진은 한 장만 남기기")
    print("다음: 사진을 보고 ml/fault/data/public/<종류>/로 옮기기 (어디에도 안 맞으면 other)")


# ---------- labels.csv 사용 조건 채우기 ----------

def license_for(name: str) -> str | None:
    for prefix in sorted(LICENSES, key=len, reverse=True):
        if name.startswith(prefix):
            return LICENSES[prefix]
    return None


def cmd_labels(args) -> None:
    path = Path(args.labels)
    with path.open(encoding="utf-8", newline="") as f:
        reader = csv.DictReader(f)
        fields = reader.fieldnames
        rows = list(reader)
    filled = 0
    for row in rows:
        name = Path(row.get("file", "")).name
        lic = license_for(name)
        if lic and not row.get("license"):
            row["license"] = lic
            row["source"] = "public"
            filled += 1
    if not args.dry_run:
        backup = path.with_suffix(".csv.bak")
        shutil.copy2(path, backup)
        with path.open("w", encoding="utf-8", newline="") as f:
            w = csv.DictWriter(f, fieldnames=fields)
            w.writeheader()
            w.writerows(rows)
    print(f"사용 조건을 채운 줄: {filled}")


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)

    d = sub.add_parser("delft", help="DelftBikes 손상 부품 잘라 종류 폴더에 넣기")
    d.add_argument("--images", required=True)
    d.add_argument("--annotations", required=True)
    d.add_argument("--out", default="ml/fault/data/public/delft")
    d.add_argument("--limit", type=int, default=200, help="종류당 최대 장수 (README 1차 목표 200장)")
    d.add_argument("--with-lock", action="store_true", help="잠금장치도 넣기 (기본은 뺌)")
    d.add_argument("--inspect", action="store_true", help="주석 모양과 부품 이름만 보기")
    d.add_argument("--dry-run", action="store_true")
    d.set_defaults(func=cmd_delft)

    r = sub.add_parser("rf", help="Roboflow YOLO 내보내기에서 고장 사진 모으기")
    r.add_argument("--export", required=True)
    r.add_argument("--project", required=True, help="파일 이름에 붙일 이름 (폴더 이름과 같게): broken-bike-detection, broken-bicycle-ksj, broken-bicycle-2")
    r.add_argument("--out", default="ml/fault/data/public/sort")
    r.add_argument("--dry-run", action="store_true")
    r.set_defaults(func=cmd_rf)

    lab = sub.add_parser("labels", help="labels.csv 공개 사진 줄에 사용 조건 채우기")
    lab.add_argument("--labels", default="ml/fault/data/labels.csv")
    lab.add_argument("--dry-run", action="store_true")
    lab.set_defaults(func=cmd_labels)

    args = p.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
