import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/auth_api.dart';
import '../theme/tokens.dart';
import '../widgets/buttons.dart';
import 'login_screen.dart';

/// 로그인한 사람 정보 (홈 화면에 넘김)
class SbUser {
  const SbUser({required this.id, required this.name, required this.role, this.districtName});

  final int id;
  final String name;
  final String role;
  final String? districtName;
}

/// 앱 시작 흐름 (디자인 가이드 6-2, 6-8)
/// 저장된 로그인 정보 확인 ⇒ 있으면 홈, 없거나 만료면 로그인 화면, 다른 역할이면 안내 화면
class SbSessionGate extends StatefulWidget {
  const SbSessionGate({
    super.key,
    required this.client,
    required this.role,
    required this.appTitle,
    required this.idLabel,
    required this.wrongRoleMessage,
    required this.homeBuilder,
  });

  final ApiClient client;

  /// 이 앱이 받는 역할 (user 또는 driver)
  final String role;
  final String appTitle;
  final String idLabel;
  final String wrongRoleMessage;
  final Widget Function(BuildContext context, SbUser user, VoidCallback logout) homeBuilder;

  @override
  State<SbSessionGate> createState() => SbSessionGateState();
}

enum _Stage { checking, loggedOut, wrongRole, loggedIn }

class SbSessionGateState extends State<SbSessionGate> {
  late final AuthApi _auth = AuthApi(widget.client);
  _Stage _stage = _Stage.checking;
  SbUser? _user;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  /// ApiClient의 onSessionExpired에서 부르면 로그인 화면으로 돌아감
  void sessionExpired() {
    if (mounted) setState(() => _stage = _Stage.loggedOut);
  }

  Future<void> _restore() async {
    final token = await widget.client.tokens.readAccessToken();
    if (token == null) {
      setState(() => _stage = _Stage.loggedOut);
      return;
    }
    try {
      final me = await _auth.me();
      _enter(
        SbUser(
          id: me['id'] as int,
          name: me['name'] as String,
          role: me['role'] as String,
          districtName: me['district_name'] as String?,
        ),
      );
    } on ApiException {
      // 만료(재발급도 실패)나 인터넷 끊김 ⇒ 로그인 화면에서 다시 시도
      if (mounted) setState(() => _stage = _Stage.loggedOut);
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
    if (mounted) setState(() => _stage = _Stage.loggedOut);
  }

  @override
  Widget build(BuildContext context) {
    switch (_stage) {
      case _Stage.checking:
        return const Scaffold(
          body: Center(child: CircularProgressIndicator(color: SbColors.accent)),
        );
      case _Stage.loggedOut:
        return SbLoginScreen(
          authApi: _auth,
          role: widget.role,
          appTitle: widget.appTitle,
          idLabel: widget.idLabel,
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
