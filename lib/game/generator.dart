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
    corners = t >= 3 ? (t >= 12 ? 2 : 1) : 0;
    crates = t >= 7 ? (t >= 20 ? 2 : 1) : 0;
    gateLockChance = t >= 5 ? math.min(0.15 + t * 0.005, 0.35) : 0.0;
    maxGateLock = math.min(2 + t ~/ 8, 9);
    layerChance = t >= 9 ? math.min(0.12 + t * 0.003, 0.3) : 0.0;
  }

  late final int w, h, colors, shapeCount, iceBlocks, maxIce, walls;
  late final int minDepth, gateSlack, corners, crates, maxGateLock;
  late final double density, axisChance, gateLockChance, layerChance;
}

/// How many tries the last [generateLevel] call needed (1001 = fallback).
int lastAttempts = 0;

Level generateLevel(int n) {
  final p = LevelParams.forLevel(n);
  // Pruning for solvability can leave a board nearly empty, so build a batch
  // of valid boards and keep the one with the most block cells (ties go to
  // more blocks, then more depth). Every step is seeded, so the pick is the
  // same on every device.
  Level? best;
  var bestScore = -1, found = 0;
  for (var attempt = 0; attempt < 1000 && found < kCandidates; attempt++) {
    final rng = Rng(n * 7919 + attempt * 104729 + 17);
    final lvl = _tryBuild(n, p, rng, relax: attempt ~/ 150);
    if (lvl == null) continue;
    found++;
    lastAttempts = attempt + 1;
    final cells = lvl.blocks
        .where((b) => !b.isCrate)
        .fold(0, (int s, b) => s + b.cells.length);
    final score = cells * 100 + lvl.blocks.length * 10 + lvl.depth;
    if (score > bestScore) {
      bestScore = score;
      best = lvl;
    }
  }
  if (best != null) return best;
  lastAttempts = 1001;
  return _fallback(n);
}

/// Valid boards built per level before the fullest is chosen.
const int kCandidates = 12;

Level? _tryBuild(int n, LevelParams p, Rng rng, {required int relax}) {
  final w = p.w, h = p.h;
  final occupied = List.filled(w * h, false);

  final walls = <Pt>{};
  void wall(int x, int y) {
    walls.add((x, y));
    occupied[y * w + x] = true;
  }

  // Irregular outline: cut small rectangles out of random corners.
  final corners = [(0, 0), (1, 0), (0, 1), (1, 1)];
  for (var i = 0; i < p.corners; i++) {
    if (!rng.chance(0.6)) continue;
    final (cx, cy) = rng.pick(corners);
    final cw = 1 + rng.nextInt(2), ch = 1 + rng.nextInt(2);
    for (var dy = 0; dy < ch; dy++) {
      for (var dx = 0; dx < cw; dx++) {
        wall(cx == 0 ? dx : w - 1 - dx, cy == 0 ? dy : h - 1 - dy);
      }
    }
  }

  // Interior walls, kept off the border so gates stay reachable.
  if (w > 2 && h > 2) {
    for (var i = 0; i < p.walls; i++) {
      wall(1 + rng.nextInt(w - 2), 1 + rng.nextInt(h - 2));
    }
  }

  final blocks = <Block>[];

  // Crates: big colorless obstacles. Their countdown is set below, once we
  // know how many colored blocks there are. Small boards only get 2x2
  // crates, or they crowd out the colored blocks.
  final big = w >= 6 ? 2 : 1;
  for (var i = 0, tries = 0; i < p.crates && tries < 40; tries++) {
    final cw = 2 + rng.nextInt(big), ch = 2 + rng.nextInt(big);
    final x = rng.nextInt(w - cw + 1), y = rng.nextInt(h - ch + 1);
    final cells = [
      for (var dy = 0; dy < ch; dy++)
        for (var dx = 0; dx < cw; dx++) (dx, dy)
    ];
    if (cells.any((c) => occupied[(c.$2 + y) * w + c.$1 + x])) continue;
    for (final c in cells) {
      occupied[(c.$2 + y) * w + c.$1 + x] = true;
    }
    blocks.add(Block(
        id: blocks.length, cells: cells, color: kCrate, x: x, y: y, ice: 1));
    i++;
  }

  // Scatter blocks until the target density is reached.
  final target = ((w * h - walls.length) * (p.density - relax * 0.05)).round();
  var filled = occupied.where((o) => o).length - walls.length;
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
  final colored = blocks.where((b) => !b.isCrate).toList();
  if (colored.length < 2) return null;

  for (var i = 0; i < p.iceBlocks; i++) {
    rng.pick(colored).ice = 1 + rng.nextInt(p.maxIce);
  }
  for (final c in blocks.where((b) => b.isCrate)) {
    c.ice = 1 + rng.nextInt(math.max(1, colored.length ~/ 2));
  }

  // Layered blocks: tuck a smaller block of another color inside.
  if (p.colors >= 2) {
    for (final b in colored) {
      if (b.cells.length < 3 || !rng.chance(p.layerChance)) continue;
      final fit = _innerPlacements(b, p.shapeCount);
      if (fit.isEmpty) continue;
      final (shape, ox, oy) = rng.pick(fit);
      b.inner = Block(
          id: -1,
          cells: shape,
          color: (b.color + 1 + rng.nextInt(p.colors - 1)) % p.colors,
          x: ox,
          y: oy);
    }
  }

  final gates = _placeGates(
      w,
      h,
      walls,
      [
        ...colored,
        for (final b in colored)
          if (b.inner != null) b.inner!
      ],
      p,
      rng);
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
    if (victim >= kInnerIdOffset) {
      blocks.firstWhere((b) => b.id == victim - kInnerIdOffset).inner = null;
    } else {
      blocks.removeWhere((b) => b.id == victim);
    }
  }
  final nColored = blocks.where((b) => !b.isCrate).length +
      blocks.where((b) => b.inner != null).length;
  if (nColored < 4 || depth < math.max(1, p.minDepth - relax)) return null;
  final live = {
    for (final b in blocks) ...[b.color, if (b.inner != null) b.inner!.color]
  };
  gates.removeWhere((g) => !live.contains(g.color));

  // A crate that would outlast every colored block is just a wall; drop it.
  // (Removing crates only ever helps, so the level stays solvable.)
  blocks.removeWhere((b) => b.isCrate && b.ice >= nColored);

  final secs = 25 + nColored * 6 + depth * 5;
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

