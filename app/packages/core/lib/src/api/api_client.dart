import 'dart:async';

import 'package:dio/dio.dart';

import 'api_config.dart';
import 'api_exception.dart';
import 'token_store.dart';

/// 모든 서버 호출 창구.
/// - 저장된 접근 토큰을 Authorization 헤더에 자동으로 붙임
/// - 401이면 재발급 토큰으로 /auth/refresh를 한 번 부르고 원래 요청을 다시 보냄
/// - 재발급도 실패하면 토큰을 지우고 onSessionExpired 호출 (로그인 화면으로)
class ApiClient {
  ApiClient({required this.tokens, String? baseUrl, Dio? dio, this.onSessionExpired})
    : dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: baseUrl ?? ApiConfig.baseUrl,
              connectTimeout: ApiConfig.connectTimeout,
              receiveTimeout: ApiConfig.receiveTimeout,
              contentType: Headers.jsonContentType,
            ),
          ) {
    this.dio.interceptors.add(QueuedInterceptorsWrapper(onRequest: _attachToken, onError: _refreshOn401));
  }

  final Dio dio;
  final TokenStore tokens;

  /// 재발급과 재시도용 (인터셉터 없음). 큐 인터셉터 안에서 같은 dio로 다시 부르면
  /// 그 요청의 오류가 앞선 오류 처리 뒤에 줄을 서서 영원히 기다리게 되므로 따로 둠.
  late final Dio _plain = Dio(dio.options)..httpClientAdapter = dio.httpClientAdapter;
  final void Function()? onSessionExpired;

  static const _retriedKey = 'sb_retried';
  static const _skipAuthKey = 'sb_skip_auth';

  /// 토큰 없이 보내야 하는 요청 (로그인, 재발급)
  static Options noAuth([Options? options]) =>
      (options ?? Options()).copyWith(extra: {...?options?.extra, _skipAuthKey: true});

  Future<T> get<T>(String path, {Map<String, dynamic>? query}) => _wrap(() => dio.get<T>(path, queryParameters: query));

  Future<T> post<T>(String path, {Object? data, Options? options}) =>
      _wrap(() => dio.post<T>(path, data: data, options: options));

  Future<T> patch<T>(String path, {Object? data}) => _wrap(() => dio.patch<T>(path, data: data));

  Future<T> delete<T>(String path) => _wrap(() => dio.delete<T>(path));

  Future<T> _wrap<T>(Future<Response<T>> Function() send) async {
    try {
      final res = await send();
      return res.data as T;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<void> _attachToken(RequestOptions options, RequestInterceptorHandler handler) async {
    if (options.extra[_skipAuthKey] != true) {
      final token = await tokens.readAccessToken();
      if (token != null) options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  Future<void> _refreshOn401(DioException err, ErrorInterceptorHandler handler) async {
    final request = err.requestOptions;
    final isAuthCall = request.extra[_skipAuthKey] == true;
    if (err.response?.statusCode != 401 || isAuthCall || request.extra[_retriedKey] == true) {
      return handler.next(err);
    }

    // 큐 인터셉터라 동시에 여러 요청이 401을 받아도 하나씩 처리됨
    // ⇒ 앞선 요청이 이미 재발급했으면 새 토큰으로 다시 보내기만 함
    final sentToken = (request.headers['Authorization'] as String?)?.replaceFirst('Bearer ', '');
    final currentToken = await tokens.readAccessToken();
    if (currentToken != null && currentToken != sentToken) {
      return _retry(request, currentToken, handler, err);
    }

    final refreshToken = await tokens.readRefreshToken();
    if (refreshToken == null) {
      await _expire();
      return handler.next(err);
    }

    try {
      final res = await _plain.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refresh_token': refreshToken},
        options: noAuth(),
      );
      final body = res.data!;
      final newAccess = body['access_token'] as String;
      await tokens.save(accessToken: newAccess, refreshToken: body['refresh_token'] as String?);
      await _retry(request, newAccess, handler, err);
    } on DioException {
      await _expire();
      return handler.next(err);
    }
  }

  Future<void> _retry(
    RequestOptions request,
    String accessToken,
    ErrorInterceptorHandler handler,
    DioException original,
  ) async {
    request.headers['Authorization'] = 'Bearer $accessToken';
    request.extra[_retriedKey] = true;
    try {
      final response = await _plain.fetch<dynamic>(request);
      handler.resolve(response);
    } on DioException catch (e) {
      handler.next(e);
    }
  }

  Future<void> _expire() async {
    await tokens.clear();
    onSessionExpired?.call();
  }
}
