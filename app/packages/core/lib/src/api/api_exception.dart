import 'package:dio/dio.dart';

/// 화면에 그대로 보여 줄 수 있는 오류 (서버의 detail 문구 또는 기본 문구)
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  bool get isUnauthorized => statusCode == 401;

  factory ApiException.fromDio(DioException e) {
    final response = e.response;
    if (response == null) {
      return ApiException('인터넷 연결을 확인해 주세요.');
    }
    final data = response.data;
    String? detail;
    if (data is Map && data['detail'] is String) {
      detail = data['detail'] as String;
    }
    return ApiException(detail ?? '잠시 후 다시 시도해 주세요. (오류 ${response.statusCode})', statusCode: response.statusCode);
  }

  @override
  String toString() => 'ApiException($statusCode): $message';
}
