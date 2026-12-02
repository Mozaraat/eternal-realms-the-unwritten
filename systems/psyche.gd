# Psyche - an inner life for every NPC and monster.
#
# Each individual gets its own temperament (so no two wolves or villagers are
# alike), emotions that rise and fall with what happens to them, a pool of
# willpower that lets them hold a course under pressure until it breaks, and a
# choose() that scores what they could do from how they feel rather than from a
# fixed script. The freedom to defy their own routine or instinct is part of the
# scoring: a brave, resolute guard holds the line when a timid one runs, and a
# grieving villager may skip work to sit alone.
#
# This class is pure state and arithmetic. The NPC and monster scripts feed it
# events (on_hurt, on_ally_died, on_kindness...) and ask it what to do.
extends RefCounted
class_name Psyche

# archetype -> [bravery, aggression, sociability, curiosity, resolve, compassion]
const ARCHETYPES := {
	"civilian": [0.35, 0.20, 0.70, 0.50, 0.45, 0.60],
	"merchant": [0.40, 0.25, 0.80, 0.40, 0.55, 0.40],
	"guard": [0.80, 0.50, 0.50, 0.30, 0.80, 0.50],
	"child": [0.20, 0.15, 0.80, 0.90, 0.20, 0.60],
	"elder": [0.40, 0.10, 0.60, 0.30, 0.85, 0.70],
	"predator": [0.65, 0.80, 0.50, 0.40, 0.50, 0.10],
	"beast": [0.50, 0.50, 0.30, 0.40, 0.45, 0.10],
	"herd": [0.20, 0.20, 0.60, 0.40, 0.30, 0.20],
	"humanoid_foe": [0.50, 0.65, 0.50, 0.40, 0.60, 0.20],
	"construct": [0.95, 0.50, 0.10, 0.20, 0.95, 0.00],
	"boss": [0.95, 0.70, 0.20, 0.30, 0.95, 0.10],
}

const EMOTION_THRESHOLD := 0.35

# Temperament (fixed per individual).
var bravery: float = 0.5
var aggression: float = 0.5
var sociability: float = 0.5
var curiosity: float = 0.5
var resolve: float = 0.5
var compassion: float = 0.5

# Emotions (0..1, change with events and fade back to temperament).
var fear: float = 0.0
var anger: float = 0.0
var joy: float = 0.2
var sadness: float = 0.0
var interest: float = 0.0

# Willpower: the strength to keep going against fear, pain or temptation.
var will: float = 0.7
var trust_player: float = 0.5
var archetype: String = "beast"

# What this individual thinks of the player, built from what the player did.
const MAX_DEEDS := 12
var affection: float = 0.0
var grudge: float = 0.0
var deeds: Array = []

var _broken_for: float = 0.0
var _rng := RandomNumberGenerator.new()
var _last_choice: String = ""

static func create(seed_text: String, archetype_name: String) -> Psyche:
	var p := Psyche.new()
	p.archetype = archetype_name if ARCHETYPES.has(archetype_name) else "beast"
	var base: Array = ARCHETYPES[p.archetype]
	p._rng.seed = absi(seed_text.hash())
	p.bravery = clampf(float(base[0]) + p._spread(), 0.02, 0.99)
	p.aggression = clampf(float(base[1]) + p._spread(), 0.02, 0.99)
	p.sociability = clampf(float(base[2]) + p._spread(), 0.02, 0.99)
	p.curiosity = clampf(float(base[3]) + p._spread(), 0.02, 0.99)
	p.resolve = clampf(float(base[4]) + p._spread(), 0.02, 0.99)
	p.compassion = clampf(float(base[5]) + p._spread(), 0.0, 0.99)
	p.joy = 0.1 + p.sociability * 0.25
	p.will = p.will_cap()
	return p

func _spread() -> float:
	return (_rng.randf() - 0.5) * 0.4

## The most willpower this individual can hold at once.
func will_cap() -> float:
	return 0.4 + 0.6 * resolve

# --- Events ------------------------------------------------------------------------

## `damage_frac` is the share of max health just lost; `hp_ratio` the health left.
func on_hurt(damage_frac: float, hp_ratio: float) -> void:
	fear = clampf(fear + damage_frac * (1.3 - bravery * 0.7) + (0.18 if hp_ratio < 0.35 else 0.0), 0.0, 1.0)
	anger = clampf(anger + damage_frac * (0.6 + aggression) + 0.05, 0.0, 1.0)
	will = clampf(will - damage_frac * 0.6 * (1.0 - resolve * 0.6) - 0.02, 0.0, 1.0)
	joy = clampf(joy - 0.25, 0.0, 1.0)

