import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// 글자를 적는 네모 칸 (PC 웹과 같은 모양). 적는 중이면 초록 테두리,
/// errorText를 넣으면 빨간 테두리와 아래 설명이 나온다. 빈 글자('')를 넣으면 테두리만 빨개진다.
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.label,
    required this.hint,
    required this.controller,
    this.errorText,
    this.isPassword = false,
    this.keyboardType,
    this.onChanged,
    this.textInputAction = TextInputAction.next,
    this.onSubmitted,
    this.showLabel = true,
    this.suffix,
    this.below,
    this.inputFormatters,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final String? errorText;
  final bool isPassword;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onSubmitted;

  /// 칸 위의 이름표. 로그인처럼 칸 안의 안내로 충분한 곳은 false.
  final bool showLabel;

  /// 칸 오른쪽에 보여줄 것 (예: 인증번호의 남은 시간).
  final Widget? suffix;

  /// 칸 아래 오른쪽 끝에 늘 있는 버튼 (예: 인증번호 재전송). 오류 문구는 그 왼쪽에 나와서
  /// 오류가 생겨도 버튼의 자리가 움직이지 않는다.
  final Widget? below;
  final List<TextInputFormatter>? inputFormatters;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  bool _hidden = true;

  InputBorder _border(Color color, [double width = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(Radii.sm),
    borderSide: BorderSide(color: color, width: width),
    gapPadding: 0, // 글자가 정확히 16에서 시작하게
  );

  @override
  Widget build(BuildContext context) {
    final hasError = widget.errorText != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.showLabel) ...[
          ExcludeSemantics(child: Text(widget.label, style: AppText.bodyStrong)),
          const SizedBox(height: Space.s8),
        ],
        Semantics(
          label: widget.label,
          child: TextField(
            controller: widget.controller,
            obscureText: widget.isPassword && _hidden,
            keyboardType: widget.keyboardType,
            textInputAction: widget.textInputAction,
            inputFormatters: widget.inputFormatters,
            onChanged: widget.onChanged,
            onSubmitted: widget.onSubmitted,
            style: AppText.body,
            cursorColor: AppColors.accent,
            decoration: InputDecoration(
              filled: true,
              fillColor: AppColors.card,
              hoverColor: AppColors.card,
              hintText: widget.hint,
              hintStyle: AppText.body.copyWith(color: AppColors.muted),
              isDense: true,
              constraints: const BoxConstraints(minHeight: Space.touch),
              contentPadding: const EdgeInsets.symmetric(horizontal: Space.s16, vertical: 13),
              enabledBorder: _border(hasError ? AppColors.busy : AppColors.line, hasError ? 2 : 1),
              focusedBorder: _border(hasError ? AppColors.busy : AppColors.accent, 2),
              suffixIconConstraints: const BoxConstraints(minWidth: Space.touch, minHeight: Space.touch),
              // 가려져 있으면 빗금 친 눈, 누르면 비밀번호가 보이면서 그냥 눈이 된다.
              suffixIcon: widget.isPassword
                  ? IconButton(
                      tooltip: _hidden ? '비밀번호 보기' : '비밀번호 숨기기',
                      constraints: const BoxConstraints(minWidth: Space.touch, minHeight: Space.touch),
                      // 눈 그림의 오른쪽 여백도 글자의 왼쪽 여백과 같은 16
                      padding: const EdgeInsets.fromLTRB(Space.s12, 14, Space.s16, 14),
                      onPressed: () => setState(() => _hidden = !_hidden),
                      icon: Icon(_hidden ? AppIcons.eyeSlash : AppIcons.eye, size: 20, color: AppColors.muted),
                    )
                  : widget.suffix == null
                  ? null
                  : Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Space.s16),
                      child: Center(widthFactor: 1, heightFactor: 1, child: widget.suffix),
                    ),
            ),
          ),
        ),
        if (widget.below != null)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Padding(
                  // 칸에서 8, 다음 칸까지 24. 한 줄이면 버튼 높이 48과 같고, 두 줄이면 다음 칸만 내려간다.
                  padding: const EdgeInsets.only(top: Space.s8, bottom: Space.s24),
                  child: hasError ? ErrorLine(widget.errorText!) : const SizedBox.shrink(),
                ),
              ),
              widget.below!,
            ],
          )
        else if (hasError && widget.errorText!.isNotEmpty) ...[
          const SizedBox(height: Space.s8),
          ErrorLine(widget.errorText!),
        ],
      ],
    );
  }
}

/// 오류 문구 한 줄: 느낌표와 빨간 글자. 칸과 동의 줄이 같이 쓴다.
class ErrorLine extends StatelessWidget {
  const ErrorLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 2),
        child: Icon(AppIcons.error, size: 12, color: AppColors.busy),
      ),
      const SizedBox(width: Space.s4),
      Expanded(
        child: Text(text, style: AppText.caption.copyWith(color: AppColors.busy)),
      ),
    ],
  );
}
