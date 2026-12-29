"""
Supabase Storage에 모은 고장 학습 사진을 학습 폴더로 내려받기 (이슈 #77).

- 원본 위치: 비공개 버킷 report-photos 안 train/<고장 종류>/ (신고 사진은 reports/라 겹치지 않음)
- 받는 곳: ml/fault/data/raw/<고장 종류>/ (git에 올리지 않음)
- 접속 정보는 서버와 같은 SUPABASE_S3_ENDPOINT_URL, SUPABASE_ACCESS_KEY_ID,
  SUPABASE_SECRET_ACCESS_KEY, SUPABASE_REGION, 버킷 이름은 REPORT_PHOTO_BUCKET (기본 report-photos)
- 이미 받은 사진은 건너뛴다 (받은 목록은 raw/.downloaded.json)

같은 자전거 묶음:
- split.py는 파일 이름의 첫 "_" 앞을 묶음으로 보고, 같은 묶음을 학습과 시험 중 한쪽에만 넣는다.
- 폰 사진 이름(예: 20261229_153012.jpg)을 그대로 쓰면 같은 날 사진이 모두 한 묶음이 되므로,
  "_"는 "-"로 바꾸고 촬영 시각이 GAP_SECONDS 안으로 이어지는 사진끼리 같은 묶음 번호를 붙인다.
- 이름이 이미 b012_1.jpg처럼 묶음 번호로 시작하면 그대로 둔다.
- 촬영 시각(EXIF)이 없으면 사진 한 장이 한 묶음이 된다.

실행: python ml/fault/download_train.py --taken-by 장수연
"""
import argparse
import csv
import json
import os
import re
import sys
from collections import Counter
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from serving.fault_label import FAULT_CODES  # noqa: E402

PREFIX = "train/"
DEFAULT_BUCKET = "report-photos"
IMAGE_SUFFIXES = {".jpg", ".jpeg", ".png", ".webp"}
GAP_SECONDS = 90
MIN_PER_LABEL = 120
TARGET_PER_LABEL = 200
LABEL_COLUMNS = ["file", "label", "source", "license", "taken_by", "note"]
MANIFEST_NAME = ".downloaded.json"

_BUNDLE_NAME = re.compile(r"^[A-Za-z]+\d+_.+")
_UNSAFE = re.compile(r"[^0-9A-Za-z가-힣._\-]+")


@dataclass(frozen=True)
class TrainObject:
    key: str
    label: str
    name: str


def parse_train_key(key: str) -> TrainObject | str:
    """train/<종류>/<파일> ⇒ TrainObject, 건너뛸 키면 그 까닭(문자열)."""
    if not key.startswith(PREFIX):
        return "train/ 밖"
    parts = key[len(PREFIX):].split("/")
    if len(parts) != 2 or not parts[1]:
        return "폴더 구조가 train/<종류>/<파일>이 아님"
    label, name = parts
    if label not in FAULT_CODES:
        return f"고장 종류 목록에 없는 폴더 ({label})"
    if Path(name).suffix.lower() not in IMAGE_SUFFIXES:
        return "사진 파일이 아님"
    return TrainObject(key=key, label=label, name=name)


def has_bundle(name: str) -> bool:
    return bool(_BUNDLE_NAME.match(name))


def safe_local_name(name: str) -> str:
    """묶음 번호로 시작하지 않으면 "_"를 "-"로 바꿔 split.py가 날짜 등을 묶음으로 읽지 않게 한다."""
    stem, suffix = os.path.splitext(name)
    stem = _UNSAFE.sub("-", stem).strip("-") or "photo"
    if not has_bundle(name):
        stem = stem.replace("_", "-")
    return stem + suffix.lower()


def group_by_time(items: list[tuple[str, datetime | None]], gap_seconds: int = GAP_SECONDS) -> dict[str, str]:
    """(파일 이름, 촬영 시각) ⇒ {파일 이름: 묶음 번호}. 시각이 gap 안으로 이어지면 같은 묶음."""
    groups: dict[str, str] = {}
    timed = sorted((t, n) for n, t in items if t is not None)
    current: str | None = None
    last: datetime | None = None
    for t, n in timed:
        if last is None or (t - last).total_seconds() > gap_seconds:
            current = "t" + t.strftime("%Y%m%d%H%M%S")
        groups[n] = current
        last = t
    for n, t in items:
        if t is None:
            groups[n] = "s" + re.sub(r"[^0-9A-Za-z]", "", Path(n).stem)[:24]
    return groups


def merge_label_rows(existing: list[dict], new_rows: list[dict]) -> list[dict]:
    """기존 labels.csv 줄은 그대로 두고, 아직 없는 파일만 뒤에 붙인다."""
    seen = {(r.get("label"), r.get("file")) for r in existing}
    merged = list(existing)
    for r in new_rows:
        if (r["label"], r["file"]) not in seen:
            merged.append({c: r.get(c, "") for c in LABEL_COLUMNS})
            seen.add((r["label"], r["file"]))
    return merged


def summary_lines(counts: Counter) -> list[str]:
    lines = []
    for code in FAULT_CODES:
        n = counts.get(code, 0)
        mark = "목표 달성" if n >= TARGET_PER_LABEL else "최소 충족" if n >= MIN_PER_LABEL else f"{MIN_PER_LABEL - n}장 부족"
        lines.append(f"{code:<7} {n:>4}장  {mark}")
    return lines


