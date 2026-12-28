import secrets

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException
from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from auth.deps import get_current_user
from auth.jwt import SECRET_KEY, create_access_token, create_refresh_token, decode_refresh_token
from auth.password import hash_password, verify_password
from auth.social import (
    SocialConfigError, SocialIdentity, SocialTokenError, exchange_kakao_code, verify_id_token,
)
from database.db_connection import get_session
from models.models import Account, SocialAccount
from schema.request import (
    FindLoginIdRequest, KakaoCodeRequest, LoginRequest, PasswordResetConfirmRequest, PasswordResetRequest,
    RefreshRequest, SignupRequest, SocialLinkRequest, SocialLoginRequest,
)
from schema.response import AccountOut, MessageOut, PasswordResetStartOut, SocialLinkOut, TokenResponse
from serving import mailer
from serving.account_recovery import (
    AttemptCounter, Cooldown, ResetTokenError, code_matches, create_reset_token, decode_reset_token,
    make_code, mask_login_id, password_fingerprint,
)
from serving.district import district_name

router = APIRouter(prefix="/auth", tags=["auth"])


def _account_out(account: Account) -> AccountOut:
    return AccountOut(
        id=account.id,
        login_id=account.login_id,
        name=account.name,
        role=account.role,
        district_id=account.district_id,
        district_name=district_name(account.district_id),
        phone=account.phone,
        email=account.email,
        created_at=account.created_at,
    )


@router.post("/login", response_model=TokenResponse)
def login(req: LoginRequest, session: Session = Depends(get_session)) -> TokenResponse:
    account = session.execute(
        select(Account).where(
            Account.login_id == req.login_id,
            Account.role == req.role,
            Account.is_active.is_(True),
        )
    ).scalar_one_or_none()

    # 소셜 로그인으로만 가입한 계정(비밀번호 없음)은 아이디 로그인 거절
    if account is None or not account.password_hash or not verify_password(req.password, account.password_hash):
        raise HTTPException(401, "아이디, 비밀번호 또는 접속 권한이 일치하지 않습니다.")

    return _token_response(account)


def _token_response(account: Account) -> TokenResponse:
    """접근 토큰(60분)과 재발급 토큰을 함께 내려 준다 (웹은 재발급 토큰을 쓰지 않아도 됨)"""
    return TokenResponse(
        access_token=create_access_token(account.id, account.role),
        refresh_token=create_refresh_token(account.id),
        user_id=account.id,
        role=account.role,
        name=account.name,
        district_id=account.district_id,
        district_name=district_name(account.district_id),
    )


@router.post("/signup", response_model=AccountOut)
def signup(req: SignupRequest, session: Session = Depends(get_session)) -> AccountOut:
    existing = session.execute(
        select(Account).where(Account.login_id == req.login_id)
    ).scalar_one_or_none()
    if existing is not None:
        raise HTTPException(409, "이미 사용 중인 아이디입니다.")

    account = Account(
        login_id=req.login_id,
        password_hash=hash_password(req.password),
        name=req.name,
        role="user",
        email=req.email,
    )
    session.add(account)
    session.commit()
    session.refresh(account)
    return _account_out(account)


@router.get("/me", response_model=AccountOut)
def me(user: Account = Depends(get_current_user)) -> AccountOut:
    return _account_out(user)


@router.post("/refresh", response_model=TokenResponse)
def refresh(req: RefreshRequest, session: Session = Depends(get_session)) -> TokenResponse:
    """재발급 토큰으로 새 접근 토큰과 새 재발급 토큰 받기 (탈퇴한 계정은 거절)"""
    user_id = decode_refresh_token(req.refresh_token)
    account = session.execute(
        select(Account).where(Account.id == user_id, Account.is_active.is_(True))
    ).scalar_one_or_none()
    if account is None:
        raise HTTPException(401, "Account not found or deactivated")
    return _token_response(account)


# ── 소셜 로그인 ─────────────────────────────────────────────────────────────
# 규칙
# - 처음 보는 소셜 계정은 일반 회원(user)으로 자동 가입
# - 기사는 아이디로 로그인한 뒤 /auth/link로 연결한 경우만 소셜 로그인
# - 관리자는 소셜 로그인과 연결 모두 없음

