"""
고장 종류 목록 (이슈 #43, 12.26 확정: 7종 + 기타)

- 신고 화면의 고장 칩, 판별 모델의 분류 클래스, 관리자 고장 확인 화면이 모두 이 목록을 함께 쓴다.
- "잘 모르겠어요"는 화면 선택지일 뿐 여기에는 넣지 않는다 (사용자가 고르면 fault_label 없이 신고).
"""
from dataclasses import dataclass


@dataclass(frozen=True)
class FaultLabel:
    code: str
    name: str
    examples: str


FAULT_LABELS: tuple[FaultLabel, ...] = (
    FaultLabel("tire", "타이어", "펑크, 바람 빠짐, 휠 휨"),
    FaultLabel("chain", "체인", "빠짐, 끊어짐, 녹"),
    FaultLabel("brake", "브레이크", "레버 헐거움, 선 끊어짐"),
    FaultLabel("saddle", "안장", "찢어짐, 높이 조절 안 됨"),
    FaultLabel("pedal", "페달", "빠짐, 부러짐"),
    FaultLabel("lock", "잠금장치와 단말기", "QR 단말기 깨짐, 잠금 안 됨"),
    FaultLabel("basket", "바구니와 핸들", "바구니 찌그러짐, 핸들 휨"),
    FaultLabel("other", "기타", "위에 없는 고장"),
)

FAULT_CODES: tuple[str, ...] = tuple(label.code for label in FAULT_LABELS)
FAULT_NAMES: dict[str, str] = {label.code: label.name for label in FAULT_LABELS}

# 최종 고장 종류를 누가 정했는지
LABEL_SOURCES: tuple[str, ...] = ("ai", "user", "admin")

# 판별 확률이 이보다 낮으면 추천 칩 없이 "AI가 판별하지 못했어요" (1차 학습 뒤 검증 결과로 조정)
AI_CONFIDENCE_MIN = 0.6


def is_fault_code(code: str | None) -> bool:
    return code in FAULT_CODES
