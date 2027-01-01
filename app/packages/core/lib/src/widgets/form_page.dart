import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'buttons.dart';

/// 화면 맨 위 줄: 왼쪽 뒤로 가기, 가운데 제목 (높이 60, 실제 따릉이 앱과 같음)
class SbPageBar extends StatelessWidget {
  const SbPageBar({super.key, required this.title, required this.onBack});

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 60,
      child: Stack(
        children: [
          Center(child: Text(title, style: SbText.sectionTitle)),
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: SbSpace.xs), // 화살표가 제목 왼쪽 끝(24)과 한 줄에 오게
              child: IconButton(
                tooltip: '뒤로',
                constraints: const BoxConstraints(minWidth: sbMinTouch, minHeight: sbMinTouch),
                onPressed: onBack,
                icon: const Icon(SbIcons.back, size: 20, color: SbColors.ink),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 입력 화면의 머리: 작은 로고, 큰 제목, 설명 한 줄
class SbPageHeader extends StatelessWidget {
  const SbPageHeader({super.key, required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 그림 왼쪽의 빈 곳만큼 당겨서 로고와 제목의 왼쪽 끝을 맞춤
        Transform.translate(
          offset: const Offset(-1.75, 0),
          child: Image.asset(SbImages.logo, package: SbImages.package, height: 28, semanticLabel: '서울 바이크'),
        ),
        const SizedBox(height: SbSpace.xs),
        Text(title, style: SbText.screenTitle),
        if (subtitle != null) ...[const SizedBox(height: SbSpace.s), Text(subtitle!, style: SbText.body)],
        const SizedBox(height: SbSpace.xxl + SbSpace.xs),
      ],
    );
  }
}

/// 화면 아래에 고정된 주 버튼 (키보드가 올라오면 바로 위로 따라 올라감)
class SbBottomButton extends StatelessWidget {
  const SbBottomButton({super.key, required this.label, required this.onPressed, this.loading = false});

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(SbSpace.screen, SbSpace.m, SbSpace.screen, SbSpace.l),
      decoration: const BoxDecoration(
        color: SbColors.card,
        border: Border(top: BorderSide(color: SbColors.line)),
      ),
      child: SbPrimaryButton(label: label, onPressed: onPressed, loading: loading),
    );
  }
}

/// 입력하는 화면의 틀 (회원가입, 아이디 찾기, 비밀번호 찾기가 함께 씀)
/// 맨 위 줄, 머리, 내용, 아래 고정 버튼으로 된 흰 화면 / 좌우 24, 칸 묶음 사이 24, 칸 이름과 칸 사이 8
class SbFormPage extends StatelessWidget {
  const SbFormPage({
    super.key,
    required this.bar,
    required this.title,
    this.subtitle,
    this.scroll,
    this.onBack,
    required this.button,
    required this.onPressed,
    this.loading = false,
    required this.children,
  });

  /// 맨 위 가운데 제목
  final String bar;

  /// 로고 아래 큰 제목
  final String title;
  final String? subtitle;
  final ScrollController? scroll;

  /// 뒤로 갈 때 할 일. 없으면 앞 화면으로 돌아감.
  final VoidCallback? onBack;
  final String button;
  final VoidCallback? onPressed;
  final bool loading;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: onBack == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onBack?.call();
      },
      child: Scaffold(
        backgroundColor: SbColors.card,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SbPageBar(title: bar, onBack: onBack ?? () => Navigator.of(context).maybePop()),
              Expanded(
                child: SingleChildScrollView(
                  controller: scroll,
                  padding: const EdgeInsets.fromLTRB(SbSpace.screen, SbSpace.l, SbSpace.screen, SbSpace.xxl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SbPageHeader(title: title, subtitle: subtitle),
                      ...children,
                    ],
                  ),
                ),
              ),
              SbBottomButton(label: button, onPressed: onPressed, loading: loading),
            ],
          ),
        ),
      ),
    );
  }
}

/// 끝난 화면의 틀: 그림, 제목, 설명은 가운데, 도움말은 버튼 바로 위
class SbDonePage extends StatelessWidget {
  const SbDonePage({
    super.key,
    required this.bar,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.help,
    required this.button,
    required this.onPressed,
    required this.onBack,
  });

  final String bar;
  final Widget icon;
  final String title;
  final String subtitle;
  final String help;
  final String button;
  final VoidCallback onPressed;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onBack();
      },
      child: Scaffold(
        backgroundColor: SbColors.card,
        body: SafeArea(
          child: Column(
            children: [
              SbPageBar(title: bar, onBack: onBack),
              Expanded(
                // 글자를 크게 키운 폰에서도 넘치지 않고 밀어 볼 수 있음
                child: CustomScrollView(
                  slivers: [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(SbSpace.screen, SbSpace.l, SbSpace.screen, SbSpace.l),
                        child: Column(
                          children: [
                            const Spacer(flex: 4),
                            ExcludeSemantics(child: icon),
                            const SizedBox(height: SbSpace.xxl),
                            Text(title, textAlign: TextAlign.center, style: SbText.screenTitle),
                            const SizedBox(height: SbSpace.s),
                            Text(subtitle, textAlign: TextAlign.center, style: SbText.body),
                            const Spacer(flex: 5),
                            const SizedBox(height: SbSpace.xxl),
                            Text(
                              help,
                              textAlign: TextAlign.center,
                              style: SbText.label.copyWith(color: SbColors.muted, fontWeight: FontWeight.w400),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SbBottomButton(label: button, onPressed: onPressed),
            ],
          ),
        ),
      ),
    );
  }
}

/// "메일을 보냈어요" 화면의 편지 그림 (둥근 편지 오른쪽 아래에 초록 체크)
class SbMailIcon extends StatelessWidget {
  const SbMailIcon({super.key});

  @override
  Widget build(BuildContext context) => const CustomPaint(size: Size(84, 72), painter: _MailPainter());
}

class _MailPainter extends CustomPainter {
  const _MailPainter();

  @override
  void paint(Canvas canvas, Size size) {
    // 76 × 60 칸에 그린 값이라 자리에 맞게 키우고, 남는 높이는 위에 둠
    final scale = size.width / 76;
    canvas.translate(0, size.height - 60 * scale);
    canvas.scale(scale);

    Paint line(Color color, double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(5.5, 5.5, 60, 45), const Radius.circular(15)),
      line(SbColors.accent, 5),
    );
    final flap = Path()
      ..moveTo(20, 20.5)
      ..lineTo(32, 29)
      ..quadraticBezierTo(35.5, 31.5, 39, 29)
      ..lineTo(51, 20.5);
    canvas.drawPath(flap, line(SbColors.accent, 5));

    const center = Offset(60, 45);
    canvas.drawCircle(center, 17, Paint()..color = SbColors.card); // 둘레의 흰 테가 편지와 떼어 줌
    canvas.drawCircle(center, 13, Paint()..color = SbColors.accent);
    final check = Path()
      ..moveTo(54.5, 45.5)
      ..lineTo(58.5, 49.5)
      ..lineTo(65.5, 41.5);
    canvas.drawPath(check, line(SbColors.card, 3.5));
  }

  @override
  bool shouldRepaint(_MailPainter old) => false;
}
