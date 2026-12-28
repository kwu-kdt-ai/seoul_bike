import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'api_client.dart';
import 'report_models.dart';

/// 사용자 앱 고장 신고 API (/station/reports)
class ReportApi {
  ReportApi(this.client);

  final ApiClient client;

  /// 사진 한 장 올리고 AI 판별 받기 (jpg, png, webp, 5MB 이하)
  Future<ReportPhoto> uploadPhoto(Uint8List bytes, {String filename = 'photo.jpg'}) async {
    final form = FormData.fromMap({'photo': MultipartFile.fromBytes(bytes, filename: filename)});
    return ReportPhoto.fromJson(await client.post<Map<String, dynamic>>('/station/reports/photo', data: form));
  }

  /// 신고 접수. faultLabel은 사용자가 고른 칩 ("잘 모르겠어요"면 null).
  Future<ReportReceipt> create({
    required String bikeId,
    required String stationId,
    required String issue,
    FaultLabel? faultLabel,
    String? photoToken,
  }) async => ReportReceipt.fromJson(
    await client.post<Map<String, dynamic>>(
      '/station/reports',
      data: {
        'bike_id': bikeId,
        'station_id': stationId,
        'issue': issue,
        'fault_label': ?faultLabel?.code,
        'photo_token': ?photoToken,
      },
    ),
  );
}
