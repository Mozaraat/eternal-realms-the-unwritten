# Eternal Realms - Launch Checklist

Status: NOT runtime-tested. The Phase 7 audit and this pass were static checks only.
No Godot engine was available when these changes were made.

## Changes in this pass
- Spawn fix: spawn/respawn height uses the live terrain (GameManager.spawn_position).
  Applied to main.gd, player.gd (fall rescue + respawn) and mmorpg_network.gd (online respawn).
- GameServices autoload (systems/game_services.gd): Esc pause menu (when the mouse is free),
  saved settings (volume, mouse sensitivity, fullscreen), 5-minute autosave (offline only),
  save on window close and on quit. F10 remains the graphics-quality toggle.
- export_presets.cfg: Windows, Linux, macOS. backend/, tools/, captures/, docs/ and notes are excluded.
- config/version set to 0.1.0.
- build.sh / build.bat: one-command import, startup log, and export.

## Known, not yet fixed
- Some other systems still build a fresh TerrainNoise for height checks (e.g. fishing in
  mmorpg_network.gd). Those are not spawn bugs; migrate them to GameManager.ground_height() in a later pass.

## You must do (needs the Godot editor)
1. Use Godot 4.7 (project.godot says 4.7). Install matching export templates.
2. Run ./build.sh (or build.bat). Send build/startup_log.txt and any errors.
3. Play-test: new game, move, farm, fish, build, fight, die/respawn, save, quit, continue.
4. Test the pause menu: resume, sliders, fullscreen, save, quit to title.
5. Set the real company name and bundle identifier in export_presets.cfg.
6. Replace icon.svg with your icon; add a boot splash (Project Settings > Application > Boot Splash).
7. Test the exported executable on a clean machine.

## Only if shipping online multiplayer
- Deploy backend/ (see backend/deploy docs), set real secrets, replace the 127.0.0.1 default
  in the multiplayer panel, and run a two-client test.

## Build
- Linux/macOS: GODOT=/path/to/godot ./build.sh
- Windows: set GODOT to your Godot executable, then run build.bat
