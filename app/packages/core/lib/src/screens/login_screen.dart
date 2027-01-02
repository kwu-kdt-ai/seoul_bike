import 'package:material_ui/material_ui.dart';

import '../api/api_exception.dart';
import '../api/auth_api.dart';
import '../api/auth_session.dart';
import '../auth/social_sign_in.dart';
import '../theme/tokens.dart';
import '../widgets/buttons.dart';
import '../widgets/photo.dart';
import '../widgets/text_field.dart';
import 'account_recovery_screen.dart';
import 'signup_screen.dart';

/// 로그인 화면 (1차 디자인): 위는 사진과 로고, 아래는 흰 시트
/// - 사용자 앱: 카카오, 구글 ⇒ 아이디 로그인 ⇒ 아이디 찾기 | 비밀번호 찾기 | 회원가입
/// - 기사 앱: 사번 로그인 ⇒ 카카오, 구글 ⇒ 연결 안내
/// 카카오, 구글: SDK로 ID 토큰을 받아 서버에 보냄 (#90). 사용자 앱은 첫 로그인 때 자동 가입, 기사 앱은 연결한 계정만.
class SbLoginScreen extends StatefulWidget {
  const SbLoginScreen({
    super.key,
    required this.authApi,
    required this.role,
    required this.idLabel,
    required this.appVersion,
    required this.onLoggedIn,
    this.socialSignIn,
  });

  final AuthApi authApi;

  /// user 또는 driver
  final String role;

  /// 아이디 또는 사번
  final String idLabel;

  /// 맨 아래 "현재 앱 버전" (pubspec.yaml의 version)
  final String appVersion;
  final ValueChanged<AuthSession> onLoggedIn;

  /// 카카오, 구글 SDK (테스트에서만 가짜를 넘김, 없으면 실제 SDK)
  final SbSocialSignIn? socialSignIn;

  @override
  State<SbLoginScreen> createState() => _SbLoginScreenState();
}

class _SbLoginScreenState extends State<SbLoginScreen> {
  final _scroll = ScrollController();
  final _id = TextEditingController();
  final _password = TextEditingController();
  late final SbSocialSignIn _socialSignIn = widget.socialSignIn ?? SdkSocialSignIn();
  bool _loading = false;

  /// 카카오나 구글 창이 떠 있는 동안 (두 번 누르거나 아이디 로그인과 겹치지 않게)
  bool _socialBusy = false;
  String? _idError;
  String? _passwordError;

  bool get _isDriver => widget.role == 'driver';

  /// 사번을, 아이디를
  String get _idObject => '${widget.idLabel}${_isDriver ? '을' : '를'}';

  @override
  void dispose() {
    _scroll.dispose();
    _id.dispose();
    _password.dispose();
    super.dispose();
  }

