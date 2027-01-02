import 'package:material_ui/material_ui.dart';
import 'package:seoulbike_core/seoulbike_core.dart';

import 'home_screen.dart';

/// 로그인 화면 맨 아래 "현재 앱 버전" (pubspec.yaml의 version과 같게 올리기)
const appVersion = '0.1.0';

void main() {
  sbUseEdgeToEdge();
  runApp(SeoulBikeUserApp(tokens: SecureTokenStore()));
}

/// 서울 바이크 사용자 앱 (com.kwukdt.seoulbike)
class SeoulBikeUserApp extends StatefulWidget {
  const SeoulBikeUserApp({
    super.key,
    required this.tokens,
    this.client,
    this.preloadImages = true,
    this.socialSignIn,
  });

  final TokenStore tokens;

  /// 테스트에서 가짜 서버를 붙일 때만 넘김
  final ApiClient? client;

  /// 테스트에서는 false (시작 화면에서 사진을 읽지 않음)
  final bool preloadImages;

  /// 테스트에서 가짜 카카오, 구글 SDK를 붙일 때만 넘김
  final SbSocialSignIn? socialSignIn;

  @override
  State<SeoulBikeUserApp> createState() => _SeoulBikeUserAppState();
}

class _SeoulBikeUserAppState extends State<SeoulBikeUserApp> {
  final _gateKey = GlobalKey<SbSessionGateState>();
  late final ApiClient _client =
      widget.client ??
      ApiClient(tokens: widget.tokens, onSessionExpired: () => _gateKey.currentState?.sessionExpired());
  late final SbSocialSignIn _socialSignIn = widget.socialSignIn ?? SdkSocialSignIn();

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
        appVersion: appVersion,
        idLabel: '아이디',
        wrongRoleMessage: '기사와 관리자 계정은 기사 앱이나 관리자 웹을 이용해 주세요.',
        preloadImages: widget.preloadImages,
        socialSignIn: _socialSignIn,
        homeBuilder: (context, user, logout) => UserHomeScreen(user: user, client: _client, onLogout: logout),
      ),
    );
  }
}
