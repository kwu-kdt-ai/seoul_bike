/// 테스트 전용: 가짜 서버 응답 (앱 코드에서는 가져오지 않기)
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'seoulbike_core.dart';

/// (메서드, 경로, 요청) ⇒ (상태 코드, 응답 본문)
typedef FakeRoute = (int, Object?) Function(RequestOptions request);

class FakeServer implements HttpClientAdapter {
  FakeServer(this.routes);

  /// 'POST /auth/login' 같은 키
  final Map<String, FakeRoute> routes;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final route = routes['${options.method} ${options.path}'];
    final (status, body) = route == null ? (404, {'detail': 'Not Found'}) : route(options);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

ApiClient fakeApiClient(FakeServer server, TokenStore tokens, {void Function()? onSessionExpired}) {
  final dio = Dio(BaseOptions(baseUrl: 'http://fake.test', contentType: Headers.jsonContentType))
    ..httpClientAdapter = server;
  return ApiClient(tokens: tokens, dio: dio, onSessionExpired: onSessionExpired);
}

/// 가짜 카카오, 구글 SDK: 정해 둔 ID 토큰을 돌려주거나(null이면 취소), 오류 문구를 던짐
class FakeSocialSignIn implements SbSocialSignIn {
  FakeSocialSignIn({this.idToken = 'fake-id-token', this.nonce, this.error});

  final String? idToken;
  final String? nonce;
  final String? error;
  final List<SbSocialProvider> calls = [];
  int signOuts = 0;

  @override
  Future<SbSocialCredential?> signIn(SbSocialProvider provider) async {
    calls.add(provider);
    if (error != null) throw SbSocialSignInException(error!);
    final token = idToken;
    return token == null ? null : SbSocialCredential(provider: provider, idToken: token, nonce: nonce);
  }

  @override
  Future<void> signOut() async => signOuts++;
}
