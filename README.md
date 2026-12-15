# Hue Slide

A free, open-source, ad-free color block sliding puzzle for Android.

Drag the blocks around the board. A block leaves when it slides into a gate of its own color that is at least as wide as the block. Clear the board before the timer runs out.

- **No ads, no tracking, no in-app purchases, no internet permission.** Progress stays on the device.
- **Unlimited levels.** They're generated on the device from a fixed seed, so level N is the same for everyone. Each one is checked for solvability before you see it.
- **Free undo** and restart.
- Block types: polyomino shapes, blocks locked to one axis (↔ / ↕), ice blocks that thaw as other blocks leave, and wall cells.

Inspired by the color-block-jam genre and by [sidhant947](https://github.com/sponsors/sidhant947)'s ad-free Android games.
It is not affiliated with any commercial game, and it contains none of their code or assets.

## Build

```sh
flutter pub get
flutter test                     # rules + solvability of levels 1-300
flutter build apk --split-per-abi
adb install build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

## How levels are generated

`lib/game/generator.dart`:

1. Scatter random shapes on the grid up to a target density.
2. Add gates so every block has a gate of its color that it is narrow enough to pass through.
3. Run a greedy solver: in each round, remove every block that can reach its gate while the others stay put. Removing a block never makes the board harder, so if the board empties, the level is solvable.
4. If the solver gets stuck, delete one of the stuck blocks and run it again.
5. The number of solver rounds is the level's "depth", a rough difficulty measure. Levels below the target depth are rejected.

## License

GPL-3.0-or-later
