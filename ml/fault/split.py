"""
고장 사진을 학습, 검증, 시험 폴더로 나누기.

- 파일 이름 앞부분(첫 "_" 앞)을 묶음 번호로 보고, 같은 묶음은 한쪽에만 들어가게 나눈다.
  (같은 자전거를 여러 각도로 찍은 사진이 학습과 시험에 섞이지 않도록)
- 원본은 그대로 두고 복사만 한다.

실행: python ml/fault/split.py --raw ml/fault/data/raw --out ml/fault/data/split
"""
import argparse
import random
import shutil
from collections import defaultdict
from pathlib import Path

IMAGE_SUFFIXES = {".jpg", ".jpeg", ".png", ".webp"}


def group_key(path: Path) -> str:
    stem = path.stem
    return stem.split("_", 1)[0] if "_" in stem else stem


def split_label(files: list[Path], ratios: tuple[float, float, float], rng: random.Random) -> dict[str, list[Path]]:
    groups: dict[str, list[Path]] = defaultdict(list)
    for f in files:
        groups[group_key(f)].append(f)

    keys = sorted(groups)
    rng.shuffle(keys)
    n = len(keys)
    n_train = round(n * ratios[0])
    n_val = round(n * ratios[1])
    parts = {
        "train": keys[:n_train],
        "val": keys[n_train:n_train + n_val],
        "test": keys[n_train + n_val:],
    }
    return {part: [f for k in ks for f in groups[k]] for part, ks in parts.items()}


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--raw", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--seed", type=int, default=42)
    parser.add_argument("--ratios", type=float, nargs=3, default=(0.8, 0.1, 0.1))
    args = parser.parse_args()

    rng = random.Random(args.seed)
    for label_dir in sorted(p for p in args.raw.iterdir() if p.is_dir()):
        files = sorted(p for p in label_dir.iterdir() if p.suffix.lower() in IMAGE_SUFFIXES)
        parts = split_label(files, tuple(args.ratios), rng)
        for part, part_files in parts.items():
            dest = args.out / part / label_dir.name
            dest.mkdir(parents=True, exist_ok=True)
            for f in part_files:
                shutil.copy2(f, dest / f.name)
        print(f"{label_dir.name}: " + ", ".join(f"{k} {len(v)}장" for k, v in parts.items()))


if __name__ == "__main__":
    main()
