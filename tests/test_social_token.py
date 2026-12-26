"""
auth/social.py ID 토큰 검증 단위 테스트 (DB, 서버, 콘솔 설정 없이 실행)

실행: python -m pytest tests/test_social_token.py
"""
import time

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa

from auth.social import SocialConfigError, SocialTokenError, allowed_audiences, verify_id_token

AUD = "test-client-id.apps.googleusercontent.com"


@pytest.fixture(scope="module")
def keys():
    private_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    other_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    return private_key, other_key


def _token(private_key, **overrides):
    now = int(time.time())
    claims = {
        "iss": "https://accounts.google.com",
        "aud": AUD,
        "sub": "1234567890",
        "iat": now,
        "exp": now + 600,
        "email": "tester@example.com",
        "email_verified": True,
        "name": "테스트",
    }
    claims.update(overrides)
    claims = {k: v for k, v in claims.items() if v is not None}
    return jwt.encode(claims, private_key, algorithm="RS256")


def _resolver(private_key):
    return lambda _token: private_key.public_key()


def test_google_valid_token(keys):
    key, _ = keys
    identity = verify_id_token("google", _token(key), audiences=[AUD], key_resolver=_resolver(key))
    assert identity.provider == "google"
    assert identity.sub == "1234567890"
    assert identity.email == "tester@example.com"
    assert identity.name == "테스트"


def test_google_unverified_email_is_dropped(keys):
    key, _ = keys
    token = _token(key, email_verified=False)
    identity = verify_id_token("google", token, audiences=[AUD], key_resolver=_resolver(key))
    assert identity.email is None


def test_wrong_signature_rejected(keys):
    key, other = keys
    with pytest.raises(SocialTokenError):
        verify_id_token("google", _token(other), audiences=[AUD], key_resolver=_resolver(key))


def test_wrong_audience_rejected(keys):
    key, _ = keys
    with pytest.raises(SocialTokenError):
        verify_id_token("google", _token(key, aud="someone-else"), audiences=[AUD], key_resolver=_resolver(key))


def test_wrong_issuer_rejected(keys):
    key, _ = keys
    with pytest.raises(SocialTokenError):
        verify_id_token("google", _token(key, iss="https://evil.example.com"), audiences=[AUD], key_resolver=_resolver(key))


def test_expired_token_rejected(keys):
    key, _ = keys
    now = int(time.time())
    token = _token(key, iat=now - 7200, exp=now - 3600)
    with pytest.raises(SocialTokenError, match="만료"):
        verify_id_token("google", token, audiences=[AUD], key_resolver=_resolver(key))


def test_hs256_token_rejected(keys):
    key, _ = keys
    now = int(time.time())
    token = jwt.encode(
        {"iss": "https://accounts.google.com", "aud": AUD, "sub": "1", "iat": now, "exp": now + 600},
        "shared-secret-that-is-long-enough-for-hs256",
        algorithm="HS256",
    )
    with pytest.raises(SocialTokenError):
        verify_id_token("google", token, audiences=[AUD], key_resolver=_resolver(key))


def test_kakao_token_uses_nickname(keys):
    key, _ = keys
    token = _token(key, iss="https://kauth.kakao.com", aud="kakao-app-key", name=None,
                   nickname="따릉", email_verified=None)
    identity = verify_id_token("kakao", token, audiences=["kakao-app-key"], key_resolver=_resolver(key))
    assert identity.provider == "kakao"
    assert identity.name == "따릉"
    assert identity.email == "tester@example.com"


def test_kakao_rejects_google_issuer(keys):
    key, _ = keys
    with pytest.raises(SocialTokenError):
        verify_id_token("kakao", _token(key, aud="kakao-app-key"), audiences=["kakao-app-key"], key_resolver=_resolver(key))


def test_nonce_mismatch_rejected(keys):
    key, _ = keys
    token = _token(key, nonce="abc")
    assert verify_id_token("google", token, audiences=[AUD], key_resolver=_resolver(key), nonce="abc")
    with pytest.raises(SocialTokenError):
        verify_id_token("google", token, audiences=[AUD], key_resolver=_resolver(key), nonce="xyz")


def test_missing_sub_rejected(keys):
    key, _ = keys
    with pytest.raises(SocialTokenError):
        verify_id_token("google", _token(key, sub=None), audiences=[AUD], key_resolver=_resolver(key))


def test_missing_client_id_config(monkeypatch):
    monkeypatch.delenv("GOOGLE_CLIENT_IDS", raising=False)
    with pytest.raises(SocialConfigError):
        allowed_audiences("google")
    monkeypatch.setenv("GOOGLE_CLIENT_IDS", "a, b ,")
    assert allowed_audiences("google") == ["a", "b"]
