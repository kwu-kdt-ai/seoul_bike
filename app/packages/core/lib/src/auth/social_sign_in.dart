import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart' show PlatformException;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart';

import '../screens/map_test_screen.dart' show kakaoNativeAppKey;

/// 구글 웹 클라이언트 ID (서버 GOOGLE_CLIENT_IDS와 같은 값). 저장소에 넣지 않고 빌드할 때 넘김:
/// flutter run --dart-define=GOOGLE_SERVER_CLIENT_ID=<웹 클라이언트 ID>
/// 안드로이드 OAuth 클라이언트는 패키지 이름과 SHA-1로 찾으므로 앱에 넣을 값이 따로 없음
const googleServerClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

/// 소셜 로그인 방식 (서버 경로 /auth/{apiName})
enum SbSocialProvider {
  kakao('kakao', '카카오'),
  google('google', '구글');

  const SbSocialProvider(this.apiName, this.label);

  final String apiName;
  final String label;
}

/// SDK에서 받은 ID 토큰 (서버가 서명과 aud, nonce를 검증)
class SbSocialCredential {
  const SbSocialCredential({required this.provider, required this.idToken, this.nonce});

  final SbSocialProvider provider;
  final String idToken;

  /// 요청할 때 넣은 값 (카카오만, 구글은 SDK 초기화 때 한 번만 넣을 수 있어 생략)
  final String? nonce;
}

/// 화면에 그대로 보여 줄 수 있는 소셜 로그인 오류
class SbSocialSignInException implements Exception {
  SbSocialSignInException(this.message);

  final String message;

  @override
  String toString() => 'SbSocialSignInException: $message';
}

/// 카카오, 구글 SDK 로그인 (위젯 테스트에서는 가짜로 바꿔 끼움)
abstract class SbSocialSignIn {
  /// ID 토큰을 받아 옴. 사용자가 취소하면 null.
  Future<SbSocialCredential?> signIn(SbSocialProvider provider);

  /// 앱 로그아웃 때 SDK 쪽 로그인도 지움 (다음에 다른 계정을 고를 수 있게). 실패해도 조용히 넘어감.
  Future<void> signOut();
}

/// 실제 SDK를 쓰는 소셜 로그인. SDK 초기화는 처음 누를 때 한 번만.
class SdkSocialSignIn implements SbSocialSignIn {
  SdkSocialSignIn();

  static Future<void>? _kakaoInit;
  static Future<void>? _googleInit;

  @override
  Future<SbSocialCredential?> signIn(SbSocialProvider provider) => switch (provider) {
    SbSocialProvider.kakao => _kakao(),
    SbSocialProvider.google => _google(),
  };

  @override
  Future<void> signOut() async {
    if (_kakaoInit != null) {
      try {
        await UserApi.instance.logout();
      } catch (_) {
        // 카카오 토큰이 이미 없거나 만료된 경우
      }
    }
    if (_googleInit != null) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
  }

  // ── 카카오 ────────────────────────────────────────────────────────────────

  Future<SbSocialCredential?> _kakao() async {
    if (kakaoNativeAppKey.isEmpty) {
      throw SbSocialSignInException('카카오 앱 키 없이 빌드한 앱이에요. --dart-define=KAKAO_NATIVE_APP_KEY로 다시 빌드해 주세요.');
    }
    _kakaoInit ??= KakaoSdk.init(nativeAppKey: kakaoNativeAppKey);
    await _kakaoInit;

    final nonce = _nonce();
    final OAuthToken token;
    try {
      token = await _kakaoToken(nonce);
    } on _Cancelled {
      return null;
    } on KakaoClientException catch (e) {
      if (e.reason == ClientErrorCause.cancelled) return null;
      throw SbSocialSignInException('카카오 로그인에 실패했어요. 잠시 후 다시 시도해 주세요.');
    } on KakaoAuthException catch (e) {
      // 동의 화면에서 취소
      if (e.error == AuthErrorCause.accessDenied) return null;
      // 키 해시나 패키지 이름이 콘솔과 다르면 여기로 옴
      throw SbSocialSignInException('카카오 로그인 설정을 확인해 주세요. (${e.error.name})');
    } on PlatformException catch (e) {
      throw SbSocialSignInException('카카오 로그인에 실패했어요. (${e.code})');
    }

    final idToken = token.idToken;
    if (idToken == null) {
      // 카카오 콘솔에서 OpenID Connect를 켜지 않으면 ID 토큰이 오지 않음
      throw SbSocialSignInException('카카오 로그인 설정을 확인해 주세요. (ID 토큰 없음)');
    }
    return SbSocialCredential(provider: SbSocialProvider.kakao, idToken: idToken, nonce: nonce);
  }

  /// 카카오톡이 있으면 카카오톡으로, 없거나 카카오톡 로그인이 안 되면 카카오계정(웹)으로
  Future<OAuthToken> _kakaoToken(String nonce) async {
    if (await isKakaoTalkInstalled()) {
      try {
        return await UserApi.instance.loginWithKakaoTalk(nonce: nonce);
      } on PlatformException catch (e) {
        // 카카오톡에서 취소를 누른 경우는 계정 로그인으로 넘기지 않음 (카카오 안내)
        if (e.code == 'CANCELED') throw const _Cancelled();
      } on KakaoClientException catch (e) {
        if (e.reason == ClientErrorCause.cancelled) throw const _Cancelled();
      }
      // 카카오톡에 연결된 계정이 없는 경우 등 ⇒ 카카오계정으로
    }
    return UserApi.instance.loginWithKakaoAccount(nonce: nonce);
  }

  // ── 구글 ──────────────────────────────────────────────────────────────────

  Future<SbSocialCredential?> _google() async {
    if (googleServerClientId.isEmpty) {
      throw SbSocialSignInException('구글 클라이언트 ID 없이 빌드한 앱이에요. --dart-define=GOOGLE_SERVER_CLIENT_ID로 다시 빌드해 주세요.');
    }
    final google = GoogleSignIn.instance;
    _googleInit ??= google.initialize(serverClientId: googleServerClientId);
    try {
      await _googleInit;
      final account = await google.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) throw SbSocialSignInException('구글 로그인 설정을 확인해 주세요. (ID 토큰 없음)');
      return SbSocialCredential(provider: SbSocialProvider.google, idToken: idToken);
    } on GoogleSignInException catch (e) {
      // SHA-1이나 패키지 이름이 콘솔과 다를 때도 canceled로 오는 경우가 있음 (README 참고)
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      throw SbSocialSignInException('구글 로그인에 실패했어요. (${e.code.name})');
    }
  }

  /// ID 토큰 재사용을 막는 임의 문자열 (서버가 토큰 안의 nonce와 비교)
  static String _nonce() {
    final random = Random.secure();
    return base64UrlEncode(List<int>.generate(24, (_) => random.nextInt(256))).replaceAll('=', '');
  }
}

class _Cancelled implements Exception {
  const _Cancelled();
}
