import 'package:material_ui/material_ui.dart';

/// 배경 사진이 같은 화면끼리는 옆으로 밀지 않고 부드럽게 바뀐다.
Route<void> fadeRoute(BuildContext context, Widget page) {
  final time = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 280);
  return PageRouteBuilder<void>(
    transitionDuration: time,
    reverseTransitionDuration: time,
    pageBuilder: (_, _, _) => page,
    transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
  );
}
