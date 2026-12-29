import 'package:material_ui/material_ui.dart';
import 'package:seoulbike_core/seoulbike_core.dart';

/// 임시 홈 화면 (2주차 "지도와 이용 중" 이슈에서 대여소 지도로 교체)
class UserHomeScreen extends StatelessWidget {
  const UserHomeScreen({super.key, required this.user, required this.client, required this.onLogout});

  final SbUser user;
  final ApiClient client;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('서울 바이크'),
        actions: [SbDangerButton(label: '로그아웃', onPressed: onLogout)],
      ),
      body: ListView(
        padding: const EdgeInsets.all(SbSpace.screen),
        children: [
          Text('${user.name}님, 반가워요', style: SbText.screenTitle),
          const SizedBox(height: SbSpace.s),
          Text('대여소 지도는 다음 단계에서 이 화면에 들어와요.', style: SbText.caption),
          const SizedBox(height: SbSpace.l),
          // 카카오 지도 기기 시험 (#76), 실제 지도 화면이 생기면 지우기
          SbSecondaryButton(
            label: '지도 시험',
            onPressed: () =>
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SbMapTestScreen(client: client))),
          ),
          const SizedBox(height: SbSpace.xxl),
          Text('재고 상태', style: SbText.sectionTitle),
          const SizedBox(height: SbSpace.m),
          Wrap(
            spacing: SbSpace.s,
            runSpacing: SbSpace.s,
            children: [for (final s in StockStatus.values) StockBadge(s)],
          ),
        ],
      ),
    );
  }
}
