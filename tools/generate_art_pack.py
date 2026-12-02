#!/usr/bin/env python3
"""Generate original, dependency-free SVG inventory icons and asset cards."""

import hashlib
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ITEM_DB = ROOT / "data" / "item_db.gd"
ITEM_DIR = ROOT / "assets" / "items"
CARD_DIR = ROOT / "assets" / "art_cards"


def colors(key: str):
    digest = hashlib.sha256(key.encode("utf-8")).digest()
    hue = int.from_bytes(digest[:2], "big") % 360
    return f"hsl({hue}, 42%, 32%)", f"hsl({(hue + 36) % 360}, 72%, 69%)"


def icon_shape(key: str, kind: str, accent: str) -> str:
    word = key.lower()
    if "potion" in word or "preserve" in word or "milk" in word:
        return f'<path d="M56 24h16v13l14 12v37a8 8 0 0 1-8 8H50a8 8 0 0 1-8-8V49l14-12z" fill="{accent}" stroke="#ead5ad" stroke-width="4"/><path d="M46 63h36" stroke="#fff1d2" stroke-width="4" opacity=".8"/><path d="M61 18h14v8H61z" fill="#c59b5c"/>'
    if any(v in word for v in ("sword", "blade", "fang", "sickle", "pickaxe", "hatchet", "rod")):
        return f'<path d="M68 17 82 31 51 66 40 56z" fill="{accent}" stroke="#f1dfbf" stroke-width="3"/><path d="m39 60 14 13-9 9-14-13z" fill="#7a5034"/><path d="m30 79 11 11-7 7-11-11z" fill="#bd9860"/>'
    if "armor" in kind or "tunic" in word or "chestplate" in word:
        return f'<path d="M39 28 51 20h26l12 8 12 18-13 9-6-8v39H38V47l-6 8-13-9z" fill="{accent}" stroke="#ead5ad" stroke-width="4" stroke-linejoin="round"/><path d="M51 22v63m26-63v63" stroke="#fff1d2" stroke-opacity=".55" stroke-width="3"/>'
    if any(v in word for v in ("flower", "herb", "petal", "orchid", "berry", "seed", "olive", "wheat", "hay")):
        return f'<path d="M64 82Q60 57 66 39" fill="none" stroke="#9abc72" stroke-width="5"/><path d="M64 66Q45 50 42 61q4 13 22 12m2-18q17-18 22-7-1 14-22 20" fill="#86a96b"/><g fill="{accent}" stroke="#f0deb5" stroke-width="2"><circle cx="65" cy="31" r="9"/><circle cx="53" cy="34" r="8"/><circle cx="75" cy="40" r="8"/><circle cx="58" cy="44" r="8"/></g><circle cx="64" cy="38" r="5" fill="#f3cf75"/>'
    if any(v in word for v in ("fish", "trout", "bass", "mackerel", "koi", "carp")):
        return f'<path d="M26 61q34-37 67 0-33 37-67 0m66 0 18-16v32z" fill="{accent}" stroke="#f1dfbf" stroke-width="4"/><circle cx="43" cy="56" r="3" fill="#15222a"/><path d="M54 43q12 18 0 36" fill="none" stroke="#fff1d2" stroke-width="3" opacity=".7"/>'
    if any(v in word for v in ("hide", "pelt", "fur", "wool")):
        return f'<path d="M34 34q12-19 25-8 13-14 23 2 19-1 17 17 12 15-2 25 3 19-18 18-15 13-27-1-20 1-17-18-14-15-1-26z" fill="{accent}" stroke="#e9d7b7" stroke-width="4"/><path d="M43 49q18-17 42 0M42 67q18 14 42 0" fill="none" stroke="#fff1d2" stroke-width="3" opacity=".65"/>'
    if any(v in word for v in ("ore", "ingot", "crystal", "shard", "pearl", "stone", "bone")):
        return f'<path d="m64 18 27 17-5 37-22 20-23-18-2-34z" fill="{accent}" stroke="#f1dfbf" stroke-width="4" stroke-linejoin="round"/><path d="m64 18 1 74m-26-38 48 1M45 74l42-39" stroke="#fff1d2" stroke-width="3" opacity=".58"/>'
    if "coin" in word or "badge" in word:
        return f'<circle cx="64" cy="61" r="35" fill="{accent}" stroke="#f3d996" stroke-width="5"/><circle cx="64" cy="61" r="25" fill="none" stroke="#fff1d2" stroke-width="3"/><path d="m64 39 6 14 15 1-11 10 4 15-14-8-14 8 4-15-11-10 15-1z" fill="#f8e8bf"/>'
    if "log" in word or "plank" in word:
        return f'<path d="M34 38q0-12 30-12t30 12v42q0 12-30 12T34 80z" fill="{accent}" stroke="#e9d7b7" stroke-width="4"/><ellipse cx="64" cy="38" rx="30" ry="12" fill="#d0a978" stroke="#f2dfbe" stroke-width="4"/><ellipse cx="64" cy="38" rx="17" ry="6" fill="none" stroke="#8c6844" stroke-width="3"/><path d="M49 52v26m15-22v28m15-29v25" stroke="#fff1d2" stroke-width="3" opacity=".45"/>'
    return f'<path d="M64 22 90 38v31L64 88 38 73V43z" fill="{accent}" stroke="#ead5ad" stroke-width="4"/><path d="m38 43 26 15 26-20M64 58v30" fill="none" stroke="#fff1d2" stroke-width="3" opacity=".7"/>'


