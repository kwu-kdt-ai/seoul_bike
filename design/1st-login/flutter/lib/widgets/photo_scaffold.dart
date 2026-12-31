import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'brand_header.dart';
import 'photo_background.dart';

/// 로그인 화면의 틀. 위는 자전거 사진과 로고, 아래는 흰 시트다.
/// 내용이 길거나 키보드가 올라오면 시트가 사진 위로 밀려 올라간다.
class PhotoSheetScaffold extends StatelessWidget {
  const PhotoSheetScaffold({super.key, required this.child, this.controller});

  final Widget child;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    // 키보드가 올라와도 사진 크기가 흔들리지 않게 화면 전체 크기로 계산한다.
    final height = MediaQuery.sizeOf(context).height;
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    final photo = (height * PhotoLayout.photoRatio / 4).round() * 4.0; // 4의 배수로 맞춘다
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: AppColors.card,
        body: Stack(
          children: [
            Positioned(top: 0, left: 0, right: 0, height: photo + Radii.sheet, child: const PhotoBackground.login()),
            Positioned(
              top: PhotoLayout.loginLogoTop(context),
              left: 0,
              right: 0,
              child: const Center(child: BrandLogo(height: PhotoLayout.loginLogo)),
            ),
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  controller: controller,
                  padding: EdgeInsets.only(top: photo),
                  child: Container(
                    width: double.infinity,
                    constraints: BoxConstraints(minHeight: math.max(0, box.maxHeight - photo)),
                    padding: EdgeInsets.fromLTRB(Space.s24, Space.s24, Space.s24, math.max(0, bottom - Space.s8)),
                    decoration: const BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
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
