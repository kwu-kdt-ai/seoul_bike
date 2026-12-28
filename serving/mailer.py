"""
서비스 안내 메일 발송 (SMTP). 아이디 찾기, 비밀번호 찾기 인증번호에 쓴다.

서버 .env
    SMTP_HOST, SMTP_PORT(기본 587, STARTTLS), SMTP_USER, SMTP_PASSWORD, MAIL_FROM(없으면 SMTP_USER)
    예: Gmail은 smtp.gmail.com, 587, 발송용 계정 주소, 그 계정의 앱 비밀번호
접속 정보가 없으면 MailUnavailable ⇒ API는 503 (나머지 기능은 그대로).
"""
import logging
import os
import smtplib
from email.message import EmailMessage
from email.utils import formataddr

logger = logging.getLogger(__name__)

SENDER_NAME = "서울자전거 따릉이"


class MailUnavailable(RuntimeError):
    pass


def is_configured() -> bool:
    return all(os.getenv(k) for k in ("SMTP_HOST", "SMTP_USER", "SMTP_PASSWORD"))


def build_message(to: str, subject: str, body: str, html_body: str | None = None) -> EmailMessage:
    """글자 버전을 기본으로 두고, HTML이 있으면 대체 본문으로 붙인다 (HTML을 못 보는 메일 앱 대비)."""
    msg = EmailMessage()
    msg["From"] = formataddr((SENDER_NAME, os.getenv("MAIL_FROM") or os.getenv("SMTP_USER") or ""))
    msg["To"] = to
    msg["Subject"] = subject
    msg.set_content(body)
    if html_body:
        msg.add_alternative(html_body, subtype="html")
    return msg


def send_mail(to: str, subject: str, body: str, html_body: str | None = None) -> None:
    if not is_configured():
        raise MailUnavailable("메일 발송 설정이 없습니다.")
    msg = build_message(to, subject, body, html_body)
    try:
        with smtplib.SMTP(os.getenv("SMTP_HOST"), int(os.getenv("SMTP_PORT", "587")), timeout=15) as smtp:
            smtp.starttls()
            smtp.login(os.getenv("SMTP_USER"), os.getenv("SMTP_PASSWORD"))
            smtp.send_message(msg)
    except Exception as e:
        logger.exception("[메일] 발송 실패")
        raise MailUnavailable("메일을 보내지 못했습니다.") from e