def _verify(provider: str, id_token: str, nonce: str | None) -> SocialIdentity:
    try:
        return verify_id_token(provider, id_token, nonce=nonce)
    except SocialConfigError as e:
        raise HTTPException(503, str(e))
    except SocialTokenError as e:
        raise HTTPException(401, str(e))


def _new_social_login_id(session: Session, provider: str) -> str:
    """소셜 가입 계정의 login_id (아이디 로그인에는 쓰지 않음, 소셜 쪽 번호는 드러내지 않음)"""
    for _ in range(5):
        login_id = f"{provider}_{secrets.token_hex(6)}"
        exists = session.execute(select(Account.id).where(Account.login_id == login_id)).first()
        if exists is None:
            return login_id
    raise HTTPException(500, "아이디를 만들지 못했습니다. 다시 시도해 주세요.")


def _social_login(session: Session, identity: SocialIdentity, allow_signup: bool = True) -> TokenResponse:
    link = session.execute(
        select(SocialAccount).where(
            SocialAccount.provider == identity.provider,
            SocialAccount.provider_sub == identity.sub,
        )
    ).scalar_one_or_none()

    if link is not None:
        account = session.get(Account, link.account_id)
        if account is None or not account.is_active:
            raise HTTPException(403, "탈퇴했거나 사용할 수 없는 계정입니다.")
        if account.role == "admin":
            raise HTTPException(403, "관리자 계정은 소셜 로그인을 사용할 수 없습니다.")
        return _token_response(account)

    if not allow_signup:
        raise HTTPException(404, "이 소셜 계정에 연결된 계정이 없습니다. 사번으로 로그인한 뒤 설정에서 연결해 주세요.")

    # 처음 보는 소셜 계정 ⇒ 일반 회원 자동 가입 (같은 이메일의 기존 계정과 자동으로 합치지 않음)
    account = Account(
        login_id=_new_social_login_id(session, identity.provider),
        password_hash=None,
        name=(identity.name or "따릉이 회원")[:100],
        role="user",
        email=identity.email,
    )
    session.add(account)
    session.flush()
    session.add(SocialAccount(
        account_id=account.id,
        provider=identity.provider,
        provider_sub=identity.sub,
        email=identity.email,
    ))
    try:
        session.commit()
    except IntegrityError:
        # 같은 소셜 계정으로 거의 동시에 두 번 가입한 경우 ⇒ 먼저 만들어진 계정으로 로그인
        session.rollback()
        return _social_login_existing_only(session, identity)
    session.refresh(account)
    return _token_response(account)


def _social_login_existing_only(session: Session, identity: SocialIdentity) -> TokenResponse:
    link = session.execute(
        select(SocialAccount).where(
            SocialAccount.provider == identity.provider,
            SocialAccount.provider_sub == identity.sub,
        )
    ).scalar_one_or_none()
    if link is None:
        raise HTTPException(409, "소셜 계정 가입 중 충돌이 났습니다. 다시 시도해 주세요.")
    return _social_login(session, identity)


@router.post("/google", response_model=TokenResponse)
def google_login(req: SocialLoginRequest, session: Session = Depends(get_session)) -> TokenResponse:
    """앱 구글 로그인: Google Sign-In에서 받은 ID 토큰 (aud는 웹 클라이언트 ID)"""
    return _social_login(session, _verify("google", req.id_token, req.nonce), req.allow_signup)


@router.post("/kakao", response_model=TokenResponse)
def kakao_login(req: SocialLoginRequest, session: Session = Depends(get_session)) -> TokenResponse:
    """앱 카카오 로그인: 카카오 SDK의 OpenID Connect ID 토큰"""
    return _social_login(session, _verify("kakao", req.id_token, req.nonce), req.allow_signup)


@router.post("/kakao/code", response_model=TokenResponse)
def kakao_code_login(req: KakaoCodeRequest, session: Session = Depends(get_session)) -> TokenResponse:
    """웹 카카오 로그인: 인가 코드를 ID 토큰으로 바꾼 뒤 앱과 같은 방식으로 처리"""
    try:
        id_token = exchange_kakao_code(req.code, req.redirect_uri)
    except SocialConfigError as e:
        raise HTTPException(503, str(e))
    except SocialTokenError as e:
        raise HTTPException(401, str(e))
    return _social_login(session, _verify("kakao", id_token, None))


