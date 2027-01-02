import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seoulbike_core/seoulbike_core.dart';
import 'package:seoulbike_core/testing.dart';

import 'package:seoulbike_driver/main.dart';

Map<String, Object?> _login(String role) => {
  'access_token': 'a1',
  'refresh_token': 'r1',
  'token_type': 'bearer',
  'user_id': 7,
  'role': role,
  'name': '수연',
};

void main() {
  testWidgets('저장된 로그인 정보가 없으면 로그인 화면', (tester) async {
    final tokens = MemoryTokenStore();
    final client = fakeApiClient(FakeServer({}), tokens);
    await tester.pumpWidget(SeoulBikeDriverApp(tokens: tokens, client: client, preloadImages: false));
    await tester.pumpAndSettle();

    expect(find.text('로그인'), findsOneWidget);
    expect(find.text('사번을 입력해주세요'), findsOneWidget);
    expect(find.text('카카오 로그인'), findsOneWidget);
  });

  testWidgets('로그인하면 홈 화면으로', (tester) async {
    final tokens = MemoryTokenStore();
    final server = FakeServer({
      'POST /auth/login': (req) => (200, _login('driver')),
      'GET /auth/links': (req) => (200, <Object>[]),
    });
    await tester.pumpWidget(
      SeoulBikeDriverApp(tokens: tokens, client: fakeApiClient(server, tokens), preloadImages: false),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), 'tester');
    await tester.enterText(find.byType(TextField).at(1), 'pw');
    await tester.ensureVisible(find.text('로그인'));
    await tester.tap(find.text('로그인'));
    await tester.pumpAndSettle();

    expect(find.textContaining('수연'), findsOneWidget);
    expect(find.text('로그아웃'), findsOneWidget);
    expect(find.text('소셜 계정 연결'), findsOneWidget);
    expect(tokens.accessToken, 'a1');
  });

  testWidgets('로그인이 틀리면 서버 문구를 칸 아래에 보여 줌', (tester) async {
    final tokens = MemoryTokenStore();
    final server = FakeServer({
      'POST /auth/login': (req) => (401, {'detail': '아이디, 비밀번호 또는 접속 권한이 일치하지 않습니다.'}),
    });
    await tester.pumpWidget(
      SeoulBikeDriverApp(tokens: tokens, client: fakeApiClient(server, tokens), preloadImages: false),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), 'tester');
    await tester.enterText(find.byType(TextField).at(1), 'wrong');
    await tester.ensureVisible(find.text('로그인'));
    await tester.tap(find.text('로그인'));
    await tester.pumpAndSettle();

    expect(find.text('아이디, 비밀번호 또는 접속 권한이 일치하지 않습니다.'), findsOneWidget);
    expect(tokens.accessToken, isNull);
  });

  testWidgets('다른 역할 계정은 안내 화면', (tester) async {
    final tokens = MemoryTokenStore()..accessToken = 'a1';
    final server = FakeServer({
      'GET /auth/me': (req) => (200, {'id': 7, 'name': '수연', 'role': 'user'}),
    });
    await tester.pumpWidget(
      SeoulBikeDriverApp(tokens: tokens, client: fakeApiClient(server, tokens), preloadImages: false),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('일반 회원은'), findsOneWidget);
  });
}
