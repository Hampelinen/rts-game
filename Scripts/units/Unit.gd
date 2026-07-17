extends CharacterBody3D

@onready var navigation_agent: NavigationAgent3D = $NavigationAgent3D
@onready var selection_marker: Node = $Selected if has_node("Selected") else null

@export var unit_type: String = ""              # sätt "Worker" i editor/spawn
@export var interact_radius: float = 2.0        # hur nära för interaktion (resource/dropoff)
@export var manual_move_stop_radius: float = 0.7
@export var final_approach_radius: float = 1.8
@export var final_approach_hysteresis: float = 0.8
var _is_underground: bool = false

var is_carrying: bool = false
var is_dead: bool = false

@onready var anim_player: AnimationPlayer = _find_animation_player()
var _anims: PackedStringArray = []

const ALIASES := {
	"idle":       ["idle", "Idle", "IDLE", "loop_idle", "Idle_Loop"],
	"walk":       ["walk", "Walk", "WALK", "run", "Move", "move"],
	"attack_01":  ["attack_01", "Attack_01", "attack", "Attack", "atk", "ATK"],
	"attack_02":  ["attack_02", "Attack_02", "attack2", "Attack2", "atk_2"],
	"take_damage":["take_damage", "Hit", "hit", "GetHit", "Damage"],
	"chop":       ["chop", "Chop", "gather", "Gather", "Mine", "Woodcut"]
}

# --- state/attrib ---
enum State { IDLE, TO_RESOURCE, GATHERING, TO_DROPOFF, DEPOSITING }
var state: State = State.IDLE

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

# --- worker ---
var capacity: int = 20
var gather_rate: int = 5
var gather_interval: float = 0.6

# --- spots ---
var gather_spot: Vector3 = Vector3.ZERO
var dropoff_spot: Vector3 = Vector3.ZERO

# --- intern ---
var carrying_type: String = ""
var carrying_amount: int = 0
var target_resource: Node3D = null
var gather_timer: float = 0.0

# --- manuell rörelse ---
var is_manual_move: bool = false
var manual_target: Vector3 = Vector3.ZERO

func _ready() -> void:
	if navigation_agent == null:
		push_error("Unit saknar barnnoden 'NavigationAgent3D'.")
		return

	if not anim_player:
		push_warning("%s: Hittar ingen AnimationPlayer i GLB-instansen." % name)
	else:
		_anims = anim_player.get_animation_list()
		# Starta i idle om den finns
		_play_alias("idle")

	# (oftast ej nödvändigt – kommenterad för säkerhet)
	# NavigationServer3D.agent_set_map(navigation_agent.get_rid(), get_world_3d().navigation_map)

	# Avoidance baseline
	navigation_agent.avoidance_enabled = true
	navigation_agent.radius = 0.35
	navigation_agent.path_desired_distance = 0.2
	navigation_agent.target_desired_distance = 0.2
	navigation_agent.avoidance_priority = randf_range(0.45, 0.55)

	navigation_agent.velocity_computed.connect(_on_nav_velocity_computed)

	# Stats från UnitData (autoload)
	var data: Dictionary = UnitData.get_data(unit_type) if unit_type != "" else {}
	if data.has("MovementSpeed"):  movement_speed = float(data["MovementSpeed"])
	if data.has("Capacity"):       capacity = int(data["Capacity"])
	if data.has("GatherRate"):     gather_rate = int(data["GatherRate"])
	if data.has("GatherInterval"): gather_interval = float(data["GatherInterval"])

	state = State.IDLE

# ---------------- Kommandon ----------------

# Högerklick (manuell move)
func move_to(target_position: Vector3) -> void:
	is_manual_move = true
	manual_target = target_position
	_set_avoidance(true)
	navigation_agent.target_desired_distance = manual_move_stop_radius
	navigation_agent.set_target_position(target_position)
	# Se till att state inte tvingar gather/dropoff-logik
	if state != State.TO_RESOURCE and state != State.TO_DROPOFF and state != State.GATHERING:
		state = State.IDLE

# Intern "job move" (till resource/dropoff)
func _job_move_to(target_position: Vector3) -> void:
	is_manual_move = false
	_set_avoidance(true)
	navigation_agent.set_target_position(target_position)

func repath_now() -> void:
	navigation_agent.set_target_position(navigation_agent.get_target_position())

func gather_resource(resource_node: Node) -> void:
	if resource_node == null or !resource_node.has_method("harvest"):
		return
	target_resource = resource_node as Node3D
	if target_resource == null:
		return
	is_manual_move = false

	carrying_type = resource_node.resource_type
	gather_spot = _compute_gather_spot(resource_node)
	state = State.TO_RESOURCE
	_job_move_to(gather_spot)

# ---------------- Loop ----------------

