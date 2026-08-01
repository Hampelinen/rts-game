#Script DayNightCycle.gd

extends Node

signal day_night_changed(is_night: bool)

@export var day_length_seconds: float = 300.0  # hur lång en hel dygnscykel är i realtid
@export var night_threshold: float = 0.6        # var på cykeln (0-1) natten börjar
@export var day_threshold: float = 0.15         # var natten slutar och dagen börjar igen

var time_of_day: float = 0.25  # 0 = midnatt, 0.25 = gryning, 0.5 = middag, 0.75 = skymning
var is_night: bool = false

var _sun: DirectionalLight3D = null
var _env: WorldEnvironment = null

const DAY_SUN_COLOR: Color = Color("#FFF4E0")
const NIGHT_SUN_COLOR: Color = Color("#93A5D1")
const DAY_ENERGY: float = 1.0
const NIGHT_ENERGY: float = 0.35
const MIN_AMBIENT_ENERGY: float = 0.35
const MAX_AMBIENT_ENERGY: float = 0.6
const NIGHT_AMBIENT_COLOR: Color = Color(0.25, 0.3, 0.45)
const DAY_AMBIENT_COLOR: Color = Color(1.0, 1.0, 1.0)

func _ready() -> void:
	_apply_visuals()
	_check_night_state()

func _process(delta: float) -> void:
	if _sun == null or _env == null:
		_sun = get_tree().get_first_node_in_group("sun")
		_env = get_tree().get_first_node_in_group("sky_environment")
		if _sun == null:
			return  # scenen har inte laddats klart än, testa igen nästa frame

	time_of_day = fmod(time_of_day + delta / day_length_seconds, 1.0)
	_apply_visuals()
	_check_night_state()

func _check_night_state() -> void:
	var should_be_night: bool = time_of_day >= night_threshold or time_of_day < day_threshold
	if should_be_night != is_night:
		is_night = should_be_night
		day_night_changed.emit(is_night)

func _apply_visuals() -> void:
	var brightness: float = clamp(sin(time_of_day * TAU), 0.0, 1.0)

	if _sun:
		_sun.rotation_degrees.x = time_of_day * 360.0 - 90.0
		_sun.light_energy = lerp(NIGHT_ENERGY, DAY_ENERGY, brightness)
		_sun.light_color = DAY_SUN_COLOR.lerp(NIGHT_SUN_COLOR, 1.0 - brightness)

	if _env and _env.environment:
		var env := _env.environment
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = NIGHT_AMBIENT_COLOR.lerp(DAY_AMBIENT_COLOR, brightness)
		env.ambient_light_energy = lerp(MIN_AMBIENT_ENERGY, MAX_AMBIENT_ENERGY, brightness)
