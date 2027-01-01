import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// 버튼은 세 종류로 고정 (디자인 가이드 7장 통일성 규칙 4번)
/// 모든 버튼: 높이 48, 둥글기 14, 글자 15 / 600, 누르면 살짝 작아짐 (1차 디자인)

/// 주 버튼: 녹색 바탕, 흰 글자. 화면에서 가장 중요한 행동 하나에만 사용.
class SbPrimaryButton extends StatelessWidget {
  const SbPrimaryButton({super.key, required this.label, this.onPressed, this.loading = false});

  final String label;
  final VoidCallback? onPressed;

  /// 서버 응답을 기다리는 동안 글자 대신 도는 표시, 누를 수 없음
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    return _SbButtonBase(
      onPressed: loading ? null : onPressed,
      background: SbColors.accent,
      child: loading
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: SbColors.muted),
            )
          : Text(label, style: SbText.bodyStrong.copyWith(color: enabled ? SbColors.card : SbColors.muted)),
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
    return _SbButtonBase(
      onPressed: onPressed,
      background: SbColors.card,
      border: SbColors.line,
      child: Text(label, style: SbText.bodyStrong.copyWith(color: onPressed == null ? SbColors.muted : null)),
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

/// 카카오 공식 버튼. 색, 말풍선, 문구는 카카오 규칙이라 바꾸지 않기 (둥글기만 다른 버튼과 같은 14).
class SbKakaoButton extends StatelessWidget {
  const SbKakaoButton({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  static const _background = Color(0xFFFEE500);
  static const _text = Color(0xD9000000);

  @override
  Widget build(BuildContext context) {
    return _SbButtonBase(
      onPressed: onPressed,
      background: _background,
      child: const _SymbolLabel(image: SbImages.kakao, text: '카카오 로그인', color: _text, gap: 10.75),
    );
  }
}

/// 구글 공식 버튼 중 테두리 없는 회색(Neutral). 색, G 로고, 문구는 구글 규칙이라 바꾸지 않기.
class SbGoogleButton extends StatelessWidget {
  const SbGoogleButton({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  static const _background = Color(0xFFF2F2F2);
  static const _text = Color(0xFF1F1F1F);

  @override
  Widget build(BuildContext context) {
    return _SbButtonBase(
      onPressed: onPressed,
      background: _background,
      child: const _SymbolLabel(image: SbImages.google, text: 'Google 계정으로 로그인', color: _text, gap: 11),
    );
  }
}

/// 심볼 그림과 문구. 그림과 첫 글자 옆의 빈틈이 서로 달라서, 보이는 간격이 둘 다 12가 되게 gap을 따로 줌.
class _SymbolLabel extends StatelessWidget {
  const _SymbolLabel({required this.image, required this.text, required this.color, required this.gap});

  final String image;
  final String text;
  final Color color;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(image, package: SbImages.package, width: 18, height: 18, excludeFromSemantics: true),
        SizedBox(width: gap),
        Flexible(
          child: Text(text, style: SbText.bodyStrong.copyWith(color: color)),
        ),
      ],
    );
  }
}

/// 모든 버튼의 공통 모양. onPressed가 없으면 회색 바탕의 누를 수 없는 버튼.
class _SbButtonBase extends StatefulWidget {
  const _SbButtonBase({
    required this.onPressed,
    required this.background,
    required this.child,
    this.border,
  });

  final VoidCallback? onPressed;
  final Color background;
  final Color? border;
  final Widget child;

  @override
  State<_SbButtonBase> createState() => _SbButtonBaseState();
}

class _SbButtonBaseState extends State<_SbButtonBase> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final off = widget.onPressed == null;
    final still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      enabled: !off,
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1,
        duration: still ? Duration.zero : const Duration(milliseconds: 120),
        child: Material(
          color: off ? SbColors.line : widget.background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SbRadius.medium),
            side: widget.border == null || off ? BorderSide.none : BorderSide(color: widget.border!),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onPressed,
            onHighlightChanged: (v) => setState(() => _pressed = v),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: sbMinTouch, minWidth: double.infinity),
              child: Center(heightFactor: 1, child: widget.child),
            ),
          ),
        ),
      ),
    );
  }
}