func on_ally_died() -> void:
	fear = clampf(fear + 0.28 * (1.0 - bravery * 0.5), 0.0, 1.0)
	sadness = clampf(sadness + 0.3 * sociability, 0.0, 1.0)
	anger = clampf(anger + 0.22 * aggression * (0.5 + compassion), 0.0, 1.0)
	will = clampf(will - 0.10 * (1.0 - resolve * 0.5), 0.0, 1.0)

func on_witness_violence() -> void:
	fear = clampf(fear + 0.12 * (1.0 - bravery * 0.6), 0.0, 1.0)
	anger = clampf(anger + 0.08 * compassion, 0.0, 1.0)

## A hostile thing is close. Small bump; call at a modest rate.
func on_threat(distance: float, reach: float) -> void:
	if distance > reach:
		return
	var closeness: float = 1.0 - clampf(distance / maxf(reach, 0.1), 0.0, 1.0)
	fear = clampf(fear + closeness * 0.06 * (1.0 - bravery * 0.7), 0.0, 1.0)

func on_kindness(amount: float) -> void:
	joy = clampf(joy + amount, 0.0, 1.0)
	fear = clampf(fear - amount * 0.5, 0.0, 1.0)
	sadness = clampf(sadness - amount * 0.4, 0.0, 1.0)
	trust_player = clampf(trust_player + amount * 0.5, 0.0, 1.0)

## Records something the player did that this individual saw or felt. Positive
## weights build fondness and trust; negative ones build a grudge and fear.
func remember_deed(kind: String, weight: float) -> void:
	weight = clampf(weight, -1.0, 1.0)
	deeds.append({"kind": kind, "weight": snappedf(weight, 0.01)})
	while deeds.size() > MAX_DEEDS:
		deeds.pop_front()
	if weight >= 0.0:
		affection = clampf(affection + weight * 0.35, 0.0, 1.0)
		grudge = clampf(grudge - weight * 0.25, 0.0, 1.0)
		on_kindness(weight * 0.4)
	else:
		var harm: float = -weight
		grudge = clampf(grudge + harm * 0.4, 0.0, 1.0)
		affection = clampf(affection - harm * 0.3, 0.0, 1.0)
		trust_player = clampf(trust_player - harm * 0.45, 0.0, 1.0)
		fear = clampf(fear + harm * 0.25 * (1.0 - bravery * 0.6), 0.0, 1.0)
		anger = clampf(anger + harm * 0.3 * (0.5 + aggression), 0.0, 1.0)

## How they regard the player: hostile, wary, neutral, friendly or devoted.
func attitude() -> String:
	if grudge >= 0.7 and grudge > affection:
		return "hostile"
	if grudge >= 0.35 and grudge > affection:
		return "wary"
	if affection >= 0.7:
		return "devoted"
	if affection >= 0.35:
		return "friendly"
	return "neutral"

func on_something_new() -> void:
	interest = clampf(interest + 0.3 * curiosity, 0.0, 1.0)

# --- Time --------------------------------------------------------------------------

## `calm` is true when nothing hostile is near, which speeds recovery.
func tick(dt: float, calm: bool) -> void:
	var recover: float = 0.30 if calm else 0.08
	fear = move_toward(fear, 0.0, dt * recover)
	anger = move_toward(anger, aggression * 0.08, dt * (0.12 if calm else 0.03))
	joy = move_toward(joy, 0.1 + sociability * 0.25, dt * 0.05)
	sadness = move_toward(sadness, 0.0, dt * 0.03)
	interest = move_toward(interest, 0.0, dt * 0.08)
	grudge = move_toward(grudge, 0.0, dt * 0.0008)
	affection = move_toward(affection, 0.0, dt * 0.0002)
	will = move_toward(will, will_cap(), dt * ((0.05 + 0.05 * resolve) if calm else 0.006))
	if _broken_for > 0.0:
		_broken_for = maxf(_broken_for - dt, 0.0)
	elif will < 0.12 and fear > 0.5:
		_broken_for = 4.0 + 4.0 * (1.0 - resolve)

## Nerve broke: they cannot hold their ground until it passes.
func is_broken() -> bool:
	return _broken_for > 0.0

# --- Judgement ---------------------------------------------------------------------

## How steady they feel right now. High holds, low runs.
func nerve(hp_ratio: float, outmatched: bool = false) -> float:
	var value: float = bravery + anger * 0.5 + will * 0.5 - fear * 0.85
	if hp_ratio < 0.3:
		value -= 0.25
	if outmatched:
		value -= 0.15
	return value

## Willpower can defy instinct: a resolute individual with strength left holds a
## line that its own fear says to abandon, unless its nerve has actually broken.
func should_flee(hp_ratio: float, outmatched: bool = false) -> bool:
	if is_broken():
		return true
	if resolve > 0.7 and will > 0.5:
		return false
	return nerve(hp_ratio, outmatched) < 0.38

