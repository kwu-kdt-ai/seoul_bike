import 'package:material_ui/material_ui.dart';

import '../api/api_exception.dart';
import '../api/auth_api.dart';
import '../api/auth_session.dart';
import '../theme/tokens.dart';
import '../widgets/buttons.dart';
import '../widgets/text_field.dart';

/// 임시 로그인 화면 (지금 웹 로그인 모양, 1차 디자인이 오면 교체)
/// 사용자 앱은 아이디, 기사 앱은 사번으로 같은 화면을 씀. 카카오, 구글 버튼은 2주차 콘솔 설정 뒤에 추가.
class SbLoginScreen extends StatefulWidget {
  const SbLoginScreen({
    super.key,
    required this.authApi,
    required this.role,
    required this.appTitle,
    required this.idLabel,
    required this.onLoggedIn,
  });

  final AuthApi authApi;

  /// user 또는 driver
  final String role;
  final String appTitle;
  final String idLabel;
  final ValueChanged<AuthSession> onLoggedIn;

  @override
  State<SbLoginScreen> createState() => _SbLoginScreenState();
}

class _SbLoginScreenState extends State<SbLoginScreen> {
  final _id = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _id.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final id = _id.text.trim();
    final password = _password.text;
    if (id.isEmpty || password.isEmpty) {
      setState(() => _error = '${widget.idLabel}, 비밀번호를 모두 입력해 주세요.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final session = await widget.authApi.login(loginId: id, password: password, role: widget.role);
      if (!mounted) return;
      widget.onLoggedIn(session);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: SbSpace.screen, vertical: SbSpace.xxl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.all(SbSpace.xl),
                decoration: BoxDecoration(
                  color: SbColors.card,
                  borderRadius: BorderRadius.circular(SbRadius.large),
                  border: Border.all(color: SbColors.line),
                ),
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(widget.appTitle, style: SbText.caption.copyWith(color: SbColors.accent)),
                      const SizedBox(height: SbSpace.xs),
                      Text('로그인', style: SbText.screenTitle),
                      const SizedBox(height: SbSpace.xxl),
                      SbTextField(
                        label: widget.idLabel,
                        controller: _id,
                        hint: '${widget.idLabel} 입력',
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.username],
                      ),
                      const SizedBox(height: SbSpace.l),
                      SbTextField(
                        label: '비밀번호',
                        controller: _password,
                        hint: '비밀번호 입력',
                        obscure: true,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(),
                        autofillHints: const [AutofillHints.password],
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: SbSpace.m),
                        Text(_error!, style: SbText.caption.copyWith(color: SbColors.danger)),
                      ],
                      const SizedBox(height: SbSpace.xxl),
                      SbPrimaryButton(label: '로그인', onPressed: _submit, loading: _loading),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
