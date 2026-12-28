import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seoulbike_core/seoulbike_core.dart';
import 'package:seoulbike_core/testing.dart';

MemoryTokenStore _signedIn() => MemoryTokenStore()..accessToken = 'a1';

Map<String, Object?> _order(int id, {String type = '재배치', List<Map<String, Object?>> reports = const []}) => {
  'id': id,
  'from_station_id': 'ST-1',
  'from_station_name': '합정역',
  'to_station_id': 'ST-2',
  'to_station_name': '망원역',
  'general_qty': 3,
  'sprout_qty': 1,
  'driver_id': 9,
  'driver_name': '기사',
  'ordered_by': 1,
  'ordered_at': '2026-12-28T09:00:00',
  'pickup_completed_at': null,
  'dropoff_completed_at': null,
  'status': '대기',
  'is_emergency': false,
  'order_type': type,
  'report_id': null,
  'bike_ids': ['SPB-1'],
  'fault_reports': reports,
};

void main() {
  group('계정 찾기', () {
    test('아이디 찾기는 토큰 없이 보내고 안내 문구를 돌려줌', () async {
      final server = FakeServer({
        'POST /auth/find-id': (req) => (202, {'message': '입력하신 이메일로 아이디를 보냈어요.'}),
      });
      final msg = await AuthApi(fakeApiClient(server, _signedIn())).findLoginId(name: '홍길동', email: 'a@b.c');

      expect(msg, contains('보냈어요'));
      expect(server.requests.single.headers['Authorization'], isNull);
      expect(server.requests.single.data, {'name': '홍길동', 'email': 'a@b.c'});
    });

    test('비밀번호 찾기는 1단계 토큰을 2단계에 그대로 보냄', () async {
      final server = FakeServer({
        'POST /auth/find-password/request': (req) => (202, {'message': '보냈어요', 'reset_token': 'rt'}),
        'POST /auth/find-password/confirm': (req) =>
            (req.data as Map)['reset_token'] == 'rt' ? (204, null) : (400, {'detail': '다시 요청해 주세요.'}),
      });
      final api = AuthApi(fakeApiClient(server, MemoryTokenStore()));
      final start = await api.requestPasswordReset(loginId: 'bike_user01', email: 'a@b.c');
      await api.confirmPasswordReset(
        resetToken: start.resetToken,
        code: '482915',
        newPassword: 'abcd123!',
        newPasswordConfirm: 'abcd123!',
      );

      expect(server.requests.map((r) => r.path), ['/auth/find-password/request', '/auth/find-password/confirm']);
    });

    test('인증번호가 틀리면 서버 문구 그대로 오류로 (재발급 시도 없음)', () async {
      final server = FakeServer({
        'POST /auth/find-password/confirm': (req) => (400, {'detail': '인증번호가 맞지 않아요. 4번 더 입력할 수 있어요.'}),
      });
      await expectLater(
        AuthApi(fakeApiClient(server, MemoryTokenStore())).confirmPasswordReset(
          resetToken: 'rt',
          code: '000000',
          newPassword: 'abcd123!',
          newPasswordConfirm: 'abcd123!',
        ),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('4번 더'))),
      );
      expect(server.requests.length, 1);
    });
  });

  group('대여소', () {
    test('가까운 반납 대여소: 쿼리와 예측 없는 칸', () async {
      final server = FakeServer({
        'GET /station/nearby': (req) => (
          200,
          [
            {
              'station_id': 'ST-1',
              'name': '합정역',
              'lat': 37.55,
              'lon': 126.91,
              'distance_m': 120,
              'basis': 'rt',
              'current_bikes': 5,
              'capacity': 10,
              'empty_docks': 5,
              'current_status': '보통',
              'target_datetime': '2026-12-28T15:00:00',
              'predicted_bikes': 4,
              'predicted_empty_docks': 6,
              'predicted_status': '보통',
            },
            {
              'station_id': 'ST-2',
              'name': null,
              'lat': 37.56,
              'lon': 126.92,
              'distance_m': 480,
              'basis': 'app',
              'current_bikes': 0,
              'capacity': 8,
              'empty_docks': 8,
              'current_status': '여유',
            },
          ],
        ),
      });
      final list = await StationApi(fakeApiClient(server, _signedIn())).nearby(lat: 37.5, lon: 126.9, limit: 2);

      expect(server.requests.single.queryParameters, {
        'lat': 37.5,
        'lon': 126.9,
        'mode': 'return',
        'limit': 2,
        'radius_m': 3000,
      });
      expect(server.requests.single.headers['Authorization'], 'Bearer a1');
      expect(list.first.hasForecast, isTrue);
      expect(list.first.targetDatetime, DateTime(2026, 12, 28, 15));
      expect(list.last.hasForecast, isFalse);
      expect(list.last.name, isNull);
    });

    test('지도 목록은 빈 조건을 쿼리에 넣지 않음', () async {
      final server = FakeServer({
        'GET /station/stations': (req) => (
          200,
          [
            {
              'station_id': 'ST-1',
              'name': '합정역',
              'district_id': 14,
              'district_name': '마포구',
              'neighborhood_name': null,
              'lat': null,
              'lon': null,
              'map_x': 0.5,
              'map_y': 0.5,
              'capacity': 10,
              'general_bike_cnt': 3,
              'sprout_bike_cnt': 1,
              'broken_bike_cnt': 0,
              'total_bikes': 4,
              'stock_level': '보통',
            },
          ],
        ),
      });
      final list = await StationApi(fakeApiClient(server, _signedIn())).stations(districtId: 14);

      expect(server.requests.single.queryParameters, {'district_id': 14});
      expect(list.single.hasLocation, isFalse);
      expect(list.single.stockLevel, '보통');
    });

    test('이용 중인 대여가 없으면 null', () async {
      final server = FakeServer({'GET /station/rentals/active': (req) => (200, null)});
      expect(await StationApi(fakeApiClient(server, _signedIn())).activeRental(), isNull);
    });
  });

  group('고장 신고', () {
    test('사진은 multipart로 올리고 추천 칩을 고름', () async {
      final server = FakeServer({
        'POST /station/reports/photo': (req) => (
          200,
          {
            'photo_token': 'pt',
            'photo_url': null,
            'ai_status': 'ok',
            'ai_label': 'chain',
            'ai_label_name': '체인',
            'ai_confidence': 0.91,
            'candidates': [
              {'code': 'chain', 'name': '체인', 'probability': 0.91},
              {'code': 'tire', 'name': '타이어', 'probability': 0.05},
            ],
          },
        ),
      });
      final photo = await ReportApi(fakeApiClient(server, _signedIn()))
          .uploadPhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF]));

      expect(server.requests.single.data, isA<FormData>());
      expect(photo.recommended, FaultLabel.chain);
      expect(photo.candidates.length, 2);
    });

    test('확률이 낮으면 추천 칩 없음', () {
      final photo = ReportPhoto.fromJson({
        'photo_token': 'pt',
        'photo_url': null,
        'ai_status': 'low_confidence',
        'ai_label': 'tire',
        'ai_label_name': '타이어',
        'ai_confidence': 0.3,
        'candidates': [],
      });
      expect(photo.aiStatus, AiStatus.lowConfidence);
      expect(photo.recommended, isNull);
    });

    test('잘 모르겠어요(칩 없음)면 fault_label을 보내지 않음', () async {
      final server = FakeServer({
        'POST /station/reports': (req) => (201, {'id': 3, 'status': '수리대기', 'reported_at': '2026-12-28T10:00:00'}),
      });
      final receipt = await ReportApi(fakeApiClient(server, _signedIn()))
          .create(bikeId: 'SPB-1', stationId: 'ST-1', issue: '소리가 나요', photoToken: 'pt');

      expect(receipt.id, 3);
      expect(server.requests.single.data, {
        'bike_id': 'SPB-1',
        'station_id': 'ST-1',
        'issue': '소리가 나요',
        'photo_token': 'pt',
      });
    });
  });

  group('기사', () {
    test('지시서 목록: 상태와 완료 날짜 쿼리, 고장 신고 사진', () async {
      final server = FakeServer({
        'GET /driver/orders': (req) => (
          200,
          [
            _order(
              1,
              type: '고장수거',
              reports: [
                {
                  'report_id': 5,
                  'bike_id': 'SPB-1',
                  'issue': '체인 빠짐',
                  'photo_url': 'https://example.test/p.jpg',
                  'final_label': 'chain',
                  'ai_label': 'chain',
                  'ai_confidence': 0.9,
                  'label_source': 'ai',
                },
              ],
            ),
          ],
        ),
      });
      final orders = await DriverApi(fakeApiClient(server, _signedIn()))
          .orders(statuses: ['대기', '진행중'], completedOn: DateTime(2026, 1, 5));

      expect(server.requests.single.queryParameters, {'status': '대기,진행중', 'completed_on': '2026-01-05'});
      expect(orders.single.totalQty, 4);
      expect(orders.single.faultReports.single.photoUrl, isNotNull);
      expect(orders.single.bikeIds, ['SPB-1']);
    });

    test('오늘 작업 요약', () async {
      final server = FakeServer({
        'GET /driver/summary/today': (req) => (
          200,
          {
            'work_date': '2026-12-28',
            'completed_orders': 3,
            'moved_bikes': 12,
            'distance_km': 4.2,
            'waiting_orders': 2,
            'in_progress_orders': 1,
          },
        ),
      });
      final s = await DriverApi(fakeApiClient(server, _signedIn())).todaySummary();

      expect(s.workDate, DateTime(2026, 12, 28));
      expect(s.movedBikes, 12);
      expect(s.distanceKm, 4.2);
    });

    test('최단 경로: 위치가 없으면 lat, lon을 보내지 않음', () async {
      final server = FakeServer({
        'POST /driver/route': (req) => (
          200,
          {
            'stops': [
              {
                'seq': 1,
                'order_id': 1,
                'station_id': 'ST-1',
                'station_name': '합정역',
                'action': 'pickup',
                'lat': 37.55,
                'lon': 126.91,
                'leg_m': 0,
              },
              {
                'seq': 2,
                'order_id': 1,
                'station_id': 'ST-2',
                'station_name': '망원역',
                'action': 'dropoff',
                'lat': 37.56,
                'lon': 126.9,
                'leg_m': 900,
              },
            ],
            'total_m': 900,
            'estimated_min': 13,
            'started_from_location': false,
            'exact': true,
          },
        ),
      });
      final route = await DriverApi(fakeApiClient(server, _signedIn())).route([1]);

      expect(server.requests.single.data, {
        'order_ids': [1],
      });
      expect(route.stops.map((s) => s.action), [StopAction.pickup, StopAction.dropoff]);
      expect(route.startedFromLocation, isFalse);
    });

    test('여러 지시서 한 번에 완료', () async {
      final server = FakeServer({
        'PATCH /driver/orders/batch': (req) => (200, [_order(1), _order(2)]),
      });
      final done = await DriverApi(fakeApiClient(server, _signedIn())).updateOrders([1, 2], OrderAction.complete);

      expect(server.requests.single.data, {
        'order_ids': [1, 2],
        'action': 'complete',
      });
      expect(done.length, 2);
    });
  });
}
