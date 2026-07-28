# Panda Peak — Godot 4.7 project

A small, editable one-button climbing game.

## Open the project

1. Install **Godot 4.7 Standard** (the non-.NET build is enough).
2. Open Godot's Project Manager.
3. Choose **Import**, select this folder's `project.godot`, and open it.
4. Press **F6** or **F5** to run.

## Controls

- Mouse click / screen tap / Space / Left / Right: switch side.
- Enter or Space: start / restart.
- Escape: return to the main menu.

## Where to edit things

- `scripts/game.gd` — gameplay, speed, obstacle spawning, animations, menus, particles, score saving.
- `scenes/main.tscn` — UI layout, colors, button styles, sprite nodes.
- `assets/panda_sheet.png` — six 16×16 panda animation frames.
- `assets/obstacles_sheet.png` — thorn branch, hornet nest, owl.
- `assets/bamboo_sheet.png` — seamless bamboo tiles with left/right branch variants.
- `assets/panda_sheet_preview.png` and `assets/obstacles_preview.png` — enlarged references; the game uses the small sheets.

## Sprite layout

### Panda sheet (`96×16`)

Each frame is exactly `16×16` pixels:

0. Climb A
1. Climb B
2. Climb C
3. Side-switch pose
4. Hurt
5. Dead

The right-side version is created with `flip_h`, so you only need to edit one facing direction.

### Obstacles sheet (`48×16`)

0. Thorn branch
1. Hornet nest
2. Owl

## Tuning

At the top of `scripts/game.gd`, change values such as:

- `FLIP_DURATION`
- starting `climb_speed`
- maximum speed
- `spawn_distance`
- player and obstacle positions/scales

The best score is saved to `user://panda_peak_save.cfg` when the game runs.

## Asset rights

The included pixel-art assets and code were created for this project. You may edit and use them in your own game.
