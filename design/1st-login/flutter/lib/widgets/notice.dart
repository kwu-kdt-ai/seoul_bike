import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// 화면 아래에 잠깐 뜨는 안내. 아래에 고정 버튼이 있는 화면은 aboveButton을 true로 해서 버튼을 가리지 않게 한다.
void showNotice(BuildContext context, String text, {bool aboveButton = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text, style: AppText.bodySmall.copyWith(color: AppColors.card)),
        backgroundColor: AppColors.ink,
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.fromLTRB(Space.s24, 0, Space.s24, aboveButton ? 88 : Space.s16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.md)),
      ),
    );
}
