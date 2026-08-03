extends CharacterBody3D

@onready var navigation_agent: NavigationAgent3D = $NavigationAgent3D
@onready var selection_marker: Node = $Selected if has_node("Selected") else null
@onready var collision_shape: CollisionShape3D = $CollisionShape3D if has_node("CollisionShape3D") else null
@onready var audio_player: AudioStreamPlayer3D = $AudioStreamPlayer3D if has_node("AudioStreamPlayer3D") else null

@export var unit_type: String = ""              # sätt "Worker" i editor/spawn
var owner_id: int = 0
@export var interact_radius: float = 1.0        # hur nära för interaktion (resource/dropoff)
@export var manual_move_stop_radius: float = 0.7
@export var final_approach_radius: float = 1.8
@export var final_approach_hysteresis: float = 0.8
@export var team_color: Color = Color.from_string("#B33A3A", Color.RED)
@export var chop_sound_interval: float = 0.8
var _is_underground: bool = false

const FloatingTextScene = preload("res://Scenes/UI/FloatingText.tscn")
const RESOURCE_TEXT_COLORS: Dictionary = {
	"gold": Color(1.0, 0.85, 0.1),
	"wood": Color(0.3, 0.9, 0.3),
}
const CHOP_SOUND: AudioStream = preload("res://Assets/Sound/freesound_community-chopping-a-tree-with-hatchet-in-a-forest-close-up-68478.mp3")
const MINE_SOUND: AudioStream = preload("res://Assets/Sound/Mining.mp3")
const ATTACK_SOUND: AudioStream = preload("res://Assets/Sound/attack_hit.mp3")
const ATTACK_SOUNDS: Dictionary = {
	"Footman": preload("res://Assets/Sound/footman_attack.mp3"),
	"Minuteman": preload("res://Assets/Sound/minuteman_attack.mp3"),
}

const GATHER_SOUNDS: Dictionary = {
	"wood": CHOP_SOUND,
	"gold": MINE_SOUND,
}
const DELIVER_SOUNDS: Dictionary = {
	"gold": preload("res://Assets/Sound/deliver_gold.mp3"),
	"wood": preload("res://Assets/Sound/deliver_wood.mp3"),
}

var _loop_sound_playing: bool = false

var _chop_sound_timer: float = 0.0
var _chop_sound_playing: bool = false

var is_carrying: bool = false
var is_dead: bool = false

@onready var anim_player: AnimationPlayer = _find_animation_player()
var _anims: PackedStringArray = []
const COLORED_PARTS := ["Upper_Torso", "Upper_Torso_2", "Cape", "Pelvis_2","Torso","Upper_Arm_L_2","Upper_Arm_R_2","Pauldrons","Neck","Kilt"]

# --- animation ---
const ALIASES := {
	"idle":       ["idle", "Idle", "IDLE", "loop_idle", "Idle_Loop"],
	"walk":       ["walk", "Walk", "WALK", "run", "Move", "move"],
	"attack_01":  ["attack_01", "Attack_01", "attack", "Attack", "atk", "ATK"],
	"attack_02":  ["attack_02", "Attack_02", "attack2", "Attack2", "atk_2"],
	"take_damage":["take_damage", "Hit", "hit", "GetHit", "Damage"],
	"chop":       ["chop", "Chop", "gather", "Gather", "Mine", "Woodcut"],
	"death":      ["death","Death"],
	"idle_02":    ["idle_02"],
	"idle_03":    ["idle_03"],
}

var _idle_variant_timer: float = 0.0
var _playing_idle_variant: bool = false
@export var idle_variant_min_interval: float = 4.0
@export var idle_variant_max_interval: float = 10.0
const IDLE_VARIANTS: Array[String] = ["idle_02","idle_03"]

# --- state/attrib ---
enum State { IDLE, TO_RESOURCE, GATHERING, TO_DROPOFF, DEPOSITING, BUILDING, ATTACKING }
var state: State = State.IDLE

# --- combat ---
var max_health: int = 0
var attack_damage: int = 0
var attack_interval: float = 1.0
var armor: float = 0.0
var attack_timer: float = 0.0
var _attack_repath_timer: float = 0.0
@export var attack_range: float = 1.5
@export var aggro_radius: float = 6.0
var target_enemy: Node = null
var _idle_scan_timer: float = 0.0
var _attack_assignments: Dictionary = {}  # anfallare -> slot-index
const ATTACK_SLOT_COUNT: int = 8
var _attack_is_manual: bool = true
var last_attacker: Node = null
var _attack_swing_active: bool = false
var is_attack_moving: bool = false
var attack_move_destination: Vector3 = Vector3.ZERO

var unit_id: int = -1
var health: int = 0
var exp: int = 0
var level: int = 1
var is_selected: bool = false

# --- rörelse ---
var movement_speed: float = 5.0
var computed_velocity: Vector3 = Vector3.ZERO
var stuck_time: float = 0.0
var _avoidance_forced_off: bool = false
var _navmesh_check_timer: float = 3.0  # ge navmeshen tid att bakas klart innan första kollen
const NAVMESH_CHECK_INTERVAL: float = 2.0
const NAVMESH_STUCK_DISTANCE: float = 1.5
const NAVMESH_RESCUE_MAX_DISTANCE: float = 50.0

# --- worker ---
var capacity: int = 20
var gather_rate: int = 5
var gather_interval: float = 0.6
var last_resource_position: Vector3 = Vector3.ZERO
var target_dropoff: Node = null
var _build_repath_timer: float = 0.0
var _build_stuck_timer: float = 0.0
const BUILD_STUCK_TIMEOUT: float = 8.0

