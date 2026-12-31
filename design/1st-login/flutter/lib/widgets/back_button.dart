import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// 화면 맨 위 줄: 왼쪽 뒤로 가기, 가운데 제목. 진짜 따릉이 앱처럼 높이 60이다.
class PageBar extends StatelessWidget {
  const PageBar({super.key, required this.title, required this.onBack});

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 60,
    child: Stack(
      children: [
        Center(child: Text(title, style: AppText.section)),
        Align(
          alignment: Alignment.centerLeft,
          child: AppBackButton(onPressed: onBack),
        ),
      ],
    ),
  );
}

/// 왼쪽 위 뒤로 가기. 어느 화면에서나 같은 자리, 같은 크기로 쓴다.
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: Space.s4), // 화살표가 제목 왼쪽 끝(24)과 한 줄에 오게
    child: IconButton(
      tooltip: '뒤로',
      constraints: const BoxConstraints(minWidth: Space.touch, minHeight: Space.touch),
      onPressed: onPressed,
      icon: const Icon(AppIcons.back, size: 20, color: AppColors.ink),
    ),
  );
}
