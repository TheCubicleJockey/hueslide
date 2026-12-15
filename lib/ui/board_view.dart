import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';

import '../game/controller.dart';
import '../game/model.dart';

const List<Color> kPalette = [
  Color(0xFFE53935), // red
  Color(0xFF1E88E5), // blue
  Color(0xFF43A047), // green
  Color(0xFFFDD835), // yellow
  Color(0xFF8E24AA), // purple
  Color(0xFFFB8C00), // orange
  Color(0xFF00ACC1), // cyan
];

class _Exiting {
  _Exiting(this.block, this.from, this.dir);
  final Block block;
  final Offset from;
  final Offset dir;
  double t = 0;
}

class BoardView extends StatefulWidget {
  const BoardView({super.key, required this.controller});
  final GameController controller;

  @override
  State<BoardView> createState() => _BoardViewState();
}

class _BoardViewState extends State<BoardView>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  /// Rendered top-left of each block, in cell units; eases toward the
  /// logical position so moves look smooth.
  final Map<int, Offset> _vis = {};
  final List<_Exiting> _exiting = [];

  // Drag state.
  Block? _drag;
  Offset _dragStart = Offset.zero;
  int _startX = 0, _startY = 0;

  // Layout, set by build.
  double _cell = 1;
  Offset _origin = Offset.zero;

  GameController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _onTick(Duration now) {
    final dt = _last == Duration.zero
        ? 0.0
        : (now - _last).inMicroseconds / 1e6;
    _last = now;

    for (final e in c.exits) {
      final b = e.block;
      final (dx, dy) = e.gate.side.dir;
      _exiting.add(_Exiting(b.copy(),
          _vis[b.id] ?? Offset(b.x.toDouble(), b.y.toDouble()),
          Offset(dx.toDouble(), dy.toDouble())));
      _vis.remove(b.id);
    }
    c.exits.clear();

    final k = 1 - math.exp(-dt * 28);
    for (final b in c.board.blocks) {
      final target = Offset(b.x.toDouble(), b.y.toDouble());
      final cur = _vis[b.id];
      _vis[b.id] = cur == null ? target : Offset.lerp(cur, target, k)!;
    }
    for (final e in _exiting) {
      e.t += dt * 2.2;
    }
    _exiting.removeWhere((e) => e.t >= 1);
    c.tick(dt);
    setState(() {});
  }

  (int, int) _cellAt(Offset p) {
    final q = (p - _origin) / _cell;
    return (q.dx.floor(), q.dy.floor());
  }

  void _panStart(DragStartDetails d) {
    final (x, y) = _cellAt(d.localPosition);
    final b = c.board.blockAt(x, y);
    if (b == null) return;
    _drag = b;
    _dragStart = d.localPosition;
    _startX = b.x;
    _startY = b.y;
    c.beginDrag(b);
  }

  void _panUpdate(DragUpdateDetails d) {
    final b = _drag;
    if (b == null) return;
    final delta = (d.localPosition - _dragStart) / _cell;
    c.dragTo(b, _startX + delta.dx.round(), _startY + delta.dy.round());
  }

  void _panEnd() {
    if (_drag == null) return;
    _drag = null;
    c.endDrag();
  }

  @override
  Widget build(BuildContext context) {
    final board = c.board;
    return LayoutBuilder(builder: (context, box) {
      // Leave room around the grid for the gate bars.
      final cell = math.min(box.maxWidth / (board.w + 0.9),
          box.maxHeight / (board.h + 0.9));
      _cell = cell;
      final size = Size(board.w * cell, board.h * cell);
      _origin = Offset((box.maxWidth - size.width) / 2,
          (box.maxHeight - size.height) / 2);
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: _panStart,
        onPanUpdate: _panUpdate,
        onPanEnd: (_) => _panEnd(),
        onPanCancel: _panEnd,
        child: CustomPaint(
          size: Size(box.maxWidth, box.maxHeight),
          painter: _BoardPainter(
            board: board,
            vis: _vis,
            exiting: _exiting,
            cell: cell,
            origin: _origin,
            dragging: _drag?.id,
          ),
        ),
      );
    });
  }
}

class _BoardPainter extends CustomPainter {
  _BoardPainter({
    required this.board,
    required this.vis,
    required this.exiting,
    required this.cell,
    required this.origin,
    required this.dragging,
  });

  final Board board;
  final Map<int, Offset> vis;
  final List<_Exiting> exiting;
  final double cell;
  final Offset origin;
  final int? dragging;