# --- spots ---
var gather_spot: Vector3 = Vector3.ZERO
var dropoff_spot: Vector3 = Vector3.ZERO

# --- gather ---
var carrying_type: String = ""
var carrying_amount: int = 0
var target_resource: Node3D = null
var gather_timer: float = 0.0

# --- manuell rörelse ---
var is_manual_move: bool = false
var manual_target: Vector3 = Vector3.ZERO

# --- byggnation ---
var target_building: Node = null
var build_spot: Vector3 = Vector3.ZERO
var _is_registered_builder: bool = false
const BUILD_GRID_CELL_SIZE: float = BuildingData.GRID_CELL_SIZE

# --- path painter ---
var _path_stamp_timer: float = 0.0
const PATH_STAMP_INTERVAL: float = 0.35



func _ready() -> void:
	if navigation_agent == null:
		push_error("Unit saknar barnnoden 'NavigationAgent3D'.")
		return
	
	var player: PlayerManager.Player = PlayerManager.get_player(owner_id)
	if player:
		team_color = TeamColors.PALETTE[player.team_id % TeamColors.PALETTE.size()]
	
	if not anim_player:
		push_warning("%s: Hittar ingen AnimationPlayer i GLB-instansen." % name)
	else:
		_anims = anim_player.get_animation_list()
		# Starta i idle om den finns
		_play_alias("idle")
	
	_idle_variant_timer = randf_range(idle_variant_min_interval, idle_variant_max_interval)
	
	_fix_shading(self)
	_apply_team_color(self)

	# (oftast ej nödvändigt – kommenterad för säkerhet)
	# NavigationServer3D.agent_set_map(navigation_agent.get_rid(), get_world_3d().navigation_map)

	# Avoidance baseline
	navigation_agent.avoidance_enabled = true
	navigation_agent.radius = 0.4
	navigation_agent.path_desired_distance = 0.2
	navigation_agent.target_desired_distance = 0.2
	navigation_agent.avoidance_priority = randf_range(0.1, 0.9)
	navigation_agent.max_neighbors = 6

	navigation_agent.velocity_computed.connect(_on_nav_velocity_computed)

	# Stats från UnitData (autoload)
	var data: Dictionary = UnitData.get_data(unit_type) if unit_type != "" else {}
	if data.has("MovementSpeed"):  movement_speed = float(data["MovementSpeed"])
	if data.has("Capacity"):       capacity = int(data["Capacity"])
	if data.has("GatherRate"):     gather_rate = int(data["GatherRate"])
	if data.has("GatherInterval"): gather_interval = float(data["GatherInterval"])
	if data.has("Attack"):      attack_damage = int(data["Attack"])
	if data.has("AttackSpeed"): attack_interval = 1.0 / max(0.01, float(data["AttackSpeed"]))
	if data.has("AttackRange"): attack_range = float(data["AttackRange"])
	if data.has("Armor"):       armor = float(data["Armor"])

	state = State.IDLE

# ---------------- Kommandon ----------------

# Högerklick (manuell move)
func move_to(target_position: Vector3) -> void:
	is_attack_moving = false
	if is_instance_valid(target_building) and _is_registered_builder:
		target_building.remove_builder(self)
	_is_registered_builder = false
	target_building = null

	_to_idle()

	is_manual_move = true
	manual_target = target_position
	_set_avoidance(true)
	navigation_agent.target_desired_distance = manual_move_stop_radius
	navigation_agent.set_target_position(target_position)

# Intern "job move" (till resource/dropoff)
func _job_move_to(target_position: Vector3) -> void:
	if navigation_agent == null:
		push_warning("%s (owner %d, typ %s) saknar navigation_agent i _job_move_to()" % [name, owner_id, unit_type])
		return
	is_manual_move = false
	_set_avoidance(true)
	navigation_agent.set_target_position(target_position)

func repath_now() -> void:
	if state == State.IDLE:
		return
	navigation_agent.set_target_position(navigation_agent.get_target_position())

func gather_resource(resource_node: Node) -> void:
	if resource_node == null or !resource_node.has_method("harvest"):
		return

	if is_instance_valid(target_resource) and target_resource != resource_node and target_resource.has_method("release_slot"):
		target_resource.release_slot(self)

	var chosen: Node = resource_node
	if chosen.has_method("has_free_slot") and not chosen.has_free_slot():
		chosen = _find_nearest_resource_of_type(chosen.resource_type, chosen.global_position, resource_node)
		if chosen == null:
			_to_idle()  # inget ledigt i närheten – stanna, precis som i AoE
			return

	target_resource = chosen as Node3D
	if target_resource == null:
		return

	is_manual_move = false
	carrying_type = chosen.resource_type
	last_resource_position = chosen.global_position
	gather_spot = _get_gather_spot_for(chosen)
	state = State.TO_RESOURCE
	_job_move_to(gather_spot)

# ---------------- Loop ----------------

func _compute_build_spot(building: Node) -> Vector3:
	var center: Vector3 = building.global_position
	var size: Vector2i = Vector2i(1, 1)
	if "building_type" in building and building.building_type != "":
		size = BuildingData.get_data(building.building_type).get("size", Vector2i(1, 1))
	var footprint_radius: float = max(size.x, size.y) * BUILD_GRID_CELL_SIZE * 0.5
	var r: float = footprint_radius + interact_radius
	var base_angle: float = float(unit_id % 32) / 32.0 * TAU
	var j: float = float((unit_id * 2246822519 + 3266489917) & 1023) / 1023.0
	var jitter_a: float = lerp(-0.3, 0.3, j)
	var angle: float = base_angle + jitter_a
	return center + Vector3(r * cos(angle), 0.0, r * sin(angle))

