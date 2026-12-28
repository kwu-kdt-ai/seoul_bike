"""
학습한 model.pt를 서버용 ONNX 파일로 바꾸기 (서버는 torch 없이 onnxruntime으로 판별).

실행: python ml/fault/export_onnx.py --model ml/fault/runs/v1/model.pt --out ml/fault/runs/v1/fault.onnx
서버: VM에 파일을 올리고 .env의 FAULT_MODEL_PATH에 경로 지정 (serving/fault_classifier.py)
"""
import argparse
import sys
from pathlib import Path

import torch

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from serving.fault_label import FAULT_CODES  # noqa: E402

sys.path.insert(0, str(Path(__file__).resolve().parent))
from train import IMAGE_SIZE, build_model  # noqa: E402


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--model", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()

    checkpoint = torch.load(args.model, map_location="cpu")
    if list(checkpoint["labels"]) != list(FAULT_CODES):
        raise SystemExit(f"모델의 종류 순서가 서버와 다릅니다: {checkpoint['labels']} != {list(FAULT_CODES)}")

    model = build_model(len(FAULT_CODES))
    model.load_state_dict(checkpoint["state_dict"])
    model.eval()

    dummy = torch.zeros(1, 3, IMAGE_SIZE, IMAGE_SIZE)
    torch.onnx.export(
        model, dummy, args.out,
        input_names=["image"], output_names=["logits"],
        dynamic_axes={"image": {0: "batch"}, "logits": {0: "batch"}},
        opset_version=17,
    )
    print(f"저장: {args.out}")


if __name__ == "__main__":
    main()
