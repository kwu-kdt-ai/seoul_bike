import 'package:material_ui/material_ui.dart';
import 'package:seoulbike_core/seoulbike_core.dart';

import 'home_screen.dart';

void main() {
  runApp(SeoulBikeUserApp(tokens: SecureTokenStore()));
}

/// 서울 바이크 사용자 앱 (com.kwukdt.seoulbike)
class SeoulBikeUserApp extends StatefulWidget {
  const SeoulBikeUserApp({super.key, required this.tokens, this.client});

  final TokenStore tokens;

  /// 테스트에서 가짜 서버를 붙일 때만 넘김
  final ApiClient? client;

  @override
  State<SeoulBikeUserApp> createState() => _SeoulBikeUserAppState();
}

class _SeoulBikeUserAppState extends State<SeoulBikeUserApp> {
  final _gateKey = GlobalKey<SbSessionGateState>();
  late final ApiClient _client =
      widget.client ??
      ApiClient(tokens: widget.tokens, onSessionExpired: () => _gateKey.currentState?.sessionExpired());

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '서울 바이크',
      debugShowCheckedModeBanner: false,
      theme: buildSbTheme(),
      home: SbSessionGate(
        key: _gateKey,
        client: _client,
        role: 'user',
        appTitle: '서울 바이크',
        idLabel: '아이디',
        wrongRoleMessage: '기사와 관리자 계정은 기사 앱이나 관리자 웹을 이용해 주세요.',
        homeBuilder: (context, user, logout) => UserHomeScreen(user: user, client: _client, onLogout: logout),
      ),
    );
  }
}
