import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'back_button.dart';
import 'buttons.dart';

/// 이메일처럼 생겼는지 확인한다.
bool isEmail(String text) => RegExp(r'^[^@ ]+@[^@ ]+[.][^@ ]+$').hasMatch(text.trim());

/// 입력 화면의 머리: 작은 로고, 큰 제목, 설명 한 줄.
/// 크기와 간격은 진짜 따릉이 앱의 회원가입 화면에서 재서 맞췄다.
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      // 그림 왼쪽의 빈 곳만큼 당겨서 로고와 제목의 왼쪽 끝을 맞춘다.
      Transform.translate(
        offset: const Offset(-1.75, 0),
        child: Image.asset('assets/images/logo-icon.png', height: 28, semanticLabel: '따릉이'),
      ),
      const SizedBox(height: Space.s4),
      Text(title, style: AppText.title),
      if (subtitle != null) ...[const SizedBox(height: Space.s8), Text(subtitle!, style: AppText.body)],
      const SizedBox(height: Space.s24 + Space.s4),
    ],
  );
}

/// 화면 아래에 고정된 주 버튼.
class BottomButton extends StatelessWidget {
  const BottomButton({super.key, required this.text, required this.onPressed});

  final String text;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(Space.s24, Space.s12, Space.s24, Space.s16),
    decoration: const BoxDecoration(
      color: AppColors.card,
      border: Border(top: BorderSide(color: AppColors.line)),
    ),
    child: PrimaryButton(text: text, onPressed: onPressed),
  );
}

/// 입력하는 화면의 틀: 맨 위 줄, 머리, 내용, 아래 고정 버튼으로 된 완전 흰 화면.
/// 회원가입, 아이디 찾기, 비밀번호 찾기가 모두 이 틀 하나를 쓴다.
/// 여백은 좌우 24, 칸 묶음 사이는 24, 칸 이름과 칸 사이는 8이다.
class TextPage extends StatelessWidget {
  const TextPage({
    super.key,
    required this.bar,
    required this.title,
    this.subtitle,
    this.scroll,
    this.onBack,
    required this.button,
    required this.onPressed,
    required this.children,
  });

  /// 맨 위 가운데 제목.
  final String bar;

  /// 로고 아래 큰 제목.
  final String title;
  final String? subtitle;
  final ScrollController? scroll;

  /// 뒤로 갈 때 할 일. 없으면 앞 화면으로 돌아간다.
  final VoidCallback? onBack;
  final String button;
  final VoidCallback? onPressed;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: onBack == null,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) onBack?.call();
    },
    child: _page(context),
  );

  Widget _page(BuildContext context) => Scaffold(
    backgroundColor: AppColors.card,
    body: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageBar(title: bar, onBack: onBack ?? () => Navigator.of(context).maybePop()),
          Expanded(
            child: SingleChildScrollView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(Space.s24, Space.s16, Space.s24, Space.s24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeader(title: title, subtitle: subtitle),
                  ...children,
                ],
              ),
            ),
          ),
          BottomButton(text: button, onPressed: onPressed),
        ],
      ),
    ),
  );
}

/// 끝난 화면의 틀: 그림, 제목, 설명을 가운데에 두고 도움말은 버튼 바로 위에 둔다.
/// 맨 위 줄과 아래 버튼은 입력하는 화면과 같은 자리다.
class DonePage extends StatelessWidget {
  const DonePage({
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
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) onBack();
    },
    child: Scaffold(
      backgroundColor: AppColors.card,
      body: SafeArea(
        child: Column(
          children: [
            PageBar(title: bar, onBack: onBack),
            Expanded(
              // 글자를 크게 키운 폰에서는 넘치지 않고 밀어 볼 수 있다.
              child: CustomScrollView(
                slivers: [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(Space.s24, Space.s16, Space.s24, Space.s16),
                      child: Column(
                        children: [
                          const Spacer(flex: 4),
                          ExcludeSemantics(child: icon),
                          const SizedBox(height: Space.s24),
                          Text(title, textAlign: TextAlign.center, style: AppText.title),
                          const SizedBox(height: Space.s8),
                          Text(subtitle, textAlign: TextAlign.center, style: AppText.body),
                          const Spacer(flex: 5),
                          const SizedBox(height: Space.s24),
                          Text(
                            help,
                            textAlign: TextAlign.center,
                            style: AppText.label.copyWith(color: AppColors.muted, fontWeight: FontWeight.w400),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            BottomButton(text: button, onPressed: onPressed),
          ],
        ),
      ),
    ),
  );
}
