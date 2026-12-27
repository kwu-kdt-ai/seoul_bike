import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// 버튼은 세 종류로 고정 (디자인 가이드 7장 통일성 규칙 4번)

/// 주 버튼: 녹색 바탕, 흰 글자
class SbPrimaryButton extends StatelessWidget {
  const SbPrimaryButton({super.key, required this.label, this.onPressed, this.loading = false});

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: FilledButton(
        onPressed: loading ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: SbColors.accent,
          foregroundColor: SbColors.card,
          disabledBackgroundColor: SbColors.line,
          disabledForegroundColor: SbColors.muted,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SbRadius.medium)),
          textStyle: SbText.bodyStrong,
        ),
        child: loading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: SbColors.muted),
              )
            : Text(label),
      ),
    );
  }
}

/// 보조 버튼: 흰 바탕, 회색 테두리
class SbSecondaryButton extends StatelessWidget {
  const SbSecondaryButton({super.key, required this.label, this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: SbColors.card,
          foregroundColor: SbColors.ink,
          side: const BorderSide(color: SbColors.line),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SbRadius.medium)),
          textStyle: SbText.bodyStrong,
        ),
        child: Text(label),
      ),
    );
  }
}

/// 위험 버튼: 빨간 글자 (로그아웃, 탈퇴)
class SbDangerButton extends StatelessWidget {
  const SbDangerButton({super.key, required this.label, this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: SbColors.danger,
        minimumSize: const Size(sbMinTouch, sbMinTouch),
        textStyle: SbText.bodyStrong,
      ),
      child: Text(label),
    );
  }
}