/// Every (shape, dx, dy) from the first [shapeCount] shapes that fits
/// strictly inside [b]'s cells.
List<(List<Pt>, int, int)> _innerPlacements(Block b, int shapeCount) {
  final own = b.cells.toSet();
  return [
    for (final shape in kShapes.take(shapeCount))
      if (shape.length < b.cells.length)
        for (var oy = 0; oy < b.h; oy++)
          for (var ox = 0; ox < b.w; ox++)
            if (shape.every((c) => own.contains((c.$1 + ox, c.$2 + oy))))
              (shape, ox, oy)
  ];
}

/// Every block must fit at least one gate of its color, both in width and
/// in position, or the level is rejected outright.
List<Gate>? _placeGates(
    int w, int h, Set<Pt> walls, List<Block> blocks, LevelParams p, Rng rng) {
  // A border cell that is a wall can't hold a gate: mark it used up front.
  Pt edgeCell(Side s, int i) => switch (s) {
        Side.top => (i, 0),
        Side.bottom => (i, h - 1),
        Side.left => (0, i),
        Side.right => (w - 1, i),
      };
  final used = {
    for (final s in Side.values)
      s: List.generate(
          s.horizontal ? w : h, (i) => walls.contains(edgeCell(s, i)))
  };
  final gates = <Gate>[];

  bool fitsAny(Block b) => gates.any(
      (g) => g.color == b.color && (g.side.horizontal ? b.w : b.h) <= g.length);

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
    final lock =
        rng.chance(p.gateLockChance) ? 1 + rng.nextInt(p.maxGateLock) : 0;
    return Gate(side, start, len, color, lock: lock);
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
  while (!b.solved) {
    final free = b.blocks.where((blk) => canEscape(b, blk)).toList();
    if (free.isEmpty) {
      return (
        rounds,
        b.blocks.where((x) => !x.isCrate).map((x) => x.id).toList()
      );
    }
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
      gates: [Gate(Side.top, 1, 2, 0), Gate(Side.right, 3, 2, 1)],
      timeLimit: 60,
      depth: 1,
    );
