import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import '../widgets/buttons.dart';
import '../widgets/photo_background.dart';
import 'splash_screen.dart';

/// 디자인을 볼 때만 쓰는 첫 화면. 진짜 앱에는 들어가지 않는다.
class PreviewMenu extends StatefulWidget {
  const PreviewMenu({super.key});

  @override
  State<PreviewMenu> createState() => _PreviewMenuState();
}

class _PreviewMenuState extends State<PreviewMenu> {
  Future<void>? _photo;
  bool _opening = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _photo ??= PhotoBackground.preload(context);
  }

  /// 사진이 준비되면 시작 화면을 연다. 인터넷이 느려도 3초 넘게 기다리지 않는다.
  Future<void> _open(BuildContext context, bool isDriver) async {
    if (_opening) return;
    _opening = true;
    await _photo?.timeout(const Duration(seconds: 3), onTimeout: () {});
    _opening = false;
    if (!context.mounted) return;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SplashScreen(isDriver: isDriver)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(Space.s16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('어떤 앱을 볼까요?', style: AppText.title),
            const SizedBox(height: Space.s4),
            Text('디자인 확인용 화면이에요. 진짜 로그인은 되지 않아요.', style: AppText.bodySmall.copyWith(color: AppColors.muted)),
            const SizedBox(height: Space.s24),
            PrimaryButton(text: '사용자 앱 보기', onPressed: () => _open(context, false)),
            const SizedBox(height: Space.s8),
            SecondaryButton(text: '기사 앱 보기', onPressed: () => _open(context, true)),
          ],
        ),
      ),
    ),
  );
}
