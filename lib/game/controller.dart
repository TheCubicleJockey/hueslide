import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'model.dart';

enum GameStatus { ready, playing, won, lost }

/// Free helpers, one use of each per level. No currency, no ads.
enum Booster { freeze, hammer, rocket, vacuum }

const double kFreezeSeconds = 10;

/// A block leaving the board: through [gate], or a crate crumbling in place
/// when [gate] is null.
class ExitEvent {
  ExitEvent(this.block, this.gate);
  final Block block;
  final Gate? gate;
}

class GameController extends ChangeNotifier {
  GameController(this.level) {
    reset();
  }

  final Level level;
  late Board board;
  late double timeLeft;
  GameStatus status = GameStatus.ready;
  bool paused = false;
  int moves = 0;

  /// Uses left per booster this level.
  final Map<Booster, int> boosters = {};

  /// A booster waiting for the player to tap its target.
  Booster? pending;

  /// Seconds of timer freeze left.
  double frozenFor = 0;

  /// Blocks that just left, for the view to animate. The view drains it.
  final List<ExitEvent> exits = [];

  final List<Board> _undo = [];
  Board? _before;
  bool _moved = false;

  bool get canUndo => _undo.isNotEmpty && status == GameStatus.playing;

  void reset() {
    board = Board(level);
    timeLeft = level.timeLimit.toDouble();
    status = GameStatus.ready;
    paused = false;
    moves = 0;
    boosters
      ..clear()
      ..addAll({for (final k in Booster.values) k: 1});
    pending = null;
    frozenFor = 0;
    _undo.clear();
    exits.clear();
    notifyListeners();
  }

  bool get _active =>
      (status == GameStatus.ready || status == GameStatus.playing) && !paused;

  void beginDrag(Block b) {
    if (!_active) return;
    _before = board.clone();
    _moved = false;
    if (status == GameStatus.ready) status = GameStatus.playing;
    _tryExit(b); // already standing at its gate
  }

  /// Slides [b] one cell at a time toward (tx, ty). Takes the larger axis
  /// first and falls back to the other, so blocks glide around corners.
  void dragTo(Block b, int tx, int ty) {
    if (!_active || !board.blocks.contains(b)) return;
    for (var guard = 0; guard < 64 && (b.x != tx || b.y != ty); guard++) {
      final rx = tx - b.x, ry = ty - b.y;
      final sx = rx.sign, sy = ry.sign;
      final moved = rx.abs() >= ry.abs()
          ? (sx != 0 && board.step(b, sx, 0)) ||
              (sy != 0 && board.step(b, 0, sy))
          : (sy != 0 && board.step(b, 0, sy)) ||
              (sx != 0 && board.step(b, sx, 0));
      if (!moved) break;
      if (!_moved) HapticFeedback.selectionClick();
      _moved = true;
      if (_tryExit(b)) break;
    }
    notifyListeners();
  }

  void endDrag() {
    if (_moved && _before != null) {
      _undo.add(_before!);
      moves++;
    }
    _before = null;
    notifyListeners();
  }

  bool _tryExit(Block b) {
    final g = board.exitFor(b);
    if (g == null) return false;
    _moved = true;
    exits.add(ExitEvent(b, g));
    for (final crate in board.remove(b)) {
      exits.add(ExitEvent(crate, null));
    }
    HapticFeedback.mediumImpact();
    if (board.solved) {
      status = GameStatus.won;
      HapticFeedback.heavyImpact();
    }
    notifyListeners();
    return true;
  }

  void undo() {
    if (!canUndo) return;
    board = _undo.removeLast();
    moves++;
    notifyListeners();
  }

  /// Freeze applies at once; the others arm and wait for [tapCell].
  /// Tapping an armed booster again disarms it.
  void pickBooster(Booster k) {
    if (!_active || (boosters[k] ?? 0) == 0) return;
    if (k == Booster.freeze) {
      boosters[k] = boosters[k]! - 1;
      frozenFor = kFreezeSeconds;
      if (status == GameStatus.ready) status = GameStatus.playing;
      HapticFeedback.mediumImpact();
    } else {
      pending = pending == k ? null : k;
    }
    notifyListeners();
  }

  /// Applies the armed booster at cell (x, y). Returns whether it fired.
  bool tapCell(int x, int y) {
    final k = pending;
    if (k == null || !_active) return false;
    if (k == Booster.rocket) return _rocket(y);
    final hit = board.blockAt(x, y);
    final List<Block> targets = switch (k) {
      Booster.hammer => [if (hit != null) hit],
      Booster.rocket => [],
      Booster.vacuum => hit == null || hit.isCrate
          ? []
          : board.blocks
              .where((b) => !b.isCrate && b.color == hit.color)
              .toList(),
      Booster.freeze => [],
    };
    if (targets.isEmpty) return false;

    _undo.add(board.clone()); // undo can restore the blocks, not the booster
    if (status == GameStatus.ready) status = GameStatus.playing;
    for (final t in targets) {
      if (!board.blocks.contains(t)) continue; // a crate already vanished
      exits.add(ExitEvent(t, null));
      for (final crate in board.destroy(t)) {
        exits.add(ExitEvent(crate, null));
      }
    }
    _spend(k);
    return true;
  }

  bool _rocket(int y) {
    if (!board.blocks.any((b) => b.absCells.any((c) => c.$2 == y))) {
      return false;
    }
    _undo.add(board.clone());
    if (status == GameStatus.ready) status = GameStatus.playing;
    final (shards, vanished) = board.cutRow(y);
    for (final b in [...shards, ...vanished]) {
      exits.add(ExitEvent(b, null));
    }
    _spend(Booster.rocket);
    return true;
  }

  void _spend(Booster k) {
    boosters[k] = boosters[k]! - 1;
    pending = null;
    moves++;
    HapticFeedback.heavyImpact();
    if (board.solved) status = GameStatus.won;
    notifyListeners();
  }

  void togglePause() {
    if (status != GameStatus.playing && status != GameStatus.ready) return;
    paused = !paused;
    notifyListeners();
  }

  /// Called every frame. The clock only runs once the first block is touched.
  void tick(double dt) {
    if (status != GameStatus.playing || paused) return;
    if (frozenFor > 0) {
      frozenFor = (frozenFor - dt).clamp(0, kFreezeSeconds);
      notifyListeners();
      return;
    }
    timeLeft -= dt;
    if (timeLeft <= 0) {
      timeLeft = 0;
      status = GameStatus.lost;
      HapticFeedback.vibrate();
    }
    notifyListeners();
  }

  /// 3 stars with at least half the time left, 2 with a quarter, else 1.
  int get stars {
    final f = timeLeft / level.timeLimit;
    return f >= 0.5 ? 3 : (f >= 0.25 ? 2 : 1);
  }
}
