"""
카카오, 구글 ID 토큰 검증.

- 두 곳 모두 OpenID Connect ID 토큰(RS256 JWT)을 발급하므로, 공개 키 목록(JWKS)으로 서명을 확인하고
  iss(발급자), aud(우리 앱의 클라이언트 ID), exp(만료)를 검사한다.
- 서명 키를 찾는 부분(key_resolver)을 인자로 받아, 콘솔 설정 전에도 직접 만든 키와 가짜 토큰으로 테스트할 수 있다.
- FastAPI, DB에 의존하지 않는 모듈이라 단위 테스트에서 그대로 불러 쓸 수 있다.
"""
import os
from dataclasses import dataclass
from typing import Callable, Optional

import jwt
import requests

GOOGLE_JWKS_URL = "https://www.googleapis.com/oauth2/v3/certs"
GOOGLE_ISSUERS = ("accounts.google.com", "https://accounts.google.com")

KAKAO_JWKS_URL = "https://kauth.kakao.com/.well-known/jwks.json"
KAKAO_ISSUERS = ("https://kauth.kakao.com",)
KAKAO_TOKEN_URL = "https://kauth.kakao.com/oauth/token"

PROVIDERS = ("google", "kakao")

# 서명 키 찾기: (ID 토큰 문자열) -> 공개 키
KeyResolver = Callable[[str], object]


class SocialTokenError(Exception):
    """ID 토큰이 올바르지 않을 때 (라우터에서 401로 변환)"""


class SocialConfigError(Exception):
    """서버에 클라이언트 ID 같은 설정이 없을 때 (라우터에서 503으로 변환)"""


@dataclass(frozen=True)
class SocialIdentity:
    provider: str
    sub: str
    email: Optional[str]
    name: Optional[str]


def _env_list(name: str) -> list[str]:
    return [v.strip() for v in os.getenv(name, "").split(",") if v.strip()]


def allowed_audiences(provider: str) -> list[str]:
    """
    ID 토큰의 aud로 받아 줄 클라이언트 ID 목록 (쉼표로 여러 개).
    - 구글: 앱에서 serverClientId로 넘기는 웹 클라이언트 ID (GOOGLE_CLIENT_IDS)
    - 카카오: 토큰을 발급받은 앱 키 (네이티브 앱 키, REST API 키 / KAKAO_CLIENT_IDS)
    """
    env_name = {"google": "GOOGLE_CLIENT_IDS", "kakao": "KAKAO_CLIENT_IDS"}[provider]
    audiences = _env_list(env_name)
    if not audiences:
        raise SocialConfigError(f"{env_name} 환경 변수가 없어 {provider} 로그인을 쓸 수 없습니다.")
    return audiences


_jwks_clients: dict[str, jwt.PyJWKClient] = {}


def _jwks_resolver(provider: str) -> KeyResolver:
    url = GOOGLE_JWKS_URL if provider == "google" else KAKAO_JWKS_URL
    client = _jwks_clients.get(provider)
    if client is None:
        # 공개 키 목록을 메모리에 캐시 (키가 바뀌어 kid를 못 찾으면 PyJWKClient가 다시 받아 옴)
        client = jwt.PyJWKClient(url, cache_keys=True, lifespan=3600, timeout=5)
        _jwks_clients[provider] = client

    def resolve(token: str) -> object:
        try:
            return client.get_signing_key_from_jwt(token).key
        except jwt.PyJWKClientError as e:
            raise SocialTokenError(f"{provider} 공개 키를 찾지 못했습니다: {e}") from e

    return resolve


def verify_id_token(
    provider: str,
    id_token: str,
    *,
    audiences: Optional[list[str]] = None,
    key_resolver: Optional[KeyResolver] = None,
    nonce: Optional[str] = None,
    leeway_seconds: int = 30,
) -> SocialIdentity:
    """ID 토큰을 검증하고 우리 서비스에서 쓸 사용자 정보만 돌려준다."""
    if provider not in PROVIDERS:
        raise SocialTokenError(f"지원하지 않는 로그인 방식입니다: {provider}")
    if not id_token:
        raise SocialTokenError("ID 토큰이 비어 있습니다.")

    audiences = audiences if audiences is not None else allowed_audiences(provider)
    resolver = key_resolver or _jwks_resolver(provider)
    issuers = GOOGLE_ISSUERS if provider == "google" else KAKAO_ISSUERS

    try:
        key = resolver(id_token)
        claims = jwt.decode(
            id_token,
            key=key,
            algorithms=["RS256"],
            audience=audiences,
            issuer=list(issuers),
            leeway=leeway_seconds,
            options={"require": ["iss", "aud", "exp", "iat", "sub"]},
        )
    except SocialTokenError:
        raise
    except jwt.ExpiredSignatureError as e:
        raise SocialTokenError("ID 토큰이 만료되었습니다.") from e
    except jwt.InvalidTokenError as e:
        raise SocialTokenError(f"ID 토큰이 올바르지 않습니다: {e}") from e

    if nonce is not None and claims.get("nonce") != nonce:
        raise SocialTokenError("nonce가 일치하지 않습니다.")

    email = claims.get("email")
    # 구글은 확인되지 않은 이메일을 줄 수 있어 email_verified가 참일 때만 사용
    if provider == "google" and email and claims.get("email_verified") not in (True, "true"):
        email = None

    name = claims.get("name") if provider == "google" else claims.get("nickname")
    return SocialIdentity(provider=provider, sub=str(claims["sub"]), email=email, name=name)


def exchange_kakao_code(code: str, redirect_uri: str) -> str:
    """
    웹 카카오 로그인: 인가 코드를 토큰으로 바꾸고 ID 토큰을 돌려준다.
    카카오 콘솔에서 OpenID Connect를 켜고 scope에 openid를 넣어야 id_token이 온다.
    """
    rest_api_key = os.getenv("KAKAO_REST_API_KEY", "").strip()
    if not rest_api_key:
        raise SocialConfigError("KAKAO_REST_API_KEY 환경 변수가 없어 카카오 웹 로그인을 쓸 수 없습니다.")

    data = {
        "grant_type": "authorization_code",
        "client_id": rest_api_key,
        "redirect_uri": redirect_uri,
        "code": code,
    }
    client_secret = os.getenv("KAKAO_CLIENT_SECRET", "").strip()
    if client_secret:
        data["client_secret"] = client_secret

    try:
        resp = requests.post(KAKAO_TOKEN_URL, data=data, timeout=5)
    except requests.RequestException as e:
        raise SocialTokenError(f"카카오 토큰 요청에 실패했습니다: {e}") from e

    if resp.status_code != 200:
        raise SocialTokenError(f"카카오 인가 코드가 올바르지 않습니다 (HTTP {resp.status_code}).")
    id_token = resp.json().get("id_token")
    if not id_token:
        raise SocialTokenError("카카오 응답에 id_token이 없습니다 (OpenID Connect 설정과 openid scope 확인).")
    return id_token
