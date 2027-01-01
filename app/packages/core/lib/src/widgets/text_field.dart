import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// 입력 칸 (높이 48, 둥글기 10, PC 웹과 같은 네모 칸)
/// - 기본: 회색 테두리 / 입력 중: 초록 테두리 / 오류: 빨간 테두리와 아래 오류 문구
/// - errorText에 빈 글자('')를 넣으면 문구 없이 테두리만 빨갛게 (비밀번호 조건 줄이 대신 알려 줄 때)
class SbTextField extends StatefulWidget {
  const SbTextField({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.errorText,
    this.obscure = false,
    this.keyboardType,
    this.textInputAction = TextInputAction.next,
    this.onChanged,
    this.onSubmitted,
    this.autofillHints,
    this.inputFormatters,
    this.showLabel = true,
    this.suffix,
    this.below,
  });

  final String label;
  final TextEditingController? controller;
  final String? hint;
  final String? errorText;

  /// 비밀번호 칸: 글자를 가리고 오른쪽에 눈 버튼
  final bool obscure;
  final TextInputType? keyboardType;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;

  /// 칸 위 이름표. 로그인처럼 칸 안 안내로 충분한 곳은 false (화면 읽기에는 그대로 label을 읽어 줌)
  final bool showLabel;

  /// 칸 안 오른쪽 (예: 인증번호 남은 시간)
  final Widget? suffix;

  /// 칸 아래 오른쪽 끝에 늘 있는 버튼 (예: 인증번호 재전송). 오류 문구는 그 왼쪽에 나와서 버튼 자리가 움직이지 않음.
  final Widget? below;

  @override
  State<SbTextField> createState() => _SbTextFieldState();
}

class _SbTextFieldState extends State<SbTextField> {
  bool _hidden = true;

  InputBorder _border(Color color, [double width = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(SbRadius.small),
    borderSide: BorderSide(color: color, width: width),
    gapPadding: 0,
  );

  Widget? get _suffixIcon {
    if (widget.obscure) {
      return IconButton(
        tooltip: _hidden ? '비밀번호 보기' : '비밀번호 숨기기',
        constraints: const BoxConstraints(minWidth: sbMinTouch, minHeight: sbMinTouch),
        // 눈 그림 오른쪽 여백도 글자 왼쪽 여백과 같은 16
        padding: const EdgeInsets.fromLTRB(SbSpace.m, 14, SbSpace.l, 14),
        onPressed: () => setState(() => _hidden = !_hidden),
        icon: Icon(_hidden ? SbIcons.eyeSlash : SbIcons.eye, size: 20, color: SbColors.muted),
      );
    }
    if (widget.suffix == null) return null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: SbSpace.l),
      child: Center(widthFactor: 1, heightFactor: 1, child: widget.suffix),
    );
  }

  @override
  Widget build(BuildContext context) {
    final error = widget.errorText;
    final hasError = error != null;
    final message = error != null && error.isNotEmpty ? error : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.showLabel) ...[
          ExcludeSemantics(child: Text(widget.label, style: SbText.bodyStrong)),
          const SizedBox(height: SbSpace.s),
        ],
        Semantics(
          label: widget.label,
          child: TextField(
            controller: widget.controller,
            obscureText: widget.obscure && _hidden,
            keyboardType: widget.keyboardType,
            textInputAction: widget.textInputAction,
            inputFormatters: widget.inputFormatters,
            onChanged: widget.onChanged,
            onSubmitted: widget.onSubmitted,
            autofillHints: widget.autofillHints,
            style: SbText.body,
            cursorColor: SbColors.accent,
            decoration: InputDecoration(
              filled: true,
              fillColor: SbColors.card,
              hoverColor: SbColors.card,
              hintText: widget.hint,
              hintStyle: SbText.body.copyWith(color: SbColors.muted),
              isDense: true,
              constraints: const BoxConstraints(minHeight: sbMinTouch),
              contentPadding: const EdgeInsets.symmetric(horizontal: SbSpace.l, vertical: 13),
              enabledBorder: _border(hasError ? SbColors.danger : SbColors.line, hasError ? 2 : 1),
              focusedBorder: _border(hasError ? SbColors.danger : SbColors.accent, 2),
              suffixIconConstraints: const BoxConstraints(minWidth: sbMinTouch, minHeight: sbMinTouch),
              suffixIcon: _suffixIcon,
            ),
          ),
        ),
        if (widget.below != null)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Padding(
                  // 칸에서 8, 다음 칸까지 24. 한 줄이면 버튼 높이 48과 같고, 두 줄이면 다음 칸만 내려감
                  padding: const EdgeInsets.only(top: SbSpace.s, bottom: SbSpace.xxl),
                  child: message != null ? SbErrorLine(message) : const SizedBox.shrink(),
                ),
              ),
              widget.below!,
            ],
          )
        else if (message != null) ...[
          const SizedBox(height: SbSpace.s),
          SbErrorLine(message),
        ],
      ],
    );
  }
}

