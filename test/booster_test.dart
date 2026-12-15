import 'package:flutter_test/flutter_test.dart';
import 'package:hueslide/game/controller.dart';
import 'package:hueslide/game/model.dart';

Level _level() => Level(
      number: 0,
      w: 5,
      h: 5,
      walls: {},
      blocks: [
        Block(id: 0, cells: const [(0, 0)], color: 0, x: 0, y: 0),
        Block(id: 1, cells: const [(0, 0)], color: 0, x: 4, y: 4),
        Block(id: 2, cells: const [(0, 0), (1, 0)], color: 1, x: 2, y: 2),
        Block(id: 3, cells: const [(0, 0)], color: kCrate, x: 0, y: 2, ice: 9),
      ],
      gates: [Gate(Side.top, 0, 5, 0), Gate(Side.bottom, 0, 5, 1)],
      timeLimit: 60,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('hammer smashes one block and is used up', () {
    final c = GameController(_level());
    c.pickBooster(Booster.hammer);
    expect(c.pending, Booster.hammer);
    expect(c.tapCell(1, 1), isFalse, reason: 'empty cell: nothing happens');
    expect(c.tapCell(2, 2), isTrue);
    expect(c.board.blockAt(2, 2), isNull);
    expect(c.boosters[Booster.hammer], 0);
    expect(c.pending, isNull);
    c.pickBooster(Booster.hammer);
    expect(c.pending, isNull, reason: 'no uses left');
  });

  test('vacuum removes every block of the tapped color', () {
    final c = GameController(_level());
    c.pickBooster(Booster.vacuum);
    expect(c.tapCell(0, 0), isTrue);
    expect(c.board.blocks.where((b) => b.color == 0), isEmpty);
    expect(c.board.remaining, 1);
  });

  test('rocket clears the row, crates included', () {
    final c = GameController(_level());
    c.pickBooster(Booster.rocket);
    expect(c.tapCell(3, 2), isTrue);
    expect(c.board.blockAt(2, 2), isNull);
    expect(c.board.blockAt(0, 2), isNull);
    expect(c.board.remaining, 2);
  });

  test('clearing the last blocks with a booster wins', () {
    final c = GameController(_level());
    c.pickBooster(Booster.vacuum);
    c.tapCell(0, 0);
    c.pickBooster(Booster.hammer);
    c.tapCell(2, 2);
    expect(c.status, GameStatus.won);
  });

  test('freeze stops the clock for its duration', () {
    final c = GameController(_level());
    c.pickBooster(Booster.freeze);
    expect(c.status, GameStatus.playing);
    c.tick(5);
    expect(c.timeLeft, 60);
    c.tick(6); // 5 more seconds frozen, then the tick ends
    c.tick(1);
    expect(c.timeLeft, 59);
    expect(c.boosters[Booster.freeze], 0);
  });

  test('rocket cuts through a tall block, splitting it in two', () {
    final c = GameController(Level(
      number: 0,
      w: 4,
      h: 5,
      walls: {},
      blocks: [
        Block(
            id: 0,
            cells: const [(0, 0), (0, 1), (0, 2)],
            color: 0,
            x: 1,
            y: 0,
            ice: 2),
        Block(id: 1, cells: const [(0, 0)], color: 1, x: 3, y: 3),
      ],
      gates: [Gate(Side.top, 0, 4, 0), Gate(Side.bottom, 0, 4, 1)],
      timeLimit: 60,
    ));
    c.pickBooster(Booster.rocket);
    expect(c.tapCell(0, 4), isFalse, reason: 'empty row');
    expect(c.tapCell(0, 1), isTrue);
    final red = c.board.blocks.where((b) => b.color == 0).toList();
    expect(red.map((b) => (b.x, b.y, b.cells.length)).toSet(),
        {(1, 0, 1), (1, 2, 1)});
    expect(red.every((b) => b.ice == 2), isTrue, reason: 'a cut is no exit');
    expect(c.board.blockAt(1, 1), isNull);
    expect(c.board.blockAt(1, 2), isNotNull);
    expect(c.board.remaining, 3);
    expect(c.exits, isNotEmpty);
  });

  test('rocket cuts a layered block and its inner block together', () {
    final c = GameController(Level(
      number: 0,
      w: 4,
      h: 4,
      walls: {},
      blocks: [
        Block(
            id: 0,
            cells: const [(0, 0), (1, 0), (0, 1), (1, 1)],
            color: 0,
            x: 0,
            y: 0,
            inner: Block(
                id: -1, cells: const [(0, 0), (0, 1)], color: 1, x: 1, y: 0)),
      ],
      gates: [Gate(Side.top, 0, 4, 0), Gate(Side.bottom, 0, 4, 1)],
      timeLimit: 60,
    ));
    c.pickBooster(Booster.rocket);
    expect(c.tapCell(3, 1), isTrue);
    final b = c.board.blocks.single;
    expect((b.x, b.y, b.cells.length), (0, 0, 2));
    expect((b.inner!.x, b.inner!.y, b.inner!.cells.length, b.inner!.color),
        (1, 0, 1, 1));
  });
}
