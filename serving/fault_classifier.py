"""
고장 사진 판별 (이슈 #43에서 학습한 모델을 서버에서 쓰는 쪽).

- 모델 파일: ml/fault/export_onnx.py가 만든 ONNX 파일, 경로는 FAULT_MODEL_PATH
- 서버에서는 torch 없이 onnxruntime, Pillow, numpy로만 돌린다 (가볍게 유지)
- 모델 파일이나 onnxruntime, Pillow가 없으면 status="unavailable"을 돌려준다.
  신고는 그대로 되고, 화면은 "AI가 판별하지 못했어요, 직접 골라 주세요" 상태가 된다.

결과 해석(interpret)은 모델 없이 테스트할 수 있는 순수 함수로 둔다.
"""
import logging
import os
import threading
from dataclasses import dataclass, field

from serving.fault_label import AI_CONFIDENCE_MIN, FAULT_CODES

logger = logging.getLogger(__name__)

STATUS_OK = "ok"  # 추천 칩 있음
STATUS_LOW = "low_confidence"  # 판별은 했지만 확률이 낮아 추천 없음
STATUS_UNAVAILABLE = "unavailable"  # 모델이 없거나 판별 중 오류

# ml/fault/train.py와 같은 전처리
IMAGE_SIZE = 224
RESIZE_SHORT = 256
MEAN = (0.485, 0.456, 0.406)
STD = (0.229, 0.224, 0.225)

TOP_K = 3


@dataclass(frozen=True)
class FaultPrediction:
    status: str
    label: str | None = None  # 추천 칩 (status가 ok일 때만)
    confidence: float | None = None  # 가장 높은 확률 (low_confidence여도 기록용으로 채움)
    top: list[tuple[str, float]] = field(default_factory=list)  # 확률 높은 순 TOP_K


UNAVAILABLE = FaultPrediction(STATUS_UNAVAILABLE)


def interpret(probs: dict[str, float], min_confidence: float = AI_CONFIDENCE_MIN) -> FaultPrediction:
    """종류별 확률 ⇒ 추천 칩. 가장 높은 확률이 기준 미만이면 추천 없이 low_confidence."""
    known = {code: float(p) for code, p in probs.items() if code in FAULT_CODES}
    if not known:
        return UNAVAILABLE
    ranked = sorted(known.items(), key=lambda kv: (-kv[1], FAULT_CODES.index(kv[0])))
    best_code, best_prob = ranked[0]
    top = [(code, round(p, 4)) for code, p in ranked[:TOP_K]]
    if best_prob >= min_confidence:
        return FaultPrediction(STATUS_OK, best_code, round(best_prob, 4), top)
    return FaultPrediction(STATUS_LOW, None, round(best_prob, 4), top)


# ── 모델 실행 (ONNX) ───────────────────────────────────────────────────────────────

_session_lock = threading.Lock()
_session = None
_session_failed = False


def _load_session():
    global _session, _session_failed
    path = os.getenv("FAULT_MODEL_PATH")
    if not path or _session_failed:
        return None
    with _session_lock:
        if _session is None and not _session_failed:
            try:
                import onnxruntime as ort

                _session = ort.InferenceSession(path, providers=["CPUExecutionProvider"])
                logger.info("[고장 판별] 모델 불러옴: %s", path)
            except Exception:
                _session_failed = True  # 매 요청마다 다시 시도하지 않음 (서버 재시작으로 재시도)
                logger.exception("[고장 판별] 모델을 불러오지 못해 판별 없이 동작합니다")
    return _session


def _preprocess(image_bytes: bytes):
    import io

    import numpy as np
    from PIL import Image, ImageOps

    img = ImageOps.exif_transpose(Image.open(io.BytesIO(image_bytes))).convert("RGB")
    w, h = img.size
    scale = RESIZE_SHORT / min(w, h)
    img = img.resize((max(1, round(w * scale)), max(1, round(h * scale))), Image.BILINEAR)
    w, h = img.size
    left, top = (w - IMAGE_SIZE) // 2, (h - IMAGE_SIZE) // 2
    img = img.crop((left, top, left + IMAGE_SIZE, top + IMAGE_SIZE))
    arr = (np.asarray(img, dtype=np.float32) / 255.0 - np.array(MEAN, dtype=np.float32)) / np.array(STD, dtype=np.float32)
    return arr.transpose(2, 0, 1)[None, ...]


def classify(image_bytes: bytes) -> FaultPrediction:
    session = _load_session()
    if session is None:
        return UNAVAILABLE
    try:
        import numpy as np

        logits = session.run(None, {session.get_inputs()[0].name: _preprocess(image_bytes)})[0][0]
        exp = np.exp(logits - logits.max())
        probs = exp / exp.sum()
        return interpret({code: float(p) for code, p in zip(FAULT_CODES, probs)})
    except Exception:
        logger.exception("[고장 판별] 판별 실패")
        return UNAVAILABLE
