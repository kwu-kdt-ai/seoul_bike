"""
사진 업로드 결과를 신고 접수까지 넘기는 서명 토큰.

사진 업로드(POST /station/reports/photo)와 신고 접수(POST /station/reports)가 따로 오기 때문에,
업로드 때 정한 사진 키와 AI 판별 결과를 서버 비밀 키로 서명해 앱에 돌려주고 신고 때 다시 받는다.
앱이 판별 결과나 다른 사람의 사진 키를 바꿔 보낼 수 없고, DB에 임시 행을 만들지 않아도 된다.
접근 토큰과 typ이 달라 API 인증에는 쓸 수 없다 (auth/jwt.decode_access_token이 거절).
"""
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone

import jwt

TOKEN_TYPE = "report_photo"
TOKEN_MINUTES = 30
ALGORITHM = "HS256"


class PhotoTokenError(ValueError):
    pass


@dataclass(frozen=True)
class PhotoClaim:
    user_id: int
    photo_key: str
    ai_label: str | None
    ai_confidence: float | None


def create_photo_token(secret: str, claim: PhotoClaim, now: datetime | None = None) -> str:
    now = now or datetime.now(timezone.utc)
    payload = {
        "typ": TOKEN_TYPE,
        "sub": str(claim.user_id),
        "key": claim.photo_key,
        "ai_label": claim.ai_label,
        "ai_conf": claim.ai_confidence,
        "iat": now,
        "exp": now + timedelta(minutes=TOKEN_MINUTES),
    }
    return jwt.encode(payload, secret, algorithm=ALGORITHM)


def decode_photo_token(secret: str, token: str, user_id: int) -> PhotoClaim:
    try:
        payload = jwt.decode(token, secret, algorithms=[ALGORITHM])
    except jwt.ExpiredSignatureError as e:
        raise PhotoTokenError("사진을 올린 지 오래되어 다시 올려 주세요.") from e
    except jwt.InvalidTokenError as e:
        raise PhotoTokenError("사진 정보가 올바르지 않아요. 다시 올려 주세요.") from e
    if payload.get("typ") != TOKEN_TYPE or payload.get("sub") != str(user_id) or not payload.get("key"):
        raise PhotoTokenError("사진 정보가 올바르지 않아요. 다시 올려 주세요.")
    return PhotoClaim(user_id, payload["key"], payload.get("ai_label"), payload.get("ai_conf"))


def final_label_and_source(fault_label: str | None, ai_label: str | None) -> tuple[str | None, str | None]:
    """신고의 최종 고장 종류와 정한 쪽.
    AI 추천 칩을 그대로 두고 보내면 ai, 다른 칩을 고르면 user, "잘 모르겠어요"면 둘 다 비움
    (AI 추천만 있고 사용자가 고르지 않은 경우도 관리자가 확인할 때까지 최종 종류는 비워 둔다)."""
    if fault_label is None:
        return None, None
    if ai_label is not None and fault_label == ai_label:
        return fault_label, "ai"
    return fault_label, "user"
