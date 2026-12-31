import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import '../widgets/app_text_field.dart';
import '../widgets/mail_icon.dart';
import '../widgets/notice.dart';
import '../widgets/password_rules.dart';
import '../widgets/text_page.dart';

const _gap = SizedBox(height: Space.s24);

/// 아이디 찾기. 이름과 이메일을 넣으면 가입한 아이디를 메일로 보낸다.
class FindIdScreen extends StatefulWidget {
  const FindIdScreen({super.key});

  @override
  State<FindIdScreen> createState() => _FindIdScreenState();
}

class _FindIdScreenState extends State<FindIdScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  bool _tried = false;
  bool _sent = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  String? get _nameError => _tried && _name.text.trim().isEmpty ? '이름을 입력해주세요' : null;

  void _send() {
    setState(() => _tried = true);
    if (_nameError != null || _emailError(_email, _tried) != null) return;
    FocusScope.of(context).unfocus();
    setState(() => _sent = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_sent) {
      // 뒤로 가면 적던 화면으로 돌아가서 이름과 이메일을 고칠 수 있다.
      return DonePage(
        bar: '아이디 찾기',
        icon: const MailIcon(),
        title: '메일을 보냈어요',
        // 가입한 사람인지 다른 사람이 알 수 없게, 계정이 없어도 같은 화면을 보여준다.
        subtitle: '입력하신 이메일로 아이디를 보냈어요.',
        help: '메일이 오지 않으면 이름과 이메일을 다시 확인해 주세요.',
        button: '로그인하기',
        onPressed: () => Navigator.of(context).pop(),
        onBack: () => setState(() => _sent = false),
      );
    }
    return TextPage(
      bar: '아이디 찾기',
      title: '가입 정보 입력',
      subtitle: '가입할 때 쓴 이름과 이메일을 입력해주세요.',
      button: '아이디 전송하기',
      onPressed: _send,
      children: [
        AppTextField(
          label: '이름',
          hint: '이름을 입력해주세요',
          controller: _name,
          onChanged: (_) => setState(() {}),
          errorText: _nameError,
        ),
        _gap,
        AppTextField(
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

/// 비밀번호 찾기. 아이디와 이메일을 넣으면 인증번호를 보내고, 인증번호로 새 비밀번호를 정한다.
class FindPasswordScreen extends StatefulWidget {
  const FindPasswordScreen({super.key});

  /// 서버 규칙과 같은 값.
  static const codeTime = Duration(minutes: 10); // 인증번호를 쓸 수 있는 시간
  static const resendTime = Duration(minutes: 1); // 다시 보낼 수 있을 때까지
  static const maxWrong = 5; // 틀릴 수 있는 횟수

  /// 미리보기에서만 쓰는 인증번호. 진짜 앱에서는 서버가 확인한다.
  static const previewCode = '123456';

  @override
  State<FindPasswordScreen> createState() => _FindPasswordScreenState();
}

class _FindPasswordScreenState extends State<FindPasswordScreen> {
  final _id = TextEditingController();
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _pw = TextEditingController();
  final _pw2 = TextEditingController();
  bool _tried = false; // 지금 단계의 버튼을 눌렀는지
  bool _sent = false; // 인증번호를 보냈는지
  int _wrong = 0; // 인증번호를 틀린 횟수
  String? _serverError; // 인증번호를 확인한 결과
  Timer? _clock;
  int _passed = 0; // 인증번호를 보내고 지난 시간(초)

  int get _left => FindPasswordScreen.codeTime.inSeconds - _passed;
  int get _resendLeft => FindPasswordScreen.resendTime.inSeconds - _passed;

  @override
  void dispose() {
    _clock?.cancel();
    for (final c in [_id, _email, _code, _pw, _pw2]) {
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

  void _sendCode() {
    FocusScope.of(context).unfocus();
    _clock?.cancel();
    _code.clear();
    setState(() {
      _sent = true;
      _tried = false;
      _wrong = 0;
      _serverError = null;
      _passed = 0;
    });
    _clock = Timer.periodic(const Duration(seconds: 1), (clock) {
      setState(() => _passed++);
      if (_left <= 0) clock.cancel();
    });
    showNotice(context, '미리보기라서 메일은 가지 않아요. 인증번호는 ${FindPasswordScreen.previewCode}이에요.', aboveButton: true);
  }

  String? get _codeError {
    if (_left <= 0) return '인증번호 유효 시간이 지났어요.\n다시 요청해 주세요.';
    if (_serverError != null) return _serverError;
    return _tried && _code.text.length < 6 ? '인증번호 6자리를 입력해주세요' : null;
  }

  String? get _pwError {
    if (!_tried) return null;
    if (_pw.text.isEmpty) return '새 비밀번호를 입력해주세요';
    return PasswordRules.allMet(_pw.text) ? null : ''; // 빨간 테두리만. 모자란 조건은 바로 아래 조건 줄이 알려준다
  }

  String? get _pw2Error {
    if (!_tried) return null;
    if (_pw2.text.isEmpty) return '새 비밀번호를 다시 입력해주세요';
    return _pw2.text == _pw.text ? null : '비밀번호가 일치하지 않아요';
  }

  void _change() {
    setState(() {
      _tried = true;
      _serverError = null; // 누를 때마다 새로 확인한다
    });
    if (_codeError != null || _pwError != null || _pw2Error != null) return;
    if (_code.text != FindPasswordScreen.previewCode) {
      setState(() {
        _wrong++;
        final left = FindPasswordScreen.maxWrong - _wrong;
        _serverError = left > 0 ? '인증번호가 맞지 않아요.\n$left번 더 입력할 수 있어요.' : '인증번호를 여러 번 틀렸어요.\n인증번호를 다시 요청해 주세요.';
      });
      return;
    }
    Navigator.of(context).pop('비밀번호를 변경했어요. 새 비밀번호로 로그인해주세요.');
  }

  @override
  Widget build(BuildContext context) => _sent ? _buildChange() : _buildRequest();

  Widget _buildRequest() => TextPage(
    key: const ValueKey('request'),
    bar: '비밀번호 찾기',
    title: '가입 정보 입력',
    subtitle: '가입할 때 쓴 아이디와 이메일을 입력해주세요.',
    button: '인증번호 전송하기',
    onPressed: _request,
    children: [
      AppTextField(label: '아이디', hint: '아이디를 입력해주세요', controller: _id, onChanged: _refresh, errorText: _idError),
      _gap,
      AppTextField(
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

  Widget _buildChange() => TextPage(
    key: const ValueKey('change'),
    bar: '비밀번호 찾기',
    title: '새 비밀번호 입력',
    subtitle: '입력하신 이메일로 인증번호를 보냈어요.',
    button: '비밀번호 변경하기',
    onPressed: _left > 0 && _wrong < FindPasswordScreen.maxWrong ? _change : null,
    children: [
      AppTextField(
        label: '인증번호',
        hint: '6자리 숫자',
        controller: _code,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
        // 숫자를 고치면 "맞지 않아요"를 지운다. 다섯 번 틀렸으면 다시 요청할 때까지 둔다.
        onChanged: (_) => setState(() {
          if (_wrong < FindPasswordScreen.maxWrong) _serverError = null;
        }),
        errorText: _codeError,
        suffix: Text(_time, style: AppText.bodySmall.copyWith(color: _left > 60 ? AppColors.accent : AppColors.busy)),
        below: _ResendButton(left: _resendLeft, onPressed: _sendCode),
      ),
      AppTextField(
        label: '새 비밀번호',
        hint: '새 비밀번호를 입력해주세요',
        controller: _pw,
        isPassword: true,
        onChanged: _refresh,
        errorText: _pwError,
      ),
      const SizedBox(height: Space.s8),
      PasswordRules(password: _pw.text),
      _gap,
      AppTextField(
        label: '새 비밀번호 확인',
        hint: '새 비밀번호를 다시 입력해주세요',
        controller: _pw2,
        isPassword: true,
        textInputAction: TextInputAction.done,
        onChanged: _refresh,
        errorText: _pw2Error,
      ),
    ],
  );

  /// 남은 시간. 9:05처럼 보여준다.
  String get _time => '${_left ~/ 60}:${(_left % 60).toString().padLeft(2, '0')}';
}

String? _emailError(TextEditingController email, bool tried) {
  if (!tried) return null;
  if (email.text.trim().isEmpty) return '이메일을 입력해주세요';
  return isEmail(email.text) ? null : '이메일 형식이 맞지 않아요';
}

/// 인증번호 재전송. 기다리는 동안은 회색 "54초 후 재전송", 0초가 되면 초록 "인증번호 재전송".
/// 칸 바로 아래부터 48이 모두 눌리고, 글자는 왼쪽 오류 문구의 첫 줄과 높이가 같다.
class _ResendButton extends StatelessWidget {
  const _ResendButton({required this.left, required this.onPressed});

  final int left;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: left > 0 ? null : onPressed,
    style: TextButton.styleFrom(
      minimumSize: const Size(Space.touch, Space.touch),
      padding: const EdgeInsets.only(left: Space.s12, top: 7),
      alignment: Alignment.topRight,
    ),
    child: Text(
      left > 0 ? '$left초 후 재전송' : '인증번호 재전송',
      style: AppText.label.copyWith(color: left > 0 ? AppColors.muted : AppColors.accent),
    ),
  );
}