func _physics_process(delta: float) -> void:
	match state:
		State.IDLE:
			_update_movement(delta)

		State.TO_RESOURCE:
			_update_movement(delta)
			if _at_position(gather_spot):
				state = State.GATHERING
				gather_timer = 0.0

		State.GATHERING:
			_play_alias("attack_01")
			_go_underground()
			if is_instance_valid(target_resource):
				_face_point(target_resource)
			else:
				_to_idle()
				return
			gather_timer -= delta
			if gather_timer <= 0.0:
				gather_timer = gather_interval
				if !is_instance_valid(target_resource):
					_to_idle()
					return
				var can_take: int = capacity - carrying_amount
				if can_take <= 0:
					_go_to_dropoff()
					return
				var took: int = target_resource.harvest(min(gather_rate, can_take))
				if took > 0:
					carrying_amount += took
					if carrying_amount >= capacity:
						_go_to_dropoff()
				else:
					if carrying_amount > 0:
						_go_to_dropoff()
					else:
						_to_idle()

		State.TO_DROPOFF:
			_update_movement(delta)
			if _at_position(dropoff_spot):
				state = State.DEPOSITING

		State.DEPOSITING:
			if carrying_amount > 0 and carrying_type != "":
				ResourceManager.add(carrying_type, carrying_amount)
			carrying_amount = 0
			if is_instance_valid(target_resource) and _resource_has_amount(target_resource):
				gather_spot = _compute_gather_spot(target_resource)
				state = State.TO_RESOURCE
				_set_avoidance(true)
				_job_move_to(gather_spot)
			else:
				_set_avoidance(true)
				_to_idle()

	if not is_dead and anim_player and state != State.GATHERING:
		if velocity.length() > 0.05:
			_play_alias("walk")
		else:
			_play_alias("idle")

func _update_movement(delta: float) -> void:
	_face_move_direction(delta)
	if navigation_agent == null:
		return

	# stoppradie per läge
	var stop_dist: float = 0.2
	if state == State.TO_RESOURCE or state == State.TO_DROPOFF:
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

	# Stanna vid manuell target
	if is_manual_move:
		if navigation_agent.is_navigation_finished() or global_position.distance_to(manual_target) <= manual_move_stop_radius:
			is_manual_move = false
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
	_surface()
	var drop: Node3D = _nearest_dropoff()
	if drop != null:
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

func _compute_gather_spot(res: Node) -> Vector3:
	var center: Vector3 = _resource_center(res)
	var r: float = max(1.6, interact_radius * 0.9)
	var base_angle: float = float(unit_id % 32) / 32.0 * TAU
	var j: float = float((unit_id * 1103515245 + 12345) & 1023) / 1023.0
	var jitter_r: float = lerp(-0.25, 0.25, j)
	var jitter_a: float = lerp(-0.35, 0.35, j)
	var angle: float = base_angle + jitter_a
	var rad: float = r + jitter_r
	return center + Vector3(rad * cos(angle), 0.0, rad * sin(angle))

func _dropoff_center(drop: Node3D) -> Vector3:
	return _get_dropoff_point(drop)

func _compute_dropoff_spot(drop: Node3D) -> Vector3:
	var center: Vector3 = _dropoff_center(drop)
	var r: float = max(1.4, interact_radius * 0.8) # något tajtare än gather
	var base_angle: float = float((unit_id * 3) % 32) / 32.0 * TAU
	var j: float = float((unit_id * 1664525 + 1013904223) & 1023) / 1023.0
	var jitter_r: float = lerp(-0.20, 0.20, j)
	var jitter_a: float = lerp(-0.30, 0.30, j)
	var angle: float = base_angle + jitter_a
	var rad: float = r + jitter_r
	return center + Vector3(rad * cos(angle), 0.0, rad * sin(angle))

func _to_idle() -> void:
	_surface()
	state = State.IDLE
	
	# nolla “jobb” och manuell rörelse
	target_resource = null
	carrying_type = ""
	carrying_amount = 0
	is_manual_move = false
	manual_target = global_position

	# stoppa allt rörelsemässigt
	computed_velocity = Vector3.ZERO
	velocity = Vector3.ZERO
	if navigation_agent:
		navigation_agent.set_velocity(Vector3.ZERO)
		# “kapa” pathen genom att sätta målet till nuvarande position
		navigation_agent.set_target_position(global_position)
		# (om din Godot-version har det: navigation_agent.clear_path())

	# tillbaka till normal avoidance (ifall vi stängde av vid dropoff)
	_set_avoidance(true)
	# litet stop-avstånd i idle så inget drar iväg
	navigation_agent.target_desired_distance = 0.2

func set_selected(selected: bool) -> void:
	if selection_marker:
		if "visible" in selection_marker:
			selection_marker.visible = selected
		elif selection_marker.has_method("show") and selection_marker.has_method("hide"):
			if selected: selection_marker.show()
			else: selection_marker.hide()

func _set_avoidance(enabled: bool) -> void:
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

func _surface() -> void:
	if not _is_underground:
		return
	_is_underground = false
	visible = true