@router.post("/link", response_model=SocialLinkOut)
def link_social(
    req: SocialLinkRequest,
    session: Session = Depends(get_session),
    user: Account = Depends(get_current_user),
) -> SocialLinkOut:
    """로그인된 계정에 카카오, 구글 계정 연결 (기사는 이걸 해야 소셜 로그인 가능)"""
    if user.role == "admin":
        raise HTTPException(403, "관리자 계정은 소셜 계정을 연결할 수 없습니다.")

    identity = _verify(req.provider, req.id_token, req.nonce)

    taken = session.execute(
        select(SocialAccount).where(
            SocialAccount.provider == identity.provider,
            SocialAccount.provider_sub == identity.sub,
        )
    ).scalar_one_or_none()
    if taken is not None:
        if taken.account_id == user.id:
            return SocialLinkOut(provider=taken.provider, email=taken.email, created_at=taken.created_at)
        raise HTTPException(409, "이미 다른 계정에 연결된 소셜 계정입니다.")

    mine = session.execute(
        select(SocialAccount).where(
            SocialAccount.account_id == user.id,
            SocialAccount.provider == identity.provider,
        )
    ).scalar_one_or_none()
    if mine is not None:
        raise HTTPException(409, "이 계정에는 이미 같은 방식의 소셜 계정이 연결되어 있습니다.")

    link = SocialAccount(
        account_id=user.id,
        provider=identity.provider,
        provider_sub=identity.sub,
        email=identity.email,
    )
    session.add(link)
    try:
        session.commit()
    except IntegrityError:
        session.rollback()
        raise HTTPException(409, "이미 연결된 소셜 계정입니다.")
    session.refresh(link)
    return SocialLinkOut(provider=link.provider, email=link.email, created_at=link.created_at)


@router.get("/links", response_model=list[SocialLinkOut])
def list_links(
    session: Session = Depends(get_session),
    user: Account = Depends(get_current_user),
) -> list[SocialLinkOut]:
    """설정 화면용: 이 계정에 연결된 소셜 계정 목록"""
    links = session.execute(
        select(SocialAccount).where(SocialAccount.account_id == user.id).order_by(SocialAccount.created_at)
    ).scalars().all()
    return [SocialLinkOut(provider=l.provider, email=l.email, created_at=l.created_at) for l in links]


# ── 아이디 찾기, 비밀번호 찾기 (일반 회원) ────────────────────────────────────────
# 가입 여부가 드러나지 않게 계정이 있든 없든 같은 응답을 주고, 메일은 응답 뒤에 보낸다
# (메일 발송 시간 차이로 가입 여부를 알 수 없게). 발송 설정이 없으면 계정을 찾기 전에 503.

_FIND_ID_MESSAGE = "입력하신 이메일로 아이디를 보냈어요. 메일이 오지 않으면 이름과 이메일을 다시 확인해 주세요."
_RESET_MESSAGE = "입력하신 이메일로 인증번호를 보냈어요. 10분 안에 입력해 주세요."
_PROVIDER_NAMES = {"kakao": "카카오", "google": "구글"}

_reset_attempts = AttemptCounter()
_mail_cooldown = Cooldown()


def _require_mailer() -> None:
    if not mailer.is_configured():
        raise HTTPException(503, "지금은 메일을 보낼 수 없어요. 잠시 뒤 다시 시도해 주세요.")


def _send_quietly(to: str, subject: str, body: str) -> None:
    try:
        mailer.send_mail(to, subject, body)
    except mailer.MailUnavailable:
        pass  # mailer가 기록함, 응답은 이미 나감


def _social_providers(session: Session, account_id: int) -> list[str]:
    rows = session.execute(select(SocialAccount.provider).where(SocialAccount.account_id == account_id)).scalars().all()
    return [_PROVIDER_NAMES.get(p, p) for p in rows]


