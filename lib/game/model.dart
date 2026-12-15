// Pure-Dart game model: no Flutter imports, so the generator, solver and
// tests can use it directly.

import 'dart:math' as math;

typedef Pt = (int, int);

enum Side { top, bottom, left, right }

extension SideDir on Side {
  /// Unit step pointing out of the board through this side.
  Pt get dir => switch (this) {
        Side.top => (0, -1),
        Side.bottom => (0, 1),
        Side.left => (-1, 0),
        Side.right => (1, 0),
      };

  bool get horizontal => this == Side.top || this == Side.bottom;
}

/// Which directions a block may slide in.
enum MoveAxis { both, horizontal, vertical }

class Block {
  Block({
    required this.id,
    required this.cells,
    required this.color,
    required this.x,
    required this.y,
    this.axis = MoveAxis.both,
    this.ice = 0,
    this.inner,
  })  : w = cells.map((c) => c.$1).reduce(math.max) + 1,
        h = cells.map((c) => c.$2).reduce(math.max) + 1;

  final int id;

  /// Cell offsets relative to (x, y); min x and min y are 0.
  final List<Pt> cells;

  /// Palette index, or [kCrate] for a colorless obstacle.
  final int color;
  final MoveAxis axis;
  final int w, h;
  int x, y;

  /// Frozen while > 0. Drops by one each time any other block exits.
  /// For a crate this is its countdown: it vanishes at 0.
  int ice;

  bool get isCrate => color == kCrate;

  /// A smaller block of another color riding inside this one. Its x/y are
  /// offsets from this block's origin. When this block leaves, the inner one
  /// is left behind in place as an ordinary block (id [innerId]).
  Block? inner;

  int get innerId => id + kInnerIdOffset;

  Iterable<Pt> get absCells => cells.map((c) => (c.$1 + x, c.$2 + y));

  Block copy() => Block(
      id: id,
      cells: cells,
      color: color,
      x: x,
      y: y,
      axis: axis,
      ice: ice,
      inner: inner?.copy());
}

/// A colored opening in the border. Spans [start, start + length) along its
/// side (columns for top/bottom, rows for left/right).
class Gate {
  Gate(this.side, this.start, this.length, this.color, {this.lock = 0});
  final Side side;
  final int start, length, color;

  /// Closed while > 0. Drops by one each time any block exits.
  int lock;

  Gate copy() => Gate(side, start, length, color, lock: lock);
}

/// Color value for crates: immovable, colorless, vanish when their count hits 0.
const int kCrate = -1;

/// Ids of blocks released from inside another block.
const int kInnerIdOffset = 10000;

class Level {
  Level({
    required this.number,
    required this.w,
    required this.h,
    required this.walls,
    required this.blocks,
    required this.gates,
    required this.timeLimit,
    this.depth = 0,
  });

  final int number, w, h;
  final Set<Pt> walls;
  final List<Block> blocks;
  final List<Gate> gates;

  /// Seconds.
  final int timeLimit;

  /// Solver rounds needed (rough difficulty measure).
  final int depth;
}

const int kEmpty = -1;
const int kWall = -2;

/// Mutable play state for one level.
class Board {
  Board(Level level)
      : w = level.w,
        h = level.h,
        walls = level.walls,
        gates = level.gates.map((g) => g.copy()).toList(),
        blocks = level.blocks.map((b) => b.copy()).toList() {
    _rebuild();
  }

  Board._clone(Board o)
      : w = o.w,
        h = o.h,
        walls = o.walls,
        gates = o.gates.map((g) => g.copy()).toList(),
        blocks = o.blocks.map((b) => b.copy()).toList() {
    _rebuild();
  }

  final int w, h;
  final Set<Pt> walls;
  final List<Gate> gates;
  final List<Block> blocks;
  late List<int> _grid;

  Board clone() => Board._clone(this);

  void _rebuild() {
    _grid = List.filled(w * h, kEmpty);
    for (final (x, y) in walls) {
      _grid[y * w + x] = kWall;
    }
    for (final b in blocks) {
      _fill(b, b.id);
    }
  }

  void _fill(Block b, int v) {
    for (final (x, y) in b.absCells) {
      _grid[y * w + x] = v;
    }
  }

  bool inBounds(int x, int y) => x >= 0 && y >= 0 && x < w && y < h;
  int at(int x, int y) => _grid[y * w + x];

