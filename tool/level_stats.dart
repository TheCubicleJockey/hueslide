// Print stats for a few generated levels: dart run tool/level_stats.dart
// ignore_for_file: avoid_print
import 'package:hueslide/game/generator.dart';

void main() {
  for (final n in [1, 4, 6, 8, 12, 20, 40, 80, 150]) {
    final l = generateLevel(n);
    final crates = l.blocks.where((b) => b.isCrate).toList();
    final locked = l.gates.where((g) => g.lock > 0).length;
    print('L$n ${l.w}x${l.h} blocks=${l.blocks.length - crates.length} '
        'crates=${crates.map((c) => c.ice).toList()} gates=${l.gates.length} '
        'locked=$locked layered=${l.blocks.where((b) => b.inner != null).length} walls=${l.walls.length} depth=${l.depth} '
        'time=${l.timeLimit}');
  }
}
