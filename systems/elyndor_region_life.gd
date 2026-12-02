# Elyndor's regional director: habitat-aware wildlife and a persistent field-to-depths journal.
# Keeps the first-region loop connected without replacing the existing quest, inventory,
# profession, settlement, or dungeon systems.
extends Node

const JOURNAL_KEY := "elyndor_field_journal"
const MAX_WILDLIFE := 22
const SPAWN_INTERVAL := 18.0
# Coarse wildlife cells cap local density independently of the global cap, so
# entering a new biome populates that habitat instead of dumping the whole
# allowance around the player. Species, budgets and biome tables live in
# BiomeProfiles and are shared with chunk dressing and ambient life.
const CELL_SIZE := 96.0
const MAX_PER_CELL := 4
const POOL_LIMIT := 12
const POOL_PER_KIND := 3

var _terrain: TerrainNoise
var _spawn_clock := 0.0
var _journal: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _last_region := ""
var _pool: Dictionary = {}
var _pooled_total := 0
var _cell_counts: Dictionary = {}

func _ready() -> void:
    add_to_group("elyndor_region_life")
    _terrain = TerrainNoise.new(GameManager.world_seed)
    _rng.seed = GameManager.world_seed + 91827
    var saved: Variant = PlayerData.stats.get(JOURNAL_KEY, {})
    _journal = saved.duplicate(true) if saved is Dictionary else {}
    for key in ["harvested", "hunted", "fished", "crafted", "regions_seen", "dungeon_floors"]:
        if not _journal.has(key): _journal[key] = 0
    for key in ["harvested_items", "hunted_species", "fish_caught", "crafted_items", "regions", "discoveries"]:
        if not (_journal.get(key, {}) is Dictionary):
            _journal[key] = {}
    if not (_journal.get("leads") is Array):
        _journal["leads"] = []
    _save_journal()
    EventBus.entity_died.connect(_on_entity_died)

func _process(delta: float) -> void:
    if GameManager.current_state != GameManager.GameState.PLAYING: return
    _spawn_clock += delta
    if _spawn_clock < SPAWN_INTERVAL: return
    _spawn_clock = 0.0
    _maintain_habitat_population()

func _save_journal() -> void:
    PlayerData.stats[JOURNAL_KEY] = _journal.duplicate(true)

func get_field_journal() -> Dictionary:
    return _journal.duplicate(true)

func record_discovery(discovery_id: String, name: String, kind: String = "landmark", clue: String = "") -> bool:
    var discoveries: Dictionary = _journal.get("discoveries", {})
    var is_new := not discoveries.has(discovery_id)
    discoveries[discovery_id] = {"name":name, "kind":kind, "clue":clue.left(220), "at":Time.get_unix_time_from_system()}
    _journal["discoveries"] = discoveries
    if is_new:
        var leads: Array = _journal.get("leads", [])
        if not clue.is_empty():
            leads.append({"name":name, "kind":kind, "clue":clue.left(220), "at":Time.get_unix_time_from_system()})
            while leads.size() > 12:
                leads.pop_front()
            _journal["leads"] = leads
        _save_journal()
        PlayerData.notify("exploration", name)
        GuildContracts.record_progress("explore", 1)
        EventBus.toast.emit("Discovery recorded: %s" % name, "discovery")
    else:
        _save_journal()
    return is_new

func record_harvest(item_id: String, amount: int = 1, resource_type: String = "") -> void:
    var gained := maxi(amount, 1)
    _journal["harvested"] = int(_journal.get("harvested", 0)) + gained
    var by_item: Dictionary = _journal.get("harvested_items", {})
    by_item[item_id] = int(by_item.get(item_id, 0)) + gained
    _journal["harvested_items"] = by_item
    # PlayerData.add_item() already reports successful collection to quests.
    # Do not notify again here or one harvest advances collect objectives twice.
    _save_journal()
    if is_instance_valid(GuildContracts):
        GuildContracts.record_progress("gather", gained, "", resource_type)
    _check_milestones()

func record_fishing(item_id: String) -> void:
    _journal["fished"] = int(_journal.get("fished", 0)) + 1
    var catches: Dictionary = _journal.get("fish_caught", {})
    catches[item_id] = int(catches.get(item_id, 0)) + 1
    _journal["fish_caught"] = catches
    PlayerData.notify("fish", item_id, 1)
    _save_journal()
    if is_instance_valid(GuildContracts):
        GuildContracts.record_progress("fish", 1)
    _check_milestones()

func record_crafting(item_id: String, amount: int = 1) -> void:
    var made := maxi(amount, 1)
    _journal["crafted"] = int(_journal.get("crafted", 0)) + made
    var recipes: Dictionary = _journal.get("crafted_items", {})
    recipes[item_id] = int(recipes.get(item_id, 0)) + made
    _journal["crafted_items"] = recipes
    _save_journal()
    if is_instance_valid(GuildContracts):
        GuildContracts.record_progress("craft", made)
    _check_milestones()

