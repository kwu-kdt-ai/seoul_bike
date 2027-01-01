import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_exception.dart';
import '../api/auth_api.dart';
import '../theme/tokens.dart';
import '../widgets/form_page.dart';
import '../widgets/text_field.dart';

const _gap = SizedBox(height: SbSpace.xxl);

String? _emailError(TextEditingController email, bool tried) {
  if (!tried) return null;
  if (email.text.trim().isEmpty) return '이메일을 입력해주세요';
  return sbIsEmail(email.text) ? null : '이메일 형식이 맞지 않아요';
}

/// 서버 문구의 첫 문장 뒤에서 줄을 바꿈 (칸 아래 두 줄로 보여 주기)
String _twoLines(String message) => message.replaceFirst('. ', '.\n');

/// 아이디 찾기 (사용자 앱): 이름과 이메일이 맞으면 서버가 아이디를 메일로 보냄
class SbFindIdScreen extends StatefulWidget {
  const SbFindIdScreen({super.key, required this.authApi});

  final AuthApi authApi;

  @override
  State<SbFindIdScreen> createState() => _SbFindIdScreenState();
}

class _SbFindIdScreenState extends State<SbFindIdScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  bool _tried = false;
  bool _loading = false;
  bool _sent = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  String? get _nameError => _tried && _name.text.trim().isEmpty ? '이름을 입력해주세요' : null;

  Future<void> _send() async {
    setState(() => _tried = true);
    if (_nameError != null || _emailError(_email, _tried) != null) return;
    FocusScope.of(context).unfocus();
    setState(() => _loading = true);
    try {
      await widget.authApi.findLoginId(name: _name.text.trim(), email: _email.text.trim());
      if (mounted) setState(() => _sent = true);
    } on ApiException catch (e) {
      if (mounted) showSbNotice(context, e.message, aboveButton: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_sent) {
      // 가입 여부와 상관없이 같은 화면 (서버 문구를 제목 아래와 버튼 위로 나눔)
      // 뒤로 가면 적던 화면으로 돌아가서 이름과 이메일을 고칠 수 있음
      return SbDonePage(
        bar: '아이디 찾기',
        icon: const SbMailIcon(),
        title: '메일을 보냈어요',
        subtitle: '입력하신 이메일로 아이디를 보냈어요.',
        help: '메일이 오지 않으면 이름과 이메일을 다시 확인해 주세요.',
        button: '로그인하기',
        onPressed: () => Navigator.of(context).pop(),
        onBack: () => setState(() => _sent = false),
      );
    }
    return SbFormPage(
      bar: '아이디 찾기',
      title: '가입 정보 입력',
      subtitle: '가입할 때 쓴 이름과 이메일을 입력해주세요.',
      button: '아이디 전송하기',
      onPressed: _send,
      loading: _loading,
      children: [
        SbTextField(
          label: '이름',
          hint: '이름을 입력해주세요',
          controller: _name,
          onChanged: (_) => setState(() {}),
          errorText: _nameError,
        ),
        _gap,
        SbTextField(
          label: '이메일',
          hint: '이메일을 입력해주세요',
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _send(),
          errorText: _emailError(_email, _tried),
        ),
      ],
    );
  }
}

/// 비밀번호 찾기 (사용자 앱)
/// 1단계: 아이디와 이메일 ⇒ 인증번호 메일 / 2단계: 인증번호 6자리와 새 비밀번호 두 번
class SbFindPasswordScreen extends StatefulWidget {
  const SbFindPasswordScreen({super.key, required this.authApi});

  final AuthApi authApi;

  /// 서버 규칙과 같은 값 (serving/account_recovery.py)
  static const codeTime = Duration(minutes: 10);
  static const resendTime = Duration(minutes: 1);

  @override
  State<SbFindPasswordScreen> createState() => _SbFindPasswordScreenState();
}

class _SbFindPasswordScreenState extends State<SbFindPasswordScreen> {
  final _id = TextEditingController();
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _password2 = TextEditingController();
  bool _tried = false; // 지금 단계의 버튼을 눌렀는지
  bool _loading = false;
  String? _resetToken; // 인증번호를 보냈으면 있음
  bool _locked = false; // 여러 번 틀려서 다시 요청해야 함
  String? _serverError; // 인증번호를 확인한 결과
  Timer? _clock;
  int _passed = 0; // 인증번호를 보내고 지난 시간(초)

  int get _left => SbFindPasswordScreen.codeTime.inSeconds - _passed;
  int get _resendLeft => SbFindPasswordScreen.resendTime.inSeconds - _passed;

  @override
  void dispose() {
    _clock?.cancel();
    for (final c in [_id, _email, _code, _password, _password2]) {
      c.dispose();
    }
    super.dispose();
  }

  void _refresh(String _) => setState(() {});

  String? get _idError => _tried && _id.text.trim().isEmpty ? '아이디를 입력해주세요' : null;

  void _request() {
    setState(() => _tried = true);
    if (_idError == null && _emailError(_email, _tried) == null) _sendCode();
  }

