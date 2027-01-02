import 'package:material_ui/material_ui.dart';
import 'package:seoulbike_core/seoulbike_core.dart';

import 'home_screen.dart';

/// 로그인 화면 맨 아래 "현재 앱 버전" (pubspec.yaml의 version과 같게 올리기)
const appVersion = '0.1.0';

void main() {
  sbUseEdgeToEdge();
  runApp(SeoulBikeDriverApp(tokens: SecureTokenStore()));
}

/// 서울 바이크 기사 앱 (com.kwukdt.seoulbike.driver)
class SeoulBikeDriverApp extends StatefulWidget {
  const SeoulBikeDriverApp({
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
  State<SeoulBikeDriverApp> createState() => _SeoulBikeDriverAppState();
}

class _SeoulBikeDriverAppState extends State<SeoulBikeDriverApp> {
  final _gateKey = GlobalKey<SbSessionGateState>();
  late final ApiClient _client =
      widget.client ??
      ApiClient(tokens: widget.tokens, onSessionExpired: () => _gateKey.currentState?.sessionExpired());
  late final SbSocialSignIn _socialSignIn = widget.socialSignIn ?? SdkSocialSignIn();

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
        appVersion: appVersion,
        idLabel: '사번',
        wrongRoleMessage: '일반 회원은 서울 바이크 앱을, 관리자는 관리자 웹을 이용해 주세요.',
        preloadImages: widget.preloadImages,
        socialSignIn: _socialSignIn,
        homeBuilder: (context, user, logout) => DriverHomeScreen(
          user: user,
          client: _client,
          socialSignIn: _socialSignIn,
          onLogout: logout,
        ),
      ),
    );
  }
}
