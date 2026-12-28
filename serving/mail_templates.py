"""
아이디 찾기, 비밀번호 찾기 안내 메일 틀 (HTML + 글자 버전).

- 색은 디자인 가이드 색표 값만: accent #00965e, accent 연한 바탕 #ecfdf5, ink #131a29,
  muted #767676, line #e5e7eb, bg #fcfcfc, card #ffffff
- 메일 앱은 웹 글꼴과 <style>을 잘 읽지 못해 표 구조와 인라인 스타일로 작성한다
- 로고는 배포 서버의 /static/img/logo.png를 쓴다 (SITE_DOMAIN이 없으면 글자 로고)
- 사용자에게서 온 값(이름, 아이디)은 모두 HTML 이스케이프한다
"""
import html
import os
from dataclasses import dataclass

ACCENT = "#00965e"
ACCENT_BG = "#ecfdf5"
INK = "#131a29"
MUTED = "#767676"
LINE = "#e5e7eb"
BG = "#fcfcfc"
CARD = "#ffffff"

FONT = "'Pretendard', -apple-system, BlinkMacSystemFont, 'Apple SD Gothic Neo', 'Malgun Gothic', sans-serif"
SERVICE_NAME = "서울자전거 따릉이"
CODE_MINUTES = 10


@dataclass(frozen=True)
class MailContent:
    subject: str
    text: str
    html: str


def _logo_html(site_domain: str | None) -> str:
    if site_domain:
        src = f"https://{html.escape(site_domain)}/static/img/logo.png"
        return f'<img src="{src}" width="120" alt="{SERVICE_NAME}" style="display:block;border:0;height:auto;">'
    return (
        f'<span style="font-family:{FONT};font-size:18px;font-weight:700;color:{ACCENT};">'
        f"{SERVICE_NAME}</span>"
    )


def _layout(title: str, body_html: str, site_domain: str | None) -> str:
    return f"""<!DOCTYPE html>
<html lang="ko"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>{html.escape(title)}</title></head>
<body style="margin:0;padding:0;background:{BG};">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:{BG};">
<tr><td align="center" style="padding:32px 16px;">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:480px;">
<tr><td style="padding:0 4px 20px;">{_logo_html(site_domain)}</td></tr>
<tr><td style="background:{CARD};border:1px solid {LINE};border-radius:16px;padding:32px 24px;font-family:{FONT};color:{INK};">
<div style="font-size:22px;font-weight:700;line-height:1.4;margin:0 0 16px;">{html.escape(title)}</div>
{body_html}
</td></tr>
<tr><td style="padding:20px 4px 0;font-family:{FONT};font-size:12px;line-height:1.6;color:{MUTED};">
직접 요청하지 않았다면 이 메일은 무시해 주세요. 계정은 그대로 안전해요.<br>
&copy; {SERVICE_NAME}
</td></tr>
</table>
</td></tr>
</table>
</body></html>"""


def _p(text_html: str, size: int = 15, color: str = INK, margin: str = "0 0 12px") -> str:
    return f'<p style="font-size:{size}px;line-height:1.6;color:{color};margin:{margin};">{text_html}</p>'


def _box(inner_html: str) -> str:
    return (
        f'<div style="background:{ACCENT_BG};border-radius:14px;padding:20px;margin:20px 0;text-align:center;">'
        f"{inner_html}</div>"
    )


def find_id_mail(name: str, login_ids: list[str], social_providers: list[str], site_domain: str | None = None) -> MailContent:
    """login_ids: 비밀번호로 가입한 계정의 아이디들, social_providers: 소셜로만 가입한 계정의 로그인 방식들."""
    safe_name = html.escape(name)
    rows = "".join(
        f'<div style="font-size:13px;color:{MUTED};margin:0 0 4px;">아이디</div>'
        f'<div style="font-size:22px;font-weight:700;color:{ACCENT};letter-spacing:0.5px;margin:0 0 12px;">{html.escape(i)}</div>'
        for i in login_ids
    )
    rows += "".join(
        f'<div style="font-size:15px;font-weight:600;color:{INK};margin:0 0 12px;">{html.escape(p)} 로그인으로 가입한 계정이에요</div>'
        for p in social_providers
    )
    body = (
        _p(f"{safe_name}님, 가입하신 계정을 알려 드려요.")
        + _box(rows)
        + _p("앱이나 웹의 로그인 화면에서 이 아이디로 로그인해 주세요. 소셜 로그인으로 가입한 계정은 그 버튼을 눌러 들어오면 돼요.", 14, MUTED, "0")
    )
    text_lines = [f"{name}님, 가입하신 계정을 알려 드려요.", ""]
    text_lines += [f"- 아이디: {i}" for i in login_ids]
    text_lines += [f"- {p} 로그인으로 가입한 계정" for p in social_providers]
    text_lines += ["", "직접 요청하지 않았다면 이 메일은 무시해 주세요."]
    return MailContent("[따릉이] 아이디 안내", "\n".join(text_lines), _layout("아이디 안내", body, site_domain))


def find_password_code_mail(code: str, site_domain: str | None = None) -> MailContent:
    spaced = " ".join(code)  # 읽기 쉽게 한 자리씩 띄움 (글자 버전은 붙여서)
    body = (
        _p("비밀번호 찾기를 요청하셨어요. 아래 인증번호를 앱이나 웹에 입력하고 새 비밀번호를 정해 주세요.")
        + _box(
            f'<div style="font-size:13px;color:{MUTED};margin:0 0 8px;">인증번호</div>'
            f'<div style="font-size:32px;font-weight:700;color:{ACCENT};letter-spacing:6px;">{html.escape(spaced)}</div>'
        )
        + _p(f"인증번호는 {CODE_MINUTES}분 동안만 쓸 수 있고, 5번 틀리면 다시 요청해야 해요.", 14, MUTED, "0")
    )
    text = (
        f"비밀번호 찾기 인증번호: {code}\n\n"
        f"{CODE_MINUTES}분 안에 앱이나 웹에 입력해 주세요. 직접 요청하지 않았다면 이 메일은 무시해 주세요."
    )
    return MailContent("[따릉이] 비밀번호 찾기 인증번호", text, _layout("비밀번호 찾기", body, site_domain))


def social_only_mail(masked_login_id: str, providers: str, site_domain: str | None = None) -> MailContent:
    safe = html.escape(providers)
    body = (
        _p("비밀번호 찾기를 요청하셨는데, 이 계정은 소셜 로그인으로 가입해 비밀번호가 없어요.")
        + _box(
            f'<div style="font-size:13px;color:{MUTED};margin:0 0 4px;">{html.escape(masked_login_id)} 계정</div>'
            f'<div style="font-size:18px;font-weight:700;color:{ACCENT};">{safe} 로그인으로 들어와 주세요</div>'
        )
        + _p(f"로그인 화면에서 {safe} 버튼을 누르면 바로 들어올 수 있어요.", 14, MUTED, "0")
    )
    text = (
        f"{masked_login_id} 계정은 {providers} 로그인으로 가입해 비밀번호가 없어요. "
        f"앱이나 웹의 로그인 화면에서 {providers} 로그인을 눌러 주세요."
    )
    return MailContent("[따릉이] 비밀번호 찾기 안내", text, _layout("비밀번호 찾기 안내", body, site_domain))


def site_domain_from_env() -> str | None:
    """배포 서버 .env의 SITE_DOMAIN (deploy/update.sh가 Caddy용으로 이미 씀)."""
    value = (os.getenv("SITE_DOMAIN") or "").strip().strip('"').strip("'")
    return value or None
