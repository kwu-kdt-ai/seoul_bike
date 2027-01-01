import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// 사진 화면(시작, 로그인)의 치수
abstract final class SbPhotoLayout {
  /// 로그인에서 사진이 차지하는 높이 (화면의 약 43%)
  static const double photoRatio = 0.425;
  static const double splashLogo = 80;
  static const double loginLogo = 56;

  /// 시계 줄 바로 아래 하늘 자리 (그림 위쪽 빈 곳 4만큼 올림)
  static double loginLogoTop(BuildContext context) => MediaQuery.viewPaddingOf(context).top - 4;

  /// 사진이 화면 높이에 맞춰 커져서, 비율로 두면 어느 폰에서나 로고가 하늘 위에 옴
  static double splashLogoTop(BuildContext context) => MediaQuery.sizeOf(context).height * 0.2167;
}

/// 시작 화면과 로그인 화면의 자전거 사진 (어둡게 덮지 않은 맑은 사진)
class SbPhoto extends StatelessWidget {
  const SbPhoto.login({super.key}) : asset = SbImages.loginPhoto, alignment = const Alignment(-0.9, 1);
  const SbPhoto.splash({super.key}) : asset = SbImages.splashPhoto, alignment = Alignment.bottomCenter;

  final String asset;

  /// 화면 크기가 달라도 자전거가 잘리지 않게 맞추는 기준
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // 사진을 읽는 동안 번쩍이지 않게 하늘과 비슷한 색을 먼저 깖
        const ColoredBox(color: SbColors.sky),
        Image.asset(
          asset,
          package: SbImages.package,
          fit: BoxFit.cover,
          alignment: alignment,
          excludeFromSemantics: true,
        ),
      ],
    );
  }
}

/// 사진 위의 팀 로고 (색은 팀 로고 파일 그대로)
class SbBrandLogo extends StatelessWidget {
  const SbBrandLogo({super.key, required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Center(
      heightFactor: 1,
      child: Image.asset(SbImages.logo, package: SbImages.package, height: height, semanticLabel: '서울 바이크'),
    );
  }
}

/// 로그인 화면의 틀: 위는 사진과 로고, 아래는 흰 시트
/// 사진은 상태 표시줄 뒤까지 채우고, 내용이 길거나 키보드가 올라오면 시트가 사진 위로 밀려 올라감
class SbPhotoSheetScaffold extends StatelessWidget {
  const SbPhotoSheetScaffold({super.key, required this.child, this.controller});

  final Widget child;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    // 키보드가 올라와도 사진 크기가 흔들리지 않게 화면 전체 크기로 계산
    final height = MediaQuery.sizeOf(context).height;
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    final photo = (height * SbPhotoLayout.photoRatio / 4).round() * 4.0; // 4의 배수
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: SbColors.card,
        body: Stack(
          children: [
            Positioned(top: 0, left: 0, right: 0, height: photo + SbRadius.sheet, child: const SbPhoto.login()),
            Positioned(
              top: SbPhotoLayout.loginLogoTop(context),
              left: 0,
              right: 0,
              child: const SbBrandLogo(height: SbPhotoLayout.loginLogo),
            ),
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  controller: controller,
                  padding: EdgeInsets.only(top: photo),
                  child: Container(
                    width: double.infinity,
                    constraints: BoxConstraints(minHeight: math.max(0, box.maxHeight - photo)),
                    padding: EdgeInsets.fromLTRB(
                      SbSpace.screen,
                      SbSpace.xxl,
                      SbSpace.screen,
                      math.max(0, bottom - SbSpace.s),
                    ),
                    decoration: const BoxDecoration(
                      color: SbColors.card,
                      borderRadius: BorderRadius.vertical(top: Radius.circular(SbRadius.sheet)),
                    ),
                    child: child,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