/// 오류 문구 한 줄: 느낌표와 빨간 글자 (입력 칸, 동의 줄이 함께 씀)
class SbErrorLine extends StatelessWidget {
  const SbErrorLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 2),
          child: Icon(SbIcons.error, size: 12, color: SbColors.danger),
        ),
        const SizedBox(width: SbSpace.xs),
        Expanded(
          child: Text(text, style: SbText.captionSmall.copyWith(color: SbColors.danger)),
        ),
      ],
    );
  }
}

/// 비밀번호 조건 (서버 규칙과 같음: 8~16자, 영문, 숫자, 특수문자)
/// 회색 체크가 조건을 맞추면 초록 체크로 바뀜. 체크와 글자 사이 4, 조건 사이 16.
class SbPasswordRules extends StatelessWidget {
  const SbPasswordRules({super.key, required this.password});

  final String password;

  static Map<String, bool> check(String v) => {
    '8~16자': v.length >= 8 && v.length <= 16,
    '영문 포함': RegExp('[A-Za-z]').hasMatch(v),
    '숫자 포함': RegExp('[0-9]').hasMatch(v),
    '특수문자 포함': RegExp('[^A-Za-z0-9]').hasMatch(v),
  };

  static bool allMet(String v) => check(v).values.every((ok) => ok);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2), // 오류 문구 줄과 같은 높이(16)
      child: Wrap(
        spacing: SbSpace.l,
        runSpacing: SbSpace.xs,
        children: [for (final r in check(password).entries) _item(r.key, r.value)],
      ),
    );
  }

  Widget _item(String text, bool ok) {
    final color = ok ? SbColors.accent : SbColors.muted;
    return Semantics(
      label: '$text ${ok ? '충족' : '아직'}',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 체크 그림은 양옆이 비어 있어서, 보이는 폭(7.2)만 자리를 차지하게 함
          SizedBox(
            width: 7.2,
            height: 14,
            child: OverflowBox(minWidth: 14, maxWidth: 14, child: Icon(SbIcons.check, size: 14, color: color)),
          ),
          const SizedBox(width: SbSpace.xs),
          Text(
            text,
            style: SbText.label.copyWith(
              color: color,
              height: 14 / 13,
              fontWeight: ok ? FontWeight.w600 : FontWeight.w400,
              // 얇은 숫자가 굵은 숫자보다 폭이 1 좁아서, 초록이 되어도 자리가 움직이지 않게 벌림
              letterSpacing: !ok && text.startsWith('8') ? 0.21 : 0,
            ),
          ),
        ],
      ),
    );
  }
}

/// 이메일처럼 생겼는지 확인 (서버도 한 번 더 확인)
bool sbIsEmail(String text) => RegExp(r'^[^@ ]+@[^@ ]+[.][^@ ]+$').hasMatch(text.trim());

/// 화면 아래에 잠깐 뜨는 안내. 아래 고정 버튼이 있는 화면은 aboveButton을 true로 해서 버튼을 가리지 않게.
void showSbNotice(BuildContext context, String text, {bool aboveButton = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text, style: SbText.bodySmall.copyWith(color: SbColors.card)),
        backgroundColor: SbColors.ink,
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.fromLTRB(SbSpace.screen, 0, SbSpace.screen, aboveButton ? 88 : SbSpace.l),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SbRadius.medium)),
      ),
    );
}