  Block? blockAt(int x, int y) {
    if (!inBounds(x, y)) return null;
    final id = at(x, y);
    if (id < 0) return null;
    for (final b in blocks) {
      if (b.id == id) return b;
    }
    return null;
  }

  bool canPlace(Block b, int nx, int ny) {
    for (final (cx, cy) in b.cells) {
      final px = cx + nx, py = cy + ny;
      if (!inBounds(px, py)) return false;
      final v = at(px, py);
      if (v == kWall || (v >= 0 && v != b.id)) return false;
    }
    return true;
  }

  static bool axisAllows(Block b, int dx, int dy) => switch (b.axis) {
        MoveAxis.both => true,
        MoveAxis.horizontal => dy == 0,
        MoveAxis.vertical => dx == 0,
      };

  /// Moves [b] one cell if legal.
  bool step(Block b, int dx, int dy) {
    if (b.ice > 0 || !axisAllows(b, dx, dy)) return false;
    if (!canPlace(b, b.x + dx, b.y + dy)) return false;
    _fill(b, kEmpty);
    b.x += dx;
    b.y += dy;
    _fill(b, b.id);
    return true;
  }

  /// The gate [b] can leave through from its current position, if any.
  Gate? exitFor(Block b) => exitAt(b, b.x, b.y);

  /// The gate [b] could leave through if it stood at (x, y).
  Gate? exitAt(Block b, int x, int y) {
    if (b.ice > 0 || b.isCrate) return null;
    for (final g in gates) {
      if (g.lock == 0 && g.color == b.color && _fits(b, g, x, y)) return g;
    }
    return null;
  }

  bool _fits(Block b, Gate g, int x, int y) {
    // The block must touch the gate's side and lie entirely within its span.
    final ok = switch (g.side) {
      Side.top => y == 0,
      Side.bottom => y + b.h == h,
      Side.left => x == 0,
      Side.right => x + b.w == w,
    };
    if (!ok) return false;
    final lo = g.side.horizontal ? x : y;
    final len = g.side.horizontal ? b.w : b.h;
    if (lo < g.start || lo + len > g.start + g.length) return false;

    // Nothing may stand between any of its cells and the edge (matters for
    // L/T shapes whose cells do not all touch the side).
    final (dx, dy) = g.side.dir;
    for (final (cx, cy) in b.cells) {
      var px = cx + x + dx, py = cy + y + dy;
      while (inBounds(px, py)) {
        final v = at(px, py);
        if (v == kWall || (v >= 0 && v != b.id)) return false;
        px += dx;
        py += dy;
      }
    }
    return true;
  }

  /// Takes [b] off the board and ticks every counter down by one: ice on
  /// blocks, crate countdowns and gate locks. Returns the crates that
  /// vanished as a result. If [b] carried an inner block, it is left behind.
  List<Block> remove(Block b) {
    _fill(b, kEmpty);
    blocks.remove(b);
    final freed = released(b);
    if (freed != null) {
      blocks.add(freed);
      _fill(freed, freed.id);
    }
    for (final o in blocks) {
      if (o.ice > 0) o.ice--;
    }
    for (final g in gates) {
      if (g.lock > 0) g.lock--;
    }
    final gone = blocks.where((o) => o.isCrate && o.ice == 0).toList();
    for (final c in gone) {
      _fill(c, kEmpty);
      blocks.remove(c);
    }
    return gone;
  }

  /// Booster removal: [b] is destroyed without using a gate. A colored
  /// block counts as an exit (counters tick, inner block released); a crate
  /// just disappears. Returns crates that vanished as a side effect.
  List<Block> destroy(Block b) {
    if (!b.isCrate) return remove(b);
    _fill(b, kEmpty);
    blocks.remove(b);
    return const [];
  }

  /// The block left behind when [b] exits, positioned on the board.
  static Block? released(Block b) {
    final i = b.inner;
    if (i == null) return null;
    return Block(
        id: b.innerId,
        cells: i.cells,
        color: i.color,
        x: b.x + i.x,
        y: b.y + i.y,
        axis: i.axis);
  }

  /// Colored blocks still on the board (crates don't count).
  int get remaining => blocks.where((b) => !b.isCrate).length;

  bool get solved => remaining == 0;
}
