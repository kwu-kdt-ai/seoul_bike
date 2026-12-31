import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import '../widgets/brand_header.dart';
import '../widgets/fade_route.dart';
import '../widgets/photo_background.dart';
import 'login_screen.dart';

/// 시작 화면. 진행 막대는 실제로 불러온 만큼 움직이고, 다 차면 로그인으로 간다.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.isDriver, this.tasks = defaultTasks});

  final bool isDriver;

  /// 시작할 때 할 일 목록. 하나가 끝날 때마다 막대가 그만큼 찬다.
  /// 진짜 앱에서는 "저장된 로그인 정보 확인" 같은 일을 여기에 더하면 된다.
  final List<Future<void> Function(BuildContext context)> tasks;

  static const List<Future<void> Function(BuildContext)> defaultTasks = [_photo, _splashPhoto, _logo, _kakao, _google];

  static Future<void> _photo(BuildContext c) => precacheImage(const AssetImage(PhotoBackground.photo), c);
  static Future<void> _splashPhoto(BuildContext c) => precacheImage(const AssetImage(PhotoBackground.splashPhoto), c);
  static Future<void> _logo(BuildContext c) => precacheImage(const AssetImage(PhotoBackground.logo), c);
  static Future<void> _kakao(BuildContext c) => precacheImage(const AssetImage('assets/images/kakao.png'), c);
  static Future<void> _google(BuildContext c) => precacheImage(const AssetImage('assets/images/google.png'), c);

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  // 막대가 처음부터 끝까지 차는 데 걸리는 가장 짧은 시간. 너무 빨리 지나가 번쩍이지 않게 한다.
  late final AnimationController _progress = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
    animationBehavior: AnimationBehavior.preserve,
  );

  // 한 가지 일을 기다리는 가장 긴 시간. 인터넷이 느려도 여기서 멈춰 있지 않는다.
  static const _maxWait = Duration(seconds: 5);

  bool _started = false;
  int _done = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    for (final task in widget.tasks) {
      _run(task(context));
    }
    if (widget.tasks.isEmpty) _advance(1);
  }

  Future<void> _run(Future<void> task) async {
    try {
      await task.timeout(_maxWait);
    } catch (_) {
      // 하나가 실패해도 앱은 열려야 하니까 다음으로 넘어간다.
    }
    _done++;
    if (mounted) _advance(_done / widget.tasks.length);
  }

  Future<void> _advance(double target) async {
    try {
      await _progress.animateTo(target, duration: _progress.duration! * (target - _progress.value)).orCancel;
    } on TickerCanceled {
      return; // 그 사이에 다음 일이 끝나서 막대가 더 멀리 가는 중
    }
    if (target == 1 && mounted) {
      Navigator.of(context).pushReplacement(fadeRoute(context, LoginScreen(isDriver: widget.isDriver)));
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.dark,
    child: Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          const PhotoBackground.splash(),
          Column(
            children: [
              SizedBox(height: PhotoLayout.splashLogoTop(context)),
              const BrandLogo(height: PhotoLayout.splashLogo),
              const SizedBox(height: Space.s16),
              const Text('시민과 함께하는 친환경 이동수단', style: AppText.bodyStrong),
              const Spacer(),
              _ProgressBar(progress: _progress),
              SizedBox(height: Space.s8 + MediaQuery.viewPaddingOf(context).bottom),
            ],
          ),
        ],
      ),
    ),
  );
}

/// 아래쪽 진행 막대와 "18%" 숫자.
class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.progress});

  final Animation<double> progress;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: progress,
    builder: (context, _) => Semantics(
      label: '불러오는 중',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.s24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '${(progress.value * 100).round()}%',
              style: AppText.caption.copyWith(color: AppColors.ink, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: Space.s8),
            Container(
              height: Space.s8,
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(2)),
              child: ColoredBox(
                color: AppColors.card,
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  // 처음에도 조금은 보이게 1%부터 시작한다.
                  widthFactor: progress.value.clamp(0.01, 1),
                  child: const ColoredBox(color: AppColors.accent),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
