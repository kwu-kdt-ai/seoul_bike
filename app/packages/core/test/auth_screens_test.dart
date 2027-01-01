import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seoulbike_core/seoulbike_core.dart';
import 'package:seoulbike_core/testing.dart';

/// 화면을 버튼으로 열고, 닫히면서 돌려준 안내 문구를 result에 담음
class _Opener extends StatefulWidget {
  const _Opener({required this.page});

  final Widget page;

  @override
  State<_Opener> createState() => _OpenerState();
}

class _OpenerState extends State<_Opener> {
  String? result;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          TextButton(
            onPressed: () async {
              final done = await Navigator.of(context).push(MaterialPageRoute<String>(builder: (_) => widget.page));
              setState(() => result = done);
            },
            child: const Text('열기'),
          ),
          Text(result ?? '결과 없음'),
        ],
      ),
    );
  }
}

Future<void> _open(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildSbTheme(),
      home: _Opener(page: page),
    ),
  );
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String hint, String text) async {
  await tester.enterText(find.widgetWithText(TextField, hint), text);
}

Future<void> _press(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label).last);
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

AuthApi _api(Map<String, FakeRoute> routes) => AuthApi(fakeApiClient(FakeServer(routes), MemoryTokenStore()));

void main() {
  group('회원가입', () {
    Future<void> fillAll(WidgetTester tester) async {
      await _type(tester, '이름을 입력해주세요', '장수연');
      await _type(tester, '아이디를 입력해주세요', 'seoul');
      await _type(tester, '이메일을 입력해주세요', 'a@b.com');
      await _type(tester, '비밀번호를 입력해주세요', 'abcd123!');
      await _type(tester, '비밀번호를 다시 입력해주세요', 'abcd123!');
      await tester.ensureVisible(find.text('개인정보 수집 및 이용에 동의합니다. (필수)'));
      await tester.tap(find.text('개인정보 수집 및 이용에 동의합니다. (필수)'));
      await tester.pump();
    }

    testWidgets('빈 칸으로 누르면 칸마다 오류 문구', (tester) async {
      await _open(tester, SbSignupScreen(authApi: _api({})));
      await _press(tester, '회원가입');

      expect(find.text('이름을 입력해주세요'), findsWidgets);
      expect(find.text('동의해야 가입할 수 있어요'), findsOneWidget);
    });

    testWidgets('이미 있는 아이디면 서버 문구를 아이디 칸 아래에', (tester) async {
      await _open(
        tester,
        SbSignupScreen(
          authApi: _api({
            'POST /auth/signup': (req) => (409, {'detail': '이미 사용 중인 아이디입니다.'}),
          }),
        ),
      );
      await fillAll(tester);
      await _press(tester, '회원가입');

      expect(find.text('이미 사용 중인 아이디입니다.'), findsOneWidget);
    });

    testWidgets('가입이 끝나면 안내 문구를 들고 돌아감', (tester) async {
      await _open(
        tester,
        SbSignupScreen(
          authApi: _api({
            'POST /auth/signup': (req) => (200, {'id': 1, 'login_id': 'seoul', 'name': '장수연', 'role': 'user'}),
          }),
        ),
      );
      await fillAll(tester);
      await _press(tester, '회원가입');

      expect(find.text('회원가입이 완료되었어요. 로그인해주세요.'), findsOneWidget);
    });
  });

  testWidgets('아이디 찾기: 보내면 메일을 보냈어요 화면', (tester) async {
    await _open(
      tester,
      SbFindIdScreen(
        authApi: _api({
          'POST /auth/find-id': (req) => (200, {'message': '입력하신 이메일로 아이디를 보냈어요.'}),
        }),
      ),
    );
    await _type(tester, '이름을 입력해주세요', '장수연');
    await _type(tester, '이메일을 입력해주세요', 'a@b.com');
    await _press(tester, '아이디 전송하기');

    expect(find.text('메일을 보냈어요'), findsOneWidget);
    expect(find.text('메일이 오지 않으면 이름과 이메일을 다시 확인해 주세요.'), findsOneWidget);
  });

  group('비밀번호 찾기', () {
    Future<void> requestCode(WidgetTester tester, Map<String, FakeRoute> confirm) async {
      await _open(
        tester,
        SbFindPasswordScreen(
          authApi: _api({
            'POST /auth/find-password/request': (req) =>
                (202, {'message': '입력하신 이메일로 인증번호를 보냈어요. 10분 안에 입력해 주세요.', 'reset_token': 't1'}),
            ...confirm,
          }),
        ),
      );
      await _type(tester, '아이디를 입력해주세요', 'seoul');
      await _type(tester, '이메일을 입력해주세요', 'a@b.com');
      await _press(tester, '인증번호 전송하기');
      await _type(tester, '6자리 숫자', '123456');
      await _type(tester, '새 비밀번호를 입력해주세요', 'abcd123!');
      await _type(tester, '새 비밀번호를 다시 입력해주세요', 'abcd123!');
    }

    testWidgets('인증번호가 틀리면 서버 문구를 두 줄로', (tester) async {
      await requestCode(tester, {
        'POST /auth/find-password/confirm': (req) => (400, {'detail': '인증번호가 맞지 않아요. 4번 더 입력할 수 있어요.'}),
      });
      await _press(tester, '비밀번호 변경하기');

      expect(find.text('인증번호가 맞지 않아요.\n4번 더 입력할 수 있어요.'), findsOneWidget);
    });

    testWidgets('여러 번 틀리면 다시 요청할 때까지 변경 버튼을 막음', (tester) async {
      await requestCode(tester, {
        'POST /auth/find-password/confirm': (req) => (429, {'detail': '인증번호를 여러 번 틀렸어요. 인증번호를 다시 요청해 주세요.'}),
      });
      await _press(tester, '비밀번호 변경하기');

      expect(find.text('인증번호를 여러 번 틀렸어요.\n인증번호를 다시 요청해 주세요.'), findsOneWidget);
    });

    testWidgets('바꾸면 안내 문구를 들고 돌아감', (tester) async {
      await requestCode(tester, {'POST /auth/find-password/confirm': (req) => (204, null)});
      await _press(tester, '비밀번호 변경하기');

      expect(find.text('비밀번호를 변경했어요. 새 비밀번호로 로그인해주세요.'), findsOneWidget);
    });
  });
}
