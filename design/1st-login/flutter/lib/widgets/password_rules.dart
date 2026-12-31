import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// 비밀번호 조건 표시. 회색 체크가 조건을 맞추면 초록 체크로 바뀐다.
/// 회원가입과 비밀번호 찾기에서 같이 쓴다. 규칙은 지금 웹, 서버와 같다.
/// 눈에 보이는 간격: 체크와 글자 사이 4, 조건과 조건 사이 16. 첫 체크는 입력 칸의 왼쪽 선에 맞춘다.
class PasswordRules extends StatelessWidget {
  const PasswordRules({super.key, required this.password});

  final String password;

  static Map<String, bool> check(String v) => {
    '8~16자': v.length >= 8 && v.length <= 16,
    '영문 포함': RegExp('[A-Za-z]').hasMatch(v),
    '숫자 포함': RegExp('[0-9]').hasMatch(v),
    '특수문자 포함': RegExp('[^A-Za-z0-9]').hasMatch(v),
  };

  static bool allMet(String v) => check(v).values.every((ok) => ok);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 2), // 오류 문구 줄과 같은 높이(16)로 맞춘다
    child: Wrap(
      spacing: Space.s16,
      runSpacing: Space.s4,
      children: [for (final r in check(password).entries) _item(r.key, r.value)],
    ),
  );

  Widget _item(String text, bool ok) {
    final color = ok ? AppColors.accent : AppColors.muted;
    return Semantics(
      label: '$text ${ok ? '충족' : '아직'}',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 체크 그림은 양옆이 비어 있어서, 보이는 폭(7.2)만 자리를 차지하게 한다.
          SizedBox(
            width: 7.2,
            height: 14,
            child: OverflowBox(minWidth: 14, maxWidth: 14, child: Icon(AppIcons.check, size: 14, color: color)),
          ),
          const SizedBox(width: Space.s4),
          Text(
            text,
            style: AppText.label.copyWith(
              color: color,
              height: 14 / 13, // 칸에서 글자까지의 거리가 오류 문구와 같게
              fontWeight: ok ? FontWeight.w600 : FontWeight.w400,
              // 얇은 숫자는 굵은 숫자보다 폭이 1 좁다. 그만큼 벌려서 초록이 되어도 자리가 움직이지 않는다.
              letterSpacing: !ok && text.startsWith('8') ? 0.21 : 0,
            ),
          ),
        ],
      ),
    );
  }
}
