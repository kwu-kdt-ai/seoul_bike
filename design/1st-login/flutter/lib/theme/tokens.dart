import 'package:material_ui/material_ui.dart';

/// 디자인 재료표. 색이나 크기를 바꾸고 싶으면 이 파일만 고치면
/// 모든 화면이 한꺼번에 바뀐다.

/// 색. 0xFF 뒤의 여섯 글자가 색 번호다. (#00965E -> 0xFF00965E)
class AppColors {
  static const accent = Color(0xFF00965E); // 대표 초록
  static const accentBg = Color(0xFFECFDF5); // 연한 초록 바탕
  static const ink = Color(0xFF131A29); // 기본 글자. 앱과 웹이 같다
  static const muted = Color(0xFF767676); // 보조 글자
  static const line = Color(0xFFE5E7EB); // 테두리
  static const bg = Color(0xFFFCFCFC); // 화면 바탕
  static const card = Color(0xFFFFFFFF); // 카드 바탕
  static const busy = Color(0xFFEF4545); // 오류, 위험
  static const soft = Color(0xFFEEF0F2); // 연한 회색 바탕
  static const box = Color(0xFFF6F7F9); // 동의 줄 바탕 (진짜 따릉이 앱에서 잰 값)
}

/// 간격. 4의 배수만 쓴다.
class Space {
  static const double s4 = 4;
  static const double s8 = 8;
  static const double s12 = 12;
  static const double s16 = 16;
  static const double s20 = 20;
  static const double s24 = 24;
  static const double touch = 48; // 손가락으로 누르는 것의 최소 높이
}

/// 모서리 둥글기.
class Radii {
  static const double sm = 10; // 입력 칸
  static const double md = 14; // 버튼, 카드
  static const double sheet = 22; // 아래에서 올라오는 시트
}

/// 글자.
class AppText {
  static const _f = 'Pretendard';

  static const title = TextStyle(
    fontFamily: _f,
    fontSize: 22,
    letterSpacing: 0,
    height: 30 / 22,
    fontWeight: FontWeight.w700,
    color: AppColors.ink,
  );
  static const section = TextStyle(
    fontFamily: _f,
    fontSize: 18,
    letterSpacing: 0,
    height: 26 / 18,
    fontWeight: FontWeight.w700,
    color: AppColors.ink,
  );
  static const bodyStrong = TextStyle(
    fontFamily: _f,
    fontSize: 15,
    letterSpacing: 0,
    height: 22 / 15,
    fontWeight: FontWeight.w600,
    color: AppColors.ink,
  );
  static const body = TextStyle(
    fontFamily: _f,
    fontSize: 15,
    letterSpacing: 0,
    height: 22 / 15,
    fontWeight: FontWeight.w400,
    color: AppColors.ink,
  );
  static const bodySmall = TextStyle(
    fontFamily: _f,
    fontSize: 14,
    letterSpacing: 0,
    height: 20 / 14,
    fontWeight: FontWeight.w400,
    color: AppColors.ink,
  );
  static const label = TextStyle(
    fontFamily: _f,
    fontSize: 13,
    letterSpacing: 0,
    height: 18 / 13,
    fontWeight: FontWeight.w600,
    color: AppColors.ink,
  );
  static const tiny = TextStyle(
    fontFamily: _f,
    fontSize: 11,
    letterSpacing: 0,
    height: 14 / 11,
    fontWeight: FontWeight.w400,
    color: AppColors.muted,
  );
  static const caption = TextStyle(
    fontFamily: _f,
    fontSize: 12,
    letterSpacing: 0,
    height: 16 / 12,
    fontWeight: FontWeight.w400,
    color: AppColors.muted,
  );
}

/// 지금 웹과 같은 Bootstrap Icons.
class AppIcons {
  static const _f = 'BootstrapIcons';
  static const login = IconData(0xf1be, fontFamily: _f);
  static const signup = IconData(0xf4dd, fontFamily: _f);
  static const error = IconData(0xf333, fontFamily: _f);
  static const back = IconData(0xf284, fontFamily: _f);
  static const eye = IconData(0xf341, fontFamily: _f);
  static const eyeSlash = IconData(0xf340, fontFamily: _f);
  static const check = IconData(0xf26e, fontFamily: _f);
}
