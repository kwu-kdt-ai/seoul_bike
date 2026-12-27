import 'api_client.dart';
import 'auth_session.dart';

/// 로그인 관련 API (/auth)
class AuthApi {
  AuthApi(this.client);

  final ApiClient client;

  /// 아이디(기사는 사번) 로그인. role은 user 또는 driver.
  Future<AuthSession> login({required String loginId, required String password, required String role}) async {
    final data = await client.post<Map<String, dynamic>>(
      '/auth/login',
      data: {'login_id': loginId, 'password': password, 'role': role},
      options: ApiClient.noAuth(),
    );
    final session = AuthSession.fromJson(data);
    await client.tokens.save(accessToken: session.accessToken, refreshToken: session.refreshToken);
    return session;
  }

  /// 저장된 토큰으로 내 정보 확인 (스플래시에서 자동 로그인 판단)
  Future<Map<String, dynamic>> me() => client.get<Map<String, dynamic>>('/auth/me');

  Future<void> logout() => client.tokens.clear();
}
