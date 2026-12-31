import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/preview_menu.dart';
import 'theme/tokens.dart';
import 'widgets/buttons.dart';

final _navigator = GlobalKey<NavigatorState>();

void main() => runApp(const TtareungiApp());

class TtareungiApp extends StatelessWidget {
  const TtareungiApp({super.key, this.home = const PreviewMenu(), this.framed = kIsWeb});

  final Widget home;

  /// true면 가짜 휴대폰 틀 안에 보여준다. 브라우저에서만 쓴다.
  final bool framed;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.dark,
    child: MaterialApp(
      title: '따릉이',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: 'Pretendard',
        visualDensity: VisualDensity.standard,
        scaffoldBackgroundColor: AppColors.bg,
        colorScheme: ColorScheme.fromSeed(seedColor: AppColors.accent, primary: AppColors.accent),
      ),
      navigatorKey: _navigator,
      builder: (context, child) => framed ? PhoneFrame(child: child!) : child!,
      home: home,
    ),
  );
}

/// 컴퓨터 브라우저로 볼 때만 화면을 휴대폰 크기(360 x 780)로 보여준다.
class PhoneFrame extends StatelessWidget {
  const PhoneFrame({super.key, required this.child});

  final Widget child;

  static void _restart() => _navigator.currentState?.pushAndRemoveUntil(
    MaterialPageRoute<void>(builder: (_) => const PreviewMenu()),
    (_) => false,
  );

  static const _notice = '디자인 미리보기예요. 입력한 내용은 어디에도 보내지 않아요.';

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // 브라우저가 막 열릴 때는 화면 크기가 잠깐 0이라서 기다린다.
    if (media.size.isEmpty) return child;
    final notice = Text(
      _notice,
      textAlign: TextAlign.center,
      style: AppText.caption.copyWith(color: AppColors.ink, decoration: TextDecoration.none),
    );
    if (media.size.width < 480) {
      return ColoredBox(
        color: AppColors.soft,
        child: Column(
          children: [
            Row(
              children: [
                const SizedBox(width: Space.s12),
                Expanded(child: notice),
                TextButton(
                  onPressed: _restart,
                  style: TextButton.styleFrom(minimumSize: const Size(Space.touch, Space.touch)),
                  child: Text('처음으로', style: AppText.label.copyWith(color: AppColors.accent)),
                ),
              ],
            ),
            // 미리보기 창은 진짜 휴대폰보다 짧아서 그대로 채우면 간격이 좁아진다.
            // 진짜 앱 캡처와 같은 비율(360 x 780)로 그린 다음 통째로 줄여서 보여준다.
            Expanded(
              child: Center(
                child: FittedBox(child: _Phone(child: child)),
              ),
            ),
          ],
        ),
      );
    }
    return ColoredBox(
      color: AppColors.soft,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(Space.s8),
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: Space.s16,
              children: [
                notice,
                SizedBox(
                  width: 140,
                  child: SecondaryButton(text: '처음으로', onPressed: _restart),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: Space.s16),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Container(
                  padding: const EdgeInsets.all(Space.s8),
                  decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(36)),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: _Phone(child: child),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 진짜 앱 캡처와 같은 크기의 가짜 휴대폰 화면. 위의 시계와 아래의 홈 막대까지 그린다.
class _Phone extends StatelessWidget {
  const _Phone({required this.child});

  final Widget child;

  static const _bars = EdgeInsets.only(top: 47.7, bottom: 32.6);

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 360,
    height: 780,
    child: Stack(
      children: [
        MediaQuery(
          data: MediaQuery.of(context).copyWith(size: const Size(360, 780), padding: _bars, viewPadding: _bars),
          child: ClipRect(child: child),
        ),
        Positioned(
          left: 32,
          right: 18,
          top: 17,
          height: 22,
          child: ExcludeSemantics(
            child: Row(
              children: [
                Text(
                  '9:41',
                  style: AppText.body.copyWith(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.none,
                  ),
                ),
                const Spacer(),
                const Icon(Icons.signal_cellular_alt, size: 18, color: AppColors.ink),
                const SizedBox(width: Space.s4),
                const Icon(Icons.wifi, size: 18, color: AppColors.ink),
                const SizedBox(width: Space.s4),
                const RotatedBox(quarterTurns: 1, child: Icon(Icons.battery_full, size: 20, color: AppColors.ink)),
              ],
            ),
          ),
        ),
        Positioned(
          left: 116,
          right: 116,
          bottom: 8,
          height: 5,
          child: DecoratedBox(
            decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(3)),
          ),
        ),
      ],
    ),
  );
}
