import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import '../widgets/app_text_field.dart';
import '../widgets/buttons.dart';
import '../widgets/notice.dart';
import '../widgets/password_rules.dart';
import '../widgets/photo_scaffold.dart';
import '../widgets/text_page.dart';
import 'account_recovery_screen.dart';

/// 로그인과 회원가입 화면. 기사 앱은 회원가입 없이 사번으로 로그인한다.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.isDriver});

  final bool isDriver;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _signup = false; // 회원가입을 보는 중인지
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _show({required bool signup}) {
    FocusScope.of(context).unfocus();
    setState(() => _signup = signup);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// 오류 문구만큼 길어지면 흰 시트를 사진 위로 올려서, 찾기 줄과 앱 버전까지 다 보이게 한다.
  void _raiseSheet() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || !_scroll.hasClients) return;
    final end = _scroll.position.maxScrollExtent;
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(end);
    } else {
      _scroll.animateTo(end, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
    }
  });

  @override
  Widget build(BuildContext context) => _signup ? _buildSignup() : _buildLogin();

  /// 로그인. 위는 자전거 사진과 로고, 아래는 흰 시트.
  Widget _buildLogin() => PhotoSheetScaffold(
    controller: _scroll,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _LoginForm(isDriver: widget.isDriver, onSignup: () => _show(signup: true), onError: _raiseSheet),
        SizedBox(height: widget.isDriver ? Space.s24 : Space.s4),
        const Text('현재 앱 버전 : 1.0.0', textAlign: TextAlign.center, style: AppText.caption),
      ],
    ),
  );

  /// 회원가입. 진짜 따릉이 앱처럼 왼쪽 위 작은 로고, 큰 제목, 아래 고정 버튼으로 둔다.
  Widget _buildSignup() => _SignupForm(
    scroll: _scroll,
    onBack: () => _show(signup: false),
    onDone: () {
      _show(signup: false);
      showNotice(context, '회원가입이 완료되었어요. 로그인해주세요.');
    },
  );
}

class _LoginForm extends StatefulWidget {
  const _LoginForm({required this.isDriver, required this.onSignup, required this.onError});

  final VoidCallback onSignup;
  final VoidCallback onError;

  final bool isDriver;

  @override
  State<_LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<_LoginForm> {
  final _id = TextEditingController();
  final _pw = TextEditingController();
  String? _idError;
  String? _pwError;

  String get _idName => widget.isDriver ? '사번' : '아이디';

  @override
  void dispose() {
    _id.dispose();
    _pw.dispose();
    super.dispose();
  }

  void _login() {
    setState(() {
      _idError = _id.text.trim().isEmpty ? '$_idName${widget.isDriver ? '을' : '를'} 입력해주세요' : null;
      _pwError = _pw.text.isEmpty ? '비밀번호를 입력해주세요' : null;
    });
    if (_idError == null && _pwError == null) {
      _next();
    } else {
      widget.onError();
    }
  }

  // 아직 서버와 연결하지 않아서 안내만 보여준다.
  void _next() => showNotice(context, '다음 화면은 아직 만드는 중이에요.');

  /// 찾기 화면을 열고, 끝나고 돌아오면 결과를 알려준다.
  Future<void> _find(Widget page) async {
    final done = await Navigator.of(context).push(MaterialPageRoute<String>(builder: (_) => page));
    if (done != null && mounted) showNotice(context, done);
  }

  // 사용자 앱: 카카오, 구글 > 아이디 로그인 > 찾기와 회원가입
  // 기사 앱: 사번 로그인 > 카카오, 구글 > 안내
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: widget.isDriver
        ? [
            ..._idLogin,
            const _OrLine(),
            ..._social,
            const SizedBox(height: Space.s12),
            Text(
              '설정에서 계정을 연결한 기사님만 쓸 수 있어요',
              textAlign: TextAlign.center,
              style: AppText.label.copyWith(color: AppColors.muted, fontWeight: FontWeight.w400),
            ),
          ]
        : [
            ..._social,
            const _OrLine(),
            ..._idLogin,
            const SizedBox(height: Space.s4), // 버튼에서 조금 떨어지게 (지혜 12/31)
            _LoginLinks(
              onFindId: () => _find(const FindIdScreen()),
              onFindPassword: () => _find(const FindPasswordScreen()),
              onSignup: widget.onSignup,
            ),
          ],
  );

