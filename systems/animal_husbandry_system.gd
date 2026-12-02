# Player-owned livestock with visible procedural animal actors and persistent husbandry data.
extends Node

var pens: Array[Dictionary] = []
var visual_animals: Array[Dictionary] = []
var _clock := 0.0
var _anim_clock := 0.0
var _last_simulated_day: int = -1
var _animal_sequence: int = 0

func _ready() -> void:
    add_to_group("animal_husbandry")
    var saved: Variant = PlayerData.stats.get("livestock", [])
    if saved is Array: pens.assign(saved)
    _last_simulated_day = int(PlayerData.stats.get("livestock_last_day", -1))
    _migrate_animal_records()
    call_deferred("_rebuild_animals")

func _input(event: InputEvent) -> void:
    if GameManager.input_locked or not (event is InputEventKey) or not event.pressed or event.echo: return
    if event.keycode not in [KEY_O, KEY_I, KEY_K]: return
    # Only claim these keys beside a pen; K is also the keyboard attack key.
    if _nearest_animal() < 0: return
    if event.keycode == KEY_O: feed_nearest()
    elif event.keycode == KEY_I: care_nearest()
    elif event.keycode == KEY_K: breed_nearest()
    get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
    _clock += delta
    _anim_clock += delta
    for visual in visual_animals:
        var root: Node3D = visual.get("root")
        if is_instance_valid(root):
            root.position.y = float(visual.get("base_y", root.position.y)) + sin(_anim_clock * 2.0 + float(visual.get("phase", 0.0))) * 0.025
            var legs: Array = visual.get("legs", [])
            for i in range(legs.size()):
                var leg: Node3D = legs[i]
                if is_instance_valid(leg): leg.rotation.x = sin(_anim_clock * 2.5 + float(i % 2) * PI) * 0.045
    if _clock < 60.0: return
    _clock = 0.0
    _simulate_livestock_days()
    for animal in pens:
        animal["needs"] = minf(100.0, float(animal.get("needs", 50.0)) + 8.0)
        var mature := int(animal.get("age_days", 0)) >= 180
        var healthy := float(animal.get("health", 100.0)) >= 40.0
        if mature and healthy and float(animal.get("needs", 0.0)) < 85.0:
            animal["production"] = float(animal.get("production", 0.0)) + 0.18
        if float(animal["production"]) >= 1.0:
            var product := _product_for(str(animal.get("kind", "")))
            if product != "":
                PlayerData.add_item(product, 1)
                animal["production"] = 0.0
    PlayerData.stats["livestock"] = pens.duplicate(true)
    PlayerData.stats["livestock_last_day"] = _last_simulated_day

func register_animal(kind: String, name: String = "", pen_position: Vector3 = Vector3.ZERO, settlement_id: String = "", building_id: String = "") -> void:
    if not ["chicken", "cow", "sheep", "rabbit"].has(kind): return
    var position := pen_position
    if position == Vector3.ZERO and GameManager.player: position = GameManager.player.global_position + Vector3(randf_range(-2.0,2.0),0,randf_range(-2.0,2.0))
    var record := _new_animal_record(kind, name if name != "" else kind.capitalize(), position, -1, "", "")
    record["settlement_id"] = settlement_id
    record["building_id"] = building_id
    pens.append(record)
    _spawn_animal(record)
    _save()
    EventBus.toast.emit("Added %s to your livestock." % kind, "success")

func feed_nearest() -> void:
    var idx := _nearest_animal()
    if idx < 0: EventBus.toast.emit("Build a coop or barn and register livestock first.", "info"); return
    if not PlayerData.remove_item("hay", 1): EventBus.toast.emit("You need a hay bundle to feed livestock.", "warning"); return
    pens[idx]["needs"] = maxf(0.0, float(pens[idx].get("needs",50.0)) - 35.0)
    pens[idx]["bond"] = float(pens[idx].get("bond",0.0)) + 2.0
    _save(); EventBus.toast.emit("You fill the trough and feed %s." % str(pens[idx].get("name","the animal")), "success")

func care_nearest() -> void:
    var idx := _nearest_animal()
    if idx < 0: EventBus.toast.emit("No livestock nearby. Build a coop, barn or sheep pen.", "info"); return
    pens[idx]["needs"] = maxf(0.0, float(pens[idx].get("needs",50.0)) - 18.0)
    pens[idx]["bond"] = float(pens[idx].get("bond",0.0)) + 5.0
    _save(); EventBus.toast.emit("You groom and inspect %s. Bond %.0f." % [str(pens[idx].get("name","your animal")), float(pens[idx].get("bond",0.0))], "success")

func breed_nearest() -> void:
    var idx := _nearest_animal()
    if idx < 0: EventBus.toast.emit("No livestock nearby.", "info"); return
    var kind := str(pens[idx].get("kind", ""))
    if kind == "chicken":
        EventBus.toast.emit("Chickens lay eggs; hatching requires a separate incubator system.", "info")
        return
    var partner := -1
    for i in range(pens.size()):
        if i == idx or str(pens[i].get("kind", "")) != kind:
            continue
        if str(pens[i].get("sex", "female")) == str(pens[idx].get("sex", "female")):
            continue
        if int(pens[i].get("age_days", 0)) < 365 or float(pens[i].get("health", 100.0)) < 55.0 or float(pens[i].get("needs", 100.0)) > 65.0:
            continue
        partner = i
        break
    if partner < 0:
        EventBus.toast.emit("You need a healthy adult male and female %s with adequate feed." % kind, "warning")
        return
    if str(pens[idx].get("sex", "female")) != "female":
        var swap := idx
        idx = partner
        partner = swap
    if int(pens[idx].get("pregnant_until_day", -1)) > LivingWorldSystem.get_world_day():
        EventBus.toast.emit("This animal is already expecting offspring.", "info")
        return
    if not PlayerData.spend_gold(5): EventBus.toast.emit("Breeding care costs 5 gold.", "warning"); return
    pens[idx]["pregnant_until_day"] = LivingWorldSystem.get_world_day() + _gestation_days(kind)
    pens[idx]["father_id"] = str(pens[partner].get("animal_id", ""))
    pens[idx]["mother_id"] = str(pens[idx].get("animal_id", ""))
    pens[idx]["last_breeding_day"] = LivingWorldSystem.get_world_day()
    _save()
    EventBus.toast.emit("%s is expecting a %s. Gestation has begun." % [str(pens[idx].get("name", kind)), kind], "success")

func _new_animal_record(kind: String, animal_name: String, position: Vector3, birth_day: int, mother_id: String, father_id: String) -> Dictionary:
    _animal_sequence += 1
    var sex := "female" if randf() < 0.5 else "male"
    return {
        "animal_id": "livestock_%d_%d" % [int(Time.get_unix_time_from_system()), _animal_sequence],
        "kind": kind, "name": animal_name, "sex": sex,
        "needs": 35.0 if birth_day >= 0 else 50.0, "health": 100.0,
        "bond": 0.0, "production": 0.0, "age_days": 0,
        "birth_day": birth_day, "mother_id": mother_id, "father_id": father_id,
        "pregnant_until_day": -1, "last_breeding_day": -10000,
        "x": position.x, "y": position.y, "z": position.z
    }

func _migrate_animal_records() -> void:
    var day := LivingWorldSystem.get_world_day()
    for animal in pens:
        if not animal.has("animal_id"):
            _animal_sequence += 1
            animal["animal_id"] = "livestock_legacy_%d_%d" % [day, _animal_sequence]
        if not animal.has("sex"):
            animal["sex"] = "female" if randf() < 0.5 else "male"
        if not animal.has("age_days"):
            animal["age_days"] = maxi(0, int(animal.get("age", 0)))
        if not animal.has("birth_day"):
            animal["birth_day"] = day - int(animal.get("age_days", 0))
        if not animal.has("health"):
            animal["health"] = 100.0
        if not animal.has("settlement_id"):
            animal["settlement_id"] = PlayerBusinessSystem.settlement_id_at(Vector3(float(animal.get("x", 0.0)), float(animal.get("y", 0.0)), float(animal.get("z", 0.0))))
        animal["age"] = int(animal.get("age_days", 0))

func _simulate_livestock_days() -> void:
    if MMORPGNetwork.is_online() and not MMORPGNetwork.is_authority():
        return
    var day := LivingWorldSystem.get_world_day()
    if _last_simulated_day < 0:
        _last_simulated_day = day
        _save()
        return
    var elapsed_days := mini(day - _last_simulated_day, 30)
    if elapsed_days <= 0:
        return
    for step in range(elapsed_days):
        var sim_day := _last_simulated_day + step + 1
        var newborns: Array[Dictionary] = []
        for animal in pens:
            animal["age_days"] = int(animal.get("age_days", 0)) + 1
            animal["age"] = int(animal["age_days"])
            var needs := float(animal.get("needs", 50.0))
            var health := float(animal.get("health", 100.0))
            if needs > 78.0:
                health -= 1.8
            elif needs < 48.0:
                health = minf(100.0, health + 0.15)
            var lifespan := _lifespan_days(str(animal.get("kind", "cow")))
            if int(animal.get("age_days", 0)) > lifespan:
                health -= 0.35 + float(int(animal.get("age_days", 0)) - lifespan) / 3650.0
            animal["needs"] = minf(100.0, needs + 1.4)
            animal["health"] = clampf(health, 0.0, 100.0)
            if int(animal.get("pregnant_until_day", -1)) > 0 and sim_day >= int(animal.get("pregnant_until_day", -1)):
                var birth_pos := Vector3(float(animal.get("x", 0.0)) + randf_range(-1.4, 1.4), float(animal.get("y", 0.0)), float(animal.get("z", 0.0)) + randf_range(-1.4, 1.4))
                var child := _new_animal_record(str(animal.get("kind", "cow")), "Young " + str(animal.get("kind", "animal")).capitalize(), birth_pos, sim_day, str(animal.get("animal_id", "")), str(animal.get("father_id", "")))
                newborns.append(child)
                animal["pregnant_until_day"] = -1
                animal["last_breeding_day"] = sim_day
                EventBus.activity.emit("A %s was born in the livestock pen" % str(animal.get("kind", "animal")), "world")
            if float(animal.get("health", 100.0)) <= 0.0:
                animal["dead"] = true
        for newborn in newborns:
            pens.append(newborn)
            call_deferred("_spawn_animal", newborn)
        for animal in pens:
            if bool(animal.get("dead", false)):
                continue
            var kind := str(animal.get("kind", ""))
            if kind == "chicken" or str(animal.get("sex", "female")) != "female":
                continue
            if int(animal.get("age_days", 0)) < 365 or float(animal.get("health", 0.0)) < 70.0 or float(animal.get("needs", 100.0)) > 55.0:
                continue
            if sim_day - int(animal.get("last_breeding_day", -10000)) < 365 or int(animal.get("pregnant_until_day", -1)) > sim_day:
                continue
            for mate in pens:
                if str(mate.get("kind", "")) != kind or str(mate.get("sex", "female")) != "male":
                    continue
                if int(mate.get("age_days", 0)) < 365 or float(mate.get("health", 0.0)) < 70.0 or float(mate.get("needs", 100.0)) > 55.0:
                    continue
                if Vector2(float(animal.get("x", 0.0)), float(animal.get("z", 0.0))).distance_to(Vector2(float(mate.get("x", 0.0)), float(mate.get("z", 0.0)))) > 24.0:
                    continue
                animal["pregnant_until_day"] = sim_day + _gestation_days(kind)
                animal["father_id"] = str(mate.get("animal_id", ""))
                animal["last_breeding_day"] = sim_day
                break
    var removed_any := false
    for i in range(pens.size() - 1, -1, -1):
        if bool(pens[i].get("dead", false)):
            pens.remove_at(i)
            removed_any = true
    _last_simulated_day += elapsed_days
    PlayerData.stats["livestock_last_day"] = _last_simulated_day
    if removed_any:
        _rebuild_animals()
    _save()

func _gestation_days(kind: String) -> int:
    match kind:
        "cow": return 280
        "sheep": return 150
        "rabbit": return 31
    return 60

func _lifespan_days(kind: String) -> int:
    match kind:
        "cow": return 18 * 365
        "sheep": return 12 * 365
        "rabbit": return 8 * 365
        "chicken": return 10 * 365
    return 12 * 365

func apply_wildlife_attack(position: Vector3, damage: float = 24.0) -> bool:
    if MMORPGNetwork.is_online() and not MMORPGNetwork.is_authority():
        return false
    var best := -1
    var best_distance := 5.5
    for i in range(pens.size()):
        var animal: Dictionary = pens[i]
        var animal_position := Vector3(float(animal.get("x", 0.0)), float(animal.get("y", 0.0)), float(animal.get("z", 0.0)))
        var distance := animal_position.distance_to(position)
        if distance < best_distance:
            best_distance = distance
            best = i
    if best < 0:
        return false
    pens[best]["health"] = maxf(0.0, float(pens[best].get("health", 100.0)) - damage)
    pens[best]["needs"] = minf(100.0, float(pens[best].get("needs", 0.0)) + 12.0)
    if float(pens[best]["health"]) <= 0.0:
        EventBus.activity.emit("A predator killed %s" % str(pens[best].get("name", "livestock")), "world")
        pens.remove_at(best)
        _rebuild_animals()
    else:
        EventBus.activity.emit("A predator injured %s" % str(pens[best].get("name", "livestock")), "world")
    _save()
    return true

func _nearest_animal() -> int:
    var player: Node3D = GameManager.player
    if player == null: return -1
    var best := -1; var best_d := 7.0
    for i in range(pens.size()):
        var p := Vector3(float(pens[i].get("x",0.0)),float(pens[i].get("y",0.0)),float(pens[i].get("z",0.0)))
        var d := player.global_position.distance_to(p)
        if d < best_d: best_d = d; best = i
    return best

func _spawn_animal(record: Dictionary) -> void:
    var kind := str(record.get("kind", "chicken"))
    var root := StaticBody3D.new(); root.name = "Livestock_" + kind
    root.collision_layer = Constants.LAYER_WORLD
    root.collision_mask = Constants.LAYER_WORLD
    var body_collision := CollisionShape3D.new(); var body_shape := CapsuleShape3D.new(); body_shape.radius = 0.32 if kind != "chicken" else 0.2; body_shape.height = 1.0 if kind != "chicken" else 0.55; body_collision.shape = body_shape; body_collision.position.y = 0.5; root.add_child(body_collision)
    root.position = Vector3(float(record.get("x",0.0)),float(record.get("y",0.0)),float(record.get("z",0.0)))
    var age_days := int(record.get("age_days", record.get("age", 0)))
    root.scale = Vector3.ONE * (0.62 if age_days < 180 else (0.82 if age_days < 365 else 1.0))
    get_tree().current_scene.add_child(root)
    var body := MeshInstance3D.new(); var body_mesh := CapsuleMesh.new(); body_mesh.radius = 0.36 if kind != "chicken" else 0.22; body_mesh.height = 0.95 if kind != "chicken" else 0.55; body.mesh = body_mesh; body.position.y = body_mesh.height * 0.5 + 0.25; body.rotation.z = PI * 0.5
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.88,0.82,0.67) if kind == "sheep" else (Color(0.88,0.82,0.72) if kind == "cow" else (Color(0.82,0.68,0.40) if kind == "chicken" else Color(0.55,0.43,0.34)))
    mat.roughness = 0.9; body.material_override = mat; root.add_child(body)
    var head := MeshInstance3D.new(); var head_mesh := SphereMesh.new(); head_mesh.radius = 0.22 if kind != "chicken" else 0.14; head_mesh.height = head_mesh.radius * 2.0; head.mesh = head_mesh; head.position = Vector3(0,0.72,-0.46); head.material_override = mat; root.add_child(head)
    var legs: Array[Node3D] = []
    for x in [-0.2,0.2]:
        for z in [-0.28,0.28]:
            var leg := MeshInstance3D.new(); var leg_mesh := CylinderMesh.new(); leg_mesh.top_radius = 0.055; leg_mesh.bottom_radius = 0.045; leg_mesh.height = 0.42 if kind != "chicken" else 0.25; leg.mesh = leg_mesh; leg.position = Vector3(x,0.22,z); leg.material_override = mat; root.add_child(leg); legs.append(leg)
    visual_animals.append({"root":root,"legs":legs,"base_y":root.position.y,"phase":randf() * TAU})

func _rebuild_animals() -> void:
    for visual in visual_animals:
        var root: Node3D = visual.get("root")
        if is_instance_valid(root): root.queue_free()
    visual_animals.clear()
    for animal in pens: _spawn_animal(animal)

func refresh_from_player_data() -> void:
    var saved: Variant = PlayerData.stats.get("livestock", [])
    pens.clear()
    if saved is Array: pens.assign(saved)
    _rebuild_animals()

func _save() -> void:
    PlayerData.stats["livestock"] = pens.duplicate(true)
    PlayerData.stats["livestock_last_day"] = _last_simulated_day

func _product_for(kind: String) -> String:
    match kind:
        "chicken": return "egg"
        "cow": return "milk"
        "sheep": return "wool"
        "rabbit": return "animal_fur"
    return ""
