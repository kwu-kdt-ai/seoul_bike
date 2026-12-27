import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seoulbike_core/seoulbike_core.dart';

void main() {
  test('서버 상태 이름으로 네 가지 상태 찾기', () {
    expect(StockStatus.fromLabel('여유'), StockStatus.ok);
    expect(StockStatus.fromLabel('보통'), StockStatus.mid);
    expect(StockStatus.fromLabel('혼잡'), StockStatus.busy);
    expect(StockStatus.fromLabel('가득'), StockStatus.full);
    expect(StockStatus.fromLabel('모름'), isNull);
  });

  testWidgets('배지는 색과 함께 항상 글자를 보여 줌', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSbTheme(),
        home: const Scaffold(body: StockBadge(StockStatus.full)),
      ),
    );
    expect(find.text('가득'), findsOneWidget);
  });
}
