import 'package:flutter_test/flutter_test.dart';
import 'package:seoulbike_core/seoulbike_core.dart';
import 'package:seoulbike_core/testing.dart';

Map<String, Object?> _token(String access, {String? refresh, String role = 'user'}) => {
  'access_token': access,
  'refresh_token': refresh,
  'token_type': 'bearer',
  'user_id': 7,
  'role': role,
  'name': '수연',
};

void main() {
  test('로그인하면 접근 토큰과 재발급 토큰을 저장', () async {
    final tokens = MemoryTokenStore();
    final server = FakeServer({'POST /auth/login': (req) => (200, _token('a1', refresh: 'r1'))});
    final session = await AuthApi(fakeApiClient(server, tokens)).login(loginId: 'u', password: 'p', role: 'user');

    expect(session.name, '수연');
    expect(tokens.accessToken, 'a1');
    expect(tokens.refreshToken, 'r1');
    expect(server.requests.single.headers['Authorization'], isNull);
  });

  test('401이면 재발급 후 원래 요청을 새 토큰으로 다시 보냄', () async {
    final tokens = MemoryTokenStore()
      ..accessToken = 'old'
      ..refreshToken = 'r1';
    final server = FakeServer({
      'GET /auth/me': (req) => req.headers['Authorization'] == 'Bearer new'
          ? (200, {'id': 7, 'name': '수연', 'role': 'user'})
          : (401, {'detail': 'Token expired'}),
      'POST /auth/refresh': (req) => (req.data as Map)['refresh_token'] == 'r1'
          ? (200, _token('new', refresh: 'r2'))
          : (401, {'detail': 'Invalid refresh token'}),
    });
    final me = await AuthApi(fakeApiClient(server, tokens)).me();

    expect(me['name'], '수연');
    expect(tokens.accessToken, 'new');
    expect(tokens.refreshToken, 'r2');
    expect(server.requests.map((r) => r.path), ['/auth/me', '/auth/refresh', '/auth/me']);
  });

  test('재발급도 실패하면 토큰을 지우고 세션 만료 알림', () async {
    var expired = false;
    final tokens = MemoryTokenStore()
      ..accessToken = 'old'
      ..refreshToken = 'bad';
    final server = FakeServer({
      'GET /auth/me': (req) => (401, {'detail': 'Token expired'}),
      'POST /auth/refresh': (req) => (401, {'detail': 'Invalid refresh token'}),
    });
    final client = fakeApiClient(server, tokens, onSessionExpired: () => expired = true);

    await expectLater(
      AuthApi(client).me(),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 401)),
    );
    expect(expired, isTrue);
    expect(tokens.accessToken, isNull);
    expect(tokens.refreshToken, isNull);
  });

  test('로그인 실패는 서버 문구 그대로 오류로', () async {
    final server = FakeServer({
      'POST /auth/login': (req) => (401, {'detail': '아이디, 비밀번호 또는 접속 권한이 일치하지 않습니다.'}),
    });
    await expectLater(
      AuthApi(fakeApiClient(server, MemoryTokenStore())).login(loginId: 'u', password: 'x', role: 'user'),
      throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('일치하지 않습니다'))),
    );
    // 로그인 요청은 재발급을 시도하지 않음
    expect(server.requests.length, 1);
  });
}
