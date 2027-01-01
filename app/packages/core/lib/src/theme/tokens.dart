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

  /// 회원가입 동의 줄 바탕 (1차 디자인, 실제 따릉이 앱에서 잰 값)
  static const box = Color(0xFFF6F7F9);

  /// 사진을 읽는 동안 먼저 까는 하늘색 (시작 화면, 로그인)
  static const sky = Color(0xFFC9E6F5);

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

  /// 화면 좌우 여백 (1차 디자인에서 16 ⇒ 24)
  static const screen = 24.0;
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

  static const _base = TextStyle(fontFamily: family, package: package, color: SbColors.ink, letterSpacing: 0);

  // 줄 높이는 1차 디자인의 공통 스타일 값 (글자 크기별로 고정)
  static final screenTitle = _base.copyWith(fontSize: 22, height: 30 / 22, fontWeight: FontWeight.w700);
  static final sectionTitle = _base.copyWith(fontSize: 18, height: 26 / 18, fontWeight: FontWeight.w700);
  static final body = _base.copyWith(fontSize: 15, height: 22 / 15, fontWeight: FontWeight.w400);
  static final bodySmall = _base.copyWith(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w400);
  static final bodyStrong = _base.copyWith(fontSize: 15, height: 22 / 15, fontWeight: FontWeight.w600);

  /// 칸 아래 안내, 비밀번호 조건 같은 작은 굵은 글자
  static final label = _base.copyWith(fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w600);
  static final caption = _base.copyWith(
    fontSize: 13,
    height: 18 / 13,
    fontWeight: FontWeight.w400,
    color: SbColors.muted,
  );
  static final captionSmall = _base.copyWith(
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w400,
    color: SbColors.muted,
  );
  static final tiny = _base.copyWith(fontSize: 11, height: 14 / 11, fontWeight: FontWeight.w600);
}

/// 지금 웹과 같은 Bootstrap Icons (fonts/BootstrapIcons.ttf)
abstract final class SbIcons {
  static const _family = 'BootstrapIcons';
  static const _package = SbText.package;

  static const back = IconData(0xf284, fontFamily: _family, fontPackage: _package);
  static const error = IconData(0xf333, fontFamily: _family, fontPackage: _package);
  static const eye = IconData(0xf341, fontFamily: _family, fontPackage: _package);
  static const eyeSlash = IconData(0xf340, fontFamily: _family, fontPackage: _package);
  static const check = IconData(0xf26e, fontFamily: _family, fontPackage: _package);
}

/// 공통 패키지에 들어 있는 그림 (Image.asset에 package도 같이 넘기기)
abstract final class SbImages {
  static const package = SbText.package;

  static const loginPhoto = 'assets/images/login-photo.jpg';
  static const splashPhoto = 'assets/images/splash-photo.jpg';
  static const logo = 'assets/images/logo-icon.png';
  static const kakao = 'assets/images/kakao.png';
  static const google = 'assets/images/google.png';

  static const all = [loginPhoto, splashPhoto, logo, kakao, google];
}

/// 누르는 요소의 최소 크기 (접근성 48 × 48)
const double sbMinTouch = 48;
