from datetime import date, datetime

from pydantic import BaseModel


class PredictionResponse(BaseModel):
    """다음 1시간 수요 예측 응답. 4개 값 모두 model.predict()가 이미 log1p 역변환까지
    끝낸(TransformedTargetRegressor) 최종 대여/반납 건수다."""

    station_id: str
    target_datetime: datetime
    general_rent_cnt: int
    sprout_rent_cnt: int
    general_rtn_cnt: int
    sprout_rtn_cnt: int


class TokenResponse(BaseModel):
    access_token: str
    refresh_token: str | None = None
    token_type: str = "bearer"
    user_id: int
    role: str
    name: str
    district_id: int | None = None
    district_name: str | None = None


class AccountOut(BaseModel):
    id: int
    login_id: str
    name: str
    role: str
    district_id: int | None
    district_name: str | None
    phone: str | None
    email: str | None
    created_at: datetime


class DistrictOut(BaseModel):
    id: int
    name: str
    total_bikes: int


class StationOut(BaseModel):
    station_id: str
    name: str
    district_id: int | None
    district_name: str | None
    neighborhood_name: str | None
    lat: float | None
    lon: float | None
    map_x: float
    map_y: float
    capacity: int
    general_bike_cnt: int
    sprout_bike_cnt: int
    broken_bike_cnt: int
    total_bikes: int
    stock_level: str


class StationDetailOut(StationOut):
    address: str | None


class RentalOut(BaseModel):
    id: int
    user_id: int
    bike_id: str
    bike_type: str
    rent_station_id: str
    rent_station_name: str | None
    return_station_id: str | None
    return_station_name: str | None
    status: str
    rent_time: datetime
    return_time: datetime | None
    distance_km: float | None
    duration_min: int | None
    carbon_reduction: float | None


class ReportOut(BaseModel):
    id: int
    bike_id: str
    station_id: str
    station_name: str | None
    reported_by: int
    issue: str
    status: str
    reported_at: datetime
    dispatch_status: str | None
    driver_name: str | None
    photo_url: str | None = None
    ai_label: str | None = None
    ai_confidence: float | None = None
    final_label: str | None = None
    label_source: str | None = None


class FaultReportBriefOut(BaseModel):
    """고장 수거 지시서에 묶인 신고 하나 (기사 앱 카드의 사진과 고장 종류)."""

    report_id: int
    bike_id: str
    issue: str
    photo_url: str | None  # 1시간 동안 열리는 서명 주소
    final_label: str | None
    ai_label: str | None
    ai_confidence: float | None
    label_source: str | None


class DispatchOut(BaseModel):
    id: int
    from_station_id: str
    from_station_name: str | None
    to_station_id: str
    to_station_name: str | None
    general_qty: int
    sprout_qty: int
    driver_id: int | None
    driver_name: str | None
    ordered_by: int
    ordered_at: datetime
    pickup_completed_at: datetime | None
    dropoff_completed_at: datetime | None
    status: str
    is_emergency: bool
    order_type: str
    report_id: int | None
    bike_ids: list[str] = []
    fault_reports: list[FaultReportBriefOut] = []  # 고장 수거 지시서만


class FavoriteOut(BaseModel):
    id: int
    station_id: str
    station_name: str | None
    general_bike_cnt: int
    sprout_bike_cnt: int
    capacity: int


class WeatherSummaryOut(BaseModel):
    today_temp: float | None
    today_rain: float | None
    today_pm10: float | None
    diff_temp: float | None
    diff_rain: float | None
    diff_pm10: float | None
    measured_label: str | None


class HourlyPointOut(BaseModel):
    hour: int
    value: int


class WeeklyPointOut(BaseModel):
    day_of_week: int
    value: int


class StockDistributionOut(BaseModel):
    normal: int
    warning: int
    danger: int
    full: int


class TodaySummaryOut(BaseModel):
    today_rentals: int
    urgent_dispatch_count: int
    full_station_count: int
    as_of_label: str


class FlowEdgeOut(BaseModel):
    from_station_id: str
    from_station_name: str | None
    to_station_id: str
    to_station_name: str | None
    district_id: int | None
    flow: int


class FeatureImportanceOut(BaseModel):
    label: str
    value: float


class ModelMonitoringOut(BaseModel):
    as_of_label: str
    actual: list[HourlyPointOut]
    predicted: list[HourlyPointOut]
    sample_station_cnt: int


