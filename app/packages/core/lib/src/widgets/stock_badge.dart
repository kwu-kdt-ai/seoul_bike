import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// 재고 상태 네 가지 (서버 판정 고갈 ⇒ 혼잡, 부족 ⇒ 보통, 적정 ⇒ 여유, 과포화 ⇒ 가득)
enum StockStatus {
  ok('여유', SbColors.stockOk, SbColors.stockOkBg),
  mid('보통', SbColors.stockMid, SbColors.stockMidBg),
  busy('혼잡', SbColors.stockBusy, SbColors.stockBusyBg),
  full('가득', SbColors.stockFull, SbColors.stockFullBg);

  const StockStatus(this.label, this.dot, this.background);

  final String label;
  final Color dot;
  final Color background;

  /// 서버 응답의 상태 이름(여유, 보통, 혼잡, 가득)으로 찾기
  static StockStatus? fromLabel(String? label) {
    for (final s in values) {
      if (s.label == label) return s;
    }
    return null;
  }
}

/// 대여소 목록, 상세 시트, 이용 중 화면, 챗봇 카드에서 모두 같은 모양으로 쓰는 배지
/// (색만으로 나누지 않고 항상 글자와 함께, 주황 점 위 글자는 ink)
class StockBadge extends StatelessWidget {
  const StockBadge(this.status, {super.key});

  final StockStatus status;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: SbSpace.s, vertical: SbSpace.xs),
      decoration: BoxDecoration(color: status.background, borderRadius: BorderRadius.circular(SbRadius.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: status.dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: SbSpace.xs),
          Text(status.label, style: SbText.tiny.copyWith(color: SbColors.ink)),
        ],
      ),
    );
  }
}