func _physics_process(delta: float) -> void:
	match state:
		State.IDLE:
			_update_movement(delta)
			if not is_manual_move or is_attack_moving:
				_idle_scan_timer -= delta
				if _idle_scan_timer <= 0.0:
					_idle_scan_timer = 0.5
					_try_auto_acquire_target()
			_update_idle_variant(delta)

		State.TO_RESOURCE:
			_update_movement(delta)
			if _at_position(gather_spot):
				state = State.GATHERING
				gather_timer = 0.0
				var gather_sound: AudioStream = GATHER_SOUNDS.get(carrying_type, CHOP_SOUND)
				_start_loop_sound(gather_sound)

		State.GATHERING:
			_play_alias("chop")
			_go_underground()
			if is_instance_valid(target_resource):
				_face_point(target_resource)
			else:
				_redirect_or_idle()
				return
			gather_timer -= delta
			if gather_timer <= 0.0:
				gather_timer = gather_interval
				if !is_instance_valid(target_resource):
					_redirect_or_idle()
					return
				var can_take: int = _get_effective_capacity(carrying_type) - carrying_amount
				if can_take <= 0:
					_go_to_dropoff()
					return
				var took: int = target_resource.harvest(min(gather_rate, can_take))
				if took > 0:
					carrying_amount += took
					if carrying_amount >= _get_effective_capacity(carrying_type):
						_go_to_dropoff()
				else:
					if carrying_amount > 0:
						_go_to_dropoff()
					else:
						var exclude_node: Node = target_resource if is_instance_valid(target_resource) else null
						var next_resource: Node = _find_nearest_resource_of_type(carrying_type, last_resource_position, exclude_node)
						if next_resource:
							gather_resource(next_resource)
						else:
							_redirect_or_idle()

		State.TO_DROPOFF:
			_update_movement(delta)
			if _at_position(dropoff_spot):
				state = State.DEPOSITING

		State.DEPOSITING:
			if carrying_amount > 0 and carrying_type != "":
				ResourceManager.add(owner_id,carrying_type, carrying_amount)
				_spawn_floating_text(carrying_amount, carrying_type)
				_play_one_shot(DELIVER_SOUNDS.get(carrying_type, null))
				if is_instance_valid(target_dropoff) and target_dropoff.has_method("on_resource_delivered"):
					target_dropoff.on_resource_delivered(carrying_type, carrying_amount)
			carrying_amount = 0

			if is_instance_valid(target_dropoff) and target_dropoff.has_method("release_dropoff_slot"):
				target_dropoff.release_dropoff_slot(self)
			target_dropoff = null

			if is_instance_valid(target_resource) and _resource_has_amount(target_resource):
				gather_spot = _get_gather_spot_for(target_resource)
				state = State.TO_RESOURCE
				_set_avoidance(true)
				_job_move_to(gather_spot)
			else:
				var exclude_node: Node = target_resource if is_instance_valid(target_resource) else null
				var next_resource: Node = _find_nearest_resource_of_type(carrying_type, last_resource_position, exclude_node)
				if next_resource:
					gather_resource(next_resource)
				else:
					_set_avoidance(true)
					_redirect_or_idle()
		
		State.BUILDING:
			if not is_instance_valid(target_building):
				_to_idle()
				return
			if "is_complete" in target_building and target_building.is_complete:
				_finish_building()
				return

			if _at_building(target_building):
				velocity = Vector3.ZERO
				computed_velocity = Vector3.ZERO
				if navigation_agent:
					navigation_agent.set_velocity(Vector3.ZERO)
				if not _is_registered_builder:
					target_building.add_builder(self)
					_is_registered_builder = true
				_build_stuck_timer = 0.0
				_play_alias("chop")
				_start_loop_sound(CHOP_SOUND)
				_face_point(target_building)
			else:
				if _is_registered_builder:
					target_building.remove_builder(self)
					_is_registered_builder = false
				_stop_loop_sound()

				_build_stuck_timer += delta
				if _build_stuck_timer > BUILD_STUCK_TIMEOUT:
					_to_idle()
					return

				_build_repath_timer -= delta
				if _build_repath_timer <= 0.0:
					_build_repath_timer = 0.5
					build_spot = _compute_build_spot(target_building)
					_job_move_to(build_spot)
				_update_movement(delta)
				
		State.ATTACKING:
			if not is_instance_valid(target_enemy):
				_to_idle()
				return
			if "health" in target_enemy and target_enemy.health <= 0:
				_to_idle()
				return
			if "is_dead" in target_enemy and target_enemy.is_dead:
				_to_idle()
				return

			var required: float = _building_footprint_radius(target_enemy) + attack_range
			var dist: float = global_position.distance_to(target_enemy.global_position)

			if dist <= required:
				velocity = Vector3.ZERO
				computed_velocity = Vector3.ZERO
				if navigation_agent:
					navigation_agent.set_velocity(Vector3.ZERO)
				_face_point(target_enemy)
				attack_timer -= delta
				if attack_timer <= 0.0 and not _attack_swing_active:
					attack_timer = attack_interval
					_attack_swing_active = true
					_play_alias("attack_01")
					_start_loop_sound(ATTACK_SOUNDS.get(unit_type, ATTACK_SOUND))
					target_enemy.take_damage(attack_damage, self)
					_await_attack_swing_finish()
			else:
				_play_alias("walk")
				_stop_loop_sound()
				_attack_repath_timer -= delta
				if _attack_repath_timer <= 0.0:
					_attack_repath_timer = 0.3

					_job_move_to(_compute_attack_spot(target_enemy))
				_update_movement(delta)

	if not is_dead and anim_player and state != State.GATHERING and not (state == State.BUILDING and _is_registered_builder) and state != State.ATTACKING  and not _playing_idle_variant:
		if velocity.length() > 0.05:
			_play_alias("walk")
		else:
			_play_alias("idle")
		
	_navmesh_check_timer -= delta
	if _navmesh_check_timer <= 0.0:
		_navmesh_check_timer = NAVMESH_CHECK_INTERVAL
		_rescue_if_off_navmesh()