@router.post("/find-id", response_model=MessageOut, status_code=202)
def find_login_id(
    req: FindLoginIdRequest, background: BackgroundTasks, session: Session = Depends(get_session)
) -> MessageOut:
    """이름과 이메일이 맞는 일반 회원 계정의 아이디를 그 이메일로 보낸다."""
    _require_mailer()
    email = req.email.strip().lower()
    if not _mail_cooldown.try_acquire(f"find:{email}"):
        return MessageOut(message=_FIND_ID_MESSAGE)
    accounts = session.execute(
        select(Account).where(
            func.lower(Account.email) == email,
            Account.name == req.name.strip(),
            Account.role == "user",
            Account.is_active.is_(True),
        )
    ).scalars().all()
    if accounts:
        lines = []
        for a in accounts:
            providers = _social_providers(session, a.id)
            if a.password_hash:
                lines.append(f"- 아이디: {a.login_id}")
            else:
                lines.append(f"- {', '.join(providers) or '소셜'} 로그인으로 가입한 계정이에요. 앱에서 {', '.join(providers) or '소셜'} 로그인을 눌러 주세요.")
        body = (
            f"{req.name.strip()}님, 서울자전거 따릉이 계정 안내예요.\n\n"
            + "\n".join(lines)
            + "\n\n직접 요청하지 않았다면 이 메일은 무시해 주세요."
        )
        background.add_task(_send_quietly, req.email, "[따릉이] 아이디 안내", body)
    return MessageOut(message=_FIND_ID_MESSAGE)


@router.post("/find-password/request", response_model=PasswordResetStartOut, status_code=202)
def request_find_password(
    req: PasswordResetRequest, background: BackgroundTasks, session: Session = Depends(get_session)
) -> PasswordResetStartOut:
    """아이디와 이메일이 맞으면 인증번호 6자리를 메일로 보낸다. 응답의 reset_token은 /auth/find-password/confirm에 그대로 보낸다."""
    _require_mailer()
    email = req.email.strip().lower()
    account = session.execute(
        select(Account).where(
            Account.login_id == req.login_id.strip(),
            func.lower(Account.email) == email,
            Account.role == "user",
            Account.is_active.is_(True),
        )
    ).scalar_one_or_none()

    code = make_code()
    can_send = _mail_cooldown.try_acquire(f"reset:{email}")
    if account is not None and account.password_hash:
        token = create_reset_token(SECRET_KEY, account.id, code, account.password_hash)
        if can_send:
            background.add_task(
                _send_quietly, account.email, "[따릉이] 비밀번호 찾기 인증번호",
                f"인증번호: {code}\n\n10분 안에 앱에 입력해 주세요. 직접 요청하지 않았다면 이 메일은 무시해 주세요.",
            )
        return PasswordResetStartOut(message=_RESET_MESSAGE, reset_token=token)

    if account is not None and can_send:
        providers = ", ".join(_social_providers(session, account.id)) or "소셜"
        background.add_task(
            _send_quietly, account.email, "[따릉이] 비밀번호 찾기 안내",
            f"{mask_login_id(account.login_id)} 계정은 {providers} 로그인으로 가입해 비밀번호가 없어요. "
            f"앱에서 {providers} 로그인을 눌러 주세요.",
        )
    # 없는 계정이나 소셜 계정은 통과할 수 없는 토큰 (응답 모양은 같게)
    return PasswordResetStartOut(message=_RESET_MESSAGE, reset_token=create_reset_token(SECRET_KEY, 0, code, None))


@router.post("/find-password/confirm", status_code=204)
def confirm_find_password(req: PasswordResetConfirmRequest, session: Session = Depends(get_session)) -> None:
    try:
        claim = decode_reset_token(SECRET_KEY, req.reset_token)
    except ResetTokenError as e:
        raise HTTPException(400, str(e))
    if _reset_attempts.is_locked(claim.jti):
        raise HTTPException(429, "인증번호를 여러 번 틀렸어요. 인증번호를 다시 요청해 주세요.")

    account = session.get(Account, claim.account_id) if claim.account_id else None
    valid = (
        account is not None
        and account.is_active
        and account.role == "user"
        and bool(account.password_hash)
        and password_fingerprint(account.password_hash) == claim.fingerprint
        and code_matches(SECRET_KEY, claim, req.code)
    )
    if not valid:
        left = _reset_attempts.add_failure(claim.jti)
        if left == 0:
            raise HTTPException(429, "인증번호를 여러 번 틀렸어요. 인증번호를 다시 요청해 주세요.")
        raise HTTPException(400, f"인증번호가 맞지 않아요. {left}번 더 입력할 수 있어요.")

    account.password_hash = hash_password(req.new_password)
    session.commit()
    _reset_attempts.clear(claim.jti)
