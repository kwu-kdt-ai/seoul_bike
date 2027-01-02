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

  /// 카카오, 구글 로그인: SDK에서 받은 ID 토큰을 서버가 검증 (provider는 kakao 또는 google).
  /// 사용자 앱은 처음 보는 계정이면 일반 회원으로 자동 가입,
  /// 기사 앱은 allowSignup false ⇒ 연결 안 된 계정이면 404 (사번 로그인 후 연결 안내 문구).
  Future<AuthSession> socialLogin({
    required String provider,
    required String idToken,
    String? nonce,
    bool allowSignup = true,
  }) async {
    final data = await client.post<Map<String, dynamic>>(
      '/auth/$provider',
      data: {'id_token': idToken, 'nonce': ?nonce, 'allow_signup': allowSignup},
      options: ApiClient.noAuth(),
    );
    final session = AuthSession.fromJson(data);
    await client.tokens.save(accessToken: session.accessToken, refreshToken: session.refreshToken);
    return session;
  }

  /// 로그인된 계정에 카카오, 구글 계정 연결 (기사는 이걸 해야 소셜 로그인 가능)
  Future<SocialLink> linkSocial({required String provider, required String idToken, String? nonce}) async {
    final data = await client.post<Map<String, dynamic>>(
      '/auth/link',
      data: {'provider': provider, 'id_token': idToken, 'nonce': ?nonce},
    );
    return SocialLink.fromJson(data);
  }

  /// 이 계정에 연결된 소셜 계정 목록
  Future<List<SocialLink>> socialLinks() async {
    final data = await client.get<List<dynamic>>('/auth/links');
    return [for (final item in data) SocialLink.fromJson(item as Map<String, dynamic>)];
  }

  /// 일반 회원가입 (비밀번호 8~16자, 영문, 숫자, 특수문자 포함)
  Future<Map<String, dynamic>> signup({
    required String loginId,
    required String password,
    required String passwordConfirm,
    required String name,
    required String email,
  }) => client.post<Map<String, dynamic>>(
    '/auth/signup',
    data: {
      'login_id': loginId,
      'password': password,
      'password_confirm': passwordConfirm,
      'name': name,
      'email': email,
    },
    options: ApiClient.noAuth(),
  );

  /// 아이디 찾기: 이름과 이메일이 맞으면 아이디를 메일로 보냄.
  /// 가입 여부와 상관없이 같은 안내 문구가 돌아옴 (화면에 그대로 보여 주기).
  Future<String> findLoginId({required String name, required String email}) async {
    final data = await client.post<Map<String, dynamic>>(
      '/auth/find-id',
      data: {'name': name, 'email': email},
      options: ApiClient.noAuth(),
    );
    return data['message'] as String;
  }

  /// 비밀번호 찾기 1단계: 인증번호 메일 요청. 받은 resetToken은 2단계에 그대로 보냄 (10분).
  Future<PasswordResetStart> requestPasswordReset({required String loginId, required String email}) async {
    final data = await client.post<Map<String, dynamic>>(
      '/auth/find-password/request',
      data: {'login_id': loginId, 'email': email},
      options: ApiClient.noAuth(),
    );
    return PasswordResetStart(message: data['message'] as String, resetToken: data['reset_token'] as String);
  }

  /// 비밀번호 찾기 2단계: 인증번호와 새 비밀번호. 틀리면 남은 횟수가 담긴 오류(400), 5번 틀리면 429.
  Future<void> confirmPasswordReset({
    required String resetToken,
    required String code,
    required String newPassword,
    required String newPasswordConfirm,
  }) => client.post<void>(
    '/auth/find-password/confirm',
    data: {
      'reset_token': resetToken,
      'code': code,
      'new_password': newPassword,
      'new_password_confirm': newPasswordConfirm,
    },
    options: ApiClient.noAuth(),
  );
}

/// 비밀번호 찾기 1단계 응답
class PasswordResetStart {
  const PasswordResetStart({required this.message, required this.resetToken});

  final String message;
  final String resetToken;
}

/// 연결된 소셜 계정 (서버 SocialLinkOut)
class SocialLink {
  const SocialLink({required this.provider, this.email});

  /// kakao | google
  final String provider;
  final String? email;

  factory SocialLink.fromJson(Map<String, dynamic> json) =>
      SocialLink(provider: json['provider'] as String, email: json['email'] as String?);
}
