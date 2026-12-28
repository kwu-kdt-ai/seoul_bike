import 'api_client.dart';
import 'driver_models.dart';
import 'json_read.dart';

/// 지시서 시작과 완료
enum OrderAction { start, complete }

/// 기사 앱 API (/driver)
class DriverApi {
  DriverApi(this.client);

  final ApiClient client;

  /// 내 지시서. statuses로 대기, 진행중 등을 고르고, completedOn을 주면 그날 완료한 것만.
  Future<List<DispatchOrder>> orders({List<String>? statuses, DateTime? completedOn}) async {
    final data = await client.get<List<dynamic>>(
      '/driver/orders',
      query: {
        if (statuses != null && statuses.isNotEmpty) 'status': statuses.join(','),
        if (completedOn != null) 'completed_on': formatDate(completedOn),
      },
    );
    return readList(data, DispatchOrder.fromJson);
  }

  Future<DriverTodaySummary> todaySummary() async =>
      DriverTodaySummary.fromJson(await client.get<Map<String, dynamic>>('/driver/summary/today'));

  /// 고른 지시서들의 최단 방문 순서 (최대 15개). 위치는 둘 다 있거나 둘 다 없어야 함.
  Future<DriverRoute> route(List<int> orderIds, {double? lat, double? lon}) async {
    assert((lat == null) == (lon == null), 'lat과 lon은 함께 보내야 해요');
    return DriverRoute.fromJson(
      await client.post<Map<String, dynamic>>('/driver/route', data: {'order_ids': orderIds, 'lat': ?lat, 'lon': ?lon}),
    );
  }

  Future<DispatchOrder> updateOrder(int orderId, OrderAction action) async => DispatchOrder.fromJson(
    await client.patch<Map<String, dynamic>>('/driver/orders/$orderId', data: {'action': action.name}),
  );

  /// 여러 지시서를 한 번에 시작하거나 완료
  Future<List<DispatchOrder>> updateOrders(List<int> orderIds, OrderAction action) async {
    final data = await client.patch<List<dynamic>>(
      '/driver/orders/batch',
      data: {'order_ids': orderIds, 'action': action.name},
    );
    return readList(data, DispatchOrder.fromJson);
  }
}
