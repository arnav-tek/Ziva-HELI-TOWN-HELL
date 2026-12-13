extends SceneTree

## Exercise production steering on a solid floor, measuring planar motion rather
## than falling distance or calling a second AI update during each physics tick.
const Spawner = preload("res://src/enemies/enemy_spawner.gd")
const ROLES := ["scout_buggy", "assault_apc", "rail_crawler", "siege_tank", "gatling_heavy", "raptor_raider", "desert_barrage_rover"]
const STEP := 1.0 / 60.0
var checks := 0
var failures := 0
var stage: Node3D

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print("PASS " if ok else "FAIL ", label)

func reset_unit(unit: BaseEnemy, position: Vector3, yaw: float = 0.0) -> void:
	unit.position = position
	unit.rotation = Vector3(0, yaw, 0)
	unit.velocity = Vector3.ZERO
	unit.stuck_recovery_phase = 0
	unit.stuck_timer = 0.0
	unit.spatial_stuck_timer = 0.0
	unit.last_recorded_pos = Vector3.ZERO
	unit.wall_slide_dir = Vector3.ZERO
	unit.avoidance_latch_timer = 0.0
	unit.avoidance_timer = 0.0
	unit.cached_avoidance = Vector3.ZERO
	unit.behavior_state = BaseEnemy.BehaviorState.PURSUE
	unit.nav_path.clear()
	unit.nav_repath_timer = 0.0

func drive(unit: BaseEnemy, heading: Vector3, speed: float, ticks: int) -> void:
	for tick in ticks:
		await physics_frame
		unit.avoidance_timer -= STEP
		unit.steer_ground_unit(heading, speed, STEP)

func obstacle(size: Vector3, position: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	body.position = position
	stage.add_child(body)
	return body

func run() -> void:
	if OS.get_environment("ZIVA_TEST_DATA_DIR").is_empty():
		quit(2)
		return
	seed(20261105)
	Engine.time_scale = 4.0
	Engine.physics_ticks_per_second = 240
	Engine.max_fps = 0
	root.get_node("CombatDirector").set_process(false)
	var game_manager := root.get_node("GameManager")
	game_manager.current_state = game_manager.RunState.ACTIVE
	stage = Node3D.new()
	root.add_child(stage)
	current_scene = stage
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 2
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(800, 1, 800)
	floor_shape.shape = box
	floor_body.position.y = -0.5
	floor_body.add_child(floor_shape)
	stage.add_child(floor_body)
	var player := Node3D.new()
	player.position = Vector3(0, 28, 0)
	player.add_to_group("player")
	stage.add_child(player)
	var spawner := Spawner.new()
	stage.add_child(spawner)
	spawner.set_process(false)
	await physics_frame
	for index in ROLES.size():
		var role: String = ROLES[index]
		var unit: BaseEnemy = spawner._create_enemy_node(role)
		unit.position = Vector3(0, 0.1, 76)
		stage.add_child(unit)
		unit.set_process(false)
		unit.set_physics_process(false)
		reset_unit(unit, Vector3(0, 0.1, 76), index * 0.7)
		await physics_frame
		var start := unit.position
		var backward := unit.basis.z
		unit._trigger_ground_unstick()
		await drive(unit, -backward, 20.0, 12)
		var displacement := unit.position - start
		check(displacement.dot(backward) > 0.2, role + " recovery backs away along chassis rear (%.2fm)" % displacement.dot(backward))
		reset_unit(unit, Vector3(0, 0.1, 76))
		await drive(unit, Vector3.FORWARD * 0.35, 20.0, 90)
		var speed := Vector2(unit.velocity.x, unit.velocity.z).length()
		check(absf(speed - 7.0) < 0.3, role + " preserves navigation creep speed (%.2fm/s)" % speed)
		reset_unit(unit, Vector3(0, 0.1, 76))
		unit.velocity = Vector3.FORWARD * 12.0
		await drive(unit, Vector3.ZERO, 20.0, 60)
		check(Vector2(unit.velocity.x, unit.velocity.z).length() < 0.1, role + " brakes for a zero navigation command")
		reset_unit(unit, Vector3(0, 0.1, 22))
		unit.velocity = Vector3.FORWARD * 10.0
		unit.entry_grace_period = 2.0
		unit.has_closed_to_attack_range = false
		unit.behavior_state = BaseEnemy.BehaviorState.ENTER
		for tick in 60:
			await physics_frame
			unit._physics_process(STEP)
		var separation := Vector2(unit.position.x, unit.position.z).length()
		check(separation > 18.0 and Vector2(unit.velocity.x, unit.velocity.z).length() < 0.1,
			role + " holds safe range during protected entry (%.2fm)" % separation)
		reset_unit(unit, Vector3(0, 0.1, -4.65))
		var saved_speed := unit.move_speed
		unit.move_speed = 8.0
		var heading := unit.get_ground_nav_heading(Vector3(0, 28, -100), STEP, 20.0)
		check(heading.z < -0.9, role + " replanning does not turn back toward a passed road node")
		unit.move_speed = saved_speed
		var curb := obstacle(Vector3(24, 0.4, 24), Vector3(0, 0.2, 48))
		reset_unit(unit, Vector3(0, 0.1, 76))
		await drive(unit, Vector3.FORWARD, 20.0, 100)
		check(unit.position.z < 57.0 and absf(unit.position.y - 0.4) < 0.05,
			role + " traverses a supported 40cm platform without getting stuck")
		curb.free()
		await physics_frame
		var wall := obstacle(Vector3(24, 4, 4), Vector3(0, 2, 64))
		reset_unit(unit, Vector3(0, 0.1, 76))
		await drive(unit, Vector3.FORWARD, 20.0, 100)
		check(unit.position.z > 66.0 and unit.position.y < 0.2,
			role + " keeps tall walls solid instead of stepping through them")
		wall.free()
		unit.free()
	stage.queue_free()
	await process_frame
	print("GROUND_NAVIGATION_COMMANDS: %d/%d passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
