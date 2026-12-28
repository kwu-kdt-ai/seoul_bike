"""
고장 신고 사진 검사, AI 판별 해석, 사진 토큰 단위 테스트 (DB, 저장소, 모델 없이 실행)

실행: python -m pytest tests/test_report_photo.py
"""
from datetime import datetime, timedelta, timezone

import pytest

from serving.fault_classifier import STATUS_LOW, STATUS_OK, STATUS_UNAVAILABLE, classify, interpret
from serving.photo_store import (
    MAX_PHOTO_BYTES,
    PhotoError,
    detect_image_ext,
    is_photo_key,
    new_photo_key,
    photo_url,
    validate_photo,
)
from serving.photo_token import (
    PhotoClaim,
    PhotoTokenError,
    create_photo_token,
    decode_photo_token,
    final_label_and_source,
)

JPG = b"\xff\xd8\xff\xe0" + b"0" * 100
PNG = b"\x89PNG\r\n\x1a\n" + b"0" * 100
WEBP = b"RIFF\x00\x00\x00\x00WEBPVP8 " + b"0" * 100
SECRET = "test-secret-for-report-photo-token-0001"


def test_detect_image_ext():
    assert detect_image_ext(JPG) == "jpg"
    assert detect_image_ext(PNG) == "png"
    assert detect_image_ext(WEBP) == "webp"
    assert detect_image_ext(b"GIF89a....") is None


def test_validate_photo_rejects_empty_big_and_unknown():
    assert validate_photo(JPG) == "jpg"
    with pytest.raises(PhotoError):
        validate_photo(b"")
    with pytest.raises(PhotoError):
        validate_photo(b"%PDF-1.7 not an image")
    with pytest.raises(PhotoError):
        validate_photo(JPG + b"0" * MAX_PHOTO_BYTES)


def test_photo_key_shape():
    key = new_photo_key(datetime(2026, 12, 28, 10, 0), "jpg")
    assert key.startswith("reports/2026/12/") and key.endswith(".jpg")
    assert is_photo_key(key)
    assert not is_photo_key("../secret.jpg")
    assert not is_photo_key("https://example.com/a.jpg")
    assert not is_photo_key(None)


def test_photo_url_without_storage_is_none(monkeypatch):
    monkeypatch.delenv("SUPABASE_S3_ENDPOINT_URL", raising=False)
    assert photo_url(new_photo_key(datetime(2026, 12, 28), "png")) is None
    assert photo_url("not-a-key") is None


def test_interpret_recommends_above_threshold():
    p = interpret({"tire": 0.8, "chain": 0.15, "brake": 0.05}, min_confidence=0.6)
    assert p.status == STATUS_OK and p.label == "tire" and p.confidence == 0.8
    assert [c for c, _ in p.top] == ["tire", "chain", "brake"]


def test_interpret_low_confidence_has_no_label():
    p = interpret({"tire": 0.4, "chain": 0.35, "saddle": 0.25}, min_confidence=0.6)
    assert p.status == STATUS_LOW and p.label is None and p.confidence == 0.4
    assert p.top[0][0] == "tire"


def test_interpret_ignores_unknown_codes():
    assert interpret({"wheelie": 0.9}).status == STATUS_UNAVAILABLE


def test_classify_without_model_is_unavailable(monkeypatch):
    monkeypatch.delenv("FAULT_MODEL_PATH", raising=False)
    assert classify(JPG).status == STATUS_UNAVAILABLE


def test_photo_token_round_trip_and_owner_check():
    claim = PhotoClaim(7, "reports/2026/12/" + "a" * 32 + ".jpg", "tire", 0.82)
    token = create_photo_token(SECRET, claim)
    assert decode_photo_token(SECRET, token, 7) == claim
    with pytest.raises(PhotoTokenError):
        decode_photo_token(SECRET, token, 8)  # 다른 사람의 사진 토큰
    with pytest.raises(PhotoTokenError):
        decode_photo_token("other-secret-for-report-photo-token-002", token, 7)


def test_photo_token_expires():
    old = datetime.now(timezone.utc) - timedelta(hours=1)
    token = create_photo_token(SECRET, PhotoClaim(7, "reports/2026/12/" + "b" * 32 + ".png", None, None), now=old)
    with pytest.raises(PhotoTokenError):
        decode_photo_token(SECRET, token, 7)


def test_final_label_and_source():
    assert final_label_and_source("tire", "tire") == ("tire", "ai")
    assert final_label_and_source("chain", "tire") == ("chain", "user")
    assert final_label_and_source("chain", None) == ("chain", "user")
    assert final_label_and_source(None, "tire") == (None, None)