def svg_art(key: str, kind: str) -> str:
    base, accent = colors(key)
    title = key.replace("_", " ").title()
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128">
<title>{title}</title><defs><linearGradient id="bg" x2="0" y2="1"><stop stop-color="{base}"/><stop offset="1" stop-color="#111820"/></linearGradient><radialGradient id="glow"><stop stop-color="{accent}" stop-opacity=".38"/><stop offset="1" stop-color="{accent}" stop-opacity="0"/></radialGradient></defs>
<rect x="3" y="3" width="122" height="122" rx="18" fill="url(#bg)" stroke="#d7bd8a" stroke-width="2"/><circle cx="64" cy="57" r="48" fill="url(#glow)"/><path d="M15 102h98" stroke="#ead5ad" stroke-opacity=".22" stroke-width="2"/>{icon_shape(key, kind, accent)}
<text x="64" y="116" fill="#f2e7d0" font-family="serif" font-size="9" letter-spacing="1.1" text-anchor="middle">{title[:18]}</text></svg>'''


def card(key: str, silhouette: str, caption: str):
    base, accent = colors(key)
    common = 'stroke="#e9d7b7" stroke-width="5" stroke-linejoin="round"'
    art = {
        "character": f'<path d="M64 27a15 15 0 1 0 0-30 15 15 0 0 0 0 30M38 43q26-16 52 0l8 49H30z" transform="translate(0 10)" fill="{accent}" {common}/><path d="m42 45-18 42m62-42 18 42" stroke="#9b7049" stroke-width="7"/>',
        "npc": f'<path d="M64 24a14 14 0 1 0 0-28 14 14 0 0 0 0 28M35 42q29-18 58 0l8 43H27z" transform="translate(0 12)" fill="{accent}" {common}/><path d="M43 53h42M52 24l12 12 12-12" fill="none" stroke="#ead5ad" stroke-width="4"/>',
        "monster": f'<path d="M27 72 35 38l22 10 7-23 13 23 21-10 8 35-20 20H43z" fill="{accent}" {common}/><circle cx="50" cy="64" r="5" fill="#fff1d2"/><circle cx="79" cy="64" r="5" fill="#fff1d2"/><path d="m55 79 9 7 9-7" fill="none" stroke="#201b1a" stroke-width="4"/>',
        "tree": f'<path d="M58 90h12V62H58z" fill="#9b7049"/><path d="m64 15 29 38H77l23 24H28l23-24H35z" fill="{accent}" {common}/><circle cx="49" cy="48" r="10" fill="#fff1d2" opacity=".2"/>',
        "house": f'<path d="M25 57 64 24l39 33v39H25z" fill="#d9c7a6" {common}/><path d="M17 59 64 17l47 42-7 8-40-35-40 35z" fill="{accent}" {common}/><path d="M54 69h20v27H54z" fill="#563a2b"/><rect x="33" y="65" width="13" height="14" fill="#8fc2c0"/>',
        "prop": f'<path d="M35 36h58v59H35z" fill="{accent}" {common}/><path d="M29 36 42 22h45l13 14M47 48v36m17-36v36m17-36v36" fill="none" stroke="#f0dfc2" stroke-width="5"/>',
        "effect": f'<path d="m64 17 10 29 28-14-17 27 25 15-32 1 2 31-16-26-17 25 4-31-32-3 27-14-15-28 27 16z" fill="{accent}" stroke="#fff1d2" stroke-width="4"/>',
    }[silhouette]
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="192" height="192" viewBox="0 0 128 128"><title>{caption}</title><defs><linearGradient id="bg" x2="0" y2="1"><stop stop-color="{base}"/><stop offset="1" stop-color="#111820"/></linearGradient></defs><rect x="3" y="3" width="122" height="122" rx="18" fill="url(#bg)" stroke="#d7bd8a" stroke-width="2"/><circle cx="64" cy="62" r="47" fill="{accent}" opacity=".18"/>{art}<path d="M16 105h96" stroke="#ead5ad" opacity=".3"/><text x="64" y="117" fill="#f2e7d0" font-family="serif" font-size="8" letter-spacing=".8" text-anchor="middle">{caption}</text></svg>'''


def main():
    ITEM_DIR.mkdir(parents=True, exist_ok=True)
    source = ITEM_DB.read_text(encoding="utf-8")
    item_ids = re.findall(r'^\s*"([^"]+)": \{"name":', source, re.MULTILINE)
    for item_id in item_ids:
        ITEM_DIR.joinpath(item_id + ".svg").write_text(svg_art(item_id, "item"), encoding="utf-8")

    cards = {
        "adventurer": ("character", "Elyndor Adventurer"),
        "village_trader": ("npc", "Village Trader"),
        "forest_guardian": ("monster", "Forest Guardian"),
        "cave_slime": ("monster", "Cave Slime"),
        "heartland_oak": ("tree", "Heartland Oak"),
        "elyndor_cottage": ("house", "Elyndor Cottage"),
        "blacksmith_forge": ("prop", "Blacksmith Forge"),
        "cultivation_burst": ("effect", "Cultivation Burst"),
    }
    CARD_DIR.mkdir(parents=True, exist_ok=True)
    for key, (shape, caption) in cards.items():
        CARD_DIR.joinpath(key + ".svg").write_text(card(key, shape, caption), encoding="utf-8")
    print(f"Generated {len(item_ids)} integrated item icons and {len(cards)} category art cards.")


if __name__ == "__main__":
    main()
