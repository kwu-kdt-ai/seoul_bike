import 'package:material_ui/material_ui.dart';

import 'photo_background.dart';

/// 사진 화면(시작, 로그인)의 치수.
class PhotoLayout {
  static const double photoRatio = 0.425; // 로그인에서 사진이 차지하는 높이 (화면의 약 43%)
  static const double splashLogo = 80; // 로고 그림 높이 (그림 위아래에 빈 곳이 조금 있다)
  static const double loginLogo = 56;

  /// 시계 줄 바로 아래 하늘 자리. 뒤의 산에 닿지 않는 크기로 둔다 (그림 위쪽 빈 곳 4만큼 올린다). 폰마다 시계 줄 높이가 달라서 그만큼 내린다.
  static double loginLogoTop(BuildContext context) => MediaQuery.viewPaddingOf(context).top - 4;

  /// 사진도 화면 높이에 맞춰 커지니까, 비율로 두면 어느 폰에서나 로고가 같은 색 하늘 위에 온다.
  static double splashLogoTop(BuildContext context) => MediaQuery.sizeOf(context).height * 0.2167;
}

/// 사진 위의 로고. 시작 화면에서 로그인으로 넘어갈 때 자리와 크기가 부드럽게 바뀐다.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, required this.height});

  final double height;

  @override
  Widget build(BuildContext context) => Center(
    heightFactor: 1,
    child: Hero(
      tag: 'brand-logo',
      child: Image.asset(PhotoBackground.logo, height: height, semanticLabel: '따릉이'),
    ),
  );
}
