import 'json_read.dart';

/// 지도 목록의 대여소 하나 (서버 StationOut, StationDetailOut)
class Station {
  const Station({
    required this.stationId,
    required this.name,
    required this.capacity,
    required this.generalBikes,
    required this.sproutBikes,
    required this.brokenBikes,
    required this.totalBikes,
    required this.stockLevel,
    this.districtId,
    this.districtName,
    this.neighborhoodName,
    this.lat,
    this.lon,
    this.address,
  });

  final String stationId;
  final String name;
  final int? districtId;
  final String? districtName;
  final String? neighborhoodName;
  final double? lat;
  final double? lon;
  final int capacity;
  final int generalBikes;
  final int sproutBikes;
  final int brokenBikes;
  final int totalBikes;

  /// 여유 | 보통 | 혼잡 | 가득 (재고 상태 배지)
  final String stockLevel;

  /// 상세 조회에서만 옴
  final String? address;

  bool get hasLocation => lat != null && lon != null;

  factory Station.fromJson(Map<String, dynamic> j) => Station(
    stationId: j['station_id'] as String,
    name: j['name'] as String,
    districtId: readIntOrNull(j['district_id']),
    districtName: j['district_name'] as String?,
    neighborhoodName: j['neighborhood_name'] as String?,
    lat: readDoubleOrNull(j['lat']),
    lon: readDoubleOrNull(j['lon']),
    capacity: readInt(j['capacity']),
    generalBikes: readInt(j['general_bike_cnt']),
    sproutBikes: readInt(j['sprout_bike_cnt']),
    brokenBikes: readInt(j['broken_bike_cnt']),
    totalBikes: readInt(j['total_bikes']),
    stockLevel: j['stock_level'] as String,
    address: j['address'] as String?,
  );
}

/// 다음 정시 예상 재고 (서버 StockForecastOut)
class StockForecast {
  const StockForecast({
    required this.stationId,
    required this.basis,
    required this.currentBikes,
    required this.capacity,
    required this.currentStatus,
    required this.currentSnapshotAt,
    required this.targetDatetime,
    required this.predictedRent,
    required this.predictedReturn,
    required this.predictedBikes,
    required this.predictedStatus,
    required this.computedAt,
  });

  final String stationId;

  /// rt(실시간 스냅샷) 또는 app(앱 재고로 대신 계산)
  final String basis;
  final int currentBikes;
  final int capacity;
  final String currentStatus;
  final DateTime currentSnapshotAt;
  final DateTime targetDatetime;
  final int predictedRent;
  final int predictedReturn;
  final int predictedBikes;
  final String predictedStatus;
  final DateTime computedAt;

  factory StockForecast.fromJson(Map<String, dynamic> j) => StockForecast(
    stationId: j['station_id'] as String,
    basis: j['basis'] as String,
    currentBikes: readInt(j['current_bikes']),
    capacity: readInt(j['capacity']),
    currentStatus: j['current_status'] as String,
    currentSnapshotAt: readTime(j['current_snapshot_at']),
    targetDatetime: readTime(j['target_datetime']),
    predictedRent: readInt(j['predicted_rent']),
    predictedReturn: readInt(j['predicted_return']),
    predictedBikes: readInt(j['predicted_bikes']),
    predictedStatus: j['predicted_status'] as String,
    computedAt: readTime(j['computed_at']),
  );
}

/// 가까운 대여소를 찾는 목적
enum NearbyMode {
  /// 빌릴 자전거가 있는 곳
  rent('rent'),

  /// 반납할 빈 거치대가 있는 곳 (이용 중 화면)
  ret('return');

  const NearbyMode(this.wire);

  final String wire;
}

