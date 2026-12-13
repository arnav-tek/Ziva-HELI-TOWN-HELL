extends SceneTree

## Production town colliders and unmodified physics callbacks: each active ground
## role must follow streets, reach combat range, and pursue a relocated player.
const ROLES := ["scout_buggy", "assault_apc", "rail_crawler", "siege_tank", "gatling_heavy", "raptor_raider", "desert_barrage_rover"]
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print("PASS " if ok else "FAIL ", label)

func planar_distance(a: Node3D, b: Node3D) -> float:
	return Vector2(a.position.x - b.position.x, a.position.z - b.position.z).length()

func run() -> void:
	if OS.get_environment("ZIVA_TEST_DATA_DIR").is_empty():
		quit(2)
		return
	seed(20261105)
	var game = load("res://scenes/main_game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	# Finish the real deferred session preparation before fixing the wave/input
	# state; otherwise its start_new_run can reset the fixture during the first role.
	while not game.is_prepared: await process_frame
	await process_frame
	game.set_process(false)
	game.get_node("MissionManager").set_process(false)
	var city: CityGenerator = game.get_node("CityGenerator")
	while city.is_generating: await process_frame
	var gm := root.get_node("GameManager")
	gm.current_state = gm.RunState.ACTIVE
	var director := root.get_node("CombatDirector")
	director.set_process(false)
	director.stop_wave_director()
	director.current_wave = 12
	director.is_wave_active = true
	var player: CharacterBody3D = game.get_node("PlayerHelicopter")
	player.set_physics_process(false)
	player.set_process(false)
	player.debug_invulnerable = true
	var spawner: EnemySpawner = game.get_node("EnemySpawner")
	spawner.set_process(false)
	Engine.time_scale = 4.0
	Engine.physics_ticks_per_second = 240
	Engine.max_fps = 0
	for role in ROLES:
		seed(20261105 + ROLES.find(role))
		var selected_role := ""
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--role="): selected_role = arg.trim_prefix("--role=")
		if not selected_role.is_empty() and role != selected_role: continue
		player.position = Vector3(0, 28, 0)
		var unit: BaseEnemy = spawner.spawn_enemy_type(role, Vector3(76, 0.1, 76), true)
		var best := planar_distance(unit, player)
		var min_height := unit.position.y
		for tick in 1200:
			await physics_frame
			best = minf(best, planar_distance(unit, player))
			min_height = minf(min_height, unit.position.y)
		check(unit.has_closed_to_attack_range and best <= unit.get_approach_range() + 1.0,
			role + " reaches engagement range through the generated town (%.2fm)" % best)
		player.position = Vector3(-76, 28, 0)
		var relocated_start := planar_distance(unit, player)
		best = relocated_start
		for tick in 900:
			await physics_frame
			best = minf(best, planar_distance(unit, player))
			min_height = minf(min_height, unit.position.y)
			if "--trace" in OS.get_cmdline_user_args() and tick % 60 == 0:
				print("RELOCATION_TRACE ", role, " tick=", tick, " pos=", unit.position,
					" velocity=", unit.velocity, " path_index=", unit.nav_path_index,
					" waypoint=", unit.nav_path[unit.nav_path_index] if unit.nav_path_index < unit.nav_path.size() else Vector3.INF,
					" recovery=", unit.stuck_recovery_phase, " wall=", unit.is_on_wall(), " yaw=", unit.rotation.y,
					" avoidance=", unit.cached_avoidance)
				for contact in unit.get_slide_collision_count():
					var collision := unit.get_slide_collision(contact)
					if Vector2(collision.get_normal().x, collision.get_normal().z).length() > 0.1:
						print("GROUND_WALL_TRACE ", collision.get_collider().get_path(), " normal=", collision.get_normal())
		check(best < relocated_start - 15.0 and best <= unit.get_approach_range() + 1.0,
			role + " replans after player relocation (%.2f -> %.2fm)" % [relocated_start, best])
		check(min_height > -0.5, role + " stays on collision-backed streets")
		print("GROUND_PURSUIT_TRACE ", role, " position=", unit.position, " state=", unit.behavior_state,
			" reason=", unit.not_firing_reason, " recovery=", unit.stuck_recovery_phase)
		unit._release_all_slots()
		unit.free()
		for projectile in get_nodes_in_group("combat_projectiles"): projectile.queue_free()
		await process_frame
	gm.current_state = gm.RunState.MENU
	game.queue_free()
	await process_frame
	print("LIVE_GROUND_PURSUIT: %d/%d passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
