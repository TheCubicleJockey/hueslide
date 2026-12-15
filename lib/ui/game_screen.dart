import 'package:material_ui/material_ui.dart';

import '../game/controller.dart';
import '../game/generator.dart';
import '../progress.dart';
import 'board_view.dart';

class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.levelNumber});
  final int levelNumber;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late int _n = widget.levelNumber;
  late GameController _c = GameController(generateLevel(_n));
  bool _saved = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _goto(int n) {
    setState(() {
      _c.dispose();
      _n = n;
      _c = GameController(generateLevel(n));
      _saved = false;
    });
  }

  String _fmt(double s) {
    final t = s.ceil();
    return '${t ~/ 60}:${(t % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1B1C2A),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _c,
          builder: (context, _) {
            if (_c.status == GameStatus.won && !_saved) {
              _saved = true;
              Progress.complete(_n, _c.stars);
            }
            return Stack(children: [
              Column(children: [
                _topBar(context),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: BoardView(
                        key: ValueKey(_c), controller: _c),
                  ),
                ),
                _bottomBar(),
              ]),
              if (_c.paused) _overlay(_pauseCard()),
              if (_c.status == GameStatus.won) _overlay(_wonCard()),
              if (_c.status == GameStatus.lost) _overlay(_lostCard()),
            ]);
          },
        ),
      ),
    );
  }

  Widget _topBar(BuildContext context) {
    final low = _c.timeLeft < 10 && _c.status == GameStatus.playing;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
      child: Row(children: [
        IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white70)),
        Text('Level $_n',
            style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w700)),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
              color: low ? const Color(0xFFE53935) : const Color(0xFF3D405B),
              borderRadius: BorderRadius.circular(20)),
          child: Row(children: [
            const Icon(Icons.timer_outlined, size: 18, color: Colors.white),
            const SizedBox(width: 6),
            Text(_fmt(_c.timeLeft),
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontFeatures: [FontFeature.tabularFigures()],
                    fontWeight: FontWeight.w700)),
          ]),
        ),
        IconButton(
            onPressed: _c.togglePause,
            icon: Icon(_c.paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                color: Colors.white70)),
      ]),
    );
  }

  Widget _bottomBar() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          _pill(Icons.undo_rounded, 'Undo', _c.canUndo ? _c.undo : null),
          _pill(Icons.refresh_rounded, 'Restart', _c.reset),
        ]),
      );

  Widget _pill(IconData icon, String label, VoidCallback? onTap) =>
      FilledButton.tonalIcon(
        onPressed: onTap,
        icon: Icon(icon),
        label: Text(label),
        style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14)),
      );

  Widget _overlay(Widget card) => Positioned.fill(
        child: ColoredBox(
          color: Colors.black54,
          child: Center(child: card),
        ),
      );

  Widget _card(List<Widget> children) => Card(
        color: const Color(0xFF2B2D42),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 28, 32, 24),
          child: Column(mainAxisSize: MainAxisSize.min, children: children),
        ),
      );

  static const _title = TextStyle(
      color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800);

  Widget _pauseCard() => _card([
        const Text('Paused', style: _title),
        const SizedBox(height: 20),
        FilledButton(onPressed: _c.togglePause, child: const Text('Resume')),
      ]);

  Widget _wonCard() => _card([
        const Text('Cleared!', style: _title),
        const SizedBox(height: 12),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(
              3,
              (i) => Icon(Icons.star_rounded,
                  size: 48,
                  color: i < _c.stars
                      ? const Color(0xFFFDD835)
                      : Colors.white24)),
        ),
        const SizedBox(height: 8),
        Text('${_c.moves} moves · ${_fmt(_c.timeLeft)} left',
            style: const TextStyle(color: Colors.white70)),
        const SizedBox(height: 20),
        Row(mainAxisSize: MainAxisSize.min, children: [
          TextButton(onPressed: _c.reset, child: const Text('Replay')),
          const SizedBox(width: 12),
          FilledButton(
              onPressed: () => _goto(_n + 1), child: const Text('Next level')),
        ]),
      ]);

  Widget _lostCard() => _card([
        const Text("Time's up", style: _title),
        const SizedBox(height: 8),
        Text('${_c.board.blocks.length} blocks left',
            style: const TextStyle(color: Colors.white70)),
        const SizedBox(height: 20),
        FilledButton(onPressed: _c.reset, child: const Text('Try again')),
      ]);
}
