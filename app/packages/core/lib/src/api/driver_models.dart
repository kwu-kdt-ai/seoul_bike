import 'json_read.dart';

/// 고장 수거 지시서에 묶인 신고 (서버 FaultReportBriefOut)
class FaultReportBrief {
  const FaultReportBrief({
    required this.reportId,
    required this.bikeId,
    required this.issue,
    this.photoUrl,
    this.finalLabel,
    this.aiLabel,
    this.aiConfidence,
    this.labelSource,
  });

  final int reportId;
  final String bikeId;
  final String issue;

  /// 1시간 동안 열리는 사진 주소
  final String? photoUrl;
  final String? finalLabel;
  final String? aiLabel;
  final double? aiConfidence;
  final String? labelSource;

  factory FaultReportBrief.fromJson(Map<String, dynamic> j) => FaultReportBrief(
    reportId: readInt(j['report_id']),
    bikeId: j['bike_id'] as String,
    issue: j['issue'] as String,
    photoUrl: j['photo_url'] as String?,
    finalLabel: j['final_label'] as String?,
    aiLabel: j['ai_label'] as String?,
    aiConfidence: readDoubleOrNull(j['ai_confidence']),
    labelSource: j['label_source'] as String?,
  );
}

/// 기사 지시서 (서버 DispatchOut)
class DispatchOrder {
  const DispatchOrder({
    required this.id,
    required this.fromStationId,
    required this.toStationId,
    required this.generalQty,
    required this.sproutQty,
    required this.orderedBy,
    required this.orderedAt,
    required this.status,
    required this.isEmergency,
    required this.orderType,
    this.fromStationName,
    this.toStationName,
    this.driverId,
    this.driverName,
    this.pickupCompletedAt,
    this.dropoffCompletedAt,
    this.reportId,
    this.bikeIds = const [],
    this.faultReports = const [],
  });

  final int id;
  final String fromStationId;
  final String? fromStationName;
  final String toStationId;
  final String? toStationName;
  final int generalQty;
  final int sproutQty;
  final int? driverId;
  final String? driverName;
  final int orderedBy;
  final DateTime orderedAt;
  final DateTime? pickupCompletedAt;
  final DateTime? dropoffCompletedAt;

  /// 대기 | 진행중 | 완료 (서버 값 그대로)
  final String status;
  final bool isEmergency;

  /// 재배치 | 고장수거
  final String orderType;
  final int? reportId;
  final List<String> bikeIds;
  final List<FaultReportBrief> faultReports;

  int get totalQty => generalQty + sproutQty;

  factory DispatchOrder.fromJson(Map<String, dynamic> j) => DispatchOrder(
    id: readInt(j['id']),
    fromStationId: j['from_station_id'] as String,
    fromStationName: j['from_station_name'] as String?,
    toStationId: j['to_station_id'] as String,
    toStationName: j['to_station_name'] as String?,
    generalQty: readInt(j['general_qty']),
    sproutQty: readInt(j['sprout_qty']),
    driverId: readIntOrNull(j['driver_id']),
    driverName: j['driver_name'] as String?,
    orderedBy: readInt(j['ordered_by']),
    orderedAt: readTime(j['ordered_at']),
    pickupCompletedAt: readTimeOrNull(j['pickup_completed_at']),
    dropoffCompletedAt: readTimeOrNull(j['dropoff_completed_at']),
    status: j['status'] as String,
    isEmergency: j['is_emergency'] as bool,
    orderType: j['order_type'] as String,
    reportId: readIntOrNull(j['report_id']),
    bikeIds: (j['bike_ids'] as List? ?? const []).cast<String>(),
    faultReports: readList(j['fault_reports'], FaultReportBrief.fromJson),
  );
}

/// 지시서 목록 위 오늘 작업 요약 (서버 DriverTodaySummaryOut)
class DriverTodaySummary {
  const DriverTodaySummary({
    required this.workDate,
    required this.completedOrders,
    required this.movedBikes,
    required this.distanceKm,
    required this.waitingOrders,
    required this.inProgressOrders,
  });

  final DateTime workDate;
  final int completedOrders;
  final int movedBikes;

  /// 완료 순서대로 이은 직선거리 합 (도로 거리 아님)
  final double distanceKm;
  final int waitingOrders;
  final int inProgressOrders;

  factory DriverTodaySummary.fromJson(Map<String, dynamic> j) => DriverTodaySummary(
    workDate: readTime(j['work_date']),
    completedOrders: readInt(j['completed_orders']),
    movedBikes: readInt(j['moved_bikes']),
    distanceKm: readDouble(j['distance_km']),
    waitingOrders: readInt(j['waiting_orders']),
    inProgressOrders: readInt(j['in_progress_orders']),
  );
}

/// 방문 순서의 한 곳
enum StopAction {
  /// 재배치 수거
  pickup,

  /// 재배치 배치
  dropoff,

  /// 고장 수거
  fault;

  static StopAction fromWire(String v) => values.byName(v);
}

class RouteStop {
  const RouteStop({
    required this.seq,
    required this.orderId,
    required this.stationId,
    required this.action,
    required this.lat,
    required this.lon,
    required this.legM,
    this.stationName,
  });

  final int seq;
  final int orderId;
  final String stationId;
  final String? stationName;
  final StopAction action;
  final double lat;
  final double lon;

  /// 앞 지점에서 이곳까지 직선거리
  final int legM;

  factory RouteStop.fromJson(Map<String, dynamic> j) => RouteStop(
    seq: readInt(j['seq']),
    orderId: readInt(j['order_id']),
    stationId: j['station_id'] as String,
    stationName: j['station_name'] as String?,
    action: StopAction.fromWire(j['action'] as String),
    lat: readDouble(j['lat']),
    lon: readDouble(j['lon']),
    legM: readInt(j['leg_m']),
  );
}

/// 최단 방문 순서 (서버 DriverRouteOut)
class DriverRoute {
  const DriverRoute({
    required this.stops,
    required this.totalM,
    required this.estimatedMin,
    required this.startedFromLocation,
    required this.exact,
  });

  final List<RouteStop> stops;
  final int totalM;
  final int estimatedMin;

  /// 거짓이면 위치를 못 받아 첫 대여소에서 출발한다고 보고 계산
  final bool startedFromLocation;

  /// 참이면 모든 순서를 따져 본 최단, 거짓이면 근사
  final bool exact;

  factory DriverRoute.fromJson(Map<String, dynamic> j) => DriverRoute(
    stops: readList(j['stops'], RouteStop.fromJson),
    totalM: readInt(j['total_m']),
    estimatedMin: readInt(j['estimated_min']),
    startedFromLocation: j['started_from_location'] as bool,
    exact: j['exact'] as bool,
  );
}
