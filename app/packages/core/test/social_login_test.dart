import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seoulbike_core/seoulbike_core.dart';
import 'package:seoulbike_core/testing.dart';

Map<String, Object?> _session(String role) => {
  'access_token': 'a1',
  'refresh_token': 'r1',
  'token_type': 'bearer',
  'user_id': 7,
  'role': role,
  'name': '수연',
};

Map<String, dynamic> _body(FakeServer server, String path) {
  final request = server.requests.lastWhere((r) => r.path == path);
  final data = request.data;
  return (data is String ? jsonDecode(data) : data) as Map<String, dynamic>;
}

/// 로그인 화면 하나만 띄우고, 로그인되면 받은 세션을 돌려줌
Future<List<AuthSession>> _pumpLogin(
  WidgetTester tester, {
  required FakeServer server,
  required FakeSocialSignIn social,
  required MemoryTokenStore tokens,
  String role = 'user',
}) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final sessions = <AuthSession>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: buildSbTheme(),
      home: SbLoginScreen(
        authApi: AuthApi(fakeApiClient(server, tokens)),
        role: role,
        idLabel: role == 'driver' ? '사번' : '아이디',
        appVersion: '0.1.0',
        socialSignIn: social,
        onLoggedIn: sessions.add,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return sessions;
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label));
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('카카오: ID 토큰과 nonce를 서버에 보내고 로그인', (tester) async {
    final tokens = MemoryTokenStore();
    final server = FakeServer({'POST /auth/kakao': (req) => (200, _session('user'))});
    final social = FakeSocialSignIn(idToken: 'kakao-token', nonce: 'n1');
    final sessions = await _pumpLogin(tester, server: server, social: social, tokens: tokens);

    await _tap(tester, '카카오 로그인');

    expect(social.calls, [SbSocialProvider.kakao]);
    expect(_body(server, '/auth/kakao'), {'id_token': 'kakao-token', 'nonce': 'n1', 'allow_signup': true});
    expect(sessions.single.name, '수연');
    expect(tokens.accessToken, 'a1');
  });

  testWidgets('구글: nonce 없이 보냄', (tester) async {
    final tokens = MemoryTokenStore();
    final server = FakeServer({'POST /auth/google': (req) => (200, _session('user'))});
    final social = FakeSocialSignIn(idToken: 'google-token');
    final sessions = await _pumpLogin(tester, server: server, social: social, tokens: tokens);

    await _tap(tester, 'Google 계정으로 로그인');

    expect(_body(server, '/auth/google'), {'id_token': 'google-token', 'allow_signup': true});
    expect(sessions, hasLength(1));
  });

  testWidgets('취소하면 서버를 부르지 않음', (tester) async {
    final tokens = MemoryTokenStore();
    final server = FakeServer({});
    final social = FakeSocialSignIn(idToken: null);
    final sessions = await _pumpLogin(tester, server: server, social: social, tokens: tokens);

    await _tap(tester, '카카오 로그인');

    expect(server.requests, isEmpty);
    expect(sessions, isEmpty);
  });

  testWidgets('SDK 오류 문구를 안내로 보여 줌', (tester) async {
    final tokens = MemoryTokenStore();
    final social = FakeSocialSignIn(error: '카카오 로그인 설정을 확인해 주세요. (ID 토큰 없음)');
    await _pumpLogin(tester, server: FakeServer({}), social: social, tokens: tokens);

    await _tap(tester, '카카오 로그인');

    expect(find.text('카카오 로그인 설정을 확인해 주세요. (ID 토큰 없음)'), findsOneWidget);
  });

  testWidgets('기사 앱: 자동 가입 없이 보내고, 연결 안 된 계정이면 서버 안내', (tester) async {
    final tokens = MemoryTokenStore();
    const notLinked = '이 소셜 계정에 연결된 계정이 없습니다. 사번으로 로그인한 뒤 설정에서 연결해 주세요.';
    final server = FakeServer({
      'POST /auth/kakao': (req) => (404, {'detail': notLinked}),
    });
    final sessions = await _pumpLogin(
      tester,
      server: server,
      social: FakeSocialSignIn(),
      tokens: tokens,
      role: 'driver',
    );

    await _tap(tester, '카카오 로그인');

    expect(_body(server, '/auth/kakao')['allow_signup'], false);
    expect(find.text(notLinked), findsOneWidget);
    expect(sessions, isEmpty);
    expect(tokens.accessToken, isNull);
  });

  group('소셜 계정 연결', () {
    Future<FakeServer> pumpSection(WidgetTester tester, List<Map<String, Object?>> links) async {
      final tokens = MemoryTokenStore()..accessToken = 'a1';
      final server = FakeServer({
        'GET /auth/links': (req) => (200, links),
        'POST /auth/link': (req) =>
            (200, {'provider': 'google', 'email': 'a@b.com', 'created_at': '2027-01-02T00:00:00'}),
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSbTheme(),
          home: Scaffold(
            body: ListView(
              children: [
                SbSocialLinkSection(
                  authApi: AuthApi(fakeApiClient(server, tokens)),
                  socialSignIn: FakeSocialSignIn(idToken: 'google-token'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return server;
    }

    testWidgets('연결된 계정은 버튼 대신 연결됨 표시', (tester) async {
      await pumpSection(tester, [
        {'provider': 'kakao', 'email': null, 'created_at': '2027-01-02T00:00:00'},
      ]);

      expect(find.text('카카오 연결됨'), findsOneWidget);
      expect(find.text('카카오 로그인'), findsNothing);
      expect(find.text('Google 계정으로 로그인'), findsOneWidget);
    });

    testWidgets('누르면 ID 토큰으로 연결하고 목록을 다시 읽음', (tester) async {
      final server = await pumpSection(tester, []);

      await _tap(tester, 'Google 계정으로 로그인');

      expect(_body(server, '/auth/link'), {'provider': 'google', 'id_token': 'google-token'});
      expect(server.requests.where((r) => r.path == '/auth/links'), hasLength(2));
    });
  });
}