# ── 실행 (Supabase 접속, 파일 쓰기) ─────────────────────────────────────────────────


def capture_time(path: Path) -> datetime | None:
    """EXIF 촬영 시각 (Pillow가 없거나 정보가 없으면 None)."""
    try:
        from PIL import Image
    except ImportError:
        return None
    try:
        with Image.open(path) as img:
            exif = img.getexif()
            raw = exif.get_ifd(0x8769).get(36867) or exif.get(306)  # DateTimeOriginal, DateTime
        return datetime.strptime(str(raw), "%Y:%m:%d %H:%M:%S") if raw else None
    except Exception:
        return None


def make_client():
    missing = [n for n in ("SUPABASE_S3_ENDPOINT_URL", "SUPABASE_ACCESS_KEY_ID", "SUPABASE_SECRET_ACCESS_KEY") if not os.getenv(n)]
    if missing:
        raise SystemExit(f"환경 변수가 없어요: {', '.join(missing)}")
    import boto3
    from botocore.config import Config

    return boto3.client(
        "s3",
        endpoint_url=os.getenv("SUPABASE_S3_ENDPOINT_URL"),
        aws_access_key_id=os.getenv("SUPABASE_ACCESS_KEY_ID"),
        aws_secret_access_key=os.getenv("SUPABASE_SECRET_ACCESS_KEY"),
        region_name=os.getenv("SUPABASE_REGION", "ap-northeast-2"),
        config=Config(signature_version="s3v4", s3={"addressing_style": "path"}),
    )


def list_keys(client, bucket: str) -> list[str]:
    keys = []
    for page in client.get_paginator("list_objects_v2").paginate(Bucket=bucket, Prefix=PREFIX):
        keys += [o["Key"] for o in page.get("Contents", []) if not o["Key"].endswith("/")]
    return keys


def read_csv(path: Path) -> list[dict]:
    if not path.exists():
        return []
    with path.open(encoding="utf-8", newline="") as f:
        return list(csv.DictReader(f))


def write_csv(path: Path, rows: list[dict]) -> None:
    with path.open("w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, fieldnames=LABEL_COLUMNS)
        w.writeheader()
        w.writerows(rows)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--raw", type=Path, default=Path("ml/fault/data/raw"))
    parser.add_argument("--labels", type=Path, default=Path("ml/fault/data/labels.csv"))
    parser.add_argument("--bucket", default=os.getenv("REPORT_PHOTO_BUCKET", DEFAULT_BUCKET))
    parser.add_argument("--taken-by", default="", help="labels.csv의 taken_by 칸에 넣을 이름")
    parser.add_argument("--gap", type=int, default=GAP_SECONDS, help="같은 묶음으로 볼 촬영 간격(초)")
    parser.add_argument("--dry-run", action="store_true", help="받지 않고 목록만 보기")
    args = parser.parse_args()

    client = make_client()
    manifest_path = args.raw / MANIFEST_NAME
    manifest: dict[str, str] = json.loads(manifest_path.read_text(encoding="utf-8")) if manifest_path.exists() else {}

    todo: list[TrainObject] = []
    skipped: Counter = Counter()
    for key in list_keys(client, args.bucket):
        parsed = parse_train_key(key)
        if isinstance(parsed, str):
            skipped[parsed] += 1
        elif key in manifest and (args.raw / parsed.label / manifest[key]).exists():
            skipped["이미 받음"] += 1
        else:
            todo.append(parsed)

    print(f"새로 받을 사진 {len(todo)}장")
    for reason, n in skipped.items():
        print(f"  건너뜀 {n}장: {reason}")
    if args.dry_run or not todo:
        return

    by_label: dict[str, list[tuple[TrainObject, Path]]] = {}
    for obj in todo:
        folder = args.raw / obj.label
        folder.mkdir(parents=True, exist_ok=True)
        dest = folder / safe_local_name(obj.name)
        client.download_file(args.bucket, obj.key, str(dest))
        by_label.setdefault(obj.label, []).append((obj, dest))

    new_rows = []
    for label, pairs in by_label.items():
        loose = [(d.name, capture_time(d)) for o, d in pairs if not has_bundle(d.name)]
        bundles = group_by_time(loose, args.gap)
        for obj, dest in pairs:
            if dest.name in bundles:
                renamed = dest.with_name(f"{bundles[dest.name]}_{dest.name}")
                dest.rename(renamed)
                dest = renamed
            manifest[obj.key] = dest.name
            source = "public" if obj.name.lower().startswith("public") else "self"
            new_rows.append({"file": dest.name, "label": label, "source": source, "taken_by": args.taken_by})

    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=1), encoding="utf-8")
    args.labels.parent.mkdir(parents=True, exist_ok=True)
    write_csv(args.labels, merge_label_rows(read_csv(args.labels), new_rows))

    counts = Counter(
        p.parent.name for p in args.raw.glob("*/*") if p.suffix.lower() in IMAGE_SUFFIXES and p.parent.name in FAULT_CODES
    )
    print(f"\n받은 사진 {len(todo)}장, labels.csv {len(new_rows)}줄 추가 (공개 이미지는 license 칸을 직접 채우기)\n")
    print("\n".join(summary_lines(counts)))


if __name__ == "__main__":
    main()
