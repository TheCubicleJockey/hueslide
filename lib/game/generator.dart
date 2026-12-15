// Deterministic level generator. Level N always comes out the same, on every
// device, because it uses its own PRNG seeded from N.
//
// Solvability: removing a block only ever frees space and thaws ice, so if
// some block can reach a matching gate with all others standing still, taking
// it out never hurts. We repeat that until the board is empty (solvable) or
// stuck (rejected). The number of rounds is the level's "depth".

import 'dart:collection';
import 'dart:math' as math;

import 'model.dart';

/// mulberry32: small, fast, and identical on every platform.
class Rng {
  Rng(int seed) : _s = seed & 0xFFFFFFFF;
  int _s;

  static int _imul(int a, int b) => (a * b) & 0xFFFFFFFF;

  int next() {
    _s = (_s + 0x6D2B79F5) & 0xFFFFFFFF;
    var t = _s;
    t = _imul(t ^ (t >>> 15), t | 1);
    t = (t ^ ((t + _imul(t ^ (t >>> 7), t | 61)) & 0xFFFFFFFF)) & 0xFFFFFFFF;
    return (t ^ (t >>> 14)) & 0xFFFFFFFF;
  }

  int nextInt(int n) => next() % n;
  double nextDouble() => next() / 4294967296.0;
  bool chance(double p) => nextDouble() < p;
  T pick<T>(List<T> l) => l[nextInt(l.length)];
}

/// Shapes ordered roughly by difficulty; early levels draw from a prefix.
const List<List<Pt>> kShapes = [
  [(0, 0)],
  [(0, 0), (1, 0)],
  [(0, 0), (0, 1)],
  [(0, 0), (1, 0), (2, 0)],
  [(0, 0), (0, 1), (0, 2)],
  [(0, 0), (1, 0), (0, 1), (1, 1)],
  [(0, 0), (0, 1), (1, 1)],
  [(0, 0), (1, 0), (0, 1)],
  [(0, 0), (1, 0), (1, 1)],
  [(1, 0), (0, 1), (1, 1)],
  [(0, 0), (0, 1), (0, 2), (1, 2)],
  [(0, 0), (1, 0), (2, 0), (0, 1)],
  [(0, 0), (1, 0), (1, 1), (1, 2)],
  [(2, 0), (0, 1), (1, 1), (2, 1)],
  [(0, 0), (1, 0), (2, 0), (1, 1)],
  [(1, 0), (0, 1), (1, 1), (2, 1)],
  [(0, 0), (0, 1), (0, 2), (1, 1)],
  [(1, 0), (0, 1), (1, 1), (1, 2)],
  [(1, 0), (2, 0), (0, 1), (1, 1)],
  [(0, 0), (1, 0), (1, 1), (2, 1)],
  [(0, 0), (0, 1), (1, 1), (1, 2)],
  [(1, 0), (0, 1), (1, 1), (0, 2)],
];

class LevelParams {
  LevelParams.forLevel(int n) {
    final t = math.max(0, n - 1);
    w = 5 + math.min(t ~/ 12, 3);
    h = math.min(w + 1 + (t ~/ 6) % 2, 10);
    colors = math.min(2 + t ~/ 5, 7);
    density = math.min(0.35 + t * 0.012, 0.72);
    shapeCount = t < 3 ? 5 : (t < 8 ? 10 : kShapes.length);
    axisChance = t >= 5 ? 0.15 : 0.0;
    iceBlocks = t >= 10 ? (t >= 25 ? 2 : 1) : 0;
    maxIce = math.min(1 + t ~/ 15, 4);
    walls = t >= 15 ? math.min((t - 15) ~/ 8 + 1, 4) : 0;
    minDepth = n <= 1 ? 1 : math.min(2 + t ~/ 6, 6);
    gateSlack = t < 10 ? 1 : 0;
  }

  late final int w, h, colors, shapeCount, iceBlocks, maxIce, walls;
  late final int minDepth, gateSlack;
  late final double density, axisChance;
}

Level generateLevel(int n) {
  final p = LevelParams.forLevel(n);
  for (var attempt = 0; attempt < 600; attempt++) {
    final rng = Rng(n * 7919 + attempt * 104729 + 17);
    final lvl = _tryBuild(n, p, rng, relax: attempt ~/ 150);
    if (lvl != null) return lvl;
  }
  return _fallback(n);
}

