import 'package:material_ui/material_ui.dart';

/// 시작 화면과 로그인 화면의 자전거 사진. 웹 로그인의 밝은 main-visual.png에서
/// 회색빛을 빼고, 로고 자리가 생기게 하늘을 위로 늘렸다.
class PhotoBackground extends StatelessWidget {
  const PhotoBackground.login({super.key}) : asset = photo, alignment = const Alignment(-0.9, 1);
  const PhotoBackground.splash({super.key}) : asset = splashPhoto, alignment = Alignment.bottomCenter;

  static const photo = 'assets/images/login-photo.jpg';
  static const splashPhoto = 'assets/images/splash-photo.jpg';
  static const logo = 'assets/images/logo-icon.png';

  /// 사진과 로고를 미리 읽어 둔다. 화면이 열리자마자 사진이 보인다.
  static Future<void> preload(BuildContext context) async {
    await Future.wait([
      for (final a in const [photo, splashPhoto, logo]) precacheImage(AssetImage(a), context),
    ]);
  }

  final String asset;

  /// 화면 크기가 달라도 자전거가 잘리지 않게 맞추는 기준.
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      // 사진을 읽는 동안 번쩍이지 않게, 하늘과 비슷한 색을 먼저 깐다.
      const ColoredBox(color: Color(0xFFC9E6F5)),
      Image.asset(asset, fit: BoxFit.cover, alignment: alignment, excludeFromSemantics: true),
    ],
  );
}
