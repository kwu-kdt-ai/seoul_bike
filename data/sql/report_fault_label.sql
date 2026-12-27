-- 고장 신고 사진과 고장 종류 칼럼 추가 (이슈 #43)
-- 운영 TiDB에 main 배포 전에 한 번 실행 (배포 뒤에 실행하면 그 사이 관리자 신고 목록, 신고 API가 오류)
-- 실행 기록: 아직 실행 전
-- 종류 코드: tire, chain, brake, saddle, pedal, lock, basket, other (serving/fault_label.py)

ALTER TABLE report ADD COLUMN IF NOT EXISTS photo_url     VARCHAR(500) NULL COMMENT '고장 사진 주소';
ALTER TABLE report ADD COLUMN IF NOT EXISTS ai_label      VARCHAR(20)  NULL COMMENT '판별 모델이 고른 고장 종류 코드';
ALTER TABLE report ADD COLUMN IF NOT EXISTS ai_confidence FLOAT        NULL COMMENT '판별 확률 0~1';
ALTER TABLE report ADD COLUMN IF NOT EXISTS final_label   VARCHAR(20)  NULL COMMENT '최종 고장 종류 코드';
ALTER TABLE report ADD COLUMN IF NOT EXISTS label_source  VARCHAR(10)  NULL COMMENT '최종 종류를 정한 쪽 ai|user|admin';
