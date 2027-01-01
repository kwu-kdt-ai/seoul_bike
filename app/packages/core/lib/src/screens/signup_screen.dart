import 'package:material_ui/material_ui.dart';

import '../api/api_exception.dart';
import '../api/auth_api.dart';
import '../theme/tokens.dart';
import '../widgets/form_page.dart';
import '../widgets/text_field.dart';

/// 회원가입 (사용자 앱). 가입이 끝나면 안내 문구를 들고 로그인 화면으로 돌아감.
class SbSignupScreen extends StatefulWidget {
  const SbSignupScreen({super.key, required this.authApi});

  final AuthApi authApi;

  @override
  State<SbSignupScreen> createState() => _SbSignupScreenState();
}

class _SbSignupScreenState extends State<SbSignupScreen> {
  final _name = TextEditingController();
  final _id = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _password2 = TextEditingController();
  bool _agree = false;
  bool _tried = false; // 가입 버튼을 한 번이라도 눌렀는지
  bool _loading = false;

  /// 서버가 알려 준 아이디 오류 (이미 사용 중인 아이디입니다.), 아이디를 고치면 지움
  String? _idTaken;

  @override
  void dispose() {
    for (final c in [_name, _id, _email, _password, _password2]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _empty(TextEditingController c, String message) => _tried && c.text.trim().isEmpty ? message : null;

  String? get _nameError => _empty(_name, '이름을 입력해주세요');

  String? get _idError => _empty(_id, '아이디를 입력해주세요') ?? _idTaken;

  String? get _emailError =>
      _empty(_email, '이메일을 입력해주세요') ?? (_tried && !sbIsEmail(_email.text) ? '이메일 형식이 맞지 않아요' : null);

  String? get _passwordError {
    if (!_tried) return null;
    if (_password.text.isEmpty) return '비밀번호를 입력해주세요';
    return SbPasswordRules.allMet(_password.text) ? null : ''; // 테두리만 빨갛게, 모자란 조건은 아래 조건 줄이 알려 줌
  }

  String? get _password2Error {
    if (!_tried) return null;
    if (_password2.text.isEmpty) return '비밀번호를 다시 입력해주세요';
    return _password2.text == _password.text ? null : '비밀번호가 일치하지 않아요';
  }

  bool get _valid =>
      _nameError == null &&
      _idError == null &&
      _emailError == null &&
      _passwordError == null &&
      _password2Error == null &&
      _agree;

  Future<void> _signup() async {
    setState(() => _tried = true);
    if (!_valid) return;
    FocusScope.of(context).unfocus();
    setState(() => _loading = true);
    try {
      await widget.authApi.signup(
        loginId: _id.text.trim(),
        password: _password.text,
        passwordConfirm: _password2.text,
        name: _name.text.trim(),
        email: _email.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop('회원가입이 완료되었어요. 로그인해주세요.');
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 409) {
        setState(() => _idTaken = e.message);
      } else {
        showSbNotice(context, e.message, aboveButton: true);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _refresh(String _) => setState(() {});

  @override
  Widget build(BuildContext context) {
    return SbFormPage(
      bar: '회원가입',
      title: '회원정보 입력',
      subtitle: '가입에 필요한 정보를 입력해주세요.',
      button: '회원가입',
      onPressed: _signup,
      loading: _loading,
      children: [
        SbTextField(
          label: '이름',
          hint: '이름을 입력해주세요',
          controller: _name,
          onChanged: _refresh,
          errorText: _nameError,
          autofillHints: const [AutofillHints.name],
        ),
        const SizedBox(height: SbSpace.xxl),
        SbTextField(
          label: '아이디',
          hint: '아이디를 입력해주세요',
          controller: _id,
          onChanged: (_) => setState(() => _idTaken = null),
          errorText: _idError,
          autofillHints: const [AutofillHints.newUsername],
        ),
        const SizedBox(height: SbSpace.xxl),
        SbTextField(
          label: '이메일',
          hint: '이메일을 입력해주세요',
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          onChanged: _refresh,
          errorText: _emailError,
          autofillHints: const [AutofillHints.email],
        ),
        const SizedBox(height: SbSpace.xxl),
        SbTextField(
          label: '비밀번호',
          hint: '비밀번호를 입력해주세요',
          controller: _password,
          obscure: true,
          onChanged: _refresh,
          errorText: _passwordError,
          autofillHints: const [AutofillHints.newPassword],
        ),
        const SizedBox(height: SbSpace.s),
        SbPasswordRules(password: _password.text),
        const SizedBox(height: SbSpace.xxl),
        SbTextField(
          label: '비밀번호 확인',
          hint: '비밀번호를 다시 입력해주세요',
          controller: _password2,
          obscure: true,
          onChanged: _refresh,
          errorText: _password2Error,
          textInputAction: TextInputAction.done,
        ),
        const SizedBox(height: SbSpace.xxl),
        _AgreeRow(value: _agree, showError: _tried && !_agree, onChanged: (v) => setState(() => _agree = v)),
      ],
    );
  }
}

/// 개인정보 동의 줄 (실제 따릉이 앱의 "전체동의"처럼 네모 안에 체크와 문구)
class _AgreeRow extends StatelessWidget {
  const _AgreeRow({required this.value, required this.showError, required this.onChanged});

  final bool value;
  final bool showError;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          checked: value,
          child: Material(
            color: value ? SbColors.accentSoft : SbColors.box,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(SbRadius.small),
              side: showError ? const BorderSide(color: SbColors.danger, width: 2) : BorderSide.none,
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onChanged(!value),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: sbMinTouch),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: SbSpace.l, vertical: SbSpace.m),
                  child: Row(
                    children: [
                      Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: value ? SbColors.accent : null,
                          border: Border.all(color: value ? SbColors.accent : SbColors.muted),
                        ),
                        child: Icon(SbIcons.check, size: 14, color: value ? SbColors.card : SbColors.muted),
                      ),
                      const SizedBox(width: SbSpace.s),
                      Expanded(
                        child: Text(
                          '개인정보 수집 및 이용에 동의합니다. (필수)',
                          style: SbText.bodySmall.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (showError) ...[const SizedBox(height: SbSpace.s), const SbErrorLine('동의해야 가입할 수 있어요')],
      ],
    );
  }
}
