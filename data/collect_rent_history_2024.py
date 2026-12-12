import time
import calendar
import pandas as pd
from datetime import datetime, timedelta
from sqlalchemy.dialects.mysql import insert

import os as _os
import sys as _sys
_sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))

from common_utils import verify_db, get_session, fetch_api_json, os, engine, TARGET_DISTRICTS
from models.models import StationLoc

def mysql_insert_ignore(table, conn, keys, data_iter):
    data = [dict(zip(keys, row)) for row in data_iter]
    stmt = insert(table.table).values(data)
    ignore_stmt = stmt.prefix_with("IGNORE")
    conn.execute(ignore_stmt)


# 표본 모드에서 매달 수집할 날짜 (둘째 주). 1년치 전체를 받으면 수집 시간과 DB 용량이
# 너무 커서, 배포용 DB는 매달 1주씩만 받아 평균값(타깃 인코딩, 시간대별 순유출 등)을 계산한다.
SAMPLE_DAYS = range(8, 15)


def load_monthly_data(target_month: int, days=None):
    """target_month월 대여 이력을 수집한다. days를 주면 그 날짜(일)만 수집한다."""
    print(f"\n{target_month}월 데이터 수집 및 요약 적재 시작" + (f" ({days[0]}~{days[-1]}일)" if days else ""))
    key = os.getenv("RENT_HISTORY_KEY")

    # 대상 대여소만 조회하고 세션을 바로 닫는다. API 수집이 길어지는 동안 연결을 쥐고 있으면
    # 클라우드 DB(TiDB)가 쉬는 연결을 끊어, 마지막 close에서 'Lost connection' 오류로 전체가 멈춘다.
    with get_session() as db:
        target_stations = db.query(StationLoc.station_id).filter(StationLoc.district.in_(TARGET_DISTRICTS)).all()
    valid_ids = {s[0] for s in target_stations}

    first_day, last_day = (days[0], days[-1]) if days else (1, calendar.monthrange(2024, target_month)[1])
    start_date = datetime(2024, target_month, first_day)
    end_date = datetime(2024, target_month, last_day)
    current = start_date

    try:
        while current <= end_date:
            date_str = current.strftime("%Y-%m-%d")
            daily_raw_data = []

            for hour in range(24):
                start_idx = 1
                while True:
                    url = f"http://openapi.seoul.go.kr:8088/{key}/json/tbCycleRentData/{start_idx}/{start_idx + 999}/{date_str}/{hour}"
                    data = fetch_api_json(url)

                    if not data or "rentData" not in data:
                        break

                    rows = data["rentData"]["row"]
                    for item in rows:
                        r_station_id = item.get("RENT_STATION_ID")
                        rt_station_id = item.get("RETURN_STATION_ID")
                        r_nm = item.get("RENT_NM", "")
                        rt_nm = item.get("RTN_NM", "")

                        is_target = (
                            (r_station_id in valid_ids) or
                            (rt_station_id in valid_ids) or
                            ("여의" in r_nm) or ("마곡" in r_nm) or
                            ("여의" in rt_nm) or ("마곡" in rt_nm)
                        )

                        if is_target:
                            daily_raw_data.append(item)

                    if len(rows) < 1000:
                        break
                    start_idx += 1000
                    time.sleep(0.05)

            if daily_raw_data:
                df = pd.DataFrame(daily_raw_data)
                df['RENT_DT'] = pd.to_datetime(df['RENT_DT'], errors='coerce')
                df['RTN_DT'] = pd.to_datetime(df['RTN_DT'], errors='coerce')
                df['USE_MIN'] = pd.to_numeric(df['USE_MIN'], errors='coerce').fillna(0)
                df['SEX_CD'] = df['SEX_CD'].astype(str).str.upper().str.strip()
                df['AGE'] = 2024 - pd.to_numeric(df['BIRTH_YEAR'], errors='coerce')

                df['male'] = (df['SEX_CD'] == 'M').astype(int)
                df['female'] = (df['SEX_CD'] == 'F').astype(int)
                df['gender_unk'] = (~df['SEX_CD'].isin(['M', 'F'])).astype(int)
                df['age_10'] = (df['AGE'] < 20).astype(int)
                df['age_20'] = ((df['AGE'] >= 20) & (df['AGE'] < 30)).astype(int)
                df['age_30'] = ((df['AGE'] >= 30) & (df['AGE'] < 40)).astype(int)
                df['age_40'] = ((df['AGE'] >= 40) & (df['AGE'] < 50)).astype(int)
                df['age_50'] = ((df['AGE'] >= 50) & (df['AGE'] < 60)).astype(int)
                df['age_60'] = (df['AGE'] >= 60).astype(int)
                df['age_unk'] = (df['AGE'].isna()).astype(int)

                df_rent = df.dropna(subset=['RENT_DT', 'RENT_STATION_ID']).copy()
                df_rent['datetime_hr'] = df_rent['RENT_DT'].dt.floor('h')
                df_rent = df_rent[df_rent['RENT_STATION_ID'].isin(valid_ids) | df_rent['RENT_NM'].str.contains('여의|마곡', na=False)]
                df_rent['general_rent_cnt'] = (df_rent['BIKE_SE_CD'] == '일반자전거').astype(int)
                df_rent['sprout_rent_cnt'] = (df_rent['BIKE_SE_CD'] == '새싹자전거').astype(int)

                rent_agg = df_rent.groupby(['datetime_hr', 'RENT_STATION_ID']).agg(
                    general_rent_cnt=('general_rent_cnt', 'sum'),
                    sprout_rent_cnt=('sprout_rent_cnt', 'sum'),
                    total_use_min=('USE_MIN', 'sum'),
                    avg_use_min=('USE_MIN', 'mean'),
                    rent_male_cnt=('male', 'sum'),
                    rent_female_cnt=('female', 'sum'),
                    rent_gender_unk_cnt=('gender_unk', 'sum'),
                    rent_age_10_cnt=('age_10', 'sum'),
                    rent_age_20_cnt=('age_20', 'sum'),
                    rent_age_30_cnt=('age_30', 'sum'),
                    rent_age_40_cnt=('age_40', 'sum'),
                    rent_age_50_cnt=('age_50', 'sum'),
                    rent_age_60_cnt=('age_60', 'sum'),
                    rent_age_unk_cnt=('age_unk', 'sum')
                ).reset_index().rename(columns={'RENT_STATION_ID': 'station_id'})

                df_rtn = df.dropna(subset=['RTN_DT', 'RETURN_STATION_ID']).copy()
                df_rtn['datetime_hr'] = df_rtn['RTN_DT'].dt.floor('h')
                df_rtn = df_rtn[df_rtn['RETURN_STATION_ID'].isin(valid_ids) | df_rtn['RTN_NM'].str.contains('여의|마곡', na=False)]
                df_rtn['general_rtn_cnt'] = (df_rtn['BIKE_SE_CD'] == '일반자전거').astype(int)
                df_rtn['sprout_rtn_cnt'] = (df_rtn['BIKE_SE_CD'] == '새싹자전거').astype(int)

                rtn_agg = df_rtn.groupby(['datetime_hr', 'RETURN_STATION_ID']).agg(
                    general_rtn_cnt=('general_rtn_cnt', 'sum'),
                    sprout_rtn_cnt=('sprout_rtn_cnt', 'sum'),
                    rtn_male_cnt=('male', 'sum'),
                    rtn_female_cnt=('female', 'sum'),
                    rtn_gender_unk_cnt=('gender_unk', 'sum'),
                    rtn_age_10_cnt=('age_10', 'sum'),
                    rtn_age_20_cnt=('age_20', 'sum'),
                    rtn_age_30_cnt=('age_30', 'sum'),
                    rtn_age_40_cnt=('age_40', 'sum'),
                    rtn_age_50_cnt=('age_50', 'sum'),
                    rtn_age_60_cnt=('age_60', 'sum'),
                    rtn_age_unk_cnt=('age_unk', 'sum')
                ).reset_index().rename(columns={'RETURN_STATION_ID': 'station_id'})

                final_df = pd.merge(rent_agg, rtn_agg, on=['datetime_hr', 'station_id'], how='outer').fillna(0)
                int_cols = [col for col in final_df.columns if col.endswith('_cnt') or col == 'total_use_min']
                final_df[int_cols] = final_df[int_cols].astype(int)
                final_df['avg_use_min'] = final_df['avg_use_min'].round(2)

                try:
                    final_df.to_sql(
                        name='rent_history_2024',
                        con=engine,
                        if_exists='append',
                        index=False,
                        method=mysql_insert_ignore
                    )
                except Exception as e:
                    print(f"적재 실패: {e}")

            current += timedelta(days=1)

    except Exception as e:
        print(f"시스템 에러 발생: {e}")
    finally:
        print(f"{target_month}월 프로세스 종료")


if __name__ == "__main__":
    verify_db(engine)
    # python data/collect_rent_history_2024.py sample  -> 1~12월 각 둘째 주(8~14일)만 수집 (배포용 표본)
    # python data/collect_rent_history_2024.py         -> 입력한 월 전체 수집 (학습용 전체 데이터)
    if len(_sys.argv) > 1 and _sys.argv[1] == "sample":
        for month in range(1, 13):
            load_monthly_data(month, days=list(SAMPLE_DAYS))
    else:
        load_monthly_data(int(input("수집할 월 입력: ")))