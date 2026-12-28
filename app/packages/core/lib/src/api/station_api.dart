import 'api_client.dart';
import 'json_read.dart';
import 'station_models.dart';

/// 사용자 앱의 대여소, 대여, 즐겨찾기 API (/station)
class StationApi {
  StationApi(this.client);

  final ApiClient client;

  /// 지도에 올릴 대여소 목록. 자치구나 재고 상태로 좁힐 수 있음.
  Future<List<Station>> stations({int? districtId, String? stockLevel}) async {
    final data = await client.get<List<dynamic>>(
      '/station/stations',
      query: {'district_id': ?districtId, 'stock_level': ?stockLevel},
    );
    return readList(data, Station.fromJson);
  }

  /// 상세 시트 (주소 포함)
  Future<Station> station(String stationId) async =>
      Station.fromJson(await client.get<Map<String, dynamic>>('/station/stations/${Uri.encodeComponent(stationId)}'));

  /// 상세 시트의 다음 정시 예상 재고
  Future<StockForecast> forecast(String stationId) async => StockForecast.fromJson(
    await client.get<Map<String, dynamic>>('/station/stations/${Uri.encodeComponent(stationId)}/forecast'),
  );

  /// 여러 대여소 예상 재고 (최대 20곳). 계산에 실패한 곳은 빠지고 요청 순서는 유지.
  Future<List<StockForecast>> forecasts(List<String> stationIds) async {
    if (stationIds.isEmpty) return const [];
    final data = await client.get<List<dynamic>>('/station/forecast', query: {'ids': stationIds.join(',')});
    return readList(data, StockForecast.fromJson);
  }

  /// 지금 위치에서 가까운 대여소 (거리순). 반납이면 빈 거치대가 있는 곳만.
  Future<List<NearbyStation>> nearby({
    required double lat,
    required double lon,
    NearbyMode mode = NearbyMode.ret,
    int limit = 5,
    int radiusM = 3000,
  }) async {
    final data = await client.get<List<dynamic>>(
      '/station/nearby',
      query: {'lat': lat, 'lon': lon, 'mode': mode.wire, 'limit': limit, 'radius_m': radiusM},
    );
    return readList(data, NearbyStation.fromJson);
  }

  Future<List<Favorite>> favorites() async =>
      readList(await client.get<List<dynamic>>('/station/favorites'), Favorite.fromJson);

  Future<Favorite> addFavorite(String stationId) async =>
      Favorite.fromJson(await client.post<Map<String, dynamic>>('/station/favorites', data: {'station_id': stationId}));

  Future<void> removeFavorite(String stationId) =>
      client.delete<void>('/station/favorites/${Uri.encodeComponent(stationId)}');

  /// 대여 (QR로 읽은 자전거 번호)
  Future<Rental> rent({required String stationId, required String bikeId, required BikeType bikeType}) async =>
      Rental.fromJson(
        await client.post<Map<String, dynamic>>(
          '/station/rentals',
          data: {'station_id': stationId, 'bike_id': bikeId, 'bike_type': bikeType.wire},
        ),
      );

  /// 반납
  Future<Rental> returnBike({required int rentalId, required String returnStationId, required String bikeId}) async =>
      Rental.fromJson(
        await client.patch<Map<String, dynamic>>(
          '/station/rentals/$rentalId/return',
          data: {'return_station_id': returnStationId, 'bike_id': bikeId},
        ),
      );

  /// 이용 중인 대여 (없으면 null)
  Future<Rental?> activeRental() async {
    final data = await client.get<Map<String, dynamic>?>('/station/rentals/active');
    return data == null ? null : Rental.fromJson(data);
  }

  Future<List<Rental>> myRentals() async =>
      readList(await client.get<List<dynamic>>('/station/rentals/me'), Rental.fromJson);
}
