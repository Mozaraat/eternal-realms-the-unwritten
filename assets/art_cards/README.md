# Original Elyndor art pack

The SVGs in this folder and `../items/` are generated original project artwork. They are self-contained vector assets created by `tools/generate_art_pack.py`; no external scans, third-party packs, brands, or copyrighted characters are used. You may edit and reuse them within this project.

## Pack contents

- `items/*.svg`: one 128×128 inventory icon per item definition in `data/item_db.gd`. `UIKit.item_icon()` already loads icons by item ID, so these render in inventory and equipment slots.
- `art_cards/*.svg`: eight 192×192 illustrated category references (player adventurer, NPC trader, two creature types, oak, cottage, forge prop, cultivation effect). These are accessible in the in-game Game Menu → **Art Gallery** tab.
- `terrain/terrain_micro_normal.png`: the original seamless 512×512 terrain normal map, mipmapped by Godot and used by the streamed terrain shader.

The art cards are 2D reference illustrations, not replacements for the existing runtime 3D content. Player bodies, villagers, monsters, trees, houses, props and effects in the world continue to use the project's procedural 3D systems. Replace or expand those systems with bespoke rigged meshes and animations in a later production-art phase.

To regenerate item icons and category cards after editing the item catalog:

```powershell
py -3 tools\generate_art_pack.py
```

To regenerate the terrain normal:

```powershell
py -3 tools\generate_terrain_micro_normal.py
```
