"""
고장 사진 판별 모델 전이 학습 1차 (MobileNetV3 Small).

- 입력: split.py가 만든 폴더 (train, val, test 아래 종류별 폴더)
- 출력: model.pt (가중치와 종류 순서), metrics.json (시험 정확도, 종류별 정확도, 혼동 행렬)
- 종류 순서는 serving/fault_label.py의 FAULT_CODES를 그대로 써서 서버와 맞춘다.

실행: python ml/fault/train.py --data ml/fault/data/split --out ml/fault/runs/v1
"""
import argparse
import json
import sys
from pathlib import Path

import torch
from torch import nn
from torch.utils.data import DataLoader
from torchvision import datasets, models, transforms

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from serving.fault_label import FAULT_CODES  # noqa: E402

IMAGE_SIZE = 224
MEAN, STD = (0.485, 0.456, 0.406), (0.229, 0.224, 0.225)


def make_loader(root: Path, train: bool, batch_size: int) -> DataLoader:
    if train:
        tf = transforms.Compose([
            transforms.RandomResizedCrop(IMAGE_SIZE, scale=(0.6, 1.0)),
            transforms.RandomHorizontalFlip(),
            transforms.ColorJitter(brightness=0.3, contrast=0.3, saturation=0.2),
            transforms.ToTensor(),
            transforms.Normalize(MEAN, STD),
        ])
    else:
        tf = transforms.Compose([
            transforms.Resize(256),
            transforms.CenterCrop(IMAGE_SIZE),
            transforms.ToTensor(),
            transforms.Normalize(MEAN, STD),
        ])
    ds = datasets.ImageFolder(root, transform=tf)
    # 폴더 이름 순서가 아니라 FAULT_CODES 순서로 라벨 번호를 맞춤
    missing = set(ds.classes) - set(FAULT_CODES)
    if missing:
        raise SystemExit(f"모르는 종류 폴더가 있습니다: {sorted(missing)}")
    remap = {ds.class_to_idx[c]: FAULT_CODES.index(c) for c in ds.classes}
    ds.target_transform = lambda t: remap[t]
    return DataLoader(ds, batch_size=batch_size, shuffle=train, num_workers=2)


def build_model(num_classes: int) -> nn.Module:
    model = models.mobilenet_v3_small(weights=models.MobileNet_V3_Small_Weights.DEFAULT)
    model.classifier[-1] = nn.Linear(model.classifier[-1].in_features, num_classes)
    return model


@torch.no_grad()
def evaluate(model: nn.Module, loader: DataLoader, device: str) -> tuple[float, list[list[int]]]:
    model.eval()
    n = len(FAULT_CODES)
    confusion = [[0] * n for _ in range(n)]
    correct = total = 0
    for images, targets in loader:
        preds = model(images.to(device)).argmax(dim=1).cpu()
        for t, p in zip(targets.tolist(), preds.tolist()):
            confusion[t][p] += 1
        correct += (preds == targets).sum().item()
        total += targets.numel()
    return (correct / total if total else 0.0), confusion


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--data", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--epochs", type=int, default=15)
    parser.add_argument("--batch-size", type=int, default=32)
    parser.add_argument("--lr", type=float, default=1e-3)
    args = parser.parse_args()

    device = "cuda" if torch.cuda.is_available() else "cpu"
    train_loader = make_loader(args.data / "train", True, args.batch_size)
    val_loader = make_loader(args.data / "val", False, args.batch_size)
    test_loader = make_loader(args.data / "test", False, args.batch_size)

    model = build_model(len(FAULT_CODES)).to(device)
    optimizer = torch.optim.AdamW(model.parameters(), lr=args.lr)
    scheduler = torch.optim.lr_scheduler.CosineAnnealingLR(optimizer, T_max=args.epochs)
    loss_fn = nn.CrossEntropyLoss()

    args.out.mkdir(parents=True, exist_ok=True)
    best_acc = -1.0
    for epoch in range(1, args.epochs + 1):
        model.train()
        for images, targets in train_loader:
            optimizer.zero_grad()
            loss = loss_fn(model(images.to(device)), targets.to(device))
            loss.backward()
            optimizer.step()
        scheduler.step()

        val_acc, _ = evaluate(model, val_loader, device)
        print(f"epoch {epoch}: 검증 정확도 {val_acc:.3f}")
        if val_acc > best_acc:
            best_acc = val_acc
            torch.save({"state_dict": model.state_dict(), "labels": list(FAULT_CODES)}, args.out / "model.pt")

    model.load_state_dict(torch.load(args.out / "model.pt", map_location=device)["state_dict"])
    test_acc, confusion = evaluate(model, test_loader, device)
    per_class = {
        code: (row[i] / sum(row) if sum(row) else None)
        for i, (code, row) in enumerate(zip(FAULT_CODES, confusion))
    }
    metrics = {
        "best_val_accuracy": best_acc,
        "test_accuracy": test_acc,
        "per_class_accuracy": per_class,
        "labels": list(FAULT_CODES),
        "confusion": confusion,
    }
    (args.out / "metrics.json").write_text(json.dumps(metrics, ensure_ascii=False, indent=2))
    print(f"시험 정확도 {test_acc:.3f}, 결과 {args.out}")


if __name__ == "__main__":
    main()
