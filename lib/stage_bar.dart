import 'package:material_ui/material_ui.dart';

import 'app_state.dart';

const _gold = Color(0xFFF2C14E);
const _cream = Color(0xFFF7EFD8);
const _card = Color(0xFF173D2B);

/// Visible level/stage selector used inside every game: «ئاست ١» …
/// with a lock on stages not yet unlocked and a tick on completed
/// ones, so progression is clear in each game.
class StageBar extends StatelessWidget {
  const StageBar({
    super.key,
    required this.total,
    required this.current,
    required this.unlocked,
    required this.done,
    required this.onTap,
    this.labels,
  });

  final int total;

  /// 0-based current stage.
  final int current;

  /// Highest unlocked stage (0-based, inclusive).
  final int unlocked;

  /// Highest completed stage (0-based), -1 for none.
  final int done;
  final ValueChanged<int> onTap;

  /// Optional per-stage label (defaults to «ئاست N»).
  final List<String>? labels;

  @override
  Widget build(BuildContext context) {
    final lang = AppStore.instance.lang;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr(
            'ئاستەکان: ${locNum(current + 1, lang)} لە ${locNum(total, lang)}',
            'المستويات: ${locNum(current + 1, lang)} من ${locNum(total, lang)}',
            'Levels: ${current + 1} of $total',
          ),
          style: const TextStyle(
            color: _gold,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: total,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final locked = i > unlocked;
              final label =
                  labels != null && i < labels!.length
                      ? labels![i]
                      : tr(
                        'ئاست ${locNum(i + 1, lang)}',
                        'المستوى ${locNum(i + 1, lang)}',
                        'Level ${i + 1}',
                      );
              return ChoiceChip(
                avatar: Icon(
                  locked
                      ? Icons.lock
                      : i <= done
                      ? Icons.check_circle
                      : Icons.play_arrow,
                  size: 16,
                  color: i == current ? Colors.black : _gold,
                ),
                label: Text(label),
                selected: i == current,
                selectedColor: _gold,
                backgroundColor: _card,
                labelStyle: TextStyle(
                  color: i == current ? Colors.black : _cream,
                  fontWeight: i == current ? FontWeight.bold : null,
                ),
                onSelected:
                    locked
                        ? (_) => ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              tr(
                                'سەرەتا ئاستی پێشوو تەواو بکە 🔒',
                                'أكمل المستوى السابق أولاً 🔒',
                                'Finish the previous level first 🔒',
                              ),
                            ),
                          ),
                        )
                        : (_) => onTap(i),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Slim progress line: label + bar, e.g. history read 3/20.
class StageProgress extends StatelessWidget {
  const StageProgress({super.key, required this.label, required this.fraction});
  final String label;
  final double fraction;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          color: _gold,
          fontSize: 16,
          fontWeight: FontWeight.bold,
        ),
      ),
      const SizedBox(height: 6),
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: LinearProgressIndicator(
          value: fraction.clamp(0, 1),
          minHeight: 10,
          backgroundColor: _card,
          color: _gold,
        ),
      ),
    ],
  );
}
