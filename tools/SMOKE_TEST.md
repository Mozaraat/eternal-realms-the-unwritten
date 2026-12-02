# Eternal Realms - Smoke Test Route (roadmap M1)

Run these in order. Each step has a pass signal you can check without reading the whole log.
Godot 4.7.x is required (the project targets 4.7 with Forward+).

## 0. Static gate (no engine needed)
    python3 tools/static_check.py
Pass: prints `STATIC CHECK: pass`. Exit code 0.
Checks missing res:// files, broken autoloads, duplicate class_name, class_name hiding an autoload,
duplicate top-level functions, mixed tab/space indentation, unbalanced brackets.

## 1. Import (engine)
    godot --headless --path . --import
Pass: exits 0. Any `Parse Error` or `Failed to load` here is a blocker. Fix it before continuing.

## 2. Boot flow (engine)
    godot --headless --path . res://tools/boot_flow.tscn
Pass: output contains `FLOW main scene instantiated` and exit code is 0.

## 3. Gameplay validation (engine)
    godot --headless --path . res://tools/gameplay_validation.tscn
Pass: exit code 0 and no line starting with `VALIDATION_FAIL`.
`VALIDATION_NOTE` lines are informational.

## 4. Whole-map audit (engine)
    godot --headless --path . res://tools/probe_world_audit.tscn
Pass: a line `AUDIT_RESULT checks=N issues=0`. Any issues are listed above that line
(burial, floating NPCs, placement outside world bounds).

## 5. Performance sample (engine, optional but recommended before M2)
    godot --path . res://tools/perf_probe.tscn
Read the `PERF steady` line. Record fps and process_ms on your hardware.

## 6. Visual capture (engine, windowed; needs a display)
    godot --path . res://tools/boot_capture.tscn
    godot --path . res://tools/ui_capture.tscn
Writes PNGs to `captures/`. Open them and check the title screen and HUD toasts by eye.

## 7. Campaign: The Unwritten (engine, windowed)

A short route through the new story layer. Use a fresh character (or a save that has
not completed the campaign).

1. Start a new game. Pass: a prologue card titled "The Ledger of Everything" fades in
   over the barley field; clicking or pressing Space dismisses it; `C` opens the
   Chronicle tab with the prologue marked `now`.
2. Complete `q_arrival`. Pass: a "THE CHRONICLE RECORDS" card appears, the Chronicle tab
   shows the deed under "Recorded deeds", and Chapter One unlocks.
3. Kill the Bandit Warlord (`q_warlord`). Pass: Chapter Three unlocks and the Azure and
   Crimson envoys appear in the Elyndor plaza on the next frame.
4. Talk to both envoys (`q_two_invitations`), then open the Chronicle. Pass: "Two
   invitations" appears. Choose one sect. Pass: only that sect's follow-up quest can be
   accepted from Thoren; the other is refused.
5. Complete `q_tide_below`, take the Heart of Depths to Lira (`q_heart_of_depths`), accept
   `q_archive_seals`, and answer the three seals in the Chronicle. Pass: each correct
   answer opens a seal, the wrong answers do not, and answering all three makes
   `q_archive_seals` ready to turn in.
6. Turn in `q_archive_seals`, accept `q_margin`, and open the Chronicle. Pass: the hall of
   silver glass section appears with both final choices.
7. Choose "Refuse the Margin". Pass: the Unwritten title is granted, an ending card plays
   before the epilogue card, Chapter Seven unlocks, and Thoren offers `q_second_line`.
8. Accept `q_second_line` and walk the barley field east of Elyndor. Pass: three
   "Unwritten" villagers are present, and talking to each completes the objective.
   On a save where you accept the clean page instead, Pass: no epilogue card, no
   Unwritten villagers, and `q_second_line` is never offered.

## Known-good archive
After every pass where steps 0 to 4 all pass, zip the project (excluding `.godot/` and `captures/`)
and keep it. Name it with the date and the commit or patch note it corresponds to.

## What these steps do not prove
Passing this route means the project loads and the scripted checks succeed. It does not prove
the game is fun, that multiplayer or the backend works, or that the art is correct. Those need
the M2 playtest and the visual gate in DEVELOPMENT_ROADMAP_2026.md.
