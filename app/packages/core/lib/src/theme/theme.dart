import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// 두 앱 공통 테마. 화면에서는 가능한 한 이 테마와 공통 컴포넌트만 사용.
ThemeData buildSbTheme() {
  const scheme = ColorScheme.light(
    primary: SbColors.accent,
    onPrimary: SbColors.card,
    secondary: SbColors.accent,
    onSecondary: SbColors.card,
    surface: SbColors.card,
    onSurface: SbColors.ink,
    error: SbColors.danger,
    onError: SbColors.card,
    outline: SbColors.line,
  );

  final inputBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(SbRadius.small),
    borderSide: const BorderSide(color: SbColors.line),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: SbColors.bg,
    // 지금 웹처럼 단순한 눌림 효과 (InkSparkle 셰이더는 쓰지 않음)
    splashFactory: InkRipple.splashFactory,
    fontFamily: SbText.family,
    package: SbText.package,
    textTheme: TextTheme(
      headlineSmall: SbText.screenTitle,
      titleLarge: SbText.sectionTitle,
      bodyLarge: SbText.body,
      bodyMedium: SbText.bodySmall,
      bodySmall: SbText.caption,
      labelSmall: SbText.tiny,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: SbColors.bg,
      foregroundColor: SbColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: SbText.sectionTitle,
    ),
    dividerTheme: const DividerThemeData(color: SbColors.line, thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: SbColors.card,
      contentPadding: const EdgeInsets.symmetric(horizontal: SbSpace.l, vertical: SbSpace.m),
      hintStyle: SbText.bodySmall.copyWith(color: SbColors.muted),
      labelStyle: SbText.bodySmall.copyWith(color: SbColors.muted),
      errorStyle: SbText.captionSmall.copyWith(color: SbColors.danger),
      border: inputBorder,
      enabledBorder: inputBorder,
      focusedBorder: inputBorder.copyWith(borderSide: const BorderSide(color: SbColors.accent, width: 1.5)),
      errorBorder: inputBorder.copyWith(borderSide: const BorderSide(color: SbColors.danger)),
      focusedErrorBorder: inputBorder.copyWith(borderSide: const BorderSide(color: SbColors.danger, width: 1.5)),
    ),
  );
}

/// 사진을 상태 표시줄과 아래 막대 뒤까지 채우기 (1차 디자인) / main에서 runApp 전에 부르기
void sbUseEdgeToEdge() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Color(0x00000000),
      systemNavigationBarColor: Color(0x00000000),
      systemNavigationBarContrastEnforced: false,
    ),
  );
}
