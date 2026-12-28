"""
고장 신고 사진 저장 (Supabase Storage, S3 호환 방식).

- 버킷은 공개하지 않는다. 화면에는 PHOTO_URL_SECONDS 동안만 열리는 서명 주소를 내준다
  (사진에 사람 얼굴이나 차량 번호가 찍힐 수 있어서).
- DB의 report.photo_url에는 버킷 안 경로(키)만 저장한다. 주소는 응답할 때마다 새로 만든다.
- 접속 정보는 모델 기록과 같은 SUPABASE_S3_ENDPOINT_URL, SUPABASE_ACCESS_KEY_ID,
  SUPABASE_SECRET_ACCESS_KEY, SUPABASE_REGION을 쓰고, 버킷 이름만 REPORT_PHOTO_BUCKET으로 따로 둔다.
  접속 정보가 없으면 업로드 API는 503, 목록 응답의 사진 주소는 빈 값이 된다 (나머지 기능은 그대로).

파일 검사와 키 만들기는 boto3 없이 테스트할 수 있게 순수 함수로 둔다.
"""
import logging
import os
import re
import threading
import uuid
from datetime import datetime

logger = logging.getLogger(__name__)

MAX_PHOTO_BYTES = 5 * 1024 * 1024
PHOTO_URL_SECONDS = 60 * 60
DEFAULT_BUCKET = "report-photos"

_CONTENT_TYPES = {"jpg": "image/jpeg", "png": "image/png", "webp": "image/webp"}
_KEY_PATTERN = re.compile(r"^reports/\d{4}/\d{2}/[0-9a-f]{32}\.(jpg|png|webp)$")


class PhotoError(ValueError):
    """올린 파일이 사진 조건에 맞지 않을 때 (화면에 그대로 보여 줄 문구)."""


class PhotoStoreUnavailable(RuntimeError):
    """저장소 접속 정보가 없거나 업로드에 실패했을 때."""


def detect_image_ext(data: bytes) -> str | None:
    """파일 앞부분으로 형식을 판단한다 (클라이언트가 보낸 Content-Type은 믿지 않음)."""
    if data[:3] == b"\xff\xd8\xff":
        return "jpg"
    if data[:8] == b"\x89PNG\r\n\x1a\n":
        return "png"
    if data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "webp"
    return None


def validate_photo(data: bytes) -> str:
    """검사를 통과하면 확장자를, 아니면 PhotoError."""
    if not data:
        raise PhotoError("사진 파일이 비어 있어요.")
    if len(data) > MAX_PHOTO_BYTES:
        raise PhotoError(f"사진은 {MAX_PHOTO_BYTES // (1024 * 1024)}MB 이하로 올려 주세요.")
    ext = detect_image_ext(data)
    if ext is None:
        raise PhotoError("JPG, PNG, WEBP 사진만 올릴 수 있어요.")
    return ext


def new_photo_key(now: datetime, ext: str) -> str:
    return f"reports/{now:%Y}/{now:%m}/{uuid.uuid4().hex}.{ext}"


def is_photo_key(key: str | None) -> bool:
    return bool(key) and _KEY_PATTERN.match(key) is not None


def content_type_for(key: str) -> str:
    return _CONTENT_TYPES[key.rsplit(".", 1)[-1]]


# ── Supabase Storage 접속 ──────────────────────────────────────────────────────────

_client_lock = threading.Lock()
_client = None


def bucket_name() -> str:
    return os.getenv("REPORT_PHOTO_BUCKET", DEFAULT_BUCKET)


def is_configured() -> bool:
    return all(
        os.getenv(name)
        for name in ("SUPABASE_S3_ENDPOINT_URL", "SUPABASE_ACCESS_KEY_ID", "SUPABASE_SECRET_ACCESS_KEY")
    )


def _get_client():
    global _client
    if not is_configured():
        raise PhotoStoreUnavailable("사진 저장소 접속 정보가 없습니다.")
    with _client_lock:
        if _client is None:
            import boto3  # 서버 이미지에 있음 (requirements.txt)
            from botocore.config import Config

            _client = boto3.client(
                "s3",
                endpoint_url=os.getenv("SUPABASE_S3_ENDPOINT_URL"),
                aws_access_key_id=os.getenv("SUPABASE_ACCESS_KEY_ID"),
                aws_secret_access_key=os.getenv("SUPABASE_SECRET_ACCESS_KEY"),
                region_name=os.getenv("SUPABASE_REGION", "ap-northeast-2"),
                config=Config(signature_version="s3v4", s3={"addressing_style": "path"}),
            )
    return _client


def upload_photo(key: str, data: bytes) -> None:
    try:
        _get_client().put_object(Bucket=bucket_name(), Key=key, Body=data, ContentType=content_type_for(key))
    except PhotoStoreUnavailable:
        raise
    except Exception as e:
        logger.exception("[신고 사진] 업로드 실패 key=%s", key)
        raise PhotoStoreUnavailable("사진을 저장하지 못했습니다.") from e


def photo_url(key: str | None) -> str | None:
    """화면에 줄 서명 주소. 키가 아니거나 저장소를 쓸 수 없으면 None (목록 응답은 계속)."""
    if not is_photo_key(key) or not is_configured():
        return None
    try:
        return _get_client().generate_presigned_url(
            "get_object", Params={"Bucket": bucket_name(), "Key": key}, ExpiresIn=PHOTO_URL_SECONDS
        )
    except Exception:
        logger.exception("[신고 사진] 서명 주소 생성 실패 key=%s", key)
        return None
