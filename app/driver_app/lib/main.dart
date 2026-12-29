import 'package:material_ui/material_ui.dart';
import 'package:seoulbike_core/seoulbike_core.dart';

import 'home_screen.dart';

void main() {
  runApp(SeoulBikeDriverApp(tokens: SecureTokenStore()));
}

/// 서울 바이크 기사 앱 (com.kwukdt.seoulbike.driver)
class SeoulBikeDriverApp extends StatefulWidget {
  const SeoulBikeDriverApp({super.key, required this.tokens, this.client});

  final TokenStore tokens;

  /// 테스트에서 가짜 서버를 붙일 때만 넘김
  final ApiClient? client;

  @override
  State<SeoulBikeDriverApp> createState() => _SeoulBikeDriverAppState();
}

class _SeoulBikeDriverAppState extends State<SeoulBikeDriverApp> {
  final _gateKey = GlobalKey<SbSessionGateState>();
  late final ApiClient _client =
      widget.client ??
      ApiClient(tokens: widget.tokens, onSessionExpired: () => _gateKey.currentState?.sessionExpired());

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '서울 바이크 기사',
      debugShowCheckedModeBanner: false,
      theme: buildSbTheme(),
      home: SbSessionGate(
        key: _gateKey,
        client: _client,
        role: 'driver',
        appTitle: '서울 바이크 기사용',
        idLabel: '사번',
        wrongRoleMessage: '일반 회원은 서울 바이크 앱을, 관리자는 관리자 웹을 이용해 주세요.',
        homeBuilder: (context, user, logout) => DriverHomeScreen(user: user, client: _client, onLogout: logout),
      ),
    );
  }
}
