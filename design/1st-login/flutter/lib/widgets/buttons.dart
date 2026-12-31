import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// 주 버튼 (초록). 화면에서 제일 중요한 행동 하나에만 쓴다.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.text, required this.onPressed, this.icon});

  final String text;
  final IconData? icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => _BaseButton(
    onPressed: onPressed,
    background: AppColors.accent,
    radius: Radii.md,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 18, color: onPressed == null ? AppColors.muted : AppColors.card),
          const SizedBox(width: Space.s8),
        ],
        Text(text, style: AppText.bodyStrong.copyWith(color: onPressed == null ? AppColors.muted : AppColors.card)),
      ],
    ),
  );
}

/// 보조 버튼 (흰 바탕, 회색 테두리).
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({super.key, required this.text, required this.onPressed});

  final String text;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => _BaseButton(
    onPressed: onPressed,
    background: AppColors.card,
    border: AppColors.line,
    radius: Radii.md,
    child: Text(text, style: AppText.bodyStrong.copyWith(color: onPressed == null ? AppColors.muted : null)),
  );
}

/// 카카오 공식 버튼. 색, 말풍선, 문구는 카카오 규칙이라 바꾸면 안 된다.
/// 둥글기는 모든 버튼과 같은 14 (카카오 규칙은 12).
class KakaoLoginButton extends StatelessWidget {
  const KakaoLoginButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => _BaseButton(
    onPressed: onPressed,
    background: const Color(0xFFFEE500),
    radius: Radii.md,
    child: const _LogoLabel(image: 'assets/images/kakao.png', text: '카카오 로그인', color: Color(0xD9000000), gap: 10.75),
  );
}

/// 구글 공식 버튼. 색, G 로고, 문구는 구글 규칙이라 바꾸면 안 된다.
/// 카카오 버튼과 맞추려고 공식 세 가지 중 테두리 없는 회색(Neutral)을 썼다.
/// 글꼴은 가이드대로 Pretendard를 썼다 (구글이 권하는 글꼴은 Roboto).
class GoogleLoginButton extends StatelessWidget {
  const GoogleLoginButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => _BaseButton(
    onPressed: onPressed,
    background: const Color(0xFFF2F2F2),
    radius: Radii.md,
    child: const _LogoLabel(
      image: 'assets/images/google.png',
      text: 'Google 계정으로 로그인',
      color: Color(0xFF1F1F1F),
      gap: 11,
    ),
  );
}

class _LogoLabel extends StatelessWidget {
  const _LogoLabel({required this.image, required this.text, required this.color, required this.gap});

  final String image;
  final String text;
  final Color color;

  /// 심볼 그림과 첫 글자 옆에 있는 빈틈이 서로 달라서, 눈에 보이는 간격이 둘 다 12가 되게 따로 준다.
  final double gap;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Image.asset(image, width: 18, height: 18, excludeFromSemantics: true),
      SizedBox(width: gap),
      Flexible(
        child: Text(text, style: AppText.bodyStrong.copyWith(color: color)),
      ),
    ],
  );
}

/// 모든 버튼의 공통 모양. 높이는 48이고 누르면 살짝 작아진다.
/// onPressed가 없으면 회색 바탕의 못 누르는 버튼이 된다.
class _BaseButton extends StatefulWidget {
  const _BaseButton({
    required this.onPressed,
    required this.background,
    required this.radius,
    required this.child,
    this.border,
  });

  final VoidCallback? onPressed;
  final Color background;
  final Color? border;
  final double radius;
  final Widget child;

  @override
  State<_BaseButton> createState() => _BaseButtonState();
}

class _BaseButtonState extends State<_BaseButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final off = widget.onPressed == null;
    return Semantics(
      button: true,
      enabled: !off,
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1,
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 120),
        child: Material(
          color: off ? AppColors.line : widget.background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(widget.radius),
            side: widget.border == null || off ? BorderSide.none : BorderSide(color: widget.border!),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onPressed,
            onHighlightChanged: (v) => setState(() => _pressed = v),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: Space.touch, minWidth: double.infinity),
              child: Center(heightFactor: 1, child: widget.child),
            ),
          ),
        ),
      ),
    );
  }
}
