/// 로그인 응답 (서버 TokenResponse)
class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.userId,
    required this.role,
    required this.name,
    this.refreshToken,
    this.districtId,
    this.districtName,
  });

  final String accessToken;
  final String? refreshToken;
  final int userId;

  /// admin | driver | user
  final String role;
  final String name;
  final int? districtId;
  final String? districtName;

  factory AuthSession.fromJson(Map<String, dynamic> json) => AuthSession(
    accessToken: json['access_token'] as String,
    refreshToken: json['refresh_token'] as String?,
    userId: json['user_id'] as int,
    role: json['role'] as String,
    name: json['name'] as String,
    districtId: json['district_id'] as int?,
    districtName: json['district_name'] as String?,
  );
}