/// 가까운 대여소 (서버 NearbyStationOut). 예측에 실패하면 predicted 칸이 비어 있음.
class NearbyStation {
  const NearbyStation({
    required this.stationId,
    required this.lat,
    required this.lon,
    required this.distanceM,
    required this.basis,
    required this.currentBikes,
    required this.capacity,
    required this.emptyDocks,
    required this.currentStatus,
    this.name,
    this.targetDatetime,
    this.predictedBikes,
    this.predictedEmptyDocks,
    this.predictedStatus,
  });

  final String stationId;
  final String? name;
  final double lat;
  final double lon;
  final int distanceM;
  final String basis;
  final int currentBikes;
  final int capacity;
  final int emptyDocks;
  final String currentStatus;
  final DateTime? targetDatetime;
  final int? predictedBikes;
  final int? predictedEmptyDocks;
  final String? predictedStatus;

  bool get hasForecast => predictedBikes != null;

  factory NearbyStation.fromJson(Map<String, dynamic> j) => NearbyStation(
    stationId: j['station_id'] as String,
    name: j['name'] as String?,
    lat: readDouble(j['lat']),
    lon: readDouble(j['lon']),
    distanceM: readInt(j['distance_m']),
    basis: j['basis'] as String,
    currentBikes: readInt(j['current_bikes']),
    capacity: readInt(j['capacity']),
    emptyDocks: readInt(j['empty_docks']),
    currentStatus: j['current_status'] as String,
    targetDatetime: readTimeOrNull(j['target_datetime']),
    predictedBikes: readIntOrNull(j['predicted_bikes']),
    predictedEmptyDocks: readIntOrNull(j['predicted_empty_docks']),
    predictedStatus: j['predicted_status'] as String?,
  );
}

/// 즐겨찾기 (서버 FavoriteOut)
class Favorite {
  const Favorite({
    required this.id,
    required this.stationId,
    required this.generalBikes,
    required this.sproutBikes,
    required this.capacity,
    this.stationName,
  });

  final int id;
  final String stationId;
  final String? stationName;
  final int generalBikes;
  final int sproutBikes;
  final int capacity;

  factory Favorite.fromJson(Map<String, dynamic> j) => Favorite(
    id: readInt(j['id']),
    stationId: j['station_id'] as String,
    stationName: j['station_name'] as String?,
    generalBikes: readInt(j['general_bike_cnt']),
    sproutBikes: readInt(j['sprout_bike_cnt']),
    capacity: readInt(j['capacity']),
  );
}

/// 자전거 종류
enum BikeType {
  general('general'),
  sprout('sprout');

  const BikeType(this.wire);

  final String wire;
}

/// 대여 기록 (서버 RentalOut)
class Rental {
  const Rental({
    required this.id,
    required this.bikeId,
    required this.bikeType,
    required this.rentStationId,
    required this.status,
    required this.rentTime,
    this.rentStationName,
    this.returnStationId,
    this.returnStationName,
    this.returnTime,
    this.distanceKm,
    this.durationMin,
    this.carbonReduction,
  });

  final int id;
  final String bikeId;
  final String bikeType;
  final String rentStationId;
  final String? rentStationName;
  final String? returnStationId;
  final String? returnStationName;
  final String status;
  final DateTime rentTime;
  final DateTime? returnTime;
  final double? distanceKm;
  final int? durationMin;
  final double? carbonReduction;

  bool get isActive => returnTime == null;

  factory Rental.fromJson(Map<String, dynamic> j) => Rental(
    id: readInt(j['id']),
    bikeId: j['bike_id'] as String,
    bikeType: j['bike_type'] as String,
    rentStationId: j['rent_station_id'] as String,
    rentStationName: j['rent_station_name'] as String?,
    returnStationId: j['return_station_id'] as String?,
    returnStationName: j['return_station_name'] as String?,
    status: j['status'] as String,
    rentTime: readTime(j['rent_time']),
    returnTime: readTimeOrNull(j['return_time']),
    distanceKm: readDoubleOrNull(j['distance_km']),
    durationMin: readIntOrNull(j['duration_min']),
    carbonReduction: readDoubleOrNull(j['carbon_reduction']),
  );
}
