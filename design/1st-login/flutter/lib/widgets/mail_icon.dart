import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// "메일을 보냈어요" 화면의 편지 그림. 둥근 편지 오른쪽 아래에 초록 체크를 얹는다.
class MailIcon extends StatelessWidget {
  const MailIcon({super.key});

  @override
  Widget build(BuildContext context) => const CustomPaint(size: Size(84, 72), painter: _MailPainter());
}

class _MailPainter extends CustomPainter {
  const _MailPainter();

  @override
  void paint(Canvas canvas, Size size) {
    // 아래 숫자는 76 x 60 칸에 그린 값이라 자리에 맞게 키우고, 남는 높이는 위에 둔다.
    final scale = size.width / 76;
    canvas.translate(0, size.height - 60 * scale);
    canvas.scale(scale);

    Paint line(Color color, double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(5.5, 5.5, 60, 45), const Radius.circular(15)),
      line(AppColors.accent, 5),
    );
    final flap = Path()
      ..moveTo(20, 20.5)
      ..lineTo(32, 29)
      ..quadraticBezierTo(35.5, 31.5, 39, 29)
      ..lineTo(51, 20.5);
    canvas.drawPath(flap, line(AppColors.accent, 5));

    const center = Offset(60, 45);
    canvas.drawCircle(center, 17, Paint()..color = AppColors.card); // 둘레의 흰 테가 편지와 떼어 준다
    canvas.drawCircle(center, 13, Paint()..color = AppColors.accent);
    final check = Path()
      ..moveTo(54.5, 45.5)
      ..lineTo(58.5, 49.5)
      ..lineTo(65.5, 41.5);
    canvas.drawPath(check, line(AppColors.card, 3.5));
  }

  @override
  bool shouldRepaint(_MailPainter old) => false;
}
