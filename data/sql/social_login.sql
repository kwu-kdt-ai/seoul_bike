-- 카카오, 구글 로그인 DB 변경 (이슈 #41)
-- 운영 TiDB에 main 배포 전에 한 번 실행 / 두 번 실행해도 결과가 같도록 작성
-- 실행 기록: 아직 실행 전

-- 1) 소셜 로그인으로만 가입한 계정은 비밀번호가 없으므로 빈 값 허용
ALTER TABLE account
    MODIFY COLUMN password_hash VARCHAR(255) NULL COMMENT '비밀번호 해시 (소셜 로그인으로만 가입한 계정은 빈 값)';

-- 2) 카카오, 구글 계정 연결
CREATE TABLE IF NOT EXISTS social_account (
    id           INT          NOT NULL AUTO_INCREMENT,
    account_id   INT          NOT NULL COMMENT '연결된 서비스 계정',
    provider     VARCHAR(20)  NOT NULL COMMENT 'google|kakao',
    provider_sub VARCHAR(255) NOT NULL COMMENT 'ID 토큰의 sub (소셜 쪽 사용자 고유 번호)',
    email        VARCHAR(255) NULL     COMMENT '연결할 때 받은 이메일 (참고용)',
    created_at   DATETIME     NULL     DEFAULT CURRENT_TIMESTAMP COMMENT '연결 일시',
    PRIMARY KEY (id),
    UNIQUE KEY uq_social_provider_sub (provider, provider_sub),
    UNIQUE KEY uq_social_account_provider (account_id, provider),
    KEY ix_social_account_account_id (account_id),
    CONSTRAINT fk_social_account_account FOREIGN KEY (account_id) REFERENCES account (id),
    CONSTRAINT ck_social_provider CHECK (provider IN ('google', 'kakao'))
);
