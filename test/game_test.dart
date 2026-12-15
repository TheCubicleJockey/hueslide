import 'package:flutter_test/flutter_test.dart';
import 'package:hueslide/game/generator.dart';
import 'package:hueslide/game/model.dart';

void main() {
  test('levels 1-300 generate, are solvable and deterministic', () {
    final sw = Stopwatch()..start();
    var slowest = 0;
    final depths = <int, int>{};
    for (var n = 1; n <= 300; n++) {
      final t0 = sw.elapsedMilliseconds;
      final lvl = generateLevel(n);
      slowest = (sw.elapsedMilliseconds - t0).clamp(slowest, 1 << 30);
      expect(solveDepth(lvl), isNotNull, reason: 'level $n unsolvable');
      depths[lvl.depth] = (depths[lvl.depth] ?? 0) + 1;
      final again = generateLevel(n);
      expect(again.blocks.length, lvl.blocks.length);
      expect(again.gates.length, lvl.gates.length);
    }
    // ignore: avoid_print
    print('300 levels x2 in ${sw.elapsedMilliseconds}ms, '
        'slowest ${slowest}ms, depth histogram $depths');
  });

  test('block exits only through matching gate that fits', () {
    final lvl = Level(
      number: 0,
      w: 4,
      h: 4,
      walls: {},
      blocks: [
        Block(id: 0, cells: const [(0, 0), (1, 0)], color: 0, x: 1, y: 2),
      ],
      gates: [Gate(Side.top, 1, 2, 0), Gate(Side.left, 0, 4, 1)],
      timeLimit: 60,
    );
    final b = Board(lvl);
    final blk = b.blocks.single;
    expect(b.exitFor(blk), isNull);
    expect(b.step(blk, 0, -1), isTrue);
    expect(b.exitFor(blk), isNull);
    expect(b.step(blk, 0, -1), isTrue);
    expect(b.exitFor(blk)?.side, Side.top);
    expect(b.step(blk, 1, 0), isTrue); // now spans cols 2-3, gate is 1-2
    expect(b.exitFor(blk), isNull);
    expect(b.step(blk, -1, 0) && b.step(blk, -1, 0), isTrue);
    expect(b.exitFor(blk), isNull); // left gate is the wrong color
  });

  test('ice blocks cannot move until thawed', () {
    final lvl = Level(
      number: 0,
      w: 4,
      h: 4,
      walls: {},
      blocks: [
        Block(id: 0, cells: const [(0, 0)], color: 0, x: 0, y: 0),
        Block(id: 1, cells: const [(0, 0)], color: 1, x: 2, y: 2, ice: 1),
      ],
      gates: [Gate(Side.top, 0, 1, 0), Gate(Side.bottom, 2, 1, 1)],
      timeLimit: 60,
    );
    final b = Board(lvl);
    final ice = b.blocks[1];
    expect(b.step(ice, 0, 1), isFalse);
    b.remove(b.blocks[0]);
    expect(ice.ice, 0);
    expect(b.step(ice, 0, 1), isTrue);
    expect(b.exitFor(ice)?.side, Side.bottom);
  });

  test('locked gate opens after enough exits; crate vanishes at zero', () {
    final lvl = Level(
      number: 0,
      w: 5,
      h: 5,
      walls: {},
      blocks: [
        Block(id: 0, cells: const [(0, 0)], color: 0, x: 0, y: 0),
        Block(id: 1, cells: const [(0, 0)], color: 0, x: 1, y: 0),
        Block(id: 2, cells: const [(0, 0)], color: 1, x: 4, y: 4),
        Block(
            id: 3,
            cells: const [(0, 0), (1, 0), (0, 1), (1, 1)],
            color: kCrate,
            x: 2,
            y: 2,
            ice: 2),
      ],
      gates: [
        Gate(Side.top, 0, 2, 0),
        Gate(Side.bottom, 4, 1, 1, lock: 2),
      ],
      timeLimit: 60,
    );
    final b = Board(lvl);
    final red = b.blocks[2], crate = b.blocks[3];
    expect(b.exitFor(red), isNull, reason: 'gate still locked');
    expect(b.step(crate, 1, 0), isFalse, reason: 'crates never move');
    expect(b.remove(b.blocks[0]), isEmpty);
    expect(b.gates[1].lock, 1);
    final gone = b.remove(b.blocks[0]);
    expect(gone.single.isCrate, isTrue);
    expect(b.blockAt(2, 2), isNull);
    expect(b.exitFor(red)?.side, Side.bottom);
    b.remove(red);
    expect(b.solved, isTrue);
  });

  test('win ignores crates still standing', () {
    final b = Board(Level(
      number: 0,
      w: 4,
      h: 4,
      walls: {},
      blocks: [
        Block(id: 0, cells: const [(0, 0)], color: 0, x: 0, y: 0),
        Block(id: 1, cells: const [(0, 0)], color: kCrate, x: 3, y: 3, ice: 5),
      ],
      gates: [Gate(Side.top, 0, 1, 0)],
      timeLimit: 60,
    ));
    expect(b.solved, isFalse);
    b.remove(b.blocks[0]);
    expect(b.solved, isTrue);
    expect(b.blocks.single.isCrate, isTrue);
  });

  test('layered block leaves its inner block behind', () {
    final b = Board(Level(
      number: 0,
      w: 4,
      h: 4,
      walls: {},
      blocks: [
        Block(
            id: 0,
            cells: const [(0, 0), (1, 0), (2, 0)],
            color: 0,
            x: 1,
            y: 1,
            inner: Block(id: -1, cells: const [(0, 0)], color: 1, x: 2, y: 0)),
      ],
      gates: [Gate(Side.top, 1, 3, 0), Gate(Side.left, 0, 1, 1)],
      timeLimit: 60,
    ));
    final outer = b.blocks.single;
    expect(b.step(outer, 0, -1), isTrue);
    expect(b.exitFor(outer)?.side, Side.top);
    b.remove(outer);
    expect(b.solved, isFalse);
    final inner = b.blocks.single;
    expect((inner.x, inner.y, inner.color), (3, 0, 1));
    expect(inner.id, kInnerIdOffset);
    expect(b.blockAt(3, 0), inner);
    expect(b.step(inner, -1, 0) && b.step(inner, -1, 0) && b.step(inner, -1, 0),
        isTrue);
    expect(b.exitFor(inner)?.side, Side.left);
  });
}