func _finish_building() -> void:
	if is_instance_valid(target_building) and _is_registered_builder:
		target_building.remove_builder(self)
	_is_registered_builder = false
	target_building = null
	_to_idle()

func _update_movement(delta: float) -> void:
	_face_move_direction(delta)
	if navigation_agent == null:
		return

	# stoppradie per läge
	var stop_dist: float = 0.2
	if state == State.TO_RESOURCE or state == State.TO_DROPOFF or state == State.BUILDING:
		stop_dist = interact_radius
	if is_manual_move:
		stop_dist = manual_move_stop_radius
	navigation_agent.target_desired_distance = stop_dist

	# Final approach för DROP-OFF: stäng av avoidance i större zon
	if state == State.TO_DROPOFF:
		var to_goal: Vector3 = dropoff_spot - global_position
		to_goal.y = 0.0
		var dist_goal: float = to_goal.length()

		# slå PÅ avoidance igen först när vi lämnat hysteresis-zonen
		if _avoidance_forced_off and dist_goal > (final_approach_radius + final_approach_hysteresis):
			_set_avoidance(true)

		var final_zone: float = max(interact_radius, final_approach_radius)
		if dist_goal <= final_zone:
			_set_avoidance(false)

			if dist_goal > 0.01:
				var dir_final: Vector3 = to_goal / dist_goal
				var approach_t: float = clamp(dist_goal / max(0.01, final_zone), 0.0, 1.0)
				var final_speed: float = float(lerp(0.6, 1.0, approach_t)) * (movement_speed * 0.55)
				velocity.x = dir_final.x * final_speed
				velocity.z = dir_final.z * final_speed
			else:
				velocity = Vector3.ZERO

			velocity.y = 0.0
			move_and_slide()
			_update_stuck(delta)
			return

	# Normal marsch (avoidance på/av beroende på läge)
	if navigation_agent.is_navigation_finished():
		computed_velocity = Vector3.ZERO
	else:
		var next_point: Vector3 = navigation_agent.get_next_path_position()
		var to_next: Vector3 = next_point - global_position
		to_next.y = 0.0
		var dist: float = to_next.length()
		var dir: Vector3 = Vector3.ZERO if dist == 0.0 else (to_next / dist)

		var slow_zone: float = max(0.5, stop_dist * 2.0)
		var speed: float = movement_speed
		var t: float = 1.0 if slow_zone <= 0.0 else dist / slow_zone
		if dist < slow_zone:
			speed = lerp(0.6 * movement_speed, movement_speed, t)

		if navigation_agent.avoidance_enabled:
			navigation_agent.set_velocity(dir * speed)
			velocity = computed_velocity
		else:
			velocity.x = dir.x * speed
			velocity.z = dir.z * speed
	
	if velocity.length() > 0.3:
		_path_stamp_timer -= delta
		if _path_stamp_timer <= 0.0:
			_path_stamp_timer = PATH_STAMP_INTERVAL
			PathPainter.stamp(global_position)
	
	if is_manual_move:
		if navigation_agent.is_navigation_finished() or global_position.distance_to(manual_target) <= manual_move_stop_radius:
			is_manual_move = false
			is_attack_moving = false
			computed_velocity = Vector3.ZERO
			velocity = Vector3.ZERO

	velocity.y = 0.0
	move_and_slide()
	_update_stuck(delta)

func _update_stuck(delta: float) -> void:
	if velocity.length() < 0.05 and !navigation_agent.is_navigation_finished():
		stuck_time += delta
		if stuck_time > 0.7:
			repath_now()
			stuck_time = 0.0
	else:
		stuck_time = 0.0

func _on_nav_velocity_computed(safe_velocity: Vector3) -> void:
	safe_velocity.y = 0.0
	var max_speed: float = movement_speed * 1.1
	if safe_velocity.length() > max_speed:
		safe_velocity = safe_velocity.normalized() * max_speed
	computed_velocity = safe_velocity

# ---------------- Hjälpfunktioner ----------------

func _at_position(pos: Vector3) -> bool:
	return global_position.distance_to(pos) <= interact_radius

func _face_point(n: Node3D) -> void:
	if n == null: return
	var to: Vector3 = n.global_position - global_position
	to.y = 0.0
	if to.length() > 0.001:
		look_at(global_position + to, Vector3.UP)

func _go_to_dropoff() -> void:
	_stop_loop_sound()
	_surface()
	var drop: Node3D = _nearest_dropoff()
	if drop != null:
		target_dropoff = drop
		if drop.has_method("reserve_dropoff_slot"):
			dropoff_spot = drop.reserve_dropoff_slot(self)
		else:
			dropoff_spot = _compute_dropoff_spot(drop)
		state = State.TO_DROPOFF
		is_manual_move = false
		_set_avoidance(true)
		_job_move_to(dropoff_spot)
	else:
		_to_idle()