  /// 인증번호 요청 (처음 보낼 때와 재전송이 같음)
  Future<void> _sendCode() async {
    FocusScope.of(context).unfocus();
    setState(() => _loading = true);
    try {
      final start = await widget.authApi.requestPasswordReset(loginId: _id.text.trim(), email: _email.text.trim());
      if (!mounted) return;
      _clock?.cancel();
      _code.clear();
      setState(() {
        _resetToken = start.resetToken;
        _tried = false;
        _locked = false;
        _serverError = null;
        _passed = 0;
      });
      _clock = Timer.periodic(const Duration(seconds: 1), (clock) {
        setState(() => _passed++);
        if (_left <= 0) clock.cancel();
      });
      showSbNotice(context, start.message, aboveButton: true);
    } on ApiException catch (e) {
      if (mounted) showSbNotice(context, e.message, aboveButton: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String? get _codeError {
    if (_left <= 0) return '인증번호 유효 시간이 지났어요.\n다시 요청해 주세요.';
    if (_serverError != null) return _serverError;
    return _tried && _code.text.length < 6 ? '인증번호 6자리를 입력해주세요' : null;
  }

  String? get _passwordError {
    if (!_tried) return null;
    if (_password.text.isEmpty) return '새 비밀번호를 입력해주세요';
    return SbPasswordRules.allMet(_password.text) ? null : ''; // 테두리만 빨갛게, 모자란 조건은 아래 조건 줄이 알려 줌
  }

  String? get _password2Error {
    if (!_tried) return null;
    if (_password2.text.isEmpty) return '새 비밀번호를 다시 입력해주세요';
    return _password2.text == _password.text ? null : '비밀번호가 일치하지 않아요';
  }

  Future<void> _change() async {
    setState(() {
      _tried = true;
      if (!_locked) _serverError = null; // 누를 때마다 새로 확인
    });
    if (_codeError != null || _passwordError != null || _password2Error != null) return;
    FocusScope.of(context).unfocus();
    setState(() => _loading = true);
    try {
      await widget.authApi.confirmPasswordReset(
        resetToken: _resetToken!,
        code: _code.text,
        newPassword: _password.text,
        newPasswordConfirm: _password2.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop('비밀번호를 변경했어요. 새 비밀번호로 로그인해주세요.');
    } on ApiException catch (e) {
      if (!mounted) return;
      // 서버 문구 그대로: 인증번호가 맞지 않아요. 4번 더 입력할 수 있어요. / 여러 번 틀렸어요 (429)
      setState(() {
        _locked = e.statusCode == 429;
        _serverError = _twoLines(e.message);
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => _resetToken == null ? _buildRequest() : _buildChange();

  Widget _buildRequest() {
    return SbFormPage(
      key: const ValueKey('request'),
      bar: '비밀번호 찾기',
      title: '가입 정보 입력',
      subtitle: '가입할 때 쓴 아이디와 이메일을 입력해주세요.',
      button: '인증번호 전송하기',
      onPressed: _request,
      loading: _loading,
      children: [
        SbTextField(label: '아이디', hint: '아이디를 입력해주세요', controller: _id, onChanged: _refresh, errorText: _idError),
        _gap,
        SbTextField(
          label: '이메일',
          hint: '이메일을 입력해주세요',
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          onChanged: _refresh,
          onSubmitted: (_) => _request(),
          errorText: _emailError(_email, _tried),
        ),
      ],
    );
  }

  Widget _buildChange() {
    return SbFormPage(
      key: const ValueKey('change'),
      bar: '비밀번호 찾기',
      title: '새 비밀번호 입력',
      subtitle: '입력하신 이메일로 인증번호를 보냈어요.',
      button: '비밀번호 변경하기',
      onPressed: _left > 0 && !_locked ? _change : null,
      loading: _loading,
      children: [
        SbTextField(
          label: '인증번호',
          hint: '6자리 숫자',
          controller: _code,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
          autofillHints: const [AutofillHints.oneTimeCode],
          // 숫자를 고치면 "맞지 않아요"를 지움. 여러 번 틀렸으면 다시 요청할 때까지 둠.
          onChanged: (_) => setState(() {
            if (!_locked) _serverError = null;
          }),
          errorText: _codeError,
          suffix: Text(_time, style: SbText.bodySmall.copyWith(color: _left > 60 ? SbColors.accent : SbColors.danger)),
          below: _ResendButton(left: _resendLeft, onPressed: _loading ? null : _sendCode),
        ),
        SbTextField(
          label: '새 비밀번호',
          hint: '새 비밀번호를 입력해주세요',
          controller: _password,
          obscure: true,
          onChanged: _refresh,
          errorText: _passwordError,
          autofillHints: const [AutofillHints.newPassword],
        ),
        const SizedBox(height: SbSpace.s),
        SbPasswordRules(password: _password.text),
        _gap,
        SbTextField(
          label: '새 비밀번호 확인',
          hint: '새 비밀번호를 다시 입력해주세요',
          controller: _password2,
          obscure: true,
          textInputAction: TextInputAction.done,
          onChanged: _refresh,
          errorText: _password2Error,
        ),
      ],
    );
  }

  /// 남은 시간 (9:05처럼)
  String get _time {
    final left = _left < 0 ? 0 : _left;
    return '${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}';
  }
}

/// 인증번호 재전송: 기다리는 동안 회색 "54초 후 재전송", 0초가 되면 초록 "인증번호 재전송"
class _ResendButton extends StatelessWidget {
  const _ResendButton({required this.left, required this.onPressed});

  final int left;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final waiting = left > 0;
    return TextButton(
      onPressed: waiting ? null : onPressed,
      style: TextButton.styleFrom(
        minimumSize: const Size(sbMinTouch, sbMinTouch),
        padding: const EdgeInsets.only(left: SbSpace.m, top: 7),
        alignment: Alignment.topRight,
      ),
      child: Text(
        waiting ? '$left초 후 재전송' : '인증번호 재전송',
        style: SbText.label.copyWith(color: waiting ? SbColors.muted : SbColors.accent),
      ),
    );
  }
}