## Scores what they could do from how they feel, then picks the best with a little
## personal noise. `options` maps an action name to a base score. Names the model
## understands: flee, fight, freeze, hold, help, socialize, rest, wander, avoid,
## approach, follow_routine. Unknown names keep their base score.
func choose(options: Dictionary) -> String:
	var best: String = ""
	var best_score: float = -INF
	for key in options.keys():
		var name: String = str(key)
		var score: float = float(options[key]) + _desire(name)
		score += _rng.randf_range(-0.18, 0.18) * (0.6 + curiosity)
		if score > best_score:
			best_score = score
			best = name
	_last_choice = best
	return best

func last_choice() -> String:
	return _last_choice

func _desire(action: String) -> float:
	match action:
		"flee":
			return fear * 1.3 - bravery * 0.5 - will * 0.2 + (0.5 if is_broken() else 0.0)
		"fight":
			return anger * 1.0 + aggression * 0.5 + bravery * 0.4 - fear * 0.7
		"freeze":
			return fear * 0.6 * (1.0 - resolve) - bravery * 0.2
		"hold":
			return resolve * 0.5 + will * 0.3 - fear * 0.4
		"help":
			return compassion * 0.8 + sociability * 0.3 - fear * 0.6
		"socialize":
			return sociability * 0.9 + joy * 0.5 - fear - sadness * 0.3
		"rest":
			return sadness * 0.7 + (1.0 - will) * 0.5 - anger * 0.3
		"wander":
			return curiosity * 0.7 + interest * 0.5 - fear * 0.5
		"avoid":
			return fear * 0.6 - trust_player * 0.5
		"approach":
			return trust_player * 0.6 + curiosity * 0.4 - fear * 0.8
		"follow_routine":
			return 0.35 + resolve * 0.45 - sadness * 0.4 - fear * 0.3
	return 0.0

# --- Expression --------------------------------------------------------------------

func dominant() -> String:
	var best: String = "calm"
	var top: float = EMOTION_THRESHOLD
	for pair in [["fear", fear], ["anger", anger], ["sadness", sadness], ["joy", joy - 0.1]]:
		if float(pair[1]) > top:
			top = float(pair[1])
			best = str(pair[0])
	return best

## Short, speakable cue for the dominant feeling. `speaks` is true for people.
func emote(speaks: bool) -> String:
	match dominant():
		"fear":
			return "Help!" if speaks else "!"
		"anger":
			return "Enough!" if speaks else "Grr!"
		"sadness":
			return "..." 
		"joy":
			return "Ha!" if speaks else "~"
	return ""

func rage_speed() -> float:
	return 1.0 + maxf(0.0, anger - 0.6) * 0.3

## Everything that is not fixed by temperament, so a save can restore the mood.
func to_dict() -> Dictionary:
	return {
		"fear": fear, "anger": anger, "joy": joy, "sadness": sadness, "interest": interest,
		"will": will, "trust": trust_player, "affection": affection, "grudge": grudge,
		"deeds": deeds.duplicate(true),
	}

func from_dict(data: Dictionary) -> void:
	fear = clampf(float(data.get("fear", fear)), 0.0, 1.0)
	anger = clampf(float(data.get("anger", anger)), 0.0, 1.0)
	joy = clampf(float(data.get("joy", joy)), 0.0, 1.0)
	sadness = clampf(float(data.get("sadness", sadness)), 0.0, 1.0)
	interest = clampf(float(data.get("interest", interest)), 0.0, 1.0)
	will = clampf(float(data.get("will", will)), 0.0, 1.0)
	trust_player = clampf(float(data.get("trust", trust_player)), 0.0, 1.0)
	affection = clampf(float(data.get("affection", affection)), 0.0, 1.0)
	grudge = clampf(float(data.get("grudge", grudge)), 0.0, 1.0)
	deeds.clear()
	var saved: Variant = data.get("deeds", [])
	if saved is Array:
		for entry in saved:
			if entry is Dictionary and deeds.size() < MAX_DEEDS:
				deeds.append({"kind": str(entry.get("kind", "")), "weight": clampf(float(entry.get("weight", 0.0)), -1.0, 1.0)})

func summary() -> Dictionary:
	return {
		"emotion": dominant(), "fear": snappedf(fear, 0.01), "anger": snappedf(anger, 0.01),
		"joy": snappedf(joy, 0.01), "sadness": snappedf(sadness, 0.01),
		"willpower": snappedf(will, 0.01), "broken": is_broken(),
		"attitude": attitude(), "affection": snappedf(affection, 0.01), "grudge": snappedf(grudge, 0.01),
	}
