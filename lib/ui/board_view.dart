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

  /// Direction out through the gate; zero for a crate crumbling in place.
  final Offset dir;
  double t = 0;
}

/// A bit of debris from a block bursting through its gate. Cell units.
class _Particle {
  _Particle(this.pos, this.vel, this.color, this.size);
  Offset pos, vel;
  final Color color;
  final double size;
  double life = 1;
}

const Color kFrame = Color(0xFF3D405B);
const Color kCrateColor = Color(0xFF8D93AB);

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
  final List<_Particle> _particles = [];
  final math.Random _fx = math.Random();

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
    final dt =
        _last == Duration.zero ? 0.0 : (now - _last).inMicroseconds / 1e6;
    _last = now;

    for (final e in c.exits) {
      final b = e.block;
      final (dx, dy) = e.gate?.side.dir ?? (0, 0);
      final dir = Offset(dx.toDouble(), dy.toDouble());
      _exiting.add(_Exiting(b.copy()..inner = null,
          _vis[b.id] ?? Offset(b.x.toDouble(), b.y.toDouble()), dir));
      _vis.remove(b.id);
      _burst(b, dir);
    }
    c.exits.clear();

    final k = 1 - math.exp(-dt * 28);
    for (final b in c.board.blocks) {
      final target = Offset(b.x.toDouble(), b.y.toDouble());
      final cur = _vis[b.id];
      _vis[b.id] = cur == null ? target : Offset.lerp(cur, target, k)!;
    }
    for (final e in _exiting) {
      e.t += dt * 4.5;
    }
    _exiting.removeWhere((e) => e.t >= 1);
    for (final p in _particles) {
      p.pos += p.vel * dt;
      p.vel *= math.pow(0.04, dt).toDouble(); // drag
      p.life -= dt * 1.8;
    }
    _particles.removeWhere((p) => p.life <= 0);
    c.tick(dt);
    setState(() {});
  }

  /// Debris from every cell of [b], thrown out along [dir] (or in all
  /// directions for a crate).
  void _burst(Block b, Offset dir) {
    final color = b.isCrate ? kCrateColor : kPalette[b.color];
    for (final (cx, cy) in b.absCells) {
      for (var i = 0; i < 5; i++) {
        final spread = Offset(_fx.nextDouble() - 0.5, _fx.nextDouble() - 0.5);
        final vel = dir == Offset.zero
            ? spread * 7
            : dir * (4 + _fx.nextDouble() * 5) + spread * 4;
        _particles.add(_Particle(Offset(cx + 0.5, cy + 0.5) + spread * 0.6, vel,
            color, 0.12 + _fx.nextDouble() * 0.12));
      }
    }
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
      final cell = math.min(
          box.maxWidth / (board.w + 0.9), box.maxHeight / (board.h + 0.9));
      _cell = cell;
      final size = Size(board.w * cell, board.h * cell);
      // Sit near the top of the space (just clear of the gate bars) rather
      // than centered, so tall screens don't leave a gap above the board.
      final spare = box.maxHeight - size.height;
      _origin = Offset((box.maxWidth - size.width) / 2,
          math.min(spare / 2, cell * 0.45 + spare * 0.12));
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) {
          final (x, y) = _cellAt(d.localPosition);
          c.tapCell(x, y);
        },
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
            particles: _particles,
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
    required this.particles,
    required this.cell,
    required this.origin,
    required this.dragging,
  });

  final Board board;
  final Map<int, Offset> vis;
  final List<_Exiting> exiting;
  final List<_Particle> particles;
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
        Paint()..color = kFrame);
    canvas.drawRRect(
        RRect.fromRectAndRadius(inner, Radius.circular(cell * 0.12)),
        Paint()..color = const Color(0xFF242638));
    final dot = Paint()..color = const Color(0xFF2F3247);
    for (var y = 0; y < board.h; y++) {
      for (var x = 0; x < board.w; x++) {
        final r = Rect.fromLTWH(
                origin.dx + x * cell, origin.dy + y * cell, cell, cell)
            .deflate(cell * 0.06);
        canvas.drawRRect(
            RRect.fromRectAndRadius(r, Radius.circular(cell * 0.12)), dot);
      }
    }

    // Walls. Ones touching the edge take the frame's color so the board
    // outline itself looks cut away; interior ones are dark pillars.
    final wall = Paint()..color = const Color(0xFF14151F);
    final frame = Paint()..color = kFrame;
    for (final (x, y) in board.walls) {
      final r =
          Rect.fromLTWH(origin.dx + x * cell, origin.dy + y * cell, cell, cell);
      final edge = x == 0 || y == 0 || x == board.w - 1 || y == board.h - 1;
      if (edge) {
        canvas.drawRect(r.inflate(0.5), frame);
      } else {
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                r.deflate(cell * 0.04), Radius.circular(cell * 0.14)),
            wall);
      }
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
      final rr = RRect.fromRectAndRadius(r, Radius.circular(gateT * 0.4));
      canvas.drawRRect(rr, Paint()..color = kPalette[g.color]);
      if (g.lock > 0) {
        // Iced over, with the number of exits still needed to open it.
        canvas.drawRRect(rr, Paint()..color = const Color(0x80E3F2FD));
        _label(
            canvas, '${g.lock}', r.center, cell * 0.34, const Color(0xFF1565C0),
            pill: true);
      }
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

    // Leaving blocks shoot out through their gate, clipped at the edge;
    // crates shrink away in place.
    if (exiting.isNotEmpty) {
      canvas.save();
      canvas.clipRect(inner);
      for (final e in exiting) {
        final end = Offset(e.block.x * 1.0, e.block.y * 1.0);
        if (e.dir == Offset.zero) {
          final c =
              origin + (end + Offset(e.block.w / 2, e.block.h / 2)) * cell;
          canvas.save();
          canvas.translate(c.dx, c.dy);
          canvas.scale(1 - e.t);
          canvas.translate(-c.dx, -c.dy);
          _drawBlock(canvas, e.block, end);
          canvas.restore();
          continue;
        }
        final settle = Offset.lerp(e.from, end, math.min(1, e.t * 4))!;
        final reach = (e.block.w * e.dir.dx.abs() + e.block.h * e.dir.dy.abs());
        _drawBlock(canvas, e.block, settle + e.dir * (e.t * (reach + 0.5)));
      }
      canvas.restore();
    }

    for (final p in particles) {
      final c = origin + p.pos * cell;
      final sz = p.size * cell * (0.5 + 0.5 * p.life);
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(center: c, width: sz, height: sz),
              Radius.circular(sz * 0.3)),
          Paint()..color = p.color.withValues(alpha: p.life.clamp(0, 1)));
    }
  }

  void _label(
      Canvas canvas, String text, Offset center, double size, Color color,
      {bool pill = false}) {
    final tp = TextPainter(
      text: TextSpan(
          text: text,
          style: TextStyle(
              color: color, fontSize: size, fontWeight: FontWeight.w900)),
      textDirection: TextDirection.ltr,
    )..layout();
    if (pill) {
      final r = Rect.fromCenter(
          center: center,
          width: math.max(tp.width + size * 0.6, tp.height),
          height: tp.height);
      canvas.drawRRect(
          RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)),
          Paint()..color = Colors.white);
    }
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  void _drawCrate(Canvas canvas, Block b, Offset pos) {
    final r = Rect.fromLTWH(origin.dx + pos.dx * cell,
            origin.dy + pos.dy * cell, b.w * cell, b.h * cell)
        .deflate(cell * 0.07);
    final rr = RRect.fromRectAndRadius(r, Radius.circular(cell * 0.2));
    canvas.drawRRect(rr.shift(Offset(0, cell * 0.08)),
        Paint()..color = const Color(0xFF5A5F78));
    canvas.drawRRect(rr, Paint()..color = kCrateColor);
    // Diagonal hatching marks it as an obstacle rather than a block.
    canvas.save();
    canvas.clipRRect(rr);
    final hatch = Paint()
      ..color = const Color(0x33000000)
      ..strokeWidth = cell * 0.08;
    for (var d = -r.height; d < r.width; d += cell * 0.35) {
      canvas.drawLine(Offset(r.left + d, r.bottom),
          Offset(r.left + d + r.height, r.top), hatch);
    }
    canvas.restore();
    if (b.ice > 0) {
      _label(canvas, '${b.ice}', r.center, cell * 0.6, Colors.white);
    }
  }

  void _drawBlock(Canvas canvas, Block b, Offset pos,
      {bool lifted = false, bool inset = false}) {
    if (b.isCrate) return _drawCrate(canvas, b, pos);
    final cells = b.cells.toSet();
    final m = cell * (inset ? 0.2 : 0.07);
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
    final dark =
        hsl.withLightness((hsl.lightness - 0.18).clamp(0, 1)).toColor();
    final light =
        hsl.withLightness((hsl.lightness + 0.12).clamp(0, 1)).toColor();
    final bounds = path.getBounds();

    final lift = lifted ? cell * 0.06 : 0.0;
    canvas.drawPath(path.shift(Offset(0, cell * (inset ? 0.05 : 0.08))),
        Paint()..color = dark);
    final top = path.shift(Offset(0, -lift));
    if (inset) {
      // Inner pieces: flat color with a dark rim so the hue reads clearly
      // against the outer block.
      canvas.drawPath(top, Paint()..color = base);
      // Union the per-cell shapes so the rim traces only the outside edge.
      var outline = Path();
      for (final m in top.computeMetrics()) {
        outline = Path.combine(
            PathOperation.union, outline, m.extractPath(0, m.length)..close());
      }
      canvas.drawPath(
          outline,
          Paint()
            ..color = dark
            ..style = PaintingStyle.stroke
            ..strokeWidth = cell * 0.05);
    } else {
      canvas.drawPath(
          top,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [light, base],
            ).createShader(bounds));
    }

    // Badge on the cell closest to the block's centre, avoiding cells
    // covered by an inner block where possible.
    final inn = b.inner;
    final covered = {
      if (inn != null)
        for (final (cx, cy) in inn.cells) (cx + inn.x, cy + inn.y)
    };
    final open = b.cells.where((c) => !covered.contains(c)).toList();
    final pool = open.isEmpty ? b.cells : open;
    final avg = pool.fold(
            Offset.zero, (Offset s, c) => s + Offset(c.$1 + 0.5, c.$2 + 0.5)) /
        pool.length.toDouble();
    final anchor = pool.reduce((p, q) {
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
      canvas.drawPath(top, Paint()..color = const Color(0x88E3F2FD));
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

    // A block riding inside this one, drawn last so ice doesn't wash it out.
    if (inn != null) {
      _drawBlock(
          canvas, inn, pos + Offset(inn.x.toDouble(), inn.y - lift / cell),
          inset: true);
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