  /// 오류 문구만큼 길어지면 흰 시트를 사진 위로 올려서, 찾기 줄과 앱 버전까지 다 보이게 함
  void _raiseSheet() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || !_scroll.hasClients) return;
    final end = _scroll.position.maxScrollExtent;
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(end);
    } else {
      _scroll.animateTo(end, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
    }
  });

  Future<void> _login() async {
    if (_socialBusy) return;
    final id = _id.text.trim();
    final password = _password.text;
    setState(() {
      _idError = id.isEmpty ? '$_idObject 입력해주세요' : null;
      _passwordError = password.isEmpty ? '비밀번호를 입력해주세요' : null;
    });
    if (_idError != null || _passwordError != null) {
      _raiseSheet();
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _loading = true);
    try {
      final session = await widget.authApi.login(loginId: id, password: password, role: widget.role);
      if (!mounted) return;
      widget.onLoggedIn(session);
    } on ApiException catch (e) {
      if (!mounted) return;
      // 서버 문구 그대로 (아이디, 비밀번호 또는 접속 권한이 일치하지 않습니다.)
      setState(() {
        _idError = '';
        _passwordError = e.message;
      });
      _raiseSheet();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _social(SbSocialProvider provider) async {
    if (_socialBusy || _loading) return;
    FocusScope.of(context).unfocus();
    _socialBusy = true;
    try {
      final credential = await _socialSignIn.signIn(provider);
      if (credential == null || !mounted) return; // 취소
      final session = await widget.authApi.socialLogin(
        provider: provider.apiName,
        idToken: credential.idToken,
        nonce: credential.nonce,
        allowSignup: !_isDriver,
      );
      if (!mounted) return;
      widget.onLoggedIn(session);
    } on SbSocialSignInException catch (e) {
      if (mounted) showSbNotice(context, e.message);
    } on ApiException catch (e) {
      // 서버 문구 그대로 (기사 앱에서 연결 안 된 계정이면 사번 로그인 뒤 연결 안내)
      if (mounted) showSbNotice(context, e.message);
    } finally {
      _socialBusy = false;
    }
  }

  /// 회원가입이나 찾기 화면을 열고, 끝나고 돌아오면 결과를 알려 줌
  Future<void> _open(Widget page) async {
    FocusScope.of(context).unfocus();
    final done = await Navigator.of(context).push(MaterialPageRoute<String>(builder: (_) => page));
    if (done != null && mounted) showSbNotice(context, done);
  }

  /// 칸 다음 간격: 오류 문구가 있으면 24로 벌려서 문구가 바로 위 칸의 것으로 보이게
  double _after(String? error) => error == null || error.isEmpty ? SbSpace.m : SbSpace.xxl;

  @override
  Widget build(BuildContext context) {
    return SbPhotoSheetScaffold(
      controller: _scroll,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_isDriver) ...[
              ..._idLogin,
              const _OrLine(),
              ..._socialButtons,
              const SizedBox(height: SbSpace.m),
              Text(
                '설정에서 계정을 연결한 기사님만 쓸 수 있어요',
                textAlign: TextAlign.center,
                style: SbText.label.copyWith(color: SbColors.muted, fontWeight: FontWeight.w400),
              ),
              const SizedBox(height: SbSpace.xxl),
            ] else ...[
              ..._socialButtons,
              const _OrLine(),
              ..._idLogin,
              const SizedBox(height: SbSpace.xs),
              _LoginLinks(
                onFindId: () => _open(SbFindIdScreen(authApi: widget.authApi)),
                onFindPassword: () => _open(SbFindPasswordScreen(authApi: widget.authApi)),
                onSignup: () => _open(SbSignupScreen(authApi: widget.authApi)),
              ),
              const SizedBox(height: SbSpace.xs),
            ],
            Text('현재 앱 버전 : ${widget.appVersion}', textAlign: TextAlign.center, style: SbText.captionSmall),
          ],
        ),
      ),
    );
  }

  List<Widget> get _socialButtons => [
    SbKakaoButton(onPressed: () => _social(SbSocialProvider.kakao)),
    const SizedBox(height: SbSpace.m),
    SbGoogleButton(onPressed: () => _social(SbSocialProvider.google)),
  ];

  List<Widget> get _idLogin => [
    SbTextField(
      label: widget.idLabel,
      hint: '$_idObject 입력해주세요',
      controller: _id,
      errorText: _idError,
      showLabel: false,
      autofillHints: const [AutofillHints.username],
    ),
    SizedBox(height: _after(_idError)),
    SbTextField(
      label: '비밀번호',
      hint: '비밀번호를 입력해주세요',
      controller: _password,
      obscure: true,
      errorText: _passwordError,
      showLabel: false,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _login(),
      autofillHints: const [AutofillHints.password],
    ),
    SizedBox(height: _after(_passwordError)),
    SbPrimaryButton(label: '로그인', onPressed: _login, loading: _loading),
  ];
}

/// "또는" 구분선
class _OrLine extends StatelessWidget {
  const _OrLine();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: SbSpace.l),
      child: Row(
        children: [
          const Expanded(child: Divider(color: SbColors.line, height: 1, thickness: 1)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: SbSpace.m),
            child: Text('또는', style: SbText.captionSmall),
          ),
          const Expanded(child: Divider(color: SbColors.line, height: 1, thickness: 1)),
        ],
      ),
    );
  }
}

/// 로그인 아래 한 줄: 아이디 찾기 | 비밀번호 찾기 | 회원가입 (글자 끝과 세로선 사이 모두 12)
class _LoginLinks extends StatelessWidget {
  const _LoginLinks({required this.onFindId, required this.onFindPassword, required this.onSignup});

  final VoidCallback onFindId;
  final VoidCallback onFindPassword;
  final VoidCallback onSignup;

  static const double _gap = SbSpace.m;

  static const _line = SizedBox(
    width: 1,
    height: SbSpace.m,
    child: ColoredBox(color: SbColors.line),
  );

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      // 글자를 크게 키운 폰에서는 줄이 넘치지 않게 통째로 줄임
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _link('아이디 찾기', onFindId, 0.7, 1.3),
          _line,
          _link('비밀번호 찾기', onFindPassword, 1.2, 1.55),
          _line,
          _link('회원가입', onSignup, 0.55, 1.55),
        ],
      ),
    );
  }

  /// left, right: 첫 글자 왼쪽과 끝 글자 오른쪽에 원래 있는 빈틈 (그만큼 빼야 보이는 간격이 같음)
  Widget _link(String text, VoidCallback onPressed, double left, double right) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        minimumSize: const Size(sbMinTouch, sbMinTouch),
        padding: EdgeInsets.only(left: _gap - left, right: _gap - right),
        foregroundColor: SbColors.ink,
      ),
      child: Text(text, style: SbText.bodySmall),
    );
  }
}
