import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import '../widgets/photo.dart';

/// 시작할 때 할 일 하나 (끝날 때마다 진행 막대가 그만큼 참)
typedef SbStartupTask = Future<void> Function(BuildContext context);

/// 시작 화면: 맑은 사진, 로고, 문구, 실제로 불러온 만큼 차는 진행 막대
/// 할 일이 모두 끝나고 막대가 다 차면 onDone
class SbSplashScreen extends StatefulWidget {
  const SbSplashScreen({super.key, required this.tasks, required this.onDone});

  final List<SbStartupTask> tasks;
  final VoidCallback onDone;

  /// 사진과 로고를 미리 읽어 두는 일 (로그인 화면이 열리자마자 사진이 보임)
  static List<SbStartupTask> get imageTasks => [
    for (final image in SbImages.all)
      (context) => precacheImage(AssetImage(image, package: SbImages.package), context),
  ];

  @override
  State<SbSplashScreen> createState() => _SbSplashScreenState();
}

class _SbSplashScreenState extends State<SbSplashScreen> with SingleTickerProviderStateMixin {
  // 막대가 처음부터 끝까지 차는 가장 짧은 시간 (너무 빨리 지나가 번쩍이지 않게)
  late final AnimationController _progress = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
    animationBehavior: AnimationBehavior.preserve,
  );

  // 할 일 하나를 기다리는 가장 긴 시간 (인터넷이 느려도 멈춰 있지 않게)
  static const _maxWait = Duration(seconds: 5);

  bool _started = false;
  bool _finished = false;
  int _done = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.tasks.isEmpty) {
      _advance(1);
      return;
    }
    for (final task in widget.tasks) {
      _run(task(context));
    }
  }

  Future<void> _run(Future<void> task) async {
    try {
      await task.timeout(_maxWait);
    } catch (_) {
      // 하나가 실패해도 앱은 열려야 하니 다음으로 넘어감
    }
    _done++;
    if (mounted) _advance(_done / widget.tasks.length);
  }

  Future<void> _advance(double target) async {
    try {
      await _progress.animateTo(target, duration: _progress.duration! * (target - _progress.value)).orCancel;
    } on TickerCanceled {
      return; // 그 사이 다음 일이 끝나서 막대가 더 멀리 가는 중
    }
    if (target == 1 && mounted && !_finished) {
      _finished = true;
      widget.onDone();
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            const SbPhoto.splash(),
            Column(
              children: [
                SizedBox(height: SbPhotoLayout.splashLogoTop(context)),
                const SbBrandLogo(height: SbPhotoLayout.splashLogo),
                const SizedBox(height: SbSpace.l),
                Text('시민과 함께하는 친환경 이동수단', style: SbText.bodyStrong),
                const Spacer(),
                _ProgressBar(progress: _progress),
                SizedBox(height: SbSpace.s + MediaQuery.viewPaddingOf(context).bottom),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 아래쪽 진행 막대와 "18%" 숫자
class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.progress});

  final Animation<double> progress;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: progress,
      builder: (context, _) => Semantics(
        label: '불러오는 중',
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: SbSpace.screen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${(progress.value * 100).round()}%',
                style: SbText.captionSmall.copyWith(color: SbColors.ink, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: SbSpace.s),
              Container(
                height: SbSpace.s,
                width: double.infinity,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(2)),
                child: ColoredBox(
                  color: SbColors.card,
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    // 처음에도 조금은 보이게 1%부터
                    widthFactor: progress.value.clamp(0.01, 1),
                    child: const ColoredBox(color: SbColors.accent),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
