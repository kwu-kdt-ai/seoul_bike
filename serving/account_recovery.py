"""
아이디 찾기와 비밀번호 찾기에 쓰는 순수 로직 (DB, 메일 없이 테스트 가능).

비밀번호 찾기 흐름 (비밀번호는 암호화돼 있어 보여 줄 수 없으므로 인증번호로 새 비밀번호를 정한다)
    1. POST /auth/find-password/request: 아이디와 이메일이 맞으면 6자리 인증번호를 메일로 보낸다.
       응답의 reset_token에는 계정 번호, 인증번호의 HMAC, 지금 비밀번호 해시의 지문을 서명해 담는다.
       계정이 없어도 같은 모양의 토큰을 돌려줘 가입 여부가 드러나지 않게 한다 (그 토큰은 절대 통과 못 함).
    2. POST /auth/find-password/confirm: 토큰과 인증번호, 새 비밀번호를 받는다.
       - 인증번호는 10분 동안만, 토큰 하나당 5번까지만 틀릴 수 있다 (서버 메모리에서 셈)
       - 비밀번호를 바꾸면 지문이 달라져 같은 토큰을 다시 쓸 수 없다
       DB에 임시 행을 만들지 않아 운영 DB 변경 없이 배포할 수 있다.
"""
import hashlib
import hmac
import secrets
import threading
import time
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone

import jwt

TOKEN_TYPE = "password_reset"
ALGORITHM = "HS256"
CODE_MINUTES = 10
MAX_ATTEMPTS = 5
REQUEST_COOLDOWN_SECONDS = 60


class ResetTokenError(ValueError):
    pass


def make_code() -> str:
    return f"{secrets.randbelow(1_000_000):06d}"


def code_digest(secret: str, jti: str, code: str) -> str:
    """토큰마다 다른 jti를 섞어, 같은 인증번호라도 토큰마다 다른 값이 되게 한다."""
    return hmac.new(secret.encode(), f"{jti}:{code}".encode(), hashlib.sha256).hexdigest()


def password_fingerprint(password_hash: str | None) -> str:
    return hashlib.sha256((password_hash or "").encode()).hexdigest()[:16]


@dataclass(frozen=True)
class ResetClaim:
    jti: str
    account_id: int
    code_hash: str
    fingerprint: str


def create_reset_token(
    secret: str, account_id: int, code: str, password_hash: str | None, now: datetime | None = None
) -> str:
    """account_id=0은 없는 계정용 가짜 토큰 (confirm에서 항상 거절)."""
    now = now or datetime.now(timezone.utc)
    jti = secrets.token_hex(16)
    payload = {
        "typ": TOKEN_TYPE,
        "jti": jti,
        "sub": str(account_id),
        "ch": code_digest(secret, jti, code),
        "fp": password_fingerprint(password_hash),
        "iat": now,
        "exp": now + timedelta(minutes=CODE_MINUTES),
    }
    return jwt.encode(payload, secret, algorithm=ALGORITHM)


def decode_reset_token(secret: str, token: str) -> ResetClaim:
    try:
        payload = jwt.decode(token, secret, algorithms=[ALGORITHM])
    except jwt.ExpiredSignatureError as e:
        raise ResetTokenError("인증번호 유효 시간이 지났어요. 다시 요청해 주세요.") from e
    except jwt.InvalidTokenError as e:
        raise ResetTokenError("인증 정보가 올바르지 않아요. 다시 요청해 주세요.") from e
    if payload.get("typ") != TOKEN_TYPE or not payload.get("jti"):
        raise ResetTokenError("인증 정보가 올바르지 않아요. 다시 요청해 주세요.")
    return ResetClaim(payload["jti"], int(payload.get("sub", 0)), payload.get("ch", ""), payload.get("fp", ""))


def code_matches(secret: str, claim: ResetClaim, code: str) -> bool:
    return hmac.compare_digest(claim.code_hash, code_digest(secret, claim.jti, code.strip()))


def mask_login_id(login_id: str) -> str:
    """메일 제목이나 화면에 쓸 가린 아이디 (앞 2자와 끝 1자만): syeonris ⇒ sy*****s."""
    if len(login_id) <= 2:
        return login_id[0] + "*" * (len(login_id) - 1)
    if len(login_id) <= 4:
        return login_id[:1] + "*" * (len(login_id) - 2) + login_id[-1]
    return login_id[:2] + "*" * (len(login_id) - 3) + login_id[-1]


class AttemptCounter:
    """토큰(jti)별 틀린 횟수. 서버 프로세스 메모리에 두고, 유효 시간이 지난 항목은 정리한다."""

    def __init__(self, max_attempts: int = MAX_ATTEMPTS, ttl_seconds: int = CODE_MINUTES * 60):
        self.max_attempts = max_attempts
        self.ttl = ttl_seconds
        self._fails: dict[str, tuple[int, float]] = {}
        self._lock = threading.Lock()

    def _cleanup(self, now: float) -> None:
        for key in [k for k, (_, t) in self._fails.items() if now - t > self.ttl]:
            del self._fails[key]

    def is_locked(self, key: str, now: float | None = None) -> bool:
        now = time.time() if now is None else now
        with self._lock:
            self._cleanup(now)
            return self._fails.get(key, (0, now))[0] >= self.max_attempts

    def add_failure(self, key: str, now: float | None = None) -> int:
        """틀린 횟수를 하나 올리고 남은 기회를 돌려준다."""
        now = time.time() if now is None else now
        with self._lock:
            count, first = self._fails.get(key, (0, now))
            self._fails[key] = (count + 1, first)
            return max(0, self.max_attempts - count - 1)

    def clear(self, key: str) -> None:
        with self._lock:
            self._fails.pop(key, None)


class Cooldown:
    """같은 이메일로 너무 자주 메일을 보내지 않게 하는 간격 제한 (서버 메모리)."""

    def __init__(self, seconds: int = REQUEST_COOLDOWN_SECONDS):
        self.seconds = seconds
        self._last: dict[str, float] = {}
        self._lock = threading.Lock()

    def try_acquire(self, key: str, now: float | None = None) -> bool:
        now = time.time() if now is None else now
        with self._lock:
            for k in [k for k, t in self._last.items() if now - t > self.seconds]:
                del self._last[k]
            if key in self._last:
                return False
            self._last[key] = now
            return True
