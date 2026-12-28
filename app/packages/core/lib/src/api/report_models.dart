import 'json_read.dart';

/// 고장 종류 (서버 serving/fault_classifier.py와 같은 코드, 7종 + 기타)
enum FaultLabel {
  tire('tire', '타이어'),
  chain('chain', '체인'),
  brake('brake', '브레이크'),
  saddle('saddle', '안장'),
  pedal('pedal', '페달'),
  lock('lock', '잠금장치와 단말기'),
  basket('basket', '바구니와 핸들'),
  other('other', '기타');

  const FaultLabel(this.code, this.label);

  final String code;
  final String label;

  static FaultLabel? fromCode(String? code) {
    for (final f in values) {
      if (f.code == code) return f;
    }
    return null;
  }
}

/// 사진 판별 상태
enum AiStatus {
  /// 추천 칩을 보여 줄 수 있음
  ok,

  /// 확률이 낮아 추천 없음 ("AI가 판별하지 못했어요")
  lowConfidence,

  /// 판별 모델이 없거나 실패 (칩을 직접 고름)
  unavailable;

  static AiStatus fromWire(String v) => switch (v) {
    'ok' => ok,
    'low_confidence' => lowConfidence,
    _ => unavailable,
  };
}

class FaultCandidate {
  const FaultCandidate({required this.code, required this.name, required this.probability});

  final String code;
  final String name;
  final double probability;

  factory FaultCandidate.fromJson(Map<String, dynamic> j) =>
      FaultCandidate(code: j['code'] as String, name: j['name'] as String, probability: readDouble(j['probability']));
}

/// 사진 업로드와 AI 판별 결과 (서버 ReportPhotoOut).
/// photoToken을 30분 안에 신고 접수에 같이 보내면 사진과 판별 결과가 신고에 붙음.
class ReportPhoto {
  const ReportPhoto({
    required this.photoToken,
    required this.aiStatus,
    required this.candidates,
    this.photoUrl,
    this.aiLabel,
    this.aiLabelName,
    this.aiConfidence,
  });

  final String photoToken;
  final String? photoUrl;
  final AiStatus aiStatus;
  final String? aiLabel;
  final String? aiLabelName;
  final double? aiConfidence;
  final List<FaultCandidate> candidates;

  /// 화면에 "AI 추천"으로 먼저 골라 둘 칩 (추천이 없으면 null)
  FaultLabel? get recommended => aiStatus == AiStatus.ok ? FaultLabel.fromCode(aiLabel) : null;

  factory ReportPhoto.fromJson(Map<String, dynamic> j) => ReportPhoto(
    photoToken: j['photo_token'] as String,
    photoUrl: j['photo_url'] as String?,
    aiStatus: AiStatus.fromWire(j['ai_status'] as String),
    aiLabel: j['ai_label'] as String?,
    aiLabelName: j['ai_label_name'] as String?,
    aiConfidence: readDoubleOrNull(j['ai_confidence']),
    candidates: readList(j['candidates'], FaultCandidate.fromJson),
  );
}

/// 신고 접수 결과
class ReportReceipt {
  const ReportReceipt({required this.id, required this.status, required this.reportedAt});

  final int id;
  final String status;
  final DateTime reportedAt;

  factory ReportReceipt.fromJson(Map<String, dynamic> j) =>
      ReportReceipt(id: readInt(j['id']), status: j['status'] as String, reportedAt: readTime(j['reported_at']));
}
