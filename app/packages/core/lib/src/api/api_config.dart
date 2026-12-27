/// 서버 주소. 빌드할 때 바꾸려면:
/// flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
/// (안드로이드 에뮬레이터에서 내 PC의 uvicorn은 10.0.2.2)
abstract final class ApiConfig {
  static const baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://seoul-bike.168-110-15-196.sslip.io',
  );

  static const connectTimeout = Duration(seconds: 10);
  static const receiveTimeout = Duration(seconds: 20);
}
