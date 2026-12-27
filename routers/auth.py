import secrets

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from auth.deps import get_current_user
from auth.jwt import create_access_token, create_refresh_token, decode_refresh_token
from auth.password import hash_password, verify_password
from auth.social import (
    SocialConfigError, SocialIdentity, SocialTokenError, exchange_kakao_code, verify_id_token,
)
from database.db_connection import get_session
from models.models import Account, SocialAccount
from schema.request import (
    KakaoCodeRequest, LoginRequest, RefreshRequest, SignupRequest, SocialLinkRequest, SocialLoginRequest,
)
from schema.response import AccountOut, SocialLinkOut, TokenResponse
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
