import re
from typing import Literal

from pydantic import BaseModel, EmailStr, Field, field_validator

from serving.fault_label import FAULT_CODES


class LoginRequest(BaseModel):
    login_id: str
    password: str
    role: Literal["admin", "driver", "user"]


def check_password_policy(v: str) -> str:
    """회원가입과 비밀번호 재설정이 함께 쓰는 규칙: 8~16자, 영문, 숫자, 특수문자 포함."""
    if not (8 <= len(v) <= 16):
        raise ValueError("password must be 8-16 characters long")
    if not re.search(r"[A-Za-z]", v):
        raise ValueError("password must contain a letter")
    if not re.search(r"[0-9]", v):
        raise ValueError("password must contain a number")
    if not re.search(r"[^A-Za-z0-9]", v):
        raise ValueError("password must contain a special character")
    return v


class SignupRequest(BaseModel):
    login_id: str
    password: str
    password_confirm: str
    name: str
    email: EmailStr

    @field_validator("password")
    @classmethod
    def password_meets_policy(cls, v):
        return check_password_policy(v)

    @field_validator("password_confirm")
    @classmethod
    def passwords_match(cls, v, info):
        if "password" in info.data and v != info.data["password"]:
            raise ValueError("passwords do not match")
        return v


class FindLoginIdRequest(BaseModel):
    name: str = Field(min_length=1, max_length=100)
    email: EmailStr


class PasswordResetRequest(BaseModel):
    login_id: str = Field(min_length=1, max_length=50)
    email: EmailStr


class PasswordResetConfirmRequest(BaseModel):
    reset_token: str
    code: str = Field(pattern=r"^\s*\d{6}\s*$")
    new_password: str
    new_password_confirm: str

    @field_validator("new_password")
    @classmethod
    def password_meets_policy(cls, v):
        return check_password_policy(v)

    @field_validator("new_password_confirm")
    @classmethod
    def passwords_match(cls, v, info):
        if "new_password" in info.data and v != info.data["new_password"]:
            raise ValueError("passwords do not match")
        return v


class ChangeLoginIdRequest(BaseModel):
    new_login_id: str


class ChangePasswordRequest(BaseModel):
    current_password: str
    new_password: str


class RentalCreateRequest(BaseModel):
    station_id: str
    bike_id: str
    bike_type: Literal["general", "sprout"]


class ReturnRequest(BaseModel):
    return_station_id: str
    bike_id: str


class ReportCreateRequest(BaseModel):
    bike_id: str
    station_id: str
    issue: str
    # 사용자가 고른 고장 칩 (serving/fault_label.py 코드, "잘 모르겠어요"면 비움)
    fault_label: str | None = None
    # 사진을 올렸으면 POST /station/reports/photo가 돌려준 photo_token (사진 키와 AI 판별 결과 서명)
    photo_token: str | None = None

    @field_validator("fault_label")
    @classmethod
    def _check_fault_label(cls, v: str | None) -> str | None:
        if v is not None and v not in FAULT_CODES:
            raise ValueError(f"fault_label은 {', '.join(FAULT_CODES)} 중 하나여야 합니다.")
        return v


class FavoriteCreateRequest(BaseModel):
    station_id: str


class DispatchCreateRequest(BaseModel):
    from_station_id: str
    to_station_id: str
    general_qty: int = Field(default=0, ge=0)
    sprout_qty: int = Field(default=0, ge=0)
    driver_id: int | None = None
    is_emergency: bool = False


class ReportDispatchCreateRequest(BaseModel):
    station_id: str
    driver_id: int | None = None


class DispatchStatusUpdateRequest(BaseModel):
    action: Literal["start", "complete"]


class DispatchBatchStatusUpdateRequest(BaseModel):
    order_ids: list[int] = Field(min_length=1)
    action: Literal["start", "complete"]


class DriverRouteRequest(BaseModel):
    """일괄 시작할 지시서들의 최단 방문 순서 요청. 위치를 못 받았으면 lat, lon을 비워 보낸다."""
    order_ids: list[int] = Field(min_length=1, max_length=15)
    lat: float | None = Field(default=None, ge=-90, le=90)
    lon: float | None = Field(default=None, ge=-180, le=180)


class ReportStatusUpdateRequest(BaseModel):
    status: Literal["수리대기", "해결완료"]


class SocialLoginRequest(BaseModel):
    """앱 소셜 로그인: SDK에서 받은 ID 토큰 (nonce를 넣어 요청했다면 같이 보냄)"""
    id_token: str
    nonce: str | None = None
    # 기사 앱은 false: 연결 안 된 소셜 계정이면 새 일반 회원을 만들지 않고 404 (사번 로그인 후 연결 안내)
    allow_signup: bool = True


class KakaoCodeRequest(BaseModel):
    """웹 카카오 로그인: 리다이렉트로 받은 인가 코드와 그때 쓴 redirect_uri"""
    code: str
    redirect_uri: str


class SocialLinkRequest(BaseModel):
    """로그인된 계정에 소셜 계정 연결 (설정 화면, 기사 소셜 로그인 준비)"""
    provider: Literal["google", "kakao"]
    id_token: str
    nonce: str | None = None


class RefreshRequest(BaseModel):
    refresh_token: str