  List<Widget> get _social => [
    KakaoLoginButton(onPressed: _next),
    const SizedBox(height: Space.s12),
    GoogleLoginButton(onPressed: _next),
  ];

  /// 칸 다음의 간격. 오류 문구가 나오면 입력하는 화면들과 같은 24로 벌려서,
  /// 문구가 아래 칸이 아니라 바로 위 칸(8)의 것으로 보이게 한다.
  double _after(String? error) => error == null ? Space.s12 : Space.s24;

  List<Widget> get _idLogin => [
    AppTextField(
      label: _idName,
      hint: '$_idName${widget.isDriver ? '을' : '를'} 입력해주세요',
      controller: _id,
      errorText: _idError,
      showLabel: false,
    ),
    SizedBox(height: _after(_idError)),
    AppTextField(
      label: '비밀번호',
      hint: '비밀번호를 입력해주세요',
      controller: _pw,
      isPassword: true,
      errorText: _pwError,
      showLabel: false,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _login(),
    ),
    SizedBox(height: _after(_pwError)),
    PrimaryButton(text: '로그인', onPressed: _login),
  ];
}

/// "또는" 구분선.
class _OrLine extends StatelessWidget {
  const _OrLine();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.s16),
    child: Row(
      children: [
        const Expanded(child: Divider(color: AppColors.line, height: 1, thickness: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.s12),
          child: Text('또는', style: AppText.caption),
        ),
        const Expanded(child: Divider(color: AppColors.line, height: 1, thickness: 1)),
      ],
    ),
  );
}

/// 로그인 아래 한 줄: 아이디 찾기 | 비밀번호 찾기 | 회원가입.
/// 눈에 보이는 글자 끝과 세로선 사이가 네 곳 모두 12다.
class _LoginLinks extends StatelessWidget {
  const _LoginLinks({required this.onFindId, required this.onFindPassword, required this.onSignup});

  final VoidCallback onFindId;
  final VoidCallback onFindPassword;
  final VoidCallback onSignup;

  @override
  Widget build(BuildContext context) => FittedBox(
    // 글자를 크게 키운 폰에서는 줄이 넘치지 않게 통째로 줄인다.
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

  static const double _gap = Space.s12;

  static const _line = SizedBox(
    width: 1,
    height: Space.s12,
    child: ColoredBox(color: AppColors.line),
  );

  /// [left], [right]는 첫 글자 왼쪽과 끝 글자 오른쪽에 원래 있는 빈틈. 그만큼 빼야 보이는 간격이 같다.
  Widget _link(String text, VoidCallback onPressed, double left, double right) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      minimumSize: const Size(Space.touch, Space.touch),
      padding: EdgeInsets.only(left: _gap - left, right: _gap - right),
      foregroundColor: AppColors.ink,
    ),
    child: Text(text, style: AppText.bodySmall),
  );
}

class _SignupForm extends StatefulWidget {
  const _SignupForm({required this.onDone, required this.onBack, required this.scroll});

  final ScrollController scroll;
  final VoidCallback onBack;
  final VoidCallback onDone;

  @override
  State<_SignupForm> createState() => _SignupFormState();
}

class _SignupFormState extends State<_SignupForm> {
  final _name = TextEditingController();
  final _id = TextEditingController();
  final _email = TextEditingController();
  final _pw = TextEditingController();
  final _pw2 = TextEditingController();
  bool _agree = false;
  bool _tried = false; // 가입 버튼을 한 번이라도 눌렀는지

