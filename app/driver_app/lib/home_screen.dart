import 'package:material_ui/material_ui.dart';
import 'package:seoulbike_core/seoulbike_core.dart';

/// 임시 홈 화면 (2주차 "지시서와 오늘 작업 요약" 이슈에서 지시서 목록으로 교체)
class DriverHomeScreen extends StatelessWidget {
  const DriverHomeScreen({
    super.key,
    required this.user,
    required this.client,
    required this.socialSignIn,
    required this.onLogout,
  });

  final SbUser user;
  final ApiClient client;
  final SbSocialSignIn socialSignIn;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('지시서 목록'),
        actions: [SbDangerButton(label: '로그아웃', onPressed: onLogout)],
      ),
      body: ListView(
        padding: const EdgeInsets.all(SbSpace.screen),
        children: [
          Text('${user.name} 기사님', style: SbText.screenTitle),
          if (user.districtName != null) ...[
            const SizedBox(height: SbSpace.xs),
            Text('담당 자치구: ${user.districtName}', style: SbText.caption),
          ],
          const SizedBox(height: SbSpace.s),
          Text('지시서 목록은 다음 단계에서 이 화면에 들어와요.', style: SbText.caption),
          const SizedBox(height: SbSpace.l),
          // 카카오 지도 기기 시험 (#76), 실제 지도 화면이 생기면 지우기
          SbSecondaryButton(
            label: '지도 시험',
            onPressed: () =>
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SbMapTestScreen(client: client))),
          ),
          const SizedBox(height: SbSpace.xxl),
          // 카카오, 구글 계정 연결 (#90), 설정 화면이 생기면 옮기기
          SbSocialLinkSection(authApi: AuthApi(client), socialSignIn: socialSignIn),
        ],
      ),
    );
  }
}