func _nearest_dropoff() -> Node3D:
	var best: Node3D = null
	var best_d: float = INF
	for n in get_tree().get_nodes_in_group("dropoff"):
		var b: Node3D = n as Node3D
		if b == null: continue
		if not ("owner_id" in b) or b.owner_id != owner_id:
			continue
		if not ("is_complete" in b) or not b.is_complete:
			continue
		if b.has_method("accepts_resource") and not b.accepts_resource(carrying_type):
			continue
		var p: Vector3 = _get_dropoff_point(b)
		var d: float = global_position.distance_to(p)
		if d < best_d:
			best_d = d
			best = b
	return best

func _get_resource_point(res: Node) -> Vector3:
	if res == null: return global_position
	var n3: Node3D = res as Node3D
	if n3 == null: return global_position
	if n3.has_node("GatherPoint"):
		var gp: Node3D = n3.get_node("GatherPoint") as Node3D
		if gp: return gp.global_position
	return n3.global_position

func _get_dropoff_point(drop: Node3D) -> Vector3:
	if drop == null: return global_position
	if drop.has_node("DropoffPoint"):
		var dp: Node3D = drop.get_node("DropoffPoint") as Node3D
		if dp: return dp.global_position
	return drop.global_position

func _resource_has_amount(res: Node) -> bool:
	if !is_instance_valid(res) or !res.has_method("harvest"):
		return false
	return int(res.get("amount")) > 0

func _resource_center(res: Node) -> Vector3:
	var n3 := res as Node3D
	if n3 and n3.has_node("GatherPoint"):
		var gp := n3.get_node("GatherPoint") as Node3D
		if gp: return gp.global_position
	return n3.global_position

func _dropoff_center(drop: Node3D) -> Vector3:
	return _get_dropoff_point(drop)

func _compute_gather_spot(res: Node) -> Vector3:
	var center: Vector3 = _resource_center(res)
	var r: float = max(1.6, interact_radius * 0.9)

	var base_angle: float = float(unit_id % 32) / 32.0 * TAU
	var spread: float = 0.35

	# Resurser med en förskjuten GatherPoint (t.ex. Mine) har en avsedd
	# "utsida" — svänger vi hela vägen runt kan spotten hamna bakom/inuti modellen.
	var n3: Node3D = res as Node3D
	if n3 and n3.has_node("GatherPoint"):
		var outward: Vector3 = center - n3.global_position
		outward.y = 0.0
		if outward.length() > 0.5:
			base_angle = atan2(outward.z, outward.x)
			spread = 0.5

	var j: float = float((unit_id * 1103515245 + 12345) & 1023) / 1023.0
	var jitter_r: float = lerp(-0.25, 0.25, j)
	var jitter_a: float = lerp(-spread, spread, j)
	var angle: float = base_angle + jitter_a
	var rad: float = r + jitter_r
	return center + Vector3(rad * cos(angle), 0.0, rad * sin(angle))

func _compute_dropoff_spot(drop: Node3D) -> Vector3:
	var center: Vector3 = _dropoff_center(drop)
	var footprint_radius: float = _building_footprint_radius(drop)
	var r: float = footprint_radius + max(1.4, interact_radius * 0.8)
	var base_angle: float = float((unit_id * 3) % 32) / 32.0 * TAU
	var j: float = float((unit_id * 1664525 + 1013904223) & 1023) / 1023.0
	var jitter_r: float = lerp(-0.20, 0.20, j)
	var jitter_a: float = lerp(-0.30, 0.30, j)
	var angle: float = base_angle + jitter_a
	var rad: float = r + jitter_r
	return center + Vector3(rad * cos(angle), 0.0, rad * sin(angle))

func _compute_attack_spot(target: Node3D) -> Vector3:
	var min_radius: float = _building_footprint_radius(target) + attack_range * 0.85
	if target.has_method("reserve_attack_slot"):
		return target.reserve_attack_slot(self, min_radius)
	var center: Vector3 = target.global_position
	var to_self: Vector3 = global_position - center
	to_self.y = 0.0
	if to_self.length() < 0.01:
		to_self = Vector3(1, 0, 0)
	return center + to_self.normalized() * min_radius

func is_idle() -> bool:
	return state == State.IDLE

func _to_idle() -> void:
	_stop_loop_sound()
	_surface()
	if is_instance_valid(target_resource) and target_resource.has_method("release_slot"):
		target_resource.release_slot(self)
	if is_instance_valid(target_dropoff) and target_dropoff.has_method("release_dropoff_slot"):
		target_dropoff.release_dropoff_slot(self)
	if is_instance_valid(target_enemy) and target_enemy.has_method("release_attack_slot"):
		target_enemy.release_attack_slot(self)
	target_enemy = null
	target_dropoff = null
	state = State.IDLE

	target_resource = null
	carrying_type = ""
	carrying_amount = 0

	if is_attack_moving:
		is_manual_move = true
		manual_target = attack_move_destination
		_set_avoidance(true)
		if navigation_agent:
			navigation_agent.target_desired_distance = manual_move_stop_radius
			navigation_agent.set_target_position(attack_move_destination)
		return

	is_manual_move = false
	manual_target = global_position

	computed_velocity = Vector3.ZERO
	velocity = Vector3.ZERO
	if navigation_agent:
		navigation_agent.set_velocity(Vector3.ZERO)
		navigation_agent.set_target_position(global_position)

	_set_avoidance(true)
	if not navigation_agent:
		print("här dör det")
		return
	navigation_agent.target_desired_distance = 0.2

