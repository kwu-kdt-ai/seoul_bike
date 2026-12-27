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
    await tester.pumpWidget(SeoulBikeDriverApp(tokens: tokens, client: client));
    await tester.pumpAndSettle();

    expect(find.text('로그인'), findsWidgets);
    expect(find.text('사번'), findsOneWidget);
  });

  testWidgets('로그인하면 홈 화면으로', (tester) async {
    final tokens = MemoryTokenStore();
    final server = FakeServer({'POST /auth/login': (req) => (200, _login('driver'))});
    await tester.pumpWidget(SeoulBikeDriverApp(tokens: tokens, client: fakeApiClient(server, tokens)));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), 'tester');
    await tester.enterText(find.byType(TextField).at(1), 'pw');
    await tester.tap(find.widgetWithText(FilledButton, '로그인'));
    await tester.pumpAndSettle();

    expect(find.textContaining('수연'), findsOneWidget);
    expect(find.text('로그아웃'), findsOneWidget);
    expect(tokens.accessToken, 'a1');
  });

  testWidgets('다른 역할 계정은 안내 화면', (tester) async {
    final tokens = MemoryTokenStore()..accessToken = 'a1';
    final server = FakeServer({
      'GET /auth/me': (req) => (200, {'id': 7, 'name': '수연', 'role': 'user'}),
    });
    await tester.pumpWidget(SeoulBikeDriverApp(tokens: tokens, client: fakeApiClient(server, tokens)));
    await tester.pumpAndSettle();

    expect(find.textContaining('일반 회원은'), findsOneWidget);
  });
}