class PublicSummaryOut(BaseModel):
    station_count: int
    total_bikes: int
    today_rentals: int
    as_of_label: str


class CarbonSummaryOut(BaseModel):
    total_carbon_reduction_kg: float
    total_distance_km: float
    avg_duration_min: float
    completed_rental_cnt: int


class DispatchEfficiencyOut(BaseModel):
    avg_completion_min: float | None
    emergency_cnt: int
    normal_cnt: int
    completed_cnt: int
    pending_cnt: int


class DistrictRankingPointOut(BaseModel):
    district_id: int
    district_name: str
    value: int


class StockForecastOut(BaseModel):
    """대여소 다음 정시 예상 재고 (serving/stock_forecast.py).
    상태 이름은 여유/보통/혼잡/가득 네 가지. basis가 app이면 rt 스냅샷이 없어
    station_stock(앱 재고)로 대신 계산한 값이다."""

    station_id: str
    basis: str
    current_bikes: int
    capacity: int
    current_status: str
    current_snapshot_at: datetime
    target_datetime: datetime
    predicted_rent: int
    predicted_return: int
    predicted_bikes: int
    predicted_status: str
    computed_at: datetime


class NearbyStationOut(BaseModel):
    """지금 위치에서 가까운 대여소 (이용 중 화면의 반납 대여소, 챗봇의 근처 대여소).
    지금 대수의 기준(basis)은 상세 시트와 같다. 예측에 실패한 대여소는 predicted_* 칸이 비어 있다."""

    station_id: str
    name: str | None
    lat: float
    lon: float
    distance_m: int
    basis: str
    current_bikes: int
    capacity: int
    empty_docks: int
    current_status: str
    target_datetime: datetime | None = None
    predicted_bikes: int | None = None
    predicted_empty_docks: int | None = None
    predicted_status: str | None = None


class DriverTodaySummaryOut(BaseModel):
    """기사 앱 지시서 목록 위 오늘 작업 요약 (serving/driver_summary.py).
    distance_km는 완료 순서대로 대여소를 이은 직선거리 합 (도로 거리가 아닌 근사값)."""

    work_date: date
    completed_orders: int
    moved_bikes: int
    distance_km: float
    waiting_orders: int
    in_progress_orders: int


class RouteStopOut(BaseModel):
    seq: int
    order_id: int
    station_id: str
    station_name: str | None
    action: str  # pickup(재배치 수거), dropoff(재배치 배치), fault(고장 수거)
    lat: float
    lon: float
    leg_m: int  # 직전 지점(첫 곳은 지금 위치)에서 이곳까지 직선거리


class DriverRouteOut(BaseModel):
    """최단 방문 순서 (serving/route_plan.py). 거리는 직선거리, 시간은 평균 속도와 처리 시간 어림값.
    started_from_location이 거짓이면 위치를 못 받아 첫 대여소에서 출발한다고 보고 계산한 결과다."""

    stops: list[RouteStopOut]
    total_m: int
    estimated_min: int
    started_from_location: bool
    exact: bool  # 참이면 모든 순서를 비교한 정확한 최단, 거짓이면 근사


class FaultCandidateOut(BaseModel):
    code: str
    name: str
    probability: float


class ReportPhotoOut(BaseModel):
    """사진 업로드와 AI 판별 결과 (serving/fault_classifier.py).
    ai_status: ok(추천 칩 있음), low_confidence(확률이 낮아 추천 없음), unavailable(판별 못 함).
    신고 접수 때 photo_token을 그대로 보내면 사진과 판별 결과가 함께 저장된다 (30분 안)."""

    photo_token: str
    photo_url: str | None
    ai_status: str
    ai_label: str | None
    ai_label_name: str | None
    ai_confidence: float | None
    candidates: list[FaultCandidateOut]


class MessageOut(BaseModel):
    message: str


class PasswordResetStartOut(BaseModel):
    """비밀번호 재설정 1단계 응답. 계정이 있든 없든 같은 모양 (가입 여부가 드러나지 않게)."""

    message: str
    reset_token: str  # 10분 유효, POST /auth/password-reset/confirm에 그대로 보냄


class SocialLinkOut(BaseModel):
    provider: str
    email: str | None = None
    created_at: datetime | None = None