func set_selected(selected: bool) -> void:
	if selection_marker:
		if "visible" in selection_marker:
			selection_marker.visible = selected
		elif selection_marker.has_method("show") and selection_marker.has_method("hide"):
			if selected: selection_marker.show()
			else: selection_marker.hide()

func _set_avoidance(enabled: bool) -> void:
	if navigation_agent == null:
		push_warning("%s (owner %d, typ %s, state %s) saknar navigation_agent i _set_avoidance()" % [name, owner_id, unit_type, str(state)])
		return
	if navigation_agent.avoidance_enabled == enabled:
		return
	navigation_agent.avoidance_enabled = enabled
	_avoidance_forced_off = !enabled
	if !enabled:
		computed_velocity = Vector3.ZERO

func _face_move_direction(delta: float) -> void:
	var v: Vector3 = velocity
	v.y = 0.0
	if v.length() < 0.05:
		return
	var dir: Vector3 = v.normalized()
	# -Z är “framåt” i Godot → använd minustecken så nosen pekar längs rörelsen
	var target_yaw: float = atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, 8.0 * delta)  # 8.0 = hur snabbt den vrider sig

# --------- Publika API-anrop ----------
func play_idle() -> void:
	_play_alias("idle")

func play_walk() -> void:
	_play_alias("walk")

func play_attack_01() -> void:
	_play_alias("attack_01")

func play_attack_02() -> void:
	_play_alias("attack_02")

func play_take_damage() -> void:
	_play_alias("take_damage", false) # ofta icke-loop

func play_chop() -> void:
	_play_alias("chop")

# --------- Intern logik ----------
func _find_animation_player() -> AnimationPlayer:
	# Typad stack och explicit cast från pop_back()
	var stack: Array[Node] = [self]
	while stack.size() > 0:
		var n: Node = stack.pop_back() as Node
		if n is AnimationPlayer:
			return n as AnimationPlayer
		for c in n.get_children():
			stack.push_back(c)
	return null

func _play_alias(key: String, loop_if_possible: bool = true) -> void:
	if not anim_player: return
	var anim_name := _resolve_anim_name(key)
	if anim_name == "":
		# Sista fallback: gör inget men var tyst för att inte spamma
		return

	# Undvik onödiga byten
	if anim_player.is_playing() and anim_player.current_animation == anim_name:
		return

	anim_player.play(anim_name)
	# Försök styra loop om importflaggan tillåter
	var anim := anim_player.get_animation(anim_name)
	if anim:
		anim.loop_mode = Animation.LOOP_LINEAR if loop_if_possible else Animation.LOOP_NONE

func _resolve_anim_name(key: String) -> String:
	# Försök hitta en animation som matchar en av alias-strängarna
	if not ALIASES.has(key):
		return ""
	var want: PackedStringArray = ALIASES[key]
	# Förbered lowercase-lista för snabb match
	var lower_list := {}
	for a in _anims:
		lower_list[a.to_lower()] = a
	for cand in want:
		var k := cand.to_lower()
		if lower_list.has(k):
			return lower_list[k]
	# Ingen exakt alias; försök fuzzy: hitta första som innehåller aliaset
	for a in _anims:
		if a.to_lower().find(key.to_lower()) >= 0:
			return a
	# Sista chans: om key råkar finnas exakt
	if key in _anims:
		return key
	# Logga bara en gång per nyckel för felsökning (valfritt):
	# push_warning("Saknar animation för key '%s' i %s. Finns: %s" % [key, name, _anims])
	return ""

func _go_underground() -> void:
	if _is_underground:
		return
	if carrying_type != "gold":
		return
	_is_underground = true
	visible = false
	if collision_shape:
		collision_shape.disabled = true
	_set_avoidance(false)

func _surface() -> void:
	if not _is_underground:
		return
	_is_underground = false
	visible = true
	if collision_shape:
		collision_shape.disabled = false
	_set_avoidance(true)

func _find_nearest_resource_of_type(resource_type_wanted: String, from_position: Vector3, exclude: Node = null, search_radius: float = 30.0) -> Node:
	var best: Node = null
	var best_d: float = INF
	for n in get_tree().get_nodes_in_group("resource"):
		if not is_instance_valid(n) or n == exclude:
			continue
		if not ("resource_type" in n) or n.resource_type != resource_type_wanted:
			continue
		if n.has_method("has_free_slot") and not n.has_free_slot():
			continue
		var d: float = from_position.distance_to(n.global_position)
		if d < search_radius and d < best_d:
			best_d = d
			best = n
	return best

func _get_gather_spot_for(res: Node) -> Vector3:
	if res.has_method("reserve_slot"):
		return res.reserve_slot(self)
	return _compute_gather_spot(res)

func _get_effective_capacity(resource_type: String) -> int:
	return capacity + UpgradeManager.get_bonus(owner_id, resource_type + "_capacity")

func _building_footprint_radius(building: Node3D) -> float:
	for child in building.get_children():
		var cs: CollisionShape3D = child as CollisionShape3D
		if cs == null or cs.shape == null:
			continue

		var s: Shape3D = cs.shape
		var scale: Vector3 = cs.global_transform.basis.get_scale()

		if s is CylinderShape3D:
			return s.radius * max(scale.x, scale.z)
		elif s is SphereShape3D:
			return s.radius * max(scale.x, scale.z)
		elif s is CapsuleShape3D:
			return s.radius * max(scale.x, scale.z)
		elif s is BoxShape3D:
			return max(s.size.x, s.size.z) * 0.5 * max(scale.x, scale.z)

	return 1.5  # rimlig fallback om ingen kollision hittas

