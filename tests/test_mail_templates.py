"""
serving/mail_templates.py 안내 메일 틀 단위 테스트 (메일 발송 없이 실행)

실행: python -m pytest tests/test_mail_templates.py
"""
import re

from serving import mailer
from serving.mail_templates import (
    ACCENT,
    find_id_mail,
    find_password_code_mail,
    site_domain_from_env,
    social_only_mail,
)

PALETTE = {"#00965e", "#ecfdf5", "#131a29", "#767676", "#e5e7eb", "#fcfcfc", "#ffffff"}


def _colors(html_text):
    return {c.lower() for c in re.findall(r"#[0-9a-fA-F]{6}\b", html_text)}


def test_find_id_mail_shows_ids_and_escapes_name():
    mail = find_id_mail("<b>메일</b>시험", ["mailtest01"], ["카카오"])
    assert mail.subject == "[따릉이] 아이디 안내"
    assert "mailtest01" in mail.html and "mailtest01" in mail.text
    assert "카카오 로그인으로 가입한 계정" in mail.html
    assert "<b>메일</b>" not in mail.html and "&lt;b&gt;" in mail.html


def test_code_mail_has_code_in_both_versions():
    mail = find_password_code_mail("012345")
    assert "0 1 2 3 4 5" in mail.html
    assert "012345" in mail.text
    assert "10분" in mail.html


def test_social_only_mail():
    mail = social_only_mail("ma*****1", "구글")
    assert "구글 로그인으로 들어와 주세요" in mail.html
    assert "ma*****1" in mail.text


def test_only_palette_colors():
    for mail in (find_id_mail("a", ["b"], []), find_password_code_mail("123456"), social_only_mail("x*y", "카카오")):
        assert _colors(mail.html) <= PALETTE, _colors(mail.html) - PALETTE
        assert ACCENT in mail.html


def test_logo_uses_site_domain_or_text():
    assert "https://example.sslip.io/static/img/logo.png" in find_password_code_mail("123456", "example.sslip.io").html
    assert "<img" not in find_password_code_mail("123456", None).html


def test_site_domain_from_env(monkeypatch):
    monkeypatch.setenv("SITE_DOMAIN", '"bike.example.io"')
    assert site_domain_from_env() == "bike.example.io"
    monkeypatch.delenv("SITE_DOMAIN", raising=False)
    assert site_domain_from_env() is None


def test_message_has_text_and_html_parts():
    mail = find_password_code_mail("123456")
    msg = mailer.build_message("a@example.com", mail.subject, mail.text, mail.html)
    types = [part.get_content_type() for part in msg.walk()]
    assert types[0] == "multipart/alternative"
    assert "text/plain" in types and "text/html" in types
