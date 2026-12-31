import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// 로그인 / 회원가입처럼 같은 자리에서 내용을 바꾸는 탭.
class AppTabs extends StatelessWidget {
  const AppTabs({super.key, required this.labels, this.icons, required this.index, required this.onChanged});

  final List<String> labels;
  final List<IconData>? icons;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(Space.s4),
    decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(Radii.md)),
    child: Row(
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0) const SizedBox(width: Space.s4),
          Expanded(
            child: Semantics(
              button: true,
              selected: i == index,
              child: Material(
                color: i == index ? AppColors.card : const Color(0x00000000),
                borderRadius: BorderRadius.circular(Radii.sm),
                child: InkWell(
                  borderRadius: BorderRadius.circular(Radii.sm),
                  onTap: () => onChanged(i),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: Space.touch),
                    child: Center(
                      heightFactor: 1,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (icons != null) ...[
                            Icon(icons![i], size: 16, color: i == index ? AppColors.ink : AppColors.muted),
                            const SizedBox(width: Space.s8),
                          ],
                          Flexible(
                            child: Text(
                              labels[i],
                              style: AppText.bodySmall.copyWith(
                                color: i == index ? AppColors.ink : AppColors.muted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}