func record_dungeon_floor(floor_number: int) -> void:
    var previous := int(_journal.get("dungeon_floors", 0))
    _journal["dungeon_floors"] = maxi(previous, floor_number)
    _save_journal()
    if floor_number > previous and is_instance_valid(GuildContracts):
        GuildContracts.record_progress("dungeon", 1)

func _on_entity_died(entity: Node) -> void:
    if entity == null or not is_instance_valid(entity): return
    # Only count hostile creatures/monsters. Other entities may emit the shared
    # death signal for scripted cleanup and must not inflate hunting milestones.
    if not entity.is_in_group("enemy"):
        return
    _journal["hunted"] = int(_journal.get("hunted", 0)) + 1
    var species := str(entity.name)
    for property_info in entity.get_property_list():
        if str(property_info.get("name", "")) == "monster_id":
            species = str(entity.get("monster_id"))
            break
    var hunted: Dictionary = _journal.get("hunted_species", {})
    hunted[species] = int(hunted.get(species, 0)) + 1
    _journal["hunted_species"] = hunted
    _save_journal()
    _check_milestones()

func on_region_discovered(region_name: String) -> void:
    _journal["regions_seen"] = int(_journal.get("regions_seen", 0)) + 1
    _last_region = region_name
    var discovered: Dictionary = _journal.get("regions", {})
    discovered[region_name] = true
    _journal["regions"] = discovered
    _save_journal()
    if is_instance_valid(GuildContracts):
        GuildContracts.record_progress("explore", 1)
    EventBus.activity.emit("Field journal updated: %s" % region_name, "exploration")
    _check_milestones()

func _check_milestones() -> void:
    var flags: Dictionary = _journal.get("milestones", {})
    var checks := [
        {"id":"field_hand", "title":"Field Hand", "ok":int(_journal.get("harvested", 0)) >= 8, "detail":"Gather 8 regional resources"},
        {"id":"stalker", "title":"Heartlands Stalker", "ok":int(_journal.get("hunted", 0)) >= 5, "detail":"Hunt 5 creatures or monsters"},
        {"id":"angler", "title":"Waterside Regular", "ok":int(_journal.get("fished", 0)) >= 3, "detail":"Land 3 fish"},
        {"id":"artisan", "title":"Practical Artisan", "ok":int(_journal.get("crafted", 0)) >= 5, "detail":"Craft 5 items"},
        {"id":"wayfarer", "title":"Elyndor Wayfarer", "ok":int(_journal.get("regions_seen", 0)) >= 4, "detail":"Discover 4 regions"}
    ]
    for milestone in checks:
        var id: String = str(milestone.get("id", ""))
        if bool(milestone.get("ok", false)) and not bool(flags.get(id, false)):
            flags[id] = true
            EventBus.toast.emit("Field milestone: %s" % milestone.get("title", "Field milestone"), "levelup")
            EventBus.activity.emit("%s — %s" % [milestone.get("title", "Field milestone"), milestone.get("detail", "")], "journal")
    _journal["milestones"] = flags
    _save_journal()

func get_expedition_readiness() -> Dictionary:
    var milestones: Dictionary = _journal.get("milestones", {})
    var score := 0
    for id in ["field_hand", "stalker", "angler", "artisan", "wayfarer"]:
        if bool(milestones.get(id, false)): score += 1
    return {"score":score, "out_of":5, "recommended":score >= 3,
        "message":"Ready for a prepared expedition" if score >= 3 else "Explore, hunt, fish and craft before descending"}

