import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/auth_api.dart';
import '../auth/social_sign_in.dart';
import '../theme/tokens.dart';
import '../widgets/buttons.dart';
import 'login_screen.dart';
import 'splash_screen.dart';

/// 로그인한 사람 정보 (홈 화면에 넘김)
class SbUser {
  const SbUser({required this.id, required this.name, required this.role, this.districtName});

  final int id;
  final String name;
  final String role;
  final String? districtName;
}

/// 앱 시작 흐름 (디자인 가이드 6-2, 6-8)
/// 시작 화면에서 사진을 읽고 저장된 로그인 정보를 확인 ⇒ 있으면 홈, 없거나 만료면 로그인, 다른 역할이면 안내 화면
class SbSessionGate extends StatefulWidget {
  const SbSessionGate({
    super.key,
    required this.client,
    required this.role,
    required this.idLabel,
    required this.appVersion,
    required this.wrongRoleMessage,
    required this.homeBuilder,
    this.preloadImages = true,
    this.socialSignIn,
  });

  final ApiClient client;

  /// 이 앱이 받는 역할 (user 또는 driver)
  final String role;
  final String idLabel;
  final String appVersion;
  final String wrongRoleMessage;
  final Widget Function(BuildContext context, SbUser user, VoidCallback logout) homeBuilder;

  /// 시작 화면에서 사진을 미리 읽을지 (위젯 테스트에서는 그림을 읽지 않으므로 false)
  final bool preloadImages;

  /// 카카오, 구글 SDK (테스트에서만 가짜를 넘김, 없으면 실제 SDK)
  final SbSocialSignIn? socialSignIn;

  @override
  State<SbSessionGate> createState() => SbSessionGateState();
}

enum _Stage { starting, loggedOut, wrongRole, loggedIn }

class SbSessionGateState extends State<SbSessionGate> {
  late final AuthApi _auth = AuthApi(widget.client);
  late final SbSocialSignIn _socialSignIn = widget.socialSignIn ?? SdkSocialSignIn();
  _Stage _stage = _Stage.starting;

  /// 시작 화면이 끝나면 갈 곳 (저장된 로그인 확인 결과)
  _Stage _afterStart = _Stage.loggedOut;
  SbUser? _user;

  /// ApiClient의 onSessionExpired에서 부르면 로그인 화면으로 돌아감
  void sessionExpired() {
    if (mounted && _stage != _Stage.starting) setState(() => _stage = _Stage.loggedOut);
  }

  /// 시작 화면의 할 일 하나: 저장된 토큰으로 내 정보 확인
  Future<void> _restore(BuildContext _) async {
    final token = await widget.client.tokens.readAccessToken();
    if (token == null) return;
    try {
      final me = await _auth.me();
      final user = SbUser(
        id: me['id'] as int,
        name: me['name'] as String,
        role: me['role'] as String,
        districtName: me['district_name'] as String?,
      );
      _user = user;
      _afterStart = user.role == widget.role ? _Stage.loggedIn : _Stage.wrongRole;
    } on ApiException {
      // 만료(재발급도 실패)나 인터넷 끊김 ⇒ 로그인 화면에서 다시 시도
      _afterStart = _Stage.loggedOut;
    }
  }

  void _enter(SbUser user) {
    if (!mounted) return;
    setState(() {
      _user = user;
      _stage = user.role == widget.role ? _Stage.loggedIn : _Stage.wrongRole;
    });
  }

  Future<void> _logout() async {
    await _auth.logout();
    await _socialSignIn.signOut();
    if (mounted) setState(() => _stage = _Stage.loggedOut);
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    // 시작 화면에서 로그인으로 넘어갈 때 옆으로 밀지 않고 부드럽게 바뀜
    return AnimatedSwitcher(
      duration: still ? Duration.zero : const Duration(milliseconds: 280),
      child: KeyedSubtree(key: ValueKey(_stage), child: _screen(context)),
    );
  }

  Widget _screen(BuildContext context) {
    switch (_stage) {
      case _Stage.starting:
        return SbSplashScreen(
          tasks: [if (widget.preloadImages) ...SbSplashScreen.imageTasks, _restore],
          onDone: () => setState(() => _stage = _afterStart),
        );
      case _Stage.loggedOut:
        return SbLoginScreen(
          authApi: _auth,
          role: widget.role,
          idLabel: widget.idLabel,
          appVersion: widget.appVersion,
          socialSignIn: _socialSignIn,
          onLoggedIn: (s) => _enter(SbUser(id: s.userId, name: s.name, role: s.role, districtName: s.districtName)),
        );
      case _Stage.wrongRole:
        return Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(SbSpace.screen),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(widget.wrongRoleMessage, style: SbText.sectionTitle, textAlign: TextAlign.center),
                  const SizedBox(height: SbSpace.xxl),
                  SbSecondaryButton(label: '다른 계정으로 로그인', onPressed: _logout),
                ],
              ),
            ),
          ),
        );
      case _Stage.loggedIn:
        return widget.homeBuilder(context, _user!, _logout);
    }
  }
}