func build_at(building: Node) -> void:
	if building == null or not building.has_method("add_builder"):
		return
	if "is_complete" in building and building.is_complete:
		return
	target_building = building
	is_manual_move = false
	build_spot = _compute_build_spot(building)
	_is_registered_builder = false
	_build_repath_timer = 0.0
	_build_stuck_timer = 0.0
	state = State.BUILDING
	_job_move_to(build_spot)

func _at_building(building: Node3D) -> bool:
	if not is_instance_valid(building):
		return false
	
	if navigation_agent and navigation_agent.is_navigation_finished():
		return true
	
	var dist: float = global_position.distance_to(building.global_position)
	var footprint: float = _building_footprint_radius(building)
	var grace_distance: float = 0.5 
	var required_dist: float = footprint + interact_radius + grace_distance
	
	# Om arbetaren är inom byggnadens radie + interaktionsavstånd är vi framme!
	return dist <= required_dist

func _apply_team_color(root: Node) -> void:
	for child in root.get_children():
		if child is MeshInstance3D and child.name in COLORED_PARTS:
			_tint_mesh(child)
		_apply_team_color(child)  # rekursivt, täcker alla stages

func _tint_mesh(mesh_instance: MeshInstance3D) -> void:
	var mat := mesh_instance.get_active_material(0)
	if mat == null:
		return
	var tinted: Material = mat.duplicate()
	tinted.albedo_color = team_color
	mesh_instance.set_surface_override_material(0, tinted)

func _fix_shading(root: Node) -> void:
	for child in root.get_children():
		var mesh_instance: MeshInstance3D = child as MeshInstance3D
		if mesh_instance and mesh_instance.mesh:
			for i in range(mesh_instance.mesh.get_surface_count()):
				var mat: Material = mesh_instance.get_active_material(i)
				if mat == null or not (mat is BaseMaterial3D):
					continue
				var fixed: BaseMaterial3D = mat.duplicate()
				fixed.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
				mesh_instance.set_surface_override_material(i, fixed)
		_fix_shading(child)

func attack_at(target: Node, is_manual: bool = true) -> void:
	if target == null or not target.has_method("take_damage"):
		return
	if is_manual:
		is_attack_moving = false
	target_enemy = target
	is_manual_move = false
	attack_timer = 0.0
	_attack_repath_timer = 0.0
	_attack_is_manual = is_manual
	state = State.ATTACKING
	_job_move_to(_compute_attack_spot(target))

func _try_auto_acquire_target() -> void:
	if unit_type == "Worker":
		return

	var closest_unit: Node = null
	var closest_unit_d: float = INF
	
	for u in UnitManager.units.values():
		if not is_instance_valid(u) or u == self:
			continue
		if not ("owner_id" in u) or not PlayerManager.is_enemy(owner_id, u.owner_id):
			continue
		if "is_dead" in u and u.is_dead:
			continue
		var d: float = global_position.distance_to(u.global_position)
		if d < aggro_radius and d < closest_unit_d:
			closest_unit_d = d
			closest_unit = u

	if closest_unit:
		attack_at(closest_unit, false)
		return

	var closest_building: Node = null
	var closest_building_d: float = INF
	for b in get_tree().get_nodes_in_group("buildings"):
		if not is_instance_valid(b):
			continue
		if not ("owner_id" in b) or not PlayerManager.is_enemy(owner_id, b.owner_id):
			continue
		if "is_complete" in b and not b.is_complete:
			continue
		if "health" in b and b.health <= 0:
			continue
		var d: float = global_position.distance_to(b.global_position)
		if d < aggro_radius and d < closest_building_d:
			closest_building_d = d
			closest_building = b

	if closest_building:
		attack_at(closest_building, false)

func take_damage(amount: int, attacker: Node = null) -> void:
	if is_dead:
		return
	var reduction: float = armor / (armor + 10.0)
	var final_damage: int = max(1, int(round(amount * (1.0 - reduction))))
	health -= final_damage
	_play_alias("take_damage", false)
	
	if attacker and is_instance_valid(attacker):
		last_attacker = attacker
		if state == State.ATTACKING and not _attack_is_manual and target_enemy != attacker:
			attack_at(attacker, false)
	
	if health <= 0:
		_die()