func _maintain_habitat_population() -> void:
    var player: Node3D = GameManager.player
    if player == null or not is_instance_valid(player) or get_tree().current_scene == null: return
    # Manage only wildlife created by this director; authored village animals
    # remain untouched. Distant animals are parked for reuse instead of freed,
    # so roaming across a biome does not churn procedural models every tick.
    var current := get_tree().get_nodes_in_group("elyndor_spawned_wildlife")
    for animal_node in current:
        if not is_instance_valid(animal_node) or not animal_node is Critter:
            continue
        var wildlife := animal_node as Critter
        if wildlife.global_position.distance_to(player.global_position) > 105.0:
            _recycle(wildlife)
    current = get_tree().get_nodes_in_group("elyndor_spawned_wildlife")
    # Rebuild cell occupancy from live land animals so budgets follow deaths,
    # despawns and the player moving between habitats.
    _cell_counts.clear()
    var land_total := 0
    for animal_node in current:
        if not animal_node is Critter:
            continue
        land_total += 1
        var at: Vector3 = (animal_node as Node3D).global_position
        var cell := Vector2i(floori(at.x / CELL_SIZE), floori(at.z / CELL_SIZE))
        _cell_counts[cell] = int(_cell_counts.get(cell, 0)) + 1
    var pressure := LivingEcosystem.get_wildlife_pressure_at(player.global_position)
    # Unmanaged populations push more wildlife into nearby loaded habitats.
    # Hunting reduces regional pressure over subsequent simulation ticks.
    var global_cap := MAX_WILDLIFE + int(round(pressure * 24.0))
    if current.size() < global_cap:
        _maintain_aquatic_population(player, global_cap - current.size())
    if land_total >= global_cap: return
    var spawned := 0
    for attempt in range(18):
        if land_total + spawned >= global_cap or spawned >= 4: break
        var angle := _rng.randf() * TAU
        var radius := _rng.randf_range(24.0, 62.0)
        var x := player.global_position.x + cos(angle) * radius
        var z := player.global_position.z + sin(angle) * radius
        var height := _terrain.get_height(x, z)
        if height <= Constants.WATER_LEVEL + 0.6: continue
        var biome := _terrain.get_biome(x, z, height)
        var species := BiomeProfiles.creature_species(biome)
        if species.is_empty(): continue
        var cell := Vector2i(floori(x / CELL_SIZE), floori(z / CELL_SIZE))
        var cell_cap: int = mini(MAX_PER_CELL, BiomeProfiles.wildlife_budget(biome))
        if int(_cell_counts.get(cell, 0)) >= cell_cap: continue
        var kind: String = str(species[_rng.randi_range(0, species.size() - 1)])
        _spawn_creature(kind, Vector3(x, height + 0.12, z))
        _cell_counts[cell] = int(_cell_counts.get(cell, 0)) + 1
        spawned += 1


## Reuses a parked animal of the same species when possible. A parked body keeps
## its procedural model, which is the expensive part of a Critter.
func _spawn_creature(kind: String, at: Vector3) -> void:
    var animal: Critter = null
    var pool: Array = _pool.get(kind, [])
    while not pool.is_empty():
        var candidate: Variant = pool.pop_back()
        _pooled_total = maxi(0, _pooled_total - 1)
        # Save/load can free parked bodies out from under the pool; checking
        # validity first keeps `is` off a freed instance.
        if not is_instance_valid(candidate):
            continue
        if candidate is Critter:
            animal = candidate
            break
    if animal == null:
        animal = Critter.new()
        animal.kind = kind
        animal.position = at
        get_tree().current_scene.add_child(animal)
    animal.reuse_at(at)
    animal.add_to_group("elyndor_spawned_wildlife")

func _recycle(wildlife: Critter) -> void:
    if wildlife._carcass or _pooled_total >= POOL_LIMIT:
        wildlife.queue_free()
        return
    var pool: Array = _pool.get(wildlife.kind, [])
    if pool.size() >= POOL_PER_KIND:
        wildlife.queue_free()
        return
    pool.append(wildlife)
    _pool[wildlife.kind] = pool
    _pooled_total += 1
    wildlife.park()


## Small, capped schools of visible fish are created only around loaded water.
## Their long-term population remains in the regional ecology worker.
func _maintain_aquatic_population(player: Node3D, available_slots: int) -> void:
    if available_slots <= 0:
        return
    var current_fish := get_tree().get_nodes_in_group("elyndor_spawned_marine_life")
    if current_fish.size() >= 5:
        return
    var to_spawn := mini(2, mini(5 - current_fish.size(), available_slots))
    var spawned := 0
    for attempt in range(18):
        if spawned >= to_spawn:
            break
        var angle := _rng.randf() * TAU
        var radius := _rng.randf_range(18.0, 68.0)
        var x := player.global_position.x + cos(angle) * radius
        var z := player.global_position.z + sin(angle) * radius
        var bed := _terrain.get_height(x, z)
        if bed > Constants.WATER_LEVEL - 0.8:
            continue
        var water_surface := TideSystem.level_at_bed(bed)
        var fish := MarineFish.new()
        fish.is_ocean = bed < -1.2
        var spot := Vector3(x, 0.0, z)
        var temperature := float(ClimateSystem.sample_at(spot).get("temperature_c", 16.0))
        var depth := maxf(0.0, water_surface - bed)
        fish.fish_id = MarineFish.pick_species(fish.is_ocean, temperature, depth, LivingEcosystem.fish_stock_at(spot))
        fish.position = Vector3(x, water_surface - _rng.randf_range(0.35, 1.1), z)
        fish.add_to_group("elyndor_spawned_wildlife")
        fish.add_to_group("elyndor_spawned_marine_life")
        get_tree().current_scene.add_child(fish)
        spawned += 1