Level? _tryBuild(int n, LevelParams p, Rng rng, {required int relax}) {
  final w = p.w, h = p.h;
  final occupied = List.filled(w * h, false);

  // Interior walls, kept off the border so gates stay reachable.
  final walls = <Pt>{};
  if (w > 2 && h > 2) {
    for (var i = 0; i < p.walls; i++) {
      final x = 1 + rng.nextInt(w - 2), y = 1 + rng.nextInt(h - 2);
      walls.add((x, y));
      occupied[y * w + x] = true;
    }
  }

  // Scatter blocks until the target density is reached.
  final target = ((w * h - walls.length) * (p.density - relax * 0.05)).round();
  final blocks = <Block>[];
  var filled = 0;
  for (var tries = 0; tries < 300 && filled < target; tries++) {
    final shape = kShapes[rng.nextInt(p.shapeCount)];
    final sw = shape.map((c) => c.$1).reduce(math.max) + 1;
    final sh = shape.map((c) => c.$2).reduce(math.max) + 1;
    if (sw > w || sh > h) continue;
    final x = rng.nextInt(w - sw + 1), y = rng.nextInt(h - sh + 1);
    if (shape.any((c) => occupied[(c.$2 + y) * w + c.$1 + x])) continue;
    for (final c in shape) {
      occupied[(c.$2 + y) * w + c.$1 + x] = true;
    }
    filled += shape.length;
    var axis = MoveAxis.both;
    if (rng.chance(p.axisChance)) {
      axis = rng.chance(0.5) ? MoveAxis.horizontal : MoveAxis.vertical;
    }
    blocks.add(Block(
        id: blocks.length,
        cells: shape,
        color: rng.nextInt(p.colors),
        x: x,
        y: y,
        axis: axis));
  }
  if (blocks.length < 2) return null;

  for (var i = 0; i < p.iceBlocks && i < blocks.length; i++) {
    rng.pick(blocks).ice = 1 + rng.nextInt(p.maxIce);
  }

  final gates = _placeGates(w, h, blocks, p, rng);
  if (gates == null) return null;

  // Prune: while the solver gets stuck, delete one of the stuck blocks.
  // Removing blocks never makes a board harder, so this always terminates
  // with a solvable level, and the survivors are still interlocked.
  int depth;
  while (true) {
    final (d, stuck) = solve(Level(
        number: n,
        w: w,
        h: h,
        walls: walls,
        blocks: blocks,
        gates: gates,
        timeLimit: 0));
    if (stuck.isEmpty) {
      depth = d;
      break;
    }
    final victim = rng.pick(stuck);
    blocks.removeWhere((b) => b.id == victim);
  }
  if (blocks.length < 3 || depth < p.minDepth - relax) return null;
  final live = blocks.map((b) => b.color).toSet();
  gates.removeWhere((g) => !live.contains(g.color));

  final secs = 25 + blocks.length * 6 + depth * 5;
  return Level(
      number: n,
      w: w,
      h: h,
      walls: walls,
      blocks: blocks,
      gates: gates,
      timeLimit: (secs / 5).ceil() * 5,
      depth: depth);
}

/// Every block must fit at least one gate of its color, both in width and
/// in position, or the level is rejected outright.
List<Gate>? _placeGates(
    int w, int h, List<Block> blocks, LevelParams p, Rng rng) {
  final used = {
    for (final s in Side.values) s: List.filled(s.horizontal ? w : h, false)
  };
  final gates = <Gate>[];

  bool fitsAny(Block b) => gates.any((g) =>
      g.color == b.color &&
      (g.side.horizontal ? b.w : b.h) <= g.length);

  final colors = blocks.map((b) => b.color).toSet().toList()..sort();
  for (final c in colors) {
    final mine = blocks.where((b) => b.color == c).toList();
    for (var guard = 0; guard < 6; guard++) {
      final todo = mine.where((b) => !fitsAny(b)).toList();
      if (todo.isEmpty) break;
      final b = rng.pick(todo);
      final g = _newGate(w, h, b, c, used, p, rng);
      if (g == null) return null;
      gates.add(g);
    }
    if (mine.any((b) => !fitsAny(b))) return null;
  }
  return gates;
}

Gate? _newGate(int w, int h, Block b, int color, Map<Side, List<bool>> used,
    LevelParams p, Rng rng) {
  final sides = Side.values.toList();
  for (var t = 0; t < 12; t++) {
    final side = rng.pick(sides);
    final sideLen = side.horizontal ? w : h;
    final need = side.horizontal ? b.w : b.h;
    final len = math.min(need + rng.nextInt(p.gateSlack + 1), sideLen);
    if (need > sideLen) continue;
    final start = rng.nextInt(sideLen - len + 1);
    final seg = used[side]!;
    if (Iterable.generate(len, (i) => seg[start + i]).any((u) => u)) continue;
    for (var i = 0; i < len; i++) {
      seg[start + i] = true;
    }
    return Gate(side, start, len, color);
  }
  return null;
}

/// Rounds of "remove every block that can currently escape" needed to clear
/// the board, or null if the greedy solver gets stuck.
int? solveDepth(Level lvl) {
  final (d, stuck) = solve(lvl);
  return stuck.isEmpty ? d : null;
}

/// Greedy solve: (rounds taken, ids of blocks left when stuck; empty = solved).
(int, List<int>) solve(Level lvl) {
  final b = Board(lvl);
  var rounds = 0;
  while (b.blocks.isNotEmpty) {
    final free = b.blocks.where((blk) => canEscape(b, blk)).toList();
    if (free.isEmpty) return (rounds, b.blocks.map((x) => x.id).toList());
    for (final f in free) {
      b.remove(f);
    }
    rounds++;
  }
  return (rounds, const <int>[]);
}

/// Whether [blk] can reach a matching gate with every other block fixed.
bool canEscape(Board board, Block blk) {
  if (blk.ice > 0) return false;
  final seen = <Pt>{(blk.x, blk.y)};
  final q = Queue<Pt>()..add((blk.x, blk.y));
  const dirs = [(1, 0), (-1, 0), (0, 1), (0, -1)];
  while (q.isNotEmpty) {
    final (x, y) = q.removeFirst();
    if (board.exitAt(blk, x, y) != null) return true;
    for (final (dx, dy) in dirs) {
      if (!Board.axisAllows(blk, dx, dy)) continue;
      final np = (x + dx, y + dy);
      if (seen.contains(np) || !board.canPlace(blk, np.$1, np.$2)) continue;
      seen.add(np);
      q.add(np);
    }
  }
  return false;
}

Level _fallback(int n) => Level(
      number: n,
      w: 5,
      h: 6,
      walls: {},
      blocks: [
        Block(id: 0, cells: const [(0, 0), (1, 0)], color: 0, x: 1, y: 2),
        Block(id: 1, cells: const [(0, 0)], color: 1, x: 3, y: 4),
      ],
      gates: const [Gate(Side.top, 1, 2, 0), Gate(Side.right, 3, 2, 1)],
      timeLimit: 60,
      depth: 1,
    );
