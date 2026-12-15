# Genre notes: how color-block sliding puzzles play

Observed on 2026-12-14 by playing a commercial game in this genre (Color Block Jam, level 529 "very hard") on a test phone.
These notes cover game *mechanics* only. Mechanics aren't copyrightable; names, art, sound and level data are, and none of those are used here.

## Core rules (Hue Slide already has these)
- Polyomino blocks slide on a grid and stop at walls and other blocks.
- A block leaves through a border gate of its color that is at least as wide as the block.
- There's a timer per level (2:40 on the observed hard level).
- Blocks can be locked to one axis; they show ↕ / ↔ arrows.

## Seen in the reference, missing from Hue Slide
1. **Global countdowns.** Every numbered thing on the board drops by 1 each time *any* block leaves (one exit changed 14→13, 31→30, 35→34, 20→19, 9→8 all at once). Our ice blocks already work this way.
2. **Frozen gates.** Icy border segments with a counter. They're closed until the counter reaches 0.
3. **Crates.** Large, colorless, multi-cell obstacles with a counter (20 and 9 in the observed level). They disappear at 0. They're like ice, but for a plain obstacle rather than a colored block.
4. **Layered blocks.** A block of one color with a smaller block of another color inside. When the outer one leaves, the inner one stays behind as a new block.
5. **Irregular boards.** Missing corner and edge cells (walls on the border, not just inside).
6. **Star blocks.** Ordinary blocks marked with stars; clearing them collects stars. This is a progression/reward hook, not a rule change.
7. **Boosters**, offered before and during a level:
   - freeze the timer
   - rocket
   - hammer (break one block)
   - vacuum (remove all blocks of one color)

## Feel
- The exit is near-instant (under ~125 ms after the drag reaches the gate). The block bursts into particles at the gate instead of sliding out slowly.
- The board sits low on a tall portrait screen, and booster buttons fill the bottom.

## Deliberately leaving out
About ten popups and tutorials appear before the first move: events, a slot machine, leagues, a battle pass, collections, and two paid offers (one $0.99). There are also lives, coins and paid boosters.
Hue Slide has none of this: it opens straight to the puzzle.
