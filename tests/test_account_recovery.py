"""
serving/account_recovery.py 아이디 찾기와 비밀번호 재설정 단위 테스트 (DB, 메일 없이 실행)

실행: python -m pytest tests/test_account_recovery.py
"""
from datetime import datetime, timedelta, timezone

import pytest

from serving import mailer
from serving.account_recovery import (
    AttemptCounter,
    Cooldown,
    ResetTokenError,
    code_matches,
    create_reset_token,
    decode_reset_token,
    make_code,
    mask_login_id,
    password_fingerprint,
)

SECRET = "test-secret-for-password-reset-token-0001"


def test_make_code_is_six_digits():
    codes = {make_code() for _ in range(200)}
    assert all(len(c) == 6 and c.isdigit() for c in codes)
    assert len(codes) > 150  # 매번 다른 번호


def test_token_round_trip_and_code_check():
    token = create_reset_token(SECRET, 42, "012345", "hash-a")
    claim = decode_reset_token(SECRET, token)
    assert claim.account_id == 42
    assert claim.fingerprint == password_fingerprint("hash-a")
    assert code_matches(SECRET, claim, "012345")
    assert code_matches(SECRET, claim, " 012345 ")
    assert not code_matches(SECRET, claim, "012346")


def test_token_does_not_carry_plain_code():
    token = create_reset_token(SECRET, 42, "987654", "hash-a")
    import jwt

    payload = jwt.decode(token, SECRET, algorithms=["HS256"])
    assert "987654" not in str(payload)


def test_same_code_differs_per_token():
    a = decode_reset_token(SECRET, create_reset_token(SECRET, 1, "111111", "h"))
    b = decode_reset_token(SECRET, create_reset_token(SECRET, 1, "111111", "h"))
    assert a.jti != b.jti and a.code_hash != b.code_hash


def test_fingerprint_changes_after_password_change():
    assert password_fingerprint("old-hash") != password_fingerprint("new-hash")


def test_expired_and_forged_tokens_rejected():
    old = datetime.now(timezone.utc) - timedelta(minutes=11)
    with pytest.raises(ResetTokenError):
        decode_reset_token(SECRET, create_reset_token(SECRET, 1, "123456", "h", now=old))
    with pytest.raises(ResetTokenError):
        decode_reset_token("another-secret-for-password-reset-00002", create_reset_token(SECRET, 1, "123456", "h"))


def test_attempt_counter_locks_after_five():
    counter = AttemptCounter(max_attempts=5, ttl_seconds=600)
    left = [counter.add_failure("jti", now=100.0) for _ in range(5)]
    assert left == [4, 3, 2, 1, 0]
    assert counter.is_locked("jti", now=101.0)
    assert not counter.is_locked("jti", now=800.0)  # 유효 시간이 지나면 정리


def test_cooldown_per_key():
    cd = Cooldown(seconds=60)
    assert cd.try_acquire("a@x.com", now=0)
    assert not cd.try_acquire("a@x.com", now=30)
    assert cd.try_acquire("b@x.com", now=30)
    assert cd.try_acquire("a@x.com", now=61)


def test_mask_login_id():
    assert mask_login_id("syeonris") == "sy*****s"
    assert mask_login_id("abcd") == "a**d"
    assert mask_login_id("ab") == "a*"


def test_mailer_not_configured(monkeypatch):
    monkeypatch.delenv("SMTP_HOST", raising=False)
    assert not mailer.is_configured()
    with pytest.raises(mailer.MailUnavailable):
        mailer.send_mail("a@example.com", "제목", "본문")
