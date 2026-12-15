// Print stats for a few generated levels: dart run tool/level_stats.dart
// ignore_for_file: avoid_print
import 'package:hueslide/game/generator.dart';
void main() {
  for (final n in [1, 2, 5, 10, 20, 40, 80, 150]) {
    final l = generateLevel(n);
    print('L$n ${l.w}x${l.h} blocks=${l.blocks.length} gates=${l.gates.length} depth=${l.depth} time=${l.timeLimit} fallback=${l.blocks.length == 2 && l.w == 5 && l.timeLimit == 60}');
  }
}
