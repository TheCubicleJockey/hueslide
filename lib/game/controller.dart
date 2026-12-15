import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'model.dart';

enum GameStatus { ready, playing, won, lost }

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

  void togglePause() {
    if (status != GameStatus.playing && status != GameStatus.ready) return;
    paused = !paused;
    notifyListeners();
  }

  /// Called every frame. The clock only runs once the first block is touched.
  void tick(double dt) {
    if (status != GameStatus.playing || paused) return;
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
