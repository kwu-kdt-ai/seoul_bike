from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from dotenv import load_dotenv
from urllib.parse import quote_plus
import os

load_dotenv()  # .env 파일 로드

DATABASE_URL = (
    f"mysql+pymysql://"
    f"{quote_plus(os.getenv('DB_USER', ''))}:{quote_plus(os.getenv('DB_PASSWORD', ''))}"
    f"@{os.getenv('DB_HOST')}:{os.getenv('DB_PORT', '3306')}"
    f"/{os.getenv('DB_NAME')}?charset=utf8mb4"
)


# DB_SSL=true면 암호화 연결(TLS)로 접속한다. TiDB Cloud 같은 클라우드 DB는 TLS가 필수.
# 서버 인증서는 certifi(requests가 함께 설치)의 공인 CA 목록으로 검증한다.
connect_args = {}
if os.getenv("DB_SSL", "false").lower() == "true":
    import certifi
    connect_args["ssl"] = {"ca": certifi.where()}

# SQLAlchemy 엔진 생성 (DB_ECHO=true일 때만 SQL 로그 활성화, 기본은 비활성화)
# pool_recycle: 클라우드 DB는 오래 쉬는 연결을 끊으므로 30분마다 연결을 새로 맺는다.
engine = create_engine(
    DATABASE_URL,
    echo=os.getenv("DB_ECHO", "false").lower() == "true",
    connect_args=connect_args,
    pool_pre_ping=True,
    pool_recycle=1800,
)

# 세션 팩토리 생성 (autocommit/flush 비활성화로 정밀 제어)
SessionLocal = sessionmaker(
    autocommit=False,
    autoflush=False,
    bind=engine,
)


def get_session():
    """DB 세션을 생성하고 안전하게 닫아주는 제너레이터 함수"""
    with SessionLocal() as session:
        yield session