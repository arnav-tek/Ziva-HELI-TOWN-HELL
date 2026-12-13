extends RefCounted
## Procedural 3D visuals for ground and air raider enemies with authentic Nuclear Strike military styling.

const RIGS := {
	"attack_gunship": "res://scenes/enemies/air/iron_viper_visuals.tscn",
	"rocket_gunship": "res://scenes/enemies/air/crimson_desert_visuals.tscn",
	"heavy_gunship_boss": "res://scenes/enemies/air/desert_rotorblade_boss_visuals.tscn",
	"interceptor": "res://scenes/enemies/air/crimson_skyblade_visuals.tscn",
	"attack_wing": "res://scenes/enemies/air/ironclad_skyrunner_visuals.tscn",
	"escort_fighter": "res://scenes/enemies/air/astra_viper_visuals.tscn",
	"heavy_bomber": "res://scenes/enemies/air/ironclad_skycarrier_visuals.tscn",
	"minelayer": "res://scenes/enemies/air/viperhawk_gunship_visuals.tscn",
	"assault_apc": "res://scenes/enemies/assault_apc_visuals.tscn",
	"scout_buggy": "res://scenes/enemies/scout_buggy_visuals.tscn",
	"gatling_heavy": "res://scenes/enemies/gatling_heavy_visuals.tscn",
	"raptor_raider": "res://scenes/enemies/raptor_raider_visuals.tscn",
	"desert_barrage_rover": "res://scenes/enemies/desert_barrage_rover_visuals.tscn",
	"rail_crawler": "res://scenes/enemies/azure_siege_tank_visuals.tscn",
	"siege_tank": "res://scenes/enemies/desert_ironclad_visuals.tscn",
}

static var _rigs: Dictionary = {}
static var _pending: Dictionary = {}

static func prewarm_wave(wave: int) -> void:
	for role in EnemyData.VARIANTS:
		if not EnemyData.is_regular_wave_variant(role) or int(EnemyData.VARIANTS[role].get("gate_wave", 1)) > wave:
			continue
		var path := _rig_path(role)
		if not path.is_empty() and not _rigs.has(path):
			_rigs[path] = load(path)

static func clear_cache() -> void:
	for path in _pending.keys():
		if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			ResourceLoader.load_threaded_get(path)
	_pending.clear()
	_rigs.clear()

static func _rig_path(role: String) -> String:
	if role in ["torpedo_vtol", "stealth_vtol"]:
		role = "minelayer"
	return RIGS.get(role, "")

static func _load_rig(role: String) -> PackedScene:
	var path := _rig_path(role)
	if path.is_empty():
		return null
	if _pending.erase(path):
		_rigs[path] = ResourceLoader.load_threaded_get(path)
	elif not _rigs.has(path):
		_rigs[path] = load(path)
	return _rigs[path]

static func build(enemy: Node3D, role: String) -> void:
	var visual := Node3D.new()
	visual.name = "Visuals"
	enemy.add_child(visual)

	match role:
		"attack_gunship":
			_mount_air_rig(enemy, visual, _load_rig(role), "Iron Viper Gunship")

		"rocket_gunship":
			_mount_air_rig(enemy, visual, _load_rig(role), "Crimson Desert Gunship")

		"heavy_gunship_boss":
			_mount_air_rig(enemy, visual, _load_rig(role), "Desert Rotorblade Miniature Boss")

		"interceptor":
			_mount_air_rig(enemy, visual, _load_rig(role), "Crimson Skyblade")

		"attack_wing":
			_mount_air_rig(enemy, visual, _load_rig(role), "Ironclad Skyrunner")

		"escort_fighter":
			_mount_air_rig(enemy, visual, _load_rig(role), "Astra Viper")

		"heavy_bomber":
			_mount_air_rig(enemy, visual, _load_rig(role), "Ironclad Skycarrier")

		"torpedo_vtol", "stealth_vtol", "minelayer":
			_mount_air_rig(enemy, visual, _load_rig(role), "Viperhawk Gunship")

		"assault_apc":
			_mount_modular_rig(enemy, visual, _load_rig(role), "Assault APC")

		"scout_buggy":
			_mount_modular_rig(enemy, visual, _load_rig(role), "Scout Buggy")

		"gatling_heavy":
			_mount_modular_rig(enemy, visual, _load_rig(role), "Gatling Heavy")

		"raptor_raider":
			_mount_modular_rig(enemy, visual, _load_rig(role), "Raptor Raider")

		"desert_barrage_rover":
			_mount_modular_rig(enemy, visual, _load_rig(role), "Desert Barrage Rover")

		"rail_crawler":
			_mount_modular_rig(enemy, visual, _load_rig(role), "Azure Siege Tank")

		"siege_tank":
			_mount_modular_rig(enemy, visual, _load_rig(role), "Desert Ironclad")

		_:
			push_warning("RaiderVisuals: unknown role: %s" % role)

static func _mount_air_rig(enemy: Node3D, visual: Node3D, scene: PackedScene, vehicle_name: String) -> void:
	if scene:
		if visual and visual.get_parent() == enemy:
			enemy.remove_child(visual)
			visual.free()
		var rig = scene.instantiate()
		rig.name = "Visuals"
		enemy.add_child(rig)
	else:
		push_error("%s air scene unavailable" % vehicle_name)

static func _mount_modular_rig(enemy: Node3D, visual: Node3D, scene: PackedScene, vehicle_name: String) -> void:
	if scene:
		enemy.remove_child(visual)
		visual.queue_free()
		var rig = scene.instantiate()
		var new_visuals = rig.get_node_or_null("Visuals")
		var turret = rig.get_node_or_null("Turret")
		if new_visuals and turret:
			rig.remove_child(new_visuals)
			rig.remove_child(turret)
			new_visuals.owner = null
			turret.owner = null
			enemy.add_child(new_visuals)
			enemy.add_child(turret)
			rig.queue_free()
		else:
			push_error("%s visuals hierarchy incomplete (missing Visuals or Turret)" % vehicle_name)
	else:
		push_error("%s modular scene unavailable" % vehicle_name)

static func box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	instance.mesh = mesh
	instance.position = pos
	parent.add_child(instance)

static func cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, segments: int = 8) -> void:
	var instance := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.material = mat
	instance.mesh = mesh
	instance.position = pos
	parent.add_child(instance)

static func wheel_mesh(parent: Node3D, radius: float, width: float, pos: Vector3, mat: Material) -> void:
	var wheel := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = width
	mesh.radial_segments = 8
	mesh.material = mat
	wheel.mesh = mesh
	wheel.rotation.z = PI * 0.5
	wheel.position = pos
	parent.add_child(wheel)


