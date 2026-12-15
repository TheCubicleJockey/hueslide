import 'package:material_ui/material_ui.dart';

import '../progress.dart';
import 'board_view.dart' show kPalette;
import 'game_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Future<void> _play(int n) async {
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => GameScreen(levelNumber: n)));
    setState(() {}); // refresh unlocks and stars
  }

  @override
  Widget build(BuildContext context) {
    final unlocked = Progress.unlocked;
    final shown = unlocked + 30;
    return Scaffold(
      backgroundColor: const Color(0xFF1B1C2A),
      body: SafeArea(
        child: CustomScrollView(slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 40, 24, 8),
              child: Column(children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final c in kPalette.take(5))
                      Container(
                        width: 18,
                        height: 18,
                        margin: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                            color: c, borderRadius: BorderRadius.circular(5)),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text('Hue Slide',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 40,
                        fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                const Text('Slide every block out through its color.',
                    style: TextStyle(color: Colors.white60)),
                const SizedBox(height: 28),
                FilledButton(
                  onPressed: () => _play(unlocked),
                  style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 48, vertical: 18),
                      textStyle: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.w700)),
                  child: Text('Play level $unlocked'),
                ),
                const SizedBox(height: 28),
              ]),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid.builder(
              itemCount: shown,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 5, mainAxisSpacing: 10, crossAxisSpacing: 10),
              itemBuilder: (context, i) {
                final n = i + 1;
                final open = n <= unlocked;
                final stars = Progress.stars(n);
                return Material(
                  color:
                      open ? const Color(0xFF3D405B) : const Color(0xFF26283A),
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: open ? () => _play(n) : null,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        open
                            ? Text('$n',
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700))
                            : const Icon(Icons.lock_rounded,
                                color: Colors.white24, size: 18),
                        if (open)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: List.generate(
                                3,
                                (s) => Icon(Icons.star_rounded,
                                    size: 12,
                                    color: s < stars
                                        ? const Color(0xFFFDD835)
                                        : Colors.white12)),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Free & open source · no ads · no tracking',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white30, fontSize: 12),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