  @override
  void paint(Canvas canvas, Size size) {
    final inner = origin & Size(board.w * cell, board.h * cell);
    final gateT = cell * 0.28;

    // Frame and floor.
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            inner.inflate(gateT * 1.1), Radius.circular(cell * 0.3)),
        Paint()..color = const Color(0xFF3D405B));
    canvas.drawRRect(
        RRect.fromRectAndRadius(inner, Radius.circular(cell * 0.12)),
        Paint()..color = const Color(0xFF242638));
    final dot = Paint()..color = const Color(0xFF2F3247);
    for (var y = 0; y < board.h; y++) {
      for (var x = 0; x < board.w; x++) {
        final r = Rect.fromLTWH(origin.dx + x * cell, origin.dy + y * cell,
                cell, cell)
            .deflate(cell * 0.06);
        canvas.drawRRect(
            RRect.fromRectAndRadius(r, Radius.circular(cell * 0.12)), dot);
      }
    }

    // Walls.
    final wall = Paint()..color = const Color(0xFF14151F);
    for (final (x, y) in board.walls) {
      final r =
          Rect.fromLTWH(origin.dx + x * cell, origin.dy + y * cell, cell, cell)
              .deflate(cell * 0.04);
      canvas.drawRRect(
          RRect.fromRectAndRadius(r, Radius.circular(cell * 0.14)), wall);
    }

    // Gates.
    for (final g in board.gates) {
      final a = g.start * cell, l = g.length * cell, pad = cell * 0.08;
      final r = switch (g.side) {
        Side.top => Rect.fromLTWH(
            inner.left + a + pad, inner.top - gateT, l - 2 * pad, gateT * 0.8),
        Side.bottom => Rect.fromLTWH(inner.left + a + pad,
            inner.bottom + gateT * 0.2, l - 2 * pad, gateT * 0.8),
        Side.left => Rect.fromLTWH(
            inner.left - gateT, inner.top + a + pad, gateT * 0.8, l - 2 * pad),
        Side.right => Rect.fromLTWH(inner.right + gateT * 0.2,
            inner.top + a + pad, gateT * 0.8, l - 2 * pad),
      };
      canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(gateT * 0.4)),
          Paint()..color = kPalette[g.color]);
    }

    // Blocks.
    for (final b in board.blocks) {
      if (b.id == dragging) continue;
      _drawBlock(canvas, b, vis[b.id] ?? Offset(b.x * 1.0, b.y * 1.0));
    }
    for (final b in board.blocks) {
      if (b.id != dragging) continue;
      _drawBlock(canvas, b, vis[b.id] ?? Offset(b.x * 1.0, b.y * 1.0),
          lifted: true);
    }

    // Leaving blocks slide out through their gate, clipped at the edge.
    if (exiting.isNotEmpty) {
      canvas.save();
      canvas.clipRect(inner);
      for (final e in exiting) {
        final end = Offset(e.block.x * 1.0, e.block.y * 1.0);
        final settle = Offset.lerp(e.from, end, math.min(1, e.t * 4))!;
        final dist = math.max(board.w, board.h) + 2.0;
        _drawBlock(canvas, e.block, settle + e.dir * (e.t * e.t * dist));
      }
      canvas.restore();
    }
  }

  void _drawBlock(Canvas canvas, Block b, Offset pos, {bool lifted = false}) {
    final cells = b.cells.toSet();
    final m = cell * 0.07;
    final path = Path();
    for (final (cx, cy) in b.cells) {
      final l = cells.contains((cx - 1, cy)),
          r = cells.contains((cx + 1, cy)),
          u = cells.contains((cx, cy - 1)),
          d = cells.contains((cx, cy + 1));
      final x0 = origin.dx + (pos.dx + cx) * cell;
      final y0 = origin.dy + (pos.dy + cy) * cell;
      final rect = Rect.fromLTRB(x0 + (l ? 0 : m), y0 + (u ? 0 : m),
          x0 + cell - (r ? 0 : m), y0 + cell - (d ? 0 : m));
      final rad = Radius.circular(cell * 0.2);
      path.addRRect(RRect.fromRectAndCorners(rect,
          topLeft: (!l && !u) ? rad : Radius.zero,
          topRight: (!r && !u) ? rad : Radius.zero,
          bottomLeft: (!l && !d) ? rad : Radius.zero,
          bottomRight: (!r && !d) ? rad : Radius.zero));
    }

    final base = kPalette[b.color];
    final hsl = HSLColor.fromColor(base);
    final dark = hsl.withLightness((hsl.lightness - 0.18).clamp(0, 1)).toColor();
    final light =
        hsl.withLightness((hsl.lightness + 0.12).clamp(0, 1)).toColor();
    final bounds = path.getBounds();

    final lift = lifted ? cell * 0.06 : 0.0;
    canvas.drawPath(path.shift(Offset(0, cell * 0.08)), Paint()..color = dark);
    final top = path.shift(Offset(0, -lift));
    canvas.drawPath(
        top,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [light, base],
          ).createShader(bounds));

    // Badge on the cell closest to the block's centre.
    final avg = b.cells.fold(Offset.zero,
            (Offset s, c) => s + Offset(c.$1 + 0.5, c.$2 + 0.5)) /
        b.cells.length.toDouble();
    final anchor = b.cells.reduce((p, q) {
      final dp = (Offset(p.$1 + 0.5, p.$2 + 0.5) - avg).distanceSquared;
      final dq = (Offset(q.$1 + 0.5, q.$2 + 0.5) - avg).distanceSquared;
      return dp <= dq ? p : q;
    });
    final center = Offset(origin.dx + (pos.dx + anchor.$1 + 0.5) * cell,
        origin.dy + (pos.dy + anchor.$2 + 0.5) * cell - lift);

    if (b.axis != MoveAxis.both) {
      _drawArrow(canvas, center, b.axis == MoveAxis.horizontal);
    }
    if (b.ice > 0) {
      canvas.drawPath(
          top, Paint()..color = const Color(0x88E3F2FD));
      final tp = TextPainter(
        text: TextSpan(
            text: '${b.ice}',
            style: TextStyle(
                color: const Color(0xFF1565C0),
                fontSize: cell * 0.45,
                fontWeight: FontWeight.w900)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
    }
  }

  void _drawArrow(Canvas canvas, Offset c, bool horizontal) {
    final s = cell * 0.28, hd = cell * 0.11;
    final p = Paint()
      ..color = Colors.white.withValues(alpha: 0.9)
      ..strokeWidth = cell * 0.07
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final a = horizontal ? Offset(s, 0) : Offset(0, s);
    final n = horizontal ? Offset(0, hd) : Offset(hd, 0);
    final back = horizontal ? Offset(hd, 0) : Offset(0, hd);
    canvas.drawLine(c - a, c + a, p);
    canvas.drawLine(c + a, c + a - back + n, p);
    canvas.drawLine(c + a, c + a - back - n, p);
    canvas.drawLine(c - a, c - a + back + n, p);
    canvas.drawLine(c - a, c - a + back - n, p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