func _die() -> void:
	if is_dead:
		return
	is_dead = true
	set_physics_process(false)
	velocity = Vector3.ZERO
	if collision_shape:
		collision_shape.disabled = true
	if navigation_agent:
		navigation_agent.set_velocity(Vector3.ZERO)
	_stop_loop_sound()

	if is_instance_valid(target_resource) and target_resource.has_method("release_slot"):
		target_resource.release_slot(self)
	if is_instance_valid(target_dropoff) and target_dropoff.has_method("release_dropoff_slot"):
		target_dropoff.release_dropoff_slot(self)
	if is_instance_valid(target_building) and _is_registered_builder:
		target_building.remove_builder(self)
	if is_instance_valid(target_enemy) and target_enemy.has_method("release_attack_slot"):
		target_enemy.release_attack_slot(self)
	UnitManager.unregister_unit(self)

	var death_anim_name: String = _resolve_anim_name("death")
	if anim_player and death_anim_name != "":
		anim_player.play(death_anim_name)
		var anim := anim_player.get_animation(death_anim_name)
		if anim:
			anim.loop_mode = Animation.LOOP_NONE
		await anim_player.animation_finished
	else:
		await get_tree().create_timer(1.0).timeout

	await get_tree().create_timer(2.0).timeout

	var tween := create_tween()
	tween.tween_property(self, "global_position:y", global_position.y - 2.0, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tween.finished

	queue_free()

func reserve_attack_slot(attacker: Node, min_radius: float) -> Vector3:
	if _attack_assignments.has(attacker):
		return _attack_slot_position(_attack_assignments[attacker], min_radius)
	var best_i: int = -1
	var best_d: float = INF
	for i in range(ATTACK_SLOT_COUNT):
		if _attack_assignments.values().has(i):
			continue
		var pos: Vector3 = _attack_slot_position(i, min_radius)
		var d: float = attacker.global_position.distance_to(pos)
		if d < best_d:
			best_d = d
			best_i = i
	if best_i == -1:
		best_i = attacker.get_instance_id() % ATTACK_SLOT_COUNT  # alla upptagna – dela ändå på en vinkel
	_attack_assignments[attacker] = best_i
	return _attack_slot_position(best_i, min_radius)

func _attack_slot_position(index: int, min_radius: float) -> Vector3:
	var angle: float = (float(index) / float(ATTACK_SLOT_COUNT)) * TAU
	return global_position + Vector3(min_radius * cos(angle), 0.0, min_radius * sin(angle))

func release_attack_slot(attacker: Node) -> void:
	_attack_assignments.erase(attacker)

func attack_move_to(destination: Vector3) -> void:
	if is_instance_valid(target_building) and _is_registered_builder:
		target_building.remove_builder(self)
	_is_registered_builder = false
	target_building = null

	is_attack_moving = true
	attack_move_destination = destination
	_to_idle()

func halt() -> void:
	is_attack_moving = false
	_to_idle()

func _spawn_floating_text(amount: int, resource_type: String) -> void:
	if owner_id != 0:
		return
	var ft = FloatingTextScene.instantiate()
	get_tree().current_scene.add_child(ft)
	ft.global_position = global_position + Vector3(0, 2.0, 0)  # justera höjden efter din modell
	var color: Color = RESOURCE_TEXT_COLORS.get(resource_type, Color.WHITE)
	ft.setup("+%d" % amount, color)

func _play_one_shot(stream: AudioStream) -> void:
	if audio_player == null or stream == null:
		return
	_loop_sound_playing = false  # en engångston tar över samma spelare, så nollställ loop-flaggan
	audio_player.pitch_scale = randf_range(0.92, 1.08)
	audio_player.stream = stream
	audio_player.play()

func _start_loop_sound(stream: AudioStream) -> void:
	if audio_player == null or stream == null:
		return
	if _loop_sound_playing and audio_player.stream == stream and audio_player.playing:
		return  # redan rätt ljud igång, rör ingenting
	_loop_sound_playing = true
	audio_player.pitch_scale = randf_range(0.92, 1.08)
	audio_player.stream = stream
	audio_player.play()

func _stop_loop_sound() -> void:
	if not _loop_sound_playing:
		return
	_loop_sound_playing = false
	if audio_player:
		audio_player.stop()

func _redirect_or_idle() -> void:
	var exclude_node: Node = target_resource if is_instance_valid(target_resource) else null
	var next_resource: Node = _find_nearest_resource_of_type(carrying_type, last_resource_position, exclude_node)
	if next_resource:
		gather_resource(next_resource)
	else:
		_to_idle()

func _update_idle_variant(delta: float) -> void:
	if _playing_idle_variant:
		return
	if velocity.length() > 0.1:
		return  # bara när den faktiskt står stilla, inte mitt i en rörelse
	_idle_variant_timer -= delta
	if _idle_variant_timer <= 0.0:
		_idle_variant_timer = randf_range(idle_variant_min_interval, idle_variant_max_interval)
		_play_idle_variant()

func _play_idle_variant() -> void:
	var available: Array[String] = []
	for variant in IDLE_VARIANTS:
		if _resolve_anim_name(variant) != "":
			available.append(variant)
	if available.is_empty():
		return
	var anim_name: String = _resolve_anim_name(available[randi() % available.size()])
	_playing_idle_variant = true
	anim_player.play(anim_name)
	var anim := anim_player.get_animation(anim_name)
	var duration: float = 1.0
	if anim:
		anim.loop_mode = Animation.LOOP_NONE
		duration = anim.length
	await get_tree().create_timer(duration).timeout
	_playing_idle_variant = false

func _rescue_if_off_navmesh() -> void:
	if navigation_agent == null or is_dead:
		return
	var map_rid: RID = navigation_agent.get_navigation_map()
	if not map_rid.is_valid():
		return
	if NavigationServer3D.map_get_iteration_id(map_rid) == 0:
		return
	var closest: Vector3 = NavigationServer3D.map_get_closest_point(map_rid, global_position)
	var dist: float = global_position.distance_to(closest)
	if dist > NAVMESH_STUCK_DISTANCE:
		_teleport_to_home()

func _teleport_to_home() -> void:
	var home: Node = null
	for b in get_tree().get_nodes_in_group("buildings"):
		if "owner_id" in b and b.owner_id == owner_id and "building_type" in b and b.building_type == "HQ":
			home = b
			break
	if home:
		global_position = home.global_position + Vector3(randf_range(-2.0, 2.0), 0, randf_range(-2.0, 2.0))
	_to_idle()

func _await_attack_swing_finish() -> void:
	var anim_name: String = _resolve_anim_name("attack_01")
	var duration: float = attack_interval
	if anim_player and anim_name != "":
		var anim := anim_player.get_animation(anim_name)
		if anim:
			duration = max(duration, anim.length)
	await get_tree().create_timer(duration).timeout
	_attack_swing_active = false
