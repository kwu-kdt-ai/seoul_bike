import 'package:material_ui/material_ui.dart';

/// 디자인 가이드 7장 색표 (지금 웹 색 그대로) / 여기에 없는 색은 쓰지 않기.
abstract final class SbColors {
  static const accent = Color(0xFF00965E);
  static const accentSoft = Color(0xFFECFDF5);
  static const ink = Color(0xFF131A29);
  static const muted = Color(0xFF767676);
  static const line = Color(0xFFE5E7EB);
  static const bg = Color(0xFFFCFCFC);
  static const card = Color(0xFFFFFFFF);

  // 재고 상태 (글자 및 점 / 바탕)
  static const stockOk = Color(0xFF00965E);
  static const stockOkBg = Color(0xFFECFDF5);
  static const stockMid = Color(0xFFFB933D);
  static const stockMidBg = Color(0xFFFFF7ED);
  static const stockBusy = Color(0xFFEF4545);
  static const stockBusyBg = Color(0xFFFEF2F2);
  static const stockFull = Color(0xFF1F2937);

  /// 가이드의 "연한 회색": 색표의 line 값을 바탕으로 사용
  static const stockFullBg = line;

  // 지시서 구분
  static const orderCollect = Color(0xFFEF4545);
  static const orderPlace = Color(0xFF00965E);
  static const orderBroken = Color(0xFFF59E0B);

  /// 위험 버튼 글자 (로그아웃, 탈퇴)
  static const danger = Color(0xFFEF4545);
}

/// 간격은 4의 배수만 사용.
abstract final class SbSpace {
  static const xs = 4.0;
  static const s = 8.0;
  static const m = 12.0;
  static const l = 16.0;
  static const xl = 20.0;
  static const xxl = 24.0;

  /// 화면 좌우 여백
  static const screen = 16.0;
}

abstract final class SbRadius {
  static const pill = 999.0;
  static const small = 10.0;
  static const medium = 14.0;
  static const large = 16.0;
  static const sheet = 22.0;
}

/// 글꼴 표의 단계만 사용 (Pretendard, 굵기 400 / 600 / 700).
abstract final class SbText {
  static const family = 'Pretendard';
  static const package = 'seoulbike_core';

  static const _base = TextStyle(fontFamily: family, package: package, color: SbColors.ink, height: 1.4);

  static final screenTitle = _base.copyWith(fontSize: 22, fontWeight: FontWeight.w700);
  static final sectionTitle = _base.copyWith(fontSize: 18, fontWeight: FontWeight.w700);
  static final body = _base.copyWith(fontSize: 15, fontWeight: FontWeight.w400);
  static final bodySmall = _base.copyWith(fontSize: 14, fontWeight: FontWeight.w400);
  static final bodyStrong = _base.copyWith(fontSize: 15, fontWeight: FontWeight.w600);
  static final caption = _base.copyWith(fontSize: 13, fontWeight: FontWeight.w400, color: SbColors.muted);
  static final captionSmall = _base.copyWith(fontSize: 12, fontWeight: FontWeight.w400, color: SbColors.muted);
  static final tiny = _base.copyWith(fontSize: 11, fontWeight: FontWeight.w600);
}

/// 누르는 요소의 최소 크기 (접근성 48 × 48)
const double sbMinTouch = 48;
