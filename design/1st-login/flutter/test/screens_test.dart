import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ttareungi_design/main.dart';
import 'package:ttareungi_design/screens/account_recovery_screen.dart';
import 'package:ttareungi_design/screens/login_screen.dart';
import 'package:ttareungi_design/screens/splash_screen.dart';
import 'package:ttareungi_design/theme/tokens.dart';
import 'package:ttareungi_design/widgets/app_text_field.dart';
import 'package:ttareungi_design/widgets/back_button.dart';
import 'package:ttareungi_design/widgets/buttons.dart';
import 'package:ttareungi_design/widgets/password_rules.dart';
import 'package:ttareungi_design/widgets/text_page.dart';
import 'package:ttareungi_design/widgets/brand_header.dart';

Future<void> open(WidgetTester t, Widget home, Size size) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(TtareungiApp(home: home));
}

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('메뉴에서 시작 화면을 거쳐 로그인으로 간다', (t) async {
    await t.pumpWidget(const TtareungiApp());
    await t.tap(find.text('사용자 앱 보기'));
    // 테스트에서는 사진이 안 읽혀서 최대 3초를 기다린 다음 시작 화면이 열린다.
    await t.pump(const Duration(seconds: 3));
    await t.pump();
    // 시작 화면도 사진을 한 번에 최대 5초까지만 기다린다.
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
    expect(find.text('카카오 로그인'), findsOneWidget);
    expect(find.byTooltip('뒤로'), findsNothing);
  });

  testWidgets('빈칸으로 로그인하면 오류가 나온다', (t) async {
    await open(t, const LoginScreen(isDriver: false), const Size(360, 800));
    await tap(t, find.text('로그인').last);
    // 하나는 칸 안의 안내, 하나는 아래 오류 문구
    expect(find.text('아이디를 입력해주세요'), findsNWidgets(2));
    expect(find.text('비밀번호를 입력해주세요'), findsNWidgets(2));
  });

  testWidgets('로그인 오류가 나와도 맨 아래 앱 버전까지 화면 안에 보인다', (t) async {
    for (final driver in [false, true]) {
      await open(t, LoginScreen(key: UniqueKey(), isDriver: driver), const Size(360, 780));
      await tap(t, find.text('로그인').last);
      expect(t.getRect(find.textContaining('현재 앱 버전')).bottom, lessThanOrEqualTo(780));
      expect(t.getRect(find.byType(TextField).first).top, greaterThan(0));
    }
  });

  testWidgets('눈을 누르면 비밀번호가 보이고 빗금이 사라진다', (t) async {
    await open(t, const LoginScreen(isDriver: false), const Size(360, 800));
    bool hidden() => t.widget<TextField>(find.byType(TextField).last).obscureText;
    expect(hidden(), isTrue);
    expect(find.byIcon(AppIcons.eyeSlash), findsOneWidget);
    await tap(t, find.byTooltip('비밀번호 보기'));
    expect(hidden(), isFalse);
    expect(find.byIcon(AppIcons.eye), findsOneWidget);
    expect(find.byIcon(AppIcons.eyeSlash), findsNothing);
  });

  testWidgets('모든 버튼은 높이 48이고 앱마다 순서가 맞다', (t) async {
    for (final driver in [false, true]) {
      await open(t, LoginScreen(key: UniqueKey(), isDriver: driver), const Size(360, 800));
      Rect box(String text) => t.getRect(find.ancestor(of: find.text(text), matching: find.byType(InkWell)).first);
      for (final text in ['로그인', '카카오 로그인', 'Google 계정으로 로그인']) {
        expect(box(text).height, 48);
      }
      expect(box('Google 계정으로 로그인').top - box('카카오 로그인').bottom, 12);
      expect(box('카카오 로그인').top < box('로그인').top, !driver);
      expect(t.getSize(find.byType(TextField).first).height, 48);
      expect(find.textContaining('기사님만'), driver ? findsOneWidget : findsNothing);
    }
  });

  testWidgets('기사 앱에는 회원가입이 없다', (t) async {
    await open(t, const LoginScreen(isDriver: true), const Size(360, 800));
    expect(find.text('회원가입'), findsNothing);
    expect(find.text('사번을 입력해주세요'), findsOneWidget);
    expect(find.text('기사용'), findsNothing);
  });

  testWidgets('회원가입은 모두 채우고 동의해야 끝난다', (t) async {
    await open(t, const LoginScreen(isDriver: false), const Size(360, 800));
    await tap(t, find.text('회원가입'));
    await tap(t, find.text('회원가입').last);
    expect(find.text('동의해야 가입할 수 있어요'), findsOneWidget);
    final wrong = ['홍길동', 'seoul', 'bike', 'bike1234!', 'bike'];
    for (var i = 0; i < wrong.length; i++) {
      await t.enterText(find.byType(TextField).at(i), wrong[i]);
    }
    await t.pumpAndSettle();
    for (final error in ['이미 사용 중인 아이디입니다.', '이메일 형식이 맞지 않아요', '비밀번호가 일치하지 않아요']) {
      expect(find.text(error), findsOneWidget);
    }
    final values = ['홍길동', 'seoulbike', 'a@example.com', 'bike1234!', 'bike1234!'];
    for (var i = 0; i < values.length; i++) {
      await t.enterText(find.byType(TextField).at(i), values[i]);
    }
    await tap(t, find.textContaining('개인정보'));
    await tap(t, find.text('회원가입').last);
    expect(find.text('회원가입이 완료되었어요. 로그인해주세요.'), findsOneWidget);
    expect(find.text('카카오 로그인'), findsOneWidget);
  });

  testWidgets('비밀번호 조건이 모자라면 테두리만 빨개지고 문구는 나오지 않는다', (t) async {
    await open(t, const LoginScreen(isDriver: false), const Size(360, 800));
    await tap(t, find.text('회원가입'));
    await t.enterText(find.byType(TextField).at(3), 'bike1234');
    await tap(t, find.text('회원가입').last);
    final f = t.widgetList<AppTextField>(find.byType(AppTextField)).firstWhere((w) => w.label == '비밀번호');
    expect(f.errorText, '');
    expect(find.textContaining('아래 조건'), findsNothing);
  });

  testWidgets('회원가입에서 뒤로 가면 로그인으로 돌아온다', (t) async {
    await open(t, const LoginScreen(isDriver: false), const Size(360, 800));
    await tap(t, find.text('회원가입'));
    await tap(t, find.byTooltip('뒤로'));
    expect(find.text('카카오 로그인'), findsOneWidget);
  });

  testWidgets('아이디 찾기는 이름과 이메일을 받고 메일을 보냈다고 알려준다', (t) async {
    await open(t, const LoginScreen(isDriver: false), const Size(360, 800));
    await tap(t, find.text('아이디 찾기'));
    await tap(t, find.text('아이디 전송하기'));
    expect(find.text('이름을 입력해주세요'), findsNWidgets(2));
    await t.enterText(find.byType(TextField).at(0), '홍길동');
    await t.enterText(find.byType(TextField).at(1), 'a@example.com');
    await tap(t, find.text('아이디 전송하기'));
    expect(find.text('메일을 보냈어요'), findsOneWidget);
    expect(find.text('a@example.com'), findsNothing);
    await tap(t, find.byTooltip('뒤로')); // 뒤로 가면 적던 내용이 그대로 있다
    expect(find.text('a@example.com'), findsOneWidget);
    await tap(t, find.text('아이디 전송하기'));
    await tap(t, find.text('로그인하기'));
    expect(find.text('카카오 로그인'), findsOneWidget);
  });

  testWidgets('비밀번호 찾기는 시간, 틀린 횟수를 지키고 새 비밀번호로 끝난다', (t) async {
    await open(t, const LoginScreen(isDriver: false), const Size(360, 800));
    await tap(t, find.text('비밀번호 찾기'));
    await t.enterText(find.byType(TextField).at(0), 'seoulbike');
    await t.enterText(find.byType(TextField).at(1), 'a@example.com');
    Future<void> press(String text) async {
      await t.tap(find.text(text));
      await t.pump(const Duration(milliseconds: 300));
    }

    Future<void> fill(String code) async {
      for (final (i, v) in [code, 'bike1234!', 'bike1234!'].indexed) {
        await t.enterText(find.byType(TextField).at(i), v);
      }
      await t.pump();
    }

    await press('인증번호 전송하기');
    expect(find.text('새 비밀번호 입력'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    expect(find.textContaining('9:5'), findsOneWidget);
    String wait() => t.widget<Text>(find.textContaining('초 후 재전송')).data!;
    final before = wait();
    await t.pump(const Duration(seconds: 1));
    int sec(String v) => int.parse(RegExp('[0-9]+').firstMatch(v)![0]!);
    expect(sec(wait()), sec(before) - 1);
    final resend = find.textContaining('재전송');
    final spot = t.getTopRight(resend);
    for (var left = 4; left >= 1; left--) {
      await fill('000000');
      await press('비밀번호 변경하기');
      expect(find.text('인증번호가 맞지 않아요.\n$left번 더 입력할 수 있어요.'), findsOneWidget);
      expect(t.getTopRight(resend), spot); // 오류가 떠도 자리가 그대로다
      final error = t.getRect(find.byType(ErrorLine).first);
      expect(error.top - t.getRect(find.byType(TextField).first).bottom, Space.s8);
      expect(t.getRect(find.text('새 비밀번호')).top - error.bottom, Space.s24);
    }
    await fill('000000');
    await press('비밀번호 변경하기');
    expect(find.textContaining('여러 번 틀렸어요'), findsOneWidget);
    for (var i = 0; i < 600; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    expect(find.text('0:00'), findsOneWidget);
    expect(find.textContaining('유효 시간이 지났어요'), findsOneWidget);
    await press('인증번호 재전송');
    await fill('123456');
    await press('비밀번호 변경하기');
    await t.pumpAndSettle();
    expect(find.textContaining('비밀번호를 변경했어요'), findsOneWidget);
    expect(find.text('카카오 로그인'), findsOneWidget);
  });

  testWidgets('로고 자리는 사용자 앱과 기사 앱이 같다', (t) async {
    final spots = <Rect>[];
    for (final page in [const LoginScreen(isDriver: false), const LoginScreen(isDriver: true)]) {
      await open(t, KeyedSubtree(key: UniqueKey(), child: page), const Size(360, 780));
      spots.add(t.getRect(find.byWidgetPredicate((w) => w is Image && w.height == PhotoLayout.loginLogo)));
      await t.pumpWidget(const SizedBox());
    }
    expect(spots[1], spots[0]);
  });

  testWidgets('진행 막대는 불러온 만큼만 찬다', (t) async {
    final first = Completer<void>(), second = Completer<void>();
    await open(
      t,
      SplashScreen(isDriver: false, tasks: [(_) => first.future, (_) => second.future]),
      const Size(360, 640),
    );
    expect(find.text('시민과 함께하는 친환경 이동수단'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
    first.complete();
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    expect(find.text('50%'), findsOneWidget);
    second.completeError('실패해도 넘어간다');
    await t.pumpAndSettle();
    expect(find.text('카카오 로그인'), findsOneWidget);
  });

  testWidgets('입력하는 화면은 제목, 칸, 버튼의 자리와 크기가 모두 같다', (t) async {
    final spots = <List<Object?>>[];
    Future<void> measure(String bar) async {
      final title = find.byType(PageHeader), fields = find.byType(TextField);
      final page = t.widget<Scaffold>(find.byType(Scaffold).last);
      expect(page.backgroundColor, const Color(0xFFFFFFFF));
      expect(find.descendant(of: find.byType(PageBar), matching: find.text(bar)), findsOneWidget);
      spots.add([
        t.getTopLeft(title),
        t.getRect(fields.first),
        t.getSize(fields.at(1)),
        t.getRect(find.byType(PrimaryButton)),
      ]);
    }

    const size = Size(600, 780); // 테스트 글꼴은 넓어서 설명이 두 줄이 되지 않게
    await open(t, const LoginScreen(isDriver: false), size);
    await tap(t, find.text('회원가입'));
    await measure('회원가입');
    await open(t, FindIdScreen(key: UniqueKey()), size);
    await measure('아이디 찾기');
    await open(t, FindPasswordScreen(key: UniqueKey()), size);
    await measure('비밀번호 찾기');
    await t.enterText(find.byType(TextField).at(0), 'seoulbike');
    await t.enterText(find.byType(TextField).at(1), 'a@example.com');
    await t.tap(find.text('인증번호 전송하기'));
    await t.pump(const Duration(seconds: 1));
    await measure('비밀번호 찾기');
    // 끝난 화면과 오류가 뜬 화면도 버튼 자리는 같다.
    await t.tap(find.byType(PrimaryButton));
    await t.pump(const Duration(seconds: 1));
    expect(t.getRect(find.byType(PrimaryButton)), spots.first.last);
    await open(t, FindIdScreen(key: UniqueKey()), size);
    await tap(t, find.byType(PrimaryButton));
    expect(t.getRect(find.byType(PrimaryButton)), spots.first.last);
    await t.enterText(find.byType(TextField).at(0), '홍길동');
    await t.enterText(find.byType(TextField).at(1), 'a@example.com');
    await tap(t, find.byType(PrimaryButton));
    expect(find.text('메일을 보냈어요'), findsOneWidget);
    expect(t.getRect(find.byType(PrimaryButton)), spots.first.last);
    for (final spot in spots) {
      expect(spot, spots.first);
    }
  });

  testWidgets('비밀번호 조건 줄은 초록으로 바뀌어도 높이가 그대로다', (t) async {
    Future<double> height(String password) async {
      await t.pumpWidget(
        TtareungiApp(
          home: Material(
            child: Center(
              child: SizedBox(width: 600, child: PasswordRules(password: password)),
            ),
          ),
        ),
      );
      return t.getSize(find.byType(PasswordRules)).height;
    }

    final before = await height('');
    expect(await height('bike1234!'), before);
  });

  testWidgets('로그인 오류 문구는 칸에서 8, 다음 칸이나 버튼까지 24 (두 앱)', (t) async {
    for (final isDriver in [false, true]) {
      await open(t, LoginScreen(key: UniqueKey(), isDriver: isDriver), const Size(360, 780));
      final fields = find.byType(TextField), login = find.widgetWithText(PrimaryButton, '로그인');
      expect(t.getRect(fields.last).top - t.getRect(fields.first).bottom, Space.s12);
      await tap(t, login);
      final errors = find.byType(ErrorLine);
      expect(errors, findsNWidgets(2));
      for (var i = 0; i < 2; i++) {
        expect(t.getRect(errors.at(i)).top - t.getRect(fields.at(i)).bottom, Space.s8);
      }
      expect(t.getRect(fields.last).top - t.getRect(errors.first).bottom, Space.s24);
      expect(t.getRect(login).top - t.getRect(errors.last).bottom, Space.s24);
      // 맨 아래 앱 버전까지 한 화면에 보인다.
      expect(t.getRect(find.textContaining('현재 앱 버전')).bottom, lessThanOrEqualTo(780));
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('키보드가 올라오면 아래 버튼이 키보드 바로 위로 따라 올라온다', (t) async {
    const size = Size(360, 780), keyboard = 300.0;
    addTearDown(t.view.reset);
    for (final page in <Widget?>[null, FindIdScreen(key: UniqueKey()), FindPasswordScreen(key: UniqueKey())]) {
      t.view.viewInsets = FakeViewPadding.zero;
      await open(t, page ?? LoginScreen(key: UniqueKey(), isDriver: false), size);
      if (page == null) await tap(t, find.text('회원가입'));
      await tap(t, find.byType(TextField).last);
      t.view.viewInsets = const FakeViewPadding(bottom: keyboard);
      await t.pumpAndSettle();
      expect(t.getRect(find.byType(PrimaryButton)).bottom, size.height - keyboard - Space.s16);
      // 적고 있는 칸도 버튼에 가려지지 않는다.
      expect(
        t.getRect(find.byType(TextField).last).bottom,
        lessThanOrEqualTo(t.getRect(find.byType(BottomButton)).top),
      );
    }
  });

  testWidgets('큰 글자와 큰 화면에서도 넘치지 않는다', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.platformDispatcher.clearAllTestValues);
    for (final size in const [Size(360, 640), Size(412, 915)]) {
      for (final driver in [false, true]) {
        await open(t, LoginScreen(key: UniqueKey(), isDriver: driver), size);
        expect(t.takeException(), isNull);
      }
      await open(t, LoginScreen(key: UniqueKey(), isDriver: false), size);
      await t.ensureVisible(find.text('회원가입'));
      await tap(t, find.text('회원가입'));
      await tap(t, find.text('회원가입').last);
      expect(t.takeException(), isNull);
      await open(t, FindIdScreen(key: UniqueKey()), size);
      await tap(t, find.text('아이디 전송하기'));
      expect(t.takeException(), isNull);
      await t.enterText(find.byType(TextField).at(0), '홍길동');
      await t.enterText(find.byType(TextField).at(1), 'a@example.com');
      await tap(t, find.text('아이디 전송하기'));
      expect(find.text('메일을 보냈어요'), findsOneWidget);
      expect(t.takeException(), isNull);
      await open(t, FindPasswordScreen(key: UniqueKey()), size);
      await t.enterText(find.byType(TextField).at(0), 'seoulbike');
      await t.enterText(find.byType(TextField).at(1), 'a@example.com');
      await t.tap(find.text('인증번호 전송하기'));
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('비밀번호 변경하기'));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('인증번호 6자리를 입력해주세요'), findsOneWidget);
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('컴퓨터 브라우저에서는 휴대폰 틀 안에 보인다', (t) async {
    for (final size in const [Size(1280, 700), Size(390, 700)]) {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          builder: (_, child) => PhoneFrame(child: child!),
          home: const LoginScreen(isDriver: false),
        ),
      );
      expect(t.takeException(), isNull);
      await tap(t, find.text('회원가입'));
      expect(find.text('이메일'), findsOneWidget);
    }
  });
}
