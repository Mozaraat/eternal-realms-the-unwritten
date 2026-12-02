# Global constants - keep magic numbers out of logic
class_name Constants
extends Object

# Player
const PLAYER_WALK_SPEED: float = 4.5
const PLAYER_JUMP_VELOCITY: float = 5.5
const PLAYER_GRAVITY: float = 9.80665

# Aging
const STARTING_AGE: float = 5.0
const AGE_UP_THRESHOLD: float = 1.0  # Every full year triggers events

# Combat — tuned for first-hour readability (hits land, death is rare if careful)
const BASE_MELEE_DAMAGE: float = 14.0
const ATTACK_COOLDOWN: float = 0.58
const ATTACK_RANGE: float = 2.7

# Economy — early game not flooded with gold
const STARTING_GOLD: int = 18
const QUEST_GOLD_SCALE: float = 0.9
const VENDOR_BUY_MULT: float = 1.0
const VENDOR_SELL_MULT: float = 0.45
const REPAIR_GOLD_PER_DUR: float = 0.35

# World
const CHUNK_SIZE: int = 64
const CHUNK_RES: int = 40         # quads per chunk side (1.6 m per quad)
const RENDER_DISTANCE: int = 4     # chunks in each direction
const WATER_LEVEL: float = 0.0

# The world is always already ancient. A brand-new save begins this many days
# into one continuous history — only the player has a birth date, the world never
# "starts". A multiple of the 360-day year keeps a new game in Spring.
const WORLD_EPOCH_DAY: int = 11880   # 33 years of remembered history

# Where a new game starts (south edge of Elyndor village, looking north at the plaza)
const SPAWN_XZ: Vector2 = Vector2(-25.0, -12.0)

# Rookie ground around the starting village. Nothing above a slime belongs here:
# unique beasts and bosses arrive beyond it, and hostiles will not chase a
# player who is standing inside it.
const ROOKIE_SAFE_RADIUS: float = 95.0

# Physics layers
const LAYER_WORLD: int = 1
const LAYER_PLAYER: int = 2
const LAYER_NPC: int = 4
const LAYER_CREATURE: int = 8
