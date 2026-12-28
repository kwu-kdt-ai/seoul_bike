/// 서버 응답(JSON)을 모델로 옮길 때 쓰는 작은 도우미.
/// 서버는 FastAPI라 정수 칸도 가끔 실수로 오고(예: 3.0), 시간은 ISO 문자열로 온다.
library;

int readInt(Object? v) => (v as num).toInt();

int? readIntOrNull(Object? v) => v == null ? null : (v as num).toInt();

double readDouble(Object? v) => (v as num).toDouble();

double? readDoubleOrNull(Object? v) => v == null ? null : (v as num).toDouble();

DateTime readTime(Object? v) => DateTime.parse(v as String);

DateTime? readTimeOrNull(Object? v) => v == null ? null : DateTime.parse(v as String);

/// 서버로 보낼 날짜 (YYYY-MM-DD)
String formatDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

List<T> readList<T>(Object? v, T Function(Map<String, dynamic>) fromJson) =>
    (v as List? ?? const []).map((e) => fromJson((e as Map).cast<String, dynamic>())).toList();