  @override
  void dispose() {
    for (final c in [_name, _id, _email, _pw, _pw2]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _empty(TextEditingController c, String message) => _tried && c.text.trim().isEmpty ? message : null;

  // 진짜 앱에서는 서버가 알려준다. 미리보기에서는 seoul을 이미 있는 아이디로 친다.
  String? get _idError =>
      _empty(_id, '아이디를 입력해주세요') ?? (_tried && _id.text.trim() == 'seoul' ? '이미 사용 중인 아이디입니다.' : null);

  String? get _emailError =>
      _empty(_email, '이메일을 입력해주세요') ?? (_tried && !isEmail(_email.text) ? '이메일 형식이 맞지 않아요' : null);

  String? get _pwError {
    if (!_tried) return null;
    if (_pw.text.isEmpty) return '비밀번호를 입력해주세요';
    return PasswordRules.allMet(_pw.text) ? null : ''; // 빨간 테두리만. 모자란 조건은 바로 아래 조건 줄이 알려준다
  }

  String? get _pw2Error {
    if (!_tried) return null;
    if (_pw2.text.isEmpty) return '비밀번호를 다시 입력해주세요';
    return _pw2.text == _pw.text ? null : '비밀번호가 일치하지 않아요';
  }

  void _signup() {
    setState(() => _tried = true);
    final ok = _name.text.trim().isNotEmpty && _idError == null && _emailError == null;
    if (ok && _pwError == null && _pw2Error == null && _agree) widget.onDone();
  }

  void _refresh(String _) => setState(() {});

  @override
  Widget build(BuildContext context) => TextPage(
    scroll: widget.scroll,
    onBack: widget.onBack,
    bar: '회원가입',
    title: '회원정보 입력',
    subtitle: '가입에 필요한 정보를 입력해주세요.',
    button: '회원가입',
    onPressed: _signup,
    children: [
      AppTextField(
        label: '이름',
        hint: '이름을 입력해주세요',
        controller: _name,
        onChanged: _refresh,
        errorText: _empty(_name, '이름을 입력해주세요'),
      ),
      const SizedBox(height: Space.s24),
      AppTextField(label: '아이디', hint: '아이디를 입력해주세요', controller: _id, onChanged: _refresh, errorText: _idError),
      const SizedBox(height: Space.s24),
      AppTextField(
        label: '이메일',
        hint: '이메일을 입력해주세요',
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        onChanged: _refresh,
        errorText: _emailError,
      ),
      const SizedBox(height: Space.s24),
      AppTextField(
        label: '비밀번호',
        hint: '비밀번호를 입력해주세요',
        controller: _pw,
        isPassword: true,
        onChanged: _refresh,
        errorText: _pwError,
      ),
      const SizedBox(height: Space.s8),
      PasswordRules(password: _pw.text),
      const SizedBox(height: Space.s24),
      AppTextField(
        label: '비밀번호 확인',
        hint: '비밀번호를 다시 입력해주세요',
        controller: _pw2,
        isPassword: true,
        onChanged: _refresh,
        errorText: _pw2Error,
        textInputAction: TextInputAction.done,
      ),
      const SizedBox(height: Space.s24),
      _AgreeRow(value: _agree, showError: _tried && !_agree, onChanged: (v) => setState(() => _agree = v)),
    ],
  );
}

class _AgreeRow extends StatelessWidget {
  const _AgreeRow({required this.value, required this.showError, required this.onChanged});

  final bool value;
  final bool showError;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      // 진짜 앱의 "전체동의"처럼 네모 안에 체크와 문구를 둔다. 회색 F6F7F9도 진짜 앱에서 잰 값이다.
      Semantics(
        checked: value,
        child: Material(
          color: value ? AppColors.accentBg : AppColors.box,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.sm),
            side: showError ? const BorderSide(color: AppColors.busy, width: 2) : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onChanged(!value),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: Space.touch),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.s16, vertical: Space.s12),
                child: Row(
                  children: [
                    Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: value ? AppColors.accent : null,
                        border: Border.all(color: value ? AppColors.accent : AppColors.muted),
                      ),
                      child: Icon(AppIcons.check, size: 14, color: value ? AppColors.card : AppColors.muted),
                    ),
                    const SizedBox(width: Space.s8),
                    Expanded(
                      child: Text(
                        '개인정보 수집 및 이용에 동의합니다. (필수)',
                        style: AppText.bodySmall.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      if (showError) ...[const SizedBox(height: Space.s8), const ErrorLine('동의해야 가입할 수 있어요')],
    ],
  );
}
