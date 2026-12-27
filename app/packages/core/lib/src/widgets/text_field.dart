import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// 입력 칸: 기본, 입력 중(녹색 테두리), 오류(빨간 테두리와 아래 문구) / 모양은 테마의 inputDecorationTheme
class SbTextField extends StatelessWidget {
  const SbTextField({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.errorText,
    this.obscure = false,
    this.keyboardType,
    this.textInputAction,
    this.onSubmitted,
    this.autofillHints,
  });

  final String label;
  final TextEditingController? controller;
  final String? hint;
  final String? errorText;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final Iterable<String>? autofillHints;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: SbText.caption.copyWith(color: SbColors.ink, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: SbSpace.s),
        TextField(
          controller: controller,
          obscureText: obscure,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          onSubmitted: onSubmitted,
          autofillHints: autofillHints,
          style: SbText.body,
          decoration: InputDecoration(hintText: hint, errorText: errorText),
        ),
      ],
    );
  }
}
