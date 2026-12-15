// Renders a few screens to PNG for a quick visual check:
//   flutter test --update-goldens test/screenshot_test.dart
// (Text shows as boxes in tests because no fonts are loaded.)
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hueslide/game/controller.dart';
import 'package:hueslide/game/generator.dart';
import 'package:hueslide/ui/board_view.dart';
import 'package:hueslide/ui/game_screen.dart';

void main() {
  for (final n in [1, 12, 40, 150]) {
    testWidgets('board level $n', (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      final c = GameController(generateLevel(n));
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              backgroundColor: const Color(0xFF1B1C2A),
              body: Padding(
                  padding: const EdgeInsets.all(12),
                  child: BoardView(controller: c)))));
      await tester.pump(const Duration(milliseconds: 100));
      await expectLater(
          find.byType(BoardView), matchesGoldenFile('goldens/level_$n.png'));
    });
  }

  testWidgets('game screen with boosters', (tester) async {
    tester.view.physicalSize = const Size(1220, 2712);
    tester.view.devicePixelRatio = 2.8125;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: GameScreen(levelNumber: 40)));
    await tester.pump(const Duration(milliseconds: 100));
    await expectLater(
        find.byType(GameScreen), matchesGoldenFile('goldens/game_40.png'));
  });
}
