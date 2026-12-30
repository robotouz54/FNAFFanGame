extends Node

const MUSIC_BOX_ECHO_CAMERA := 10
const MUSIC_BOX_REMOTE_CAMERAS: Array[int] = [9, 8, 11]
const LURE_CAM_ROOMS: PackedStringArray = [
	"fireescape", "storage", "northhall", "janitorcloset", "backstage",
	"frontauditorium", "coliseum", "westhall", "southhall", "tearoom",
	"commonroom", "auditoriumenterance", "auditorium"
]
const COMMONROOM_POSE := "pose_listening_commonroom"
const AWAKE_POSE := "pose_awake_commonroom"
const STANDING_POSE := "pose_stand_general"
# Her karakterin kendi yÃ¼rÃ¼yÃ¼ÅŸ kÃ¼tÃ¼phanesi var (Melih tarafÄ±: pose_zombie_walk_melih).
const WALKING_POSE := "pose_zombie_walk_ouz"
## Spotlar arası yürüyüş süresinin çarpanı (2.0 = iki kat yavaş/uzun süreli yürüyüş).
const WALK_DURATION_MULTIPLIER: float = 2.0
## YÃ¼rÃ¼yÃ¼ÅŸ animasyonunun hÄ±z geÃ§iÅŸ sÃ¼resi (saniye).
const WALK_ANIMATION_FADE_SECONDS: float = 0.3
const KICKING_POSE := "pose_kicking"
const JUMPSCARE_POSE := "pose_jumpscare"

const TRANSFORMING_BUS_NAME := "TransformingEcho"
const TRANSFORMING_REVERB_ROOM_SIZE := 0.5
const TRANSFORMING_REVERB_DAMPING := 0.15
const TRANSFORMING_REVERB_WET := 0.5
const MAP_LIGHT_COUNT := 20
const FIRST_KNOCK_SOUND: AudioStream = preload("res://audio/knockfirst.wav")
const JUMPSCARE_SOUND: AudioStream = preload("res://audio/jumpscare.wav")

## YÃ¼rÃ¼yÃ¼ÅŸ hÄ±z geÃ§iÅŸi (Tween) tamamlandÄ±ÄŸÄ±nda veya iptal edildiÄŸinde yayÄ±nlanÄ±r.
signal _walk_speed_fade_finished()

@export_group("Karamsar WorldEnvironment")
@export_range(1.0, 30.0, 0.5) var dread_env_fade_seconds: float = 10.0
@export var dread_bg_color: Color = Color(0.18, 0.28, 0.44, 1.0)
@export var dread_fog_color: Color = Color(0.28, 0.44, 0.68, 1.0)
@export_range(0.0, 0.1, 0.001) var dread_fog_density: float = 0.003
@export_range(0.0, 1.0, 0.05) var dread_blue_tint: float = 0.28

@export_group("Transforming")
@export_range(0.0, 1.0, 0.05) var transforming_reverb_wet: float = TRANSFORMING_REVERB_WET

@export_group("Jumpscare")
@export_range(0.2, 5.0, 0.1) var jumpscare_time: float = 1.4
@export_range(0.05, 3.0, 0.01) var jumpscare_shake: float = 0.18
@export_range(1.0, 60.0, 0.5) var jumpscare_rotation_shake_deg: float = 7.5
@export_range(0.0, 1.0, 0.05) var jumpscare_lunge: float = 0.18
@export_group("Attack Timing")
@export_range(0.02, 2.0, 0.02) var camera_approach_walk_seconds: float = 0.08
@export_range(0.02, 1.0, 0.01) var door_break_dash_seconds: float = 0.12

# ---------------------------------------------------------------------------
# KAPI / TEKME ANIMASYONU BEKLEMELERI (saniye)
# -1  -> Difficulties.gd'deki zorluk degerini kullan (MEVCUT COOLDOWN BOZULMAZ)
# 0+  -> Yazdigin sayiyi sabit bekleme olarak kullan (zorluk seviyesine bakmaz)
# Ornek: kick_display_seconds = 0.8 -> tekme pozu 0.8 sn gorunur.
# ---------------------------------------------------------------------------
@export_range(-1.0, 30.0, 0.05) var door_window_pre_wait_seconds: float = -1.0
@export_range(-1.0, 30.0, 0.05) var broken_door_wait_min_seconds: float = -1.0
@export_range(-1.0, 30.0, 0.05) var broken_door_wait_max_seconds: float = -1.0
@export_range(-1.0, 10.0, 0.05) var kick_delay_min_seconds: float = -1.0
@export_range(-1.0, 10.0, 0.05) var kick_delay_max_seconds: float = -1.0
@export_range(-1.0, 5.0, 0.05) var kick_display_seconds: float = -1.0
@export_range(-1.0, 10.0, 0.05) var post_break_jumpscare_min_seconds: float = -1.0
@export_range(-1.0, 10.0, 0.05) var post_break_jumpscare_max_seconds: float = -1.0

var _ouz: Node3D
var _animation: AnimationPlayer
var _walk_speed_tween: Tween
var _walk_speed_fade_waiting: bool = false
var _walk_animation_slowed: bool = false
var _spots: Node3D
var _monster_spots: Node3D
var _door: DoorSystem
var _lure_sounds: Array[AudioStreamPlayer3D] = []
var _music_box: AudioStreamPlayer3D
var _music_box_2: AudioStreamPlayer3D
var _music_box_late: AudioStreamPlayer3D
var _camera_ui: CameraSystemUI
var _game: GameManager
var _audio_listener: AudioListener3D
var _player_camera: PlayerCamera
var _scare_camera: Camera3D
var _jumpscare_camera: Camera3D
var _world_env: WorldEnvironment
var _env: Environment
var _env_initialized := false
var _map_lights: Array[Light3D] = []
var _init_light_colors: Array[Color] = []
var _dread_tween: Tween
var _init_bg_color: Color
var _init_fog_enabled: bool
var _init_fog_color: Color
var _init_fog_density: float
var _transforming_sound: Node
var _transforming_reverb: AudioEffectReverb
var _first_knock_sound: AudioStreamPlayer3D
var _door_break_sound: AudioStreamPlayer3D
var _jumpscare_sound: AudioStreamPlayer3D
var _hide_controller: HideController
var _office_ambience: AudioStreamPlayer
var _charge := 1.0
var _charge_drain_multiplier := 1.0
var _awake := false
var _sequence_running := false
var _ended := false
var _room := "commonroom"
var _ouz_scale := Vector3.ONE
var _alt_song_active := false
var _next_request_timer := 0.0
var _request_active := false
var _request_waiting_for_cameras := false
var _late_start_pending := false
var _request_left := 0.0
var debug_mode: bool = false


func _ready() -> void:
	var world := get_tree().root
	_ouz = world.find_child("Ouz", true, false) as Node3D
	
	# --- GÃœNCELLENEN KISIM: Yeni kopya iÃ§in AnimationPlayer arama ---
	_animation = world.find_child("AnimationPlayerOuz", true, false) as AnimationPlayer
	if not _animation:
		# EÄŸer eski isimle bulunamazsa, yeni eklenen "Melih_" altÄ±ndaki AnimationPlayer'Ä± ara
		var melih_node = world.find_child("Melih_", true, false)
		if melih_node:
			_animation = melih_node.find_child("AnimationPlayer", true, false) as AnimationPlayer
		# EÄŸer "Melih_" yoksa sahnedeki ilk AnimationPlayer'Ä± al (son Ã§are)
		if not _animation:
			_animation = world.find_child("AnimationPlayer", true, false) as AnimationPlayer
	# ------------------------------------------------------------------
	
	_spots = world.find_child("OuzSpots", true, false) as Node3D
	_monster_spots = world.find_child("MonsterSpots", true, false) as Node3D
	_door = world.find_child("DoorSystem", true, false) as DoorSystem
	_music_box = world.find_child("MusicBox", true, false) as AudioStreamPlayer3D
	_music_box_2 = world.find_child("MusicBox2", true, false) as AudioStreamPlayer3D
	_music_box_late = world.find_child("MusicBoxLate", true, false) as AudioStreamPlayer3D
	_camera_ui = world.find_child("CameraSystemUI", true, false) as CameraSystemUI
	_game = world.find_child("GameManager", true, false) as GameManager
	_audio_listener = world.find_child("OfficeAudioListener", true, false) as AudioListener3D
	_office_ambience = world.find_child("OfficeAmbiance", true, false) as AudioStreamPlayer
	_player_camera = world.find_child("Camera3D", true, false) as PlayerCamera
	_scare_camera = world.find_child("ScareCam", true, false) as Camera3D
	_world_env = world.find_child("WorldEnvironment", true, false) as WorldEnvironment
	_transforming_sound = world.find_child("Transforming", true, false)
	_first_knock_sound = world.find_child("FirstKnockSound", true, false) as AudioStreamPlayer3D
	_door_break_sound = world.find_child("DoorBreakSound", true, false) as AudioStreamPlayer3D
	_jumpscare_sound = world.find_child("OuzJumpscareSound", true, false) as AudioStreamPlayer3D
	if not _jumpscare_sound:
		_jumpscare_sound = world.find_child("JumpscareSound", true, false) as AudioStreamPlayer3D
	_hide_controller = world.find_child("HideHitbox", true, false) as HideController
	if not _ouz or not _spots or not _animation or not _music_box or not _music_box_late or not _camera_ui:
		push_error("OuzAI: Ouz, OuzSpots, AnimationPlayerOuz (veya Melih_ altÄ±ndaki AnimationPlayer), MusicBox/MusicBoxLate veya CameraSystemUI eksik.")
		set_process(false)
		return
	_setup_world_environment()
	_setup_map_lights(world)
	_reset_dread_environment_and_lights()
	for sound_name: String in ["LureSound", "LureSound2", "LureSound3"]:
		var lure_player := world.find_child(sound_name, true, false) as AudioStreamPlayer3D
		if lure_player:
			lure_player.max_distance = 100.0
			lure_player.unit_size = 20.0
			lure_player.volume_db = AudioSettings.LURE_DB
			lure_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
			_lure_sounds.append(lure_player)
	if not _camera_ui.lure_requested.is_connected(_on_lure_requested):
		_camera_ui.lure_requested.connect(_on_lure_requested)
	if not _camera_ui.music_change_requested.is_connected(_on_music_change_requested):
		_camera_ui.music_change_requested.connect(_on_music_change_requested)

	_ensure_music_buses()
	_ensure_transforming_bus()
	_configure_transforming_sound()
	_ouz_scale = _ouz.global_transform.basis.get_scale()
	if _audio_listener:
		_audio_listener.make_current()
	if _office_ambience:
		_set_office_ambience_reduced(_camera_ui.is_open())
	if not _camera_ui.opened.is_connected(_on_camera_system_opened):
		_camera_ui.opened.connect(_on_camera_system_opened)
	if not _camera_ui.closed.is_connected(_on_camera_system_closed):
		_camera_ui.closed.connect(_on_camera_system_closed)
	_teleport_to("commonroom", COMMONROOM_POSE)
	call_deferred("_run_startup_reset_sequence")
	_charge = 1.0
	_alt_song_active = false
	_request_active = false
	_request_waiting_for_cameras = false
	_request_left = 0.0
	if not debug_mode:
		_schedule_next_song_request()
	_music_box_late.stop()
	if _music_box_2:
		_music_box_2.stop()
		_music_box_2.global_position = _ouz.global_position
		_music_box_2.max_distance = 100.0
		_music_box_2.unit_size = 12.0
		_music_box_2.volume_db = AudioSettings.MUTED_DB
		_music_box_2.max_db = AudioSettings.MUSIC_BOX_MAX_DB
		_music_box_2.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		if _music_box_2.stream is AudioStreamOggVorbis:
			(_music_box_2.stream as AudioStreamOggVorbis).loop = true
	_music_box.global_position = _ouz.global_position


func _run_startup_reset_sequence() -> void:
	await get_tree().create_timer(0.1).timeout
	if _ended:
		return
	var target_room := _room if not _room.is_empty() else "commonroom"
	_teleport_to(target_room, COMMONROOM_POSE)
	print("OuzAI: after startup reset, ouz pos=", _ouz.global_position)
	_music_box.max_distance = 100.0
	_music_box.unit_size = 12.0
	_music_box.volume_db = AudioSettings.MUTED_DB
	_music_box.max_db = AudioSettings.MUSIC_BOX_MAX_DB
	_music_box.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	_music_box_late.bus = "MusicBoxLateEcho"
	_music_box_late.volume_db = AudioSettings.MUSIC_BOX_LATE_DB
	_music_box_late.max_db = AudioSettings.MUSIC_BOX_MAX_DB
	_music_box_late.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	if _first_knock_sound:
		if _first_knock_sound.stream == null:
			_first_knock_sound.stream = FIRST_KNOCK_SOUND
		_first_knock_sound.max_distance = 100.0
		_first_knock_sound.unit_size = 20.0
	if _jumpscare_sound:
		if _jumpscare_sound.stream == null:
			_jumpscare_sound.stream = JUMPSCARE_SOUND
		_jumpscare_sound.volume_db = AudioSettings.JUMPSCARE_DB
		_jumpscare_sound.bus = AudioSettings.ensure_jumpscare_bus()
		_jumpscare_sound.process_mode = Node.PROCESS_MODE_ALWAYS
		if _jumpscare_sound is AudioStreamPlayer3D:
			var scare_3d := _jumpscare_sound as AudioStreamPlayer3D
			scare_3d.max_db = AudioSettings.WORLD_AUDIO_MAX_DB
			scare_3d.max_distance = 100.0
			scare_3d.unit_size = 20.0
	if _music_box.stream is AudioStreamOggVorbis:
		(_music_box.stream as AudioStreamOggVorbis).loop = true
	_update_music_bus()
	_music_box.play()
	_camera_ui.set_music_box_alt_active(false)
	_camera_ui.set_song_request_state(false, 0.0)
	_camera_ui.set_music_box_enabled(true)
	_camera_ui.set_music_box_charge(_charge)
	if _game:
		_game.night_won.connect(_on_game_finished)
		_game.night_lost.connect(_on_game_finished)


func _schedule_next_song_request() -> void:
	_next_request_timer = Difficulties.random_time(Difficulties.OUZ, &"song_change_request_interval_min", &"song_change_request_interval_max")


func set_charge_drain_multiplier(multiplier: float) -> void:
	_charge_drain_multiplier = maxf(multiplier, 0.0)


func _process(delta: float) -> void:
	if _ended or _awake or _sequence_running:
		return
	if debug_mode:
		_charge = 1.0
		_camera_ui.set_music_box_charge(_charge)
		_update_music_bus()
		return
	if _camera_ui.is_music_box_winding():
		_charge = minf(_charge + delta / maxf(Difficulties.time(Difficulties.OUZ, &"full_wind_seconds"), 0.1), 1.0)
	else:
		_charge = maxf(_charge - delta / maxf(Difficulties.time(Difficulties.OUZ, &"charge_drain_seconds"), 0.1) * _charge_drain_multiplier, 0.0)
	_camera_ui.set_music_box_charge(_charge)
	_update_music_bus()
	if _charge <= 0.0 and not _late_start_pending:
		_force_classic_late_from_music_box()
		return
	if _late_start_pending:
		return

	if _request_active:
		var dur := maxf(Difficulties.time(Difficulties.OUZ, &"song_change_request_duration"), 0.1)
		_request_left = maxf(_request_left - delta, 0.0)
		var progress := _request_left / dur
		_camera_ui.set_song_request_state(true, progress)
		if _request_left <= 0.0:
			_request_active = false
			_camera_ui.set_song_request_state(false, 0.0)
			if _late_start_pending:
				_schedule_next_song_request()
			else:
				_force_classic_late_from_music_box()
				return
	else:
		if _request_waiting_for_cameras:
			if _camera_ui.is_camera_feed_active():
				_start_song_change_request()
		else:
			_next_request_timer = maxf(_next_request_timer - delta, 0.0)
			if _next_request_timer <= 0.0:
				if _camera_ui.is_camera_feed_active():
					_start_song_change_request()
				else:
					_request_waiting_for_cameras = true


func _start_song_change_request() -> void:
	if _ended or _awake or _sequence_running or _late_start_pending or debug_mode or _request_active:
		_request_waiting_for_cameras = false
		return
	_request_waiting_for_cameras = false
	_request_active = true
	_request_left = maxf(Difficulties.time(Difficulties.OUZ, &"song_change_request_duration"), 0.1)
	_camera_ui.set_song_request_state(true, 1.0)


func _on_music_change_requested() -> void:
	if _ended or _awake or _sequence_running:
		return
	_alt_song_active = not _alt_song_active
	_camera_ui.set_music_box_alt_active(_alt_song_active)
	_switch_active_song_player()
	_update_music_bus()

	if _request_active:
		_request_active = false
		_request_left = 0.0
		_camera_ui.set_song_request_state(false, 0.0)
		_schedule_next_song_request()
		return

	if not _late_start_pending:
		_late_start_pending = true
		await get_tree().create_timer(Difficulties.random_time(Difficulties.OUZ, &"music_change_late_delay_min", &"music_change_late_delay_max")).timeout
		if _ended or _awake or _sequence_running:
			_late_start_pending = false
			return
		_force_classic_late_from_music_box()
		_late_start_pending = false


func _switch_active_song_player() -> void:
	var active_player := _get_active_song_player()
	var inactive_player := _music_box_2 if active_player == _music_box else _music_box
	if inactive_player and inactive_player != active_player and is_instance_valid(inactive_player) and inactive_player.playing:
		inactive_player.stream_paused = true
	if active_player and is_instance_valid(active_player):
		active_player.global_position = _ouz.global_position
		if active_player.stream is AudioStreamOggVorbis:
			(active_player.stream as AudioStreamOggVorbis).loop = true
		active_player.stream_paused = false
		if not active_player.playing and active_player.stream != null:
			active_player.play()


func _get_active_song_player() -> AudioStreamPlayer3D:
	if _alt_song_active and _music_box_2 and is_instance_valid(_music_box_2):
		return _music_box_2
	return _music_box


func _force_classic_late_from_music_box() -> void:
	_request_active = false
	_request_waiting_for_cameras = false
	_request_left = 0.0
	_alt_song_active = false
	_camera_ui.set_music_box_alt_active(false)
	_camera_ui.set_song_request_state(false, 0.0)
	if _music_box and is_instance_valid(_music_box):
		_music_box.stop()
	if _music_box_2 and is_instance_valid(_music_box_2):
		_music_box_2.stop()
	_begin_wake_sequence()


func _begin_wake_sequence() -> void:
	if _sequence_running or _awake or _ended:
		return
	_sequence_running = true
	_awake = true
	_request_active = false
	_request_waiting_for_cameras = false
	_request_left = 0.0
	_start_dread_environment_fade()
	_camera_ui.set_song_request_state(false, 0.0)
	_camera_ui.set_music_box_late_active(true)
	_camera_ui.set_music_box_enabled(false, true)
	_music_box.stop()
	if _music_box_2:
		_music_box_2.stop()
	_music_box_late.global_position = _ouz.global_position
	_music_box_late.max_distance = 100.0
	_music_box_late.unit_size = 12.0
	if _music_box_late.stream is AudioStreamOggVorbis:
		(_music_box_late.stream as AudioStreamOggVorbis).loop = true
	_music_box_late.play()
	if _player_camera:
		_player_camera.shake(0.035, 2.0)
	_update_music_bus()
	var wake_delay := Difficulties.random_time(Difficulties.OUZ, &"wake_delay_min", &"wake_delay_max")
	if wake_delay > 0.0:
		await get_tree().create_timer(wake_delay).timeout
	if _ended:
		return

	await _play_pose_with_signal(AWAKE_POSE, true)
	await _wait_commonroom_pose_change()
	if _ended:
		return
	if _room == "commonroom" and _spots and _spots.get_node_or_null("ouzSpot_commonroom2"):
		await _teleport_with_signal("commonroom2", STANDING_POSE, 1.0, true)
		_room = "commonroom"
	else:
		await _play_pose_with_signal(STANDING_POSE, true)
	await _wait_commonroom_pose_change()
	if _ended:
		return

	await _teleport_with_signal("southhall", STANDING_POSE, 1.0, true)
	if _ended:
		return
	await _wait_in_room()
	if _ended:
		return

	# --- preSouthhall ZORUNLU GEÇİŞ ---
	var pre_southhall_spot := _get_walk_marker("preSouthhall")
	var pre_door_spot := _get_walk_marker("preDoorWindow")
	if not pre_southhall_spot:
		push_error("OuzAI: preSouthhall marker'ı bulunamadı! southhall -> preDoorWindow atlaması engellendi.")
		_sequence_running = false
		return
	if pre_door_spot and pre_southhall_spot.global_position.distance_to(pre_door_spot.global_position) < 0.1:
		push_error("OuzAI: preSouthhall ve preDoorWindow aynı konumda! Akış durduruldu.")
		_sequence_running = false
		return

	await _walk_to_room_with_signal("preSouthhall", STANDING_POSE, Difficulties.time(Difficulties.OUZ, &"office_approach_walk_seconds"))
	if _ended:
		return

	# Konum doğrulaması: gerçekten preSouthhall'a ulaştı mı?
	if _ouz.global_position.distance_to(pre_southhall_spot.global_position) > 0.5:
		push_error("OuzAI: preSouthhall'a ulaşılamadı, mevcut konum: %s" % str(_ouz.global_position))
		_sequence_running = false
		return
	# ---------------------------------

	await get_tree().create_timer(_attack_time(door_window_pre_wait_seconds, &"door_window_pre_wait_seconds")).timeout
	if _ended:
		return

	var has_door_window_access := await _wait_for_door_window_access()
	if _ended or not has_door_window_access:
		return

	await _walk_to_room("preDoorWindow", STANDING_POSE, Difficulties.time(Difficulties.OUZ, &"office_approach_walk_seconds"))
	if _ended:
		return
	await _walk_to_room("DoorWindow", STANDING_POSE, Difficulties.time(Difficulties.OUZ, &"office_approach_walk_seconds"))
	if _ended:
		return

	var door_already_broken := _door != null and is_instance_valid(_door) and _door.is_broken
	var was_watching_cameras := _camera_ui != null and _camera_ui.is_open()

	if door_already_broken:
		var broken_wait := _attack_random_time(broken_door_wait_min_seconds, &"broken_door_wait_min", broken_door_wait_max_seconds, &"broken_door_wait_max")
		if broken_wait > 0.0:
			await get_tree().create_timer(broken_wait).timeout
		if _ended:
			return
	elif was_watching_cameras:
		pass
	else:
		var kick_delay := _attack_random_time(kick_delay_min_seconds, &"door_window_kick_delay_min", kick_delay_max_seconds, &"door_window_kick_delay_max")
		if kick_delay > 0.0:
			await get_tree().create_timer(kick_delay).timeout
		if _ended:
			return

		_lock_and_exit_camera_on_kick()
		_play_animation_clip(KICKING_POSE)
		_break_door_stage3()
		_shake_camera_on_door_kick(0.7, 0.6)

		await get_tree().create_timer(_attack_time(kick_display_seconds, &"kick_pose_display_seconds")).timeout
		if _ended:
			return

		_set_pose(STANDING_POSE)
		var stand_wait := _attack_random_time(post_break_jumpscare_min_seconds, &"post_break_jumpscare_delay_min", post_break_jumpscare_max_seconds, &"post_break_jumpscare_delay_max")
		if stand_wait > 0.0:
			await get_tree().create_timer(stand_wait).timeout
		if _ended:
			return

	_sequence_running = false
	await _start_jumpscare(door_already_broken)


func _lock_and_exit_camera_on_kick() -> void:
	if not _camera_ui or not is_instance_valid(_camera_ui):
		return
	_camera_ui.lock_cams("ouz_kicking")
	if _camera_ui.is_open():
		if _camera_ui.has_method("force_close"):
			_camera_ui.force_close()
		elif _camera_ui.has_method("interrupt_for_jumpscare"):
			_camera_ui.interrupt_for_jumpscare()


func _shake_camera_on_door_kick(intensity: float, duration: float) -> void:
	if not _player_camera or not is_instance_valid(_player_camera):
		return
	if _camera_ui and is_instance_valid(_camera_ui) and _camera_ui.is_open():
		return
	if _player_camera.has_method("shake"):
		_player_camera.shake(intensity, duration)
	var base_pos := _player_camera.position
	var base_rot := _player_camera.rotation
	var elapsed := 0.0
	var shake_dur := maxf(duration, 0.05)
	while elapsed < shake_dur and not _ended:
		await get_tree().process_frame
		if not is_instance_valid(_player_camera):
			return
		elapsed += get_process_delta_time()
		var decay := 1.0 - clampf(elapsed / shake_dur, 0.0, 1.0)
		var jitter := intensity * 0.08 * decay
		_player_camera.position = base_pos + Vector3(
			randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-0.5, 0.5)
		) * jitter
		var rot_jitter := deg_to_rad(10.0 * intensity * decay)
		_player_camera.rotation = base_rot + Vector3(
			randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-0.6, 0.6)
		) * rot_jitter
	if is_instance_valid(_player_camera):
		_player_camera.position = base_pos
		_player_camera.rotation = base_rot


func _setup_world_environment() -> void:
	if not _world_env or not is_instance_valid(_world_env):
		return
	_env = _world_env.environment
	if not _env:
		_env = Environment.new()
		_world_env.environment = _env
	if _env_initialized:
		return
	_init_bg_color = _env.background_color
	_init_fog_enabled = _env.fog_enabled
	_init_fog_color = _env.fog_light_color
	_init_fog_density = _env.fog_density
	_env_initialized = true


func _setup_map_lights(world: Node) -> void:
	var already_captured := not _map_lights.is_empty() and _map_lights.size() == _init_light_colors.size()
	var lights_parent := world.find_child("isiklar", true, false) as Node
	if not already_captured:
		_map_lights.clear()
		_init_light_colors.clear()
	for idx in range(1, MAP_LIGHT_COUNT + 1):
		var light_name := "isiks%d" % idx
		var light_node: Light3D = null
		if lights_parent:
			light_node = lights_parent.find_child(light_name, true, false) as Light3D
		if not light_node:
			light_node = world.find_child(light_name, true, false) as Light3D
		if light_node and not already_captured:
			_map_lights.append(light_node)
			_init_light_colors.append(light_node.light_color)


func _tint_color_blue(base_color: Color, strength: float) -> Color:
	var s := clampf(strength, 0.0, 1.0)
	var tinted := base_color.lerp(Color(0.55, 0.78, 1.0, base_color.a), s)
	tinted.r = minf(tinted.r, base_color.r * lerp(1.0, 0.85, s))
	tinted.g = minf(tinted.g, base_color.g * lerp(1.0, 0.95, s))
	tinted.b = maxf(tinted.b, base_color.b)
	return tinted


func _reset_dread_environment_and_lights() -> void:
	if _dread_tween and _dread_tween.is_valid():
		_dread_tween.kill()
		_dread_tween = null

	if _env and _env_initialized:
		if _env.background_mode == Environment.BG_COLOR:
			_env.background_color = _init_bg_color
		_env.fog_enabled = _init_fog_enabled
		_env.fog_light_color = _init_fog_color
		_env.fog_density = _init_fog_density

	for i in range(mini(_map_lights.size(), _init_light_colors.size())):
		var light_node := _map_lights[i]
		if light_node and is_instance_valid(light_node):
			light_node.light_color = _init_light_colors[i]


func _start_dread_environment_fade() -> void:
	var duration := maxf(dread_env_fade_seconds, 0.1)
	if _dread_tween and _dread_tween.is_valid():
		_dread_tween.kill()

	var has_env := _env != null
	if not has_env:
		_setup_world_environment()
		has_env = _env != null

	if has_env:
		if _env.background_mode == Environment.BG_COLOR:
			_env.background_color = _init_bg_color
		_env.fog_enabled = true
		_env.fog_light_color = _init_fog_color if _init_fog_enabled else dread_fog_color
		_env.fog_density = _init_fog_density if _init_fog_enabled else 0.0

	for i in range(mini(_map_lights.size(), _init_light_colors.size())):
		var light_node := _map_lights[i]
		if light_node and is_instance_valid(light_node):
			light_node.light_color = _init_light_colors[i]

	if not has_env and _map_lights.is_empty():
		return

	_dread_tween = create_tween()
	_dread_tween.set_parallel(true)
	_dread_tween.set_trans(Tween.TRANS_SINE)
	_dread_tween.set_ease(Tween.EASE_IN_OUT)

	if has_env:
		if _env.background_mode == Environment.BG_COLOR:
			var target_bg := _init_bg_color.lerp(dread_bg_color, dread_blue_tint)
			_dread_tween.tween_property(_env, "background_color", target_bg, duration)
		var target_fog_color := _tint_color_blue(
			_init_fog_color if _init_fog_enabled else dread_fog_color,
			dread_blue_tint
		)
		var target_fog_density := maxf(_init_fog_density, dread_fog_density) if _init_fog_enabled else dread_fog_density
		_dread_tween.tween_property(_env, "fog_light_color", target_fog_color, duration)
		_dread_tween.tween_property(_env, "fog_density", target_fog_density, duration)

	for i in range(mini(_map_lights.size(), _init_light_colors.size())):
		var light_node := _map_lights[i]
		if light_node and is_instance_valid(light_node):
			var target_light := _tint_color_blue(_init_light_colors[i], dread_blue_tint)
			_dread_tween.tween_property(light_node, "light_color", target_light, duration)


func _break_door_stage3() -> void:
	if _door_break_sound and is_instance_valid(_door_break_sound):
		_door_break_sound.stop()
		if _door_break_sound.stream != null:
			_door_break_sound.pitch_scale = randf_range(0.8, 1.2)
			_door_break_sound.play()
	if _first_knock_sound and is_instance_valid(_first_knock_sound):
		_first_knock_sound.stop()
		if _first_knock_sound.stream != null:
			_first_knock_sound.pitch_scale = randf_range(0.8, 1.2)
			_first_knock_sound.play()
	if not _door or not is_instance_valid(_door):
		return
	var from_spot := _get_spot_node("DoorKnock")
	if not from_spot:
		from_spot = _get_spot_node("DoorWindow")
	var to_spot := _get_spot_node("Inside1")
	if not to_spot:
		to_spot = _get_spot_node("JumpscareOffice")
	var dir := Vector3.FORWARD
	if from_spot and to_spot:
		dir = to_spot.global_position - from_spot.global_position
		dir.y = 0.0
	if dir.is_zero_approx():
		dir = -_ouz.global_transform.basis.z
		dir.y = 0.0
	if not _door.is_broken:
		_door.set_stage(2)
		_door.break_door(dir)


func _wait_in_room() -> void:
	await get_tree().create_timer(Difficulties.random_time(Difficulties.OUZ, &"room_wait_min", &"room_wait_max")).timeout


func _wait_for_door_window_access() -> bool:
	var coordinator := get_parent()
	if not is_instance_valid(coordinator) or not coordinator.has_method("try_reserve_door_window"):
		push_error("OuzAI: DoorWindow rezervasyon kontrolcÃ¼sÃ¼ bulunamadÄ±.")
		return false
	while not _ended:
		if coordinator.call("try_reserve_door_window", self) == true:
			return true
		await _wait_in_room()
	return false


func _release_door_window() -> void:
	var coordinator := get_parent()
	if is_instance_valid(coordinator) and coordinator.has_method("release_door_window"):
		coordinator.call("release_door_window", self)


## -1 ise zorluk seviyesindeki degeri, diger durumlarda override degerini dondurur.
func _attack_time(override: float, difficulty_key: StringName) -> float:
	if override >= 0.0:
		return override
	return Difficulties.time(Difficulties.OUZ, difficulty_key)


## Iki override da -1 ise Difficulties.random_time kullanilir (ayni sonuc korunur).
func _attack_random_time(
	min_override: float,
	min_key: StringName,
	max_override: float,
	max_key: StringName
) -> float:
	if min_override < 0.0 and max_override < 0.0:
		return Difficulties.random_time(Difficulties.OUZ, min_key, max_key)
	var minimum := _attack_time(min_override, min_key)
	var maximum := _attack_time(max_override, max_key)
	return randf_range(minf(minimum, maximum), maxf(minimum, maximum))


func _wait_commonroom_pose_change() -> void:
	await get_tree().create_timer(Difficulties.random_time(Difficulties.OUZ, &"commonroom_pose_wait_min", &"commonroom_pose_wait_max")).timeout


func _play_pose_with_signal(pose_name: String, sync_transforming: bool = false) -> void:
	if _camera_ui:
		var transition_finished: Signal = _camera_ui.lost_signal_finished
		_camera_ui.play_lost_signal(Callable(self, "_set_pose").bind(pose_name))
		if sync_transforming:
			_play_transforming_sound()
		await transition_finished
	else:
		_set_pose(pose_name)
		if sync_transforming:
			_play_transforming_sound()


func _teleport_with_signal(
	room_name: String,
	pose_name: String,
	duration_multiplier: float = 1.0,
	sync_transforming: bool = false
) -> void:
	if _camera_ui:
		if not _camera_ui.is_camera_feed_active() and duration_multiplier > 1.0:
			_teleport_to(room_name, pose_name)
			if sync_transforming:
				_play_transforming_sound()
			var transition_time := (_camera_ui.lost_signal_time + _camera_ui.pending_after_lost_time) * duration_multiplier
			await get_tree().create_timer(transition_time).timeout
			return
		var transition_finished: Signal = _camera_ui.lost_signal_finished
		_camera_ui.play_lost_signal(Callable(self, "_teleport_to").bind(room_name, pose_name), duration_multiplier)
		if sync_transforming:
			_play_transforming_sound()
		await transition_finished
	else:
		_teleport_to(room_name, pose_name)
		if sync_transforming:
			_play_transforming_sound()


func _teleport_to(room_name: String, pose_name: String) -> void:
	var spot := _get_spot_node(room_name)
	if not spot:
		push_warning("OuzAI: %s spotu bulunamadÄ±." % room_name)
		return
	var next_transform := spot.global_transform
	next_transform.basis = next_transform.basis.orthonormalized().scaled(_ouz_scale)
	_ouz.global_transform = next_transform
	_ouz.visible = true
	print("OuzAI: teleported to ", room_name, " pos=", _ouz.global_position)
	_room = room_name
	_set_pose(pose_name)
	_music_box.global_position = _ouz.global_position

	if _music_box_2:
		_music_box_2.global_position = _ouz.global_position
	_music_box_late.global_position = _ouz.global_position


func _walk_to_room(room_name: String, pose_name: String, duration: float) -> void:
	var spot := _get_walk_marker(room_name)
	if not spot:
		push_warning("OuzAI: %s yÃ¼rÃ¼yÃ¼ÅŸ marker'Ä± bulunamadÄ±." % room_name)
		return
	await _walk_to_marker(spot, room_name, pose_name, duration)


func _get_walk_marker(room_name: String) -> Node3D:
	return _get_spot_node(room_name)


func _get_spot_node(spot_key: String) -> Node3D:
	if _spots:
		var direct := _spots.get_node_or_null("ouzSpot_" + spot_key) as Node3D
		if direct:
			return direct
		var plain := _spots.get_node_or_null(spot_key) as Node3D
		if plain:
			return plain
	var root := get_tree().root
	var fallback := root.find_child("ouzSpot_" + spot_key, true, false) as Node3D
	if fallback:
		return fallback
	return root.find_child(spot_key, true, false) as Node3D


func _walk_to_marker(spot: Node3D, room_name: String, pose_name: String, duration: float) -> void:
	if not spot:
		push_warning("OuzAI: %s yÃ¼rÃ¼yÃ¼ÅŸ marker'Ä± bulunamadÄ±." % room_name)
		return
	_begin_walk_animation()
	var start_xf := _ouz.global_transform
	var target_xf := spot.global_transform
	var start_basis := start_xf.basis.orthonormalized()
	var arrival_basis := target_xf.basis.orthonormalized()
	var facing_basis := arrival_basis
	var travel_direction := target_xf.origin - start_xf.origin
	travel_direction.y = 0.0
	if not travel_direction.is_zero_approx():
		# Modelin gÃ¶rsel Ã¶nÃ¼ +Z olduÄŸu iÃ§in (glTF/asset front) hedef yÃ¶nÃ¼ ters
		# kullanÄ±lÄ±r: gÃ¶rsel yÃ¼z hedefe bakar, sÄ±rtÄ± dÃ¶nÃ¼k yÃ¼rÃ¼mez.
		facing_basis = Basis.looking_at(-travel_direction.normalized(), Vector3.UP)
	var elapsed := 0.0
	var travel_time := maxf(duration, 0.01) * WALK_DURATION_MULTIPLIER
	while elapsed < travel_time and not _ended:
		await get_tree().process_frame
		elapsed += get_process_delta_time()
		var t := clampf(elapsed / travel_time, 0.0, 1.0)
		t = t * t * (3.0 - 2.0 * t)
		var walking_xf := Transform3D.IDENTITY
		walking_xf.origin = start_xf.origin.lerp(target_xf.origin, t)
		# Ä°lk %20'de gÃ¶vdeyi yÃ¼rÃ¼yÃ¼ÅŸ yÃ¶nÃ¼ne Ã§evir, kalan boyunca hedefe
		# bakÄ±ÅŸÄ± koru; son %25'te hedefin kendi rotasyonuna yumuÅŸakÃ§a dÃ¶n.
		var facing_turn := clampf(t / 0.2, 0.0, 1.0)
		facing_turn = facing_turn * facing_turn * (3.0 - 2.0 * facing_turn)
		var walking_basis := start_basis.slerp(facing_basis, facing_turn)
		var arrival_turn := clampf((t - 0.75) / 0.25, 0.0, 1.0)
		arrival_turn = arrival_turn * arrival_turn * (3.0 - 2.0 * arrival_turn)
		walking_basis = walking_basis.slerp(arrival_basis, arrival_turn)
		walking_xf.basis = walking_basis.scaled(_ouz_scale)
		_ouz.global_transform = walking_xf
		# YavaÅŸlama: son WALK_ANIMATION_FADE_SECONDS saniyede animasyon
		# hÄ±zÄ± 0'a iner; karakter durduÄŸunda animasyon da tamamen durur.
		if not _walk_animation_slowed and travel_time - elapsed <= WALK_ANIMATION_FADE_SECONDS:
			_prepare_walk_animation_stop(travel_time - elapsed)
	if _ended:
		# Jumpscare/Ã¶lÃ¼m yÃ¼rÃ¼yÃ¼ÅŸÃ¼ kesti: animasyon hÄ±zÄ±nÄ± hemen normale al.
		_reset_animation_speed()
		return
	target_xf.basis = arrival_basis.scaled(_ouz_scale)
	_ouz.global_transform = target_xf
	_room = room_name
	# VarÄ±ÅŸ: yÃ¼rÃ¼yÃ¼ÅŸ animasyonunu 1.0 -> 0.0 arasÄ±nda yavaÅŸlat, bitince
	# normal duruÅŸ pozuna dÃ¶n (hÄ±z bu arada tekrar 1.0'a alÄ±nÄ±r).
	await _finish_walk_animation()
	if _ended:
		return
	_set_pose(pose_name)
	_music_box.global_position = _ouz.global_position

	if _music_box_2:
		_music_box_2.global_position = _ouz.global_position
	_music_box_late.global_position = _ouz.global_position


func _walk_to_room_with_signal(room_name: String, pose_name: String, duration: float) -> void:
	var spot := _get_walk_marker(room_name)
	if not spot:
		push_warning("OuzAI: %s yÃ¼rÃ¼yÃ¼ÅŸ marker'Ä± bulunamadÄ±." % room_name)
		return
	if _camera_ui:
		var transition_finished: Signal = _camera_ui.lost_signal_finished
		_camera_ui.play_lost_signal(
			Callable(self, "_walk_to_marker").bind(spot, room_name, pose_name, duration)
		)
		await transition_finished
	else:
		await _walk_to_marker(spot, room_name, pose_name, duration)


## Tek seferlik animasyon karelerini 0. frame'de dondurmadan oynatir.
## Poz degistirme amaciyla _set_pose() kullanilir; hareketli animasyonlar icin bunu kullan.
func _play_animation_clip(pose_name: String) -> void:
	if not _animation or not is_instance_valid(_animation):
		return
	_animation.speed_scale = 1.0
	var resolved_name := _resolve_pose_animation_name(pose_name)
	if resolved_name.is_empty():
		_set_pose(pose_name)
		return
	_animation.play(resolved_name, 0.0, 1.0, false)


func _set_pose(pose_name: String, warn_on_missing: bool = true, do_reset: bool = true) -> void:
	if not _animation or not is_instance_valid(_animation):
		return
	# DuruÅŸ/jumpscare gibi pozlar asla donmuÅŸ hÄ±zla oynamasÄ±n.
	_animation.speed_scale = 1.0
	var resolved_name := _resolve_pose_animation_name(pose_name)
	if resolved_name.is_empty():
		if warn_on_missing:
			push_warning("OuzAI: AnimationPlayerOuz/%s animasyonu bulunamadÄ±." % pose_name)
		return
	if do_reset and _animation.has_animation("RESET") and resolved_name != "RESET":
		_animation.play("RESET", 0.0)
		_animation.advance(0.0)
	_animation.play(resolved_name, 0.0)
	_animation.advance(0.0)


## YÃ¼rÃ¼yÃ¼ÅŸÃ¼ baÅŸlatÄ±r: walk pozu oynatÄ±lÄ±r, ardÄ±ndan AnimationPlayer hÄ±zÄ±
## WALK_ANIMATION_FADE_SECONDS sÃ¼resinde 0.0 -> 1.0 arasÄ±nda yumuÅŸakÃ§a
## aÃ§Ä±lÄ±r. Tween karakterin hareketiyle paralel Ã§alÄ±ÅŸÄ±r, burada beklenmez.
func _begin_walk_animation() -> void:
	_kill_walk_speed_tween()
	_walk_animation_slowed = false
	_play_walk_pose()
	if _animation == null or not is_instance_valid(_animation):
		return
	_animation.speed_scale = 0.0
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_animation, "speed_scale", 2.0, WALK_ANIMATION_FADE_SECONDS)
	_walk_speed_tween = tween


## YÃ¼rÃ¼yÃ¼ÅŸ animasyonunun hÄ±zÄ±nÄ± mevcut deÄŸerden 0.0'a indirir. Bu tween
## karakterin durma anÄ±yla aynÄ± anda bittiÄŸi iÃ§in animasyon da tam durur.
func _prepare_walk_animation_stop(duration: float) -> void:
	if _animation == null or not is_instance_valid(_animation):
		return
	_walk_animation_slowed = true
	_kill_walk_speed_tween()
	var from_speed := _animation.speed_scale
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_animation, "speed_scale", 0.0, maxf(duration, 0.01)).from(from_speed)
	_walk_speed_tween = tween
	_walk_speed_fade_waiting = true
	tween.finished.connect(_on_walk_speed_fade_tween_finished)


## YÃ¼rÃ¼yÃ¼ÅŸ bittiÄŸinde bekleyen yavaÅŸlamayÄ± tamamlar ve hÄ±zÄ± 1.0'a geri alÄ±r.
## BÃ¶ylece sÄ±radaki animasyonlar (duruÅŸ, jumpscare) donmuÅŸ halde kalmaz.
func _finish_walk_animation() -> void:
	if _animation == null or not is_instance_valid(_animation):
		return
	if not _walk_animation_slowed:
		_prepare_walk_animation_stop(WALK_ANIMATION_FADE_SECONDS)
	if _walk_speed_fade_waiting:
		await _walk_speed_fade_finished
	_walk_speed_fade_waiting = false
	_kill_walk_speed_tween()
	if _animation != null and is_instance_valid(_animation):
		_animation.speed_scale = 2.0


func _on_walk_speed_fade_tween_finished() -> void:
	if not _walk_speed_fade_waiting:
		return
	_walk_speed_fade_waiting = false
	_walk_speed_fade_finished.emit()


## Bekleyen hÄ±z geÃ§iÅŸini iptal eder ve bekleyen coroutine'i uyandÄ±rÄ±r; bÃ¶ylece
## jumpscare/Ã¶lÃ¼m anÄ±nda await sonsuza kadar asÄ±lÄ± kalmaz.
func _kill_walk_speed_tween() -> void:
	if _walk_speed_tween != null and _walk_speed_tween.is_valid():
		_walk_speed_tween.kill()
	_walk_speed_tween = null
	if _walk_speed_fade_waiting:
		_walk_speed_fade_waiting = false
		_walk_speed_fade_finished.emit()


## Animasyon hÄ±zÄ±nÄ± her koÅŸulda 1.0'a dÃ¶ndÃ¼rÃ¼r (jumpscare, Ã¶lÃ¼m, oyun sonu).
func _reset_animation_speed() -> void:
	_kill_walk_speed_tween()
	if _animation != null and is_instance_valid(_animation):
		_animation.speed_scale = 2.0


## Jumpscare öncesi iskeleti RESET pozuna döndürür (tek frame).
func _reset_pose_for_jumpscare() -> void:
	if _animation == null or not is_instance_valid(_animation):
		return
	_animation.speed_scale = 1.0
	if _animation.has_animation("RESET"):
		_animation.play("RESET", 0.0)
		_animation.advance(0.0)


func _play_walk_pose() -> void:
	if _ended or _animation == null or not is_instance_valid(_animation):
		return
	var walk_name := _resolve_pose_animation_name(WALKING_POSE)
	if walk_name.is_empty():
		return
	_ensure_animation_loop(walk_name)
	_set_pose(walk_name, false)


func _ensure_animation_loop(animation_name: String) -> void:
	if _animation == null:
		return
	var animation := _animation.get_animation(animation_name)
	if animation == null:
		return
	if animation.loop_mode == Animation.LOOP_NONE:
		animation.loop_mode = Animation.LOOP_LINEAR


func _resolve_pose_animation_name(pose_name: String) -> String:
	if _animation.has_animation(pose_name):
		return pose_name
	for anim_name: StringName in _animation.get_animation_list():
		var s := String(anim_name)
		if s.to_lower() == pose_name.to_lower() or s.to_lower().ends_with("/" + pose_name.to_lower()):
			return s
	return ""


func _ensure_transforming_bus() -> void:
	var bus_idx := _ensure_bus(TRANSFORMING_BUS_NAME)
	if bus_idx < 0:
		return
	if AudioServer.get_bus_effect_count(bus_idx) == 0:
		_transforming_reverb = AudioEffectReverb.new()
		_transforming_reverb.room_size = TRANSFORMING_REVERB_ROOM_SIZE
		_transforming_reverb.damping = TRANSFORMING_REVERB_DAMPING
		_transforming_reverb.wet = transforming_reverb_wet
		AudioServer.add_bus_effect(bus_idx, _transforming_reverb)
	else:
		_transforming_reverb = AudioServer.get_bus_effect(bus_idx, 0) as AudioEffectReverb
		if _transforming_reverb:
			_transforming_reverb.room_size = TRANSFORMING_REVERB_ROOM_SIZE
			_transforming_reverb.damping = TRANSFORMING_REVERB_DAMPING
			_transforming_reverb.wet = transforming_reverb_wet


func _configure_transforming_sound() -> void:
	if not _transforming_sound or not is_instance_valid(_transforming_sound):
		return
	if _transforming_sound is AudioStreamPlayer:
		var p2d := _transforming_sound as AudioStreamPlayer
		p2d.volume_db = AudioSettings.TRANSFORMING_DB
		if AudioServer.get_bus_index(TRANSFORMING_BUS_NAME) >= 0:
			p2d.bus = TRANSFORMING_BUS_NAME
	elif _transforming_sound is AudioStreamPlayer3D:
		var p3d := _transforming_sound as AudioStreamPlayer3D
		p3d.volume_db = AudioSettings.TRANSFORMING_DB
		p3d.max_db = AudioSettings.WORLD_AUDIO_MAX_DB
		p3d.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		p3d.max_distance = 100.0
		p3d.unit_size = 20.0
		if AudioServer.get_bus_index(TRANSFORMING_BUS_NAME) >= 0:
			p3d.bus = TRANSFORMING_BUS_NAME


func _play_transforming_sound() -> void:
	if not _transforming_sound or not is_instance_valid(_transforming_sound):
		return
	_configure_transforming_sound()
	if _transforming_reverb:
		_transforming_reverb.room_size = TRANSFORMING_REVERB_ROOM_SIZE
		_transforming_reverb.damping = TRANSFORMING_REVERB_DAMPING
		_transforming_reverb.wet = transforming_reverb_wet
	if _transforming_sound is AudioStreamPlayer:
		var p2d := _transforming_sound as AudioStreamPlayer
		p2d.stop()
		if p2d.stream != null:
			p2d.play()
	elif _transforming_sound is AudioStreamPlayer3D:
		var p3d := _transforming_sound as AudioStreamPlayer3D
		if _audio_listener and is_instance_valid(_audio_listener):
			p3d.global_position = _audio_listener.global_position
		p3d.stop()
		if p3d.stream != null:
			p3d.play()


func _walk_to_camera_xz_in_jumpscare_pose(custom_duration: float = -1.0) -> void:
	if _ended or not _ouz or not is_instance_valid(_ouz):
		return
	_set_pose(JUMPSCARE_POSE)
	if not _player_camera or not is_instance_valid(_player_camera):
		return
	var start_xf := _ouz.global_transform
	var start_basis := start_xf.basis.orthonormalized()
	var cam_pos := _player_camera.global_position
	var target_origin := Vector3(cam_pos.x, start_xf.origin.y, cam_pos.z)
	var travel_vec := target_origin - start_xf.origin
	travel_vec.y = 0.0
	var target_basis := start_basis
	if not travel_vec.is_zero_approx():
		target_basis = Basis.looking_at(travel_vec.normalized(), Vector3.UP)
	var elapsed := 0.0
	var chosen_duration := custom_duration if custom_duration > 0.0 else camera_approach_walk_seconds
	var travel_time := maxf(chosen_duration, 0.01)
	while elapsed < travel_time and not _ended:
		await get_tree().process_frame
		elapsed += get_process_delta_time()
		var t := clampf(elapsed / travel_time, 0.0, 1.0)
		var cur_cam := _player_camera.global_position
		var cur_target := Vector3(cur_cam.x, start_xf.origin.y, cur_cam.z)
		var step_xf := Transform3D.IDENTITY
		step_xf.origin = start_xf.origin.lerp(cur_target, t)
		step_xf.basis = start_basis.slerp(target_basis, t).scaled(_ouz_scale)
		_ouz.global_transform = step_xf
	_set_pose(JUMPSCARE_POSE)
	if _ended:
		return
	var final_cam := _player_camera.global_position
	var end_xf := Transform3D.IDENTITY
	end_xf.origin = Vector3(final_cam.x, start_xf.origin.y, final_cam.z)
	end_xf.basis = target_basis.scaled(_ouz_scale)
	_ouz.global_transform = end_xf
	_set_pose(JUMPSCARE_POSE)


func _start_jumpscare(door_was_already_broken: bool = false) -> void:
	if _ended:
		return
	if _camera_ui and is_instance_valid(_camera_ui):
		_camera_ui.set_input_blocked(true)
	var player_hidden := _hide_controller != null and _hide_controller.is_concealed()
	var was_watching_cameras := _camera_ui != null and _camera_ui.is_open()
	var cutscene_mgr := get_tree().get_first_node_in_group("jumpscare_cutscene_manager") as JumpscareCutsceneManager
	var context := JumpscareCutsceneManager.resolve_context(player_hidden, was_watching_cameras)
	var use_custom_cutscene := cutscene_mgr != null and cutscene_mgr.has_cutscene("ouz", context)

	if not use_custom_cutscene:
		var jumpscare_spot_name := "JumpscareDesk" if player_hidden else "JumpscareOffice"
		var target_spot := _get_spot_node(jumpscare_spot_name)
		if target_spot:
			_teleport_to(jumpscare_spot_name, JUMPSCARE_POSE)
		else:
			_room = jumpscare_spot_name
	# Erken poz atamasını RESET'e çek (asıl jumpscare pozu aşağıda RESET+1 frame sonrası uygulanır).
	_reset_pose_for_jumpscare()
	_ended = true
	_reset_animation_speed()
	_release_door_window()
	_reset_dread_environment_and_lights()
	if _camera_ui:
		_camera_ui.hide_mobile_exit_button()
		_camera_ui.set_mobile_hide_exit_mode(false)
		_camera_ui.lock_cams("jumpscare")
		if was_watching_cameras:
			_camera_ui.interrupt_for_jumpscare()
	if _player_camera:
		var scare_cam_is_usable := false
		if not player_hidden:
			_scare_camera = _resolve_scare_camera()
			scare_cam_is_usable = _scare_camera != null and is_instance_valid(_scare_camera)
		if scare_cam_is_usable:
			if not was_watching_cameras and not door_was_already_broken:
				_player_camera.snap_to_base()
			_jumpscare_camera = _scare_camera
			_force_jumpscare_camera_current()
		else:
			_jumpscare_camera = _player_camera
			_force_jumpscare_camera_current()
		_player_camera.set_frozen(true)
		var scare_controller := _jumpscare_camera as PlayerCamera
		if scare_controller:
			scare_controller.set_frozen(true)
			# Shake, jumpscare pozu başladıktan sonra tetiklenecek.
	if not door_was_already_broken and was_watching_cameras:
		_play_animation_clip(KICKING_POSE)
		_break_door_stage3()
		_shake_camera_on_door_kick(0.8, 0.7)

	# Jumpscare animasyonundan hemen önce: RESET -> 1 frame bekle -> jumpscare pozu.
	_reset_pose_for_jumpscare()
	await get_tree().process_frame
	if not use_custom_cutscene:
		_set_pose(JUMPSCARE_POSE, true, false)
	# Kamera shake efekti RESET tamamlandıktan sonra başlasın.
	if _jumpscare_camera and is_instance_valid(_jumpscare_camera):
		var jumpscare_controller := _jumpscare_camera as PlayerCamera
		if jumpscare_controller:
			jumpscare_controller.shake(jumpscare_shake * 0.5, jumpscare_time)
	if _jumpscare_sound and is_instance_valid(_jumpscare_sound):
		if _jumpscare_sound is AudioStreamPlayer3D:
			(_jumpscare_sound as AudioStreamPlayer3D).global_position = _ouz.global_position
		_jumpscare_sound.stop()
		if _jumpscare_sound.stream != null:
			_jumpscare_sound.play()
	var played_cutscene := false
	if use_custom_cutscene:
		played_cutscene = await cutscene_mgr.play_cutscene("ouz", context, _player_camera)
	if not played_cutscene and _jumpscare_camera:
		await _run_jumpscare_shake()
	if _game and is_instance_valid(_game):
		if _game.has_method("trigger_game_over_frozen"):
			await _game.trigger_game_over_frozen()
		else:
			_game.trigger_game_over()
	else:
		get_tree().reload_current_scene()


func _resolve_scare_camera() -> Camera3D:
	if _player_camera == null or not is_instance_valid(_player_camera):
		return null
	if _scare_camera != null and is_instance_valid(_scare_camera):
		if _scare_camera.get_viewport() == _player_camera.get_viewport():
			return _scare_camera
	var scene_root := get_tree().current_scene if get_tree() else null
	if scene_root:
		for candidate: Node in scene_root.find_children("ScareCam", "Camera3D", true, false):
			var camera := candidate as Camera3D
			if camera and camera.get_viewport() == _player_camera.get_viewport():
				return camera
	return null


func _force_jumpscare_camera_current() -> void:
	if _jumpscare_camera == null or not is_instance_valid(_jumpscare_camera):
		return
	var camera_viewport := _jumpscare_camera.get_viewport()
	if camera_viewport:
		for candidate: Node in camera_viewport.find_children("*", "Camera3D", true, false):
			var other_camera := candidate as Camera3D
			if other_camera and other_camera != _jumpscare_camera and other_camera.current:
				other_camera.current = false
	_jumpscare_camera.current = true
	_jumpscare_camera.make_current()
	if camera_viewport and camera_viewport.get_camera_3d() != _jumpscare_camera:
		_jumpscare_camera.call_deferred("make_current")


func _run_jumpscare_shake() -> void:
	var start_position := _ouz.global_position
	var target_position := _jumpscare_camera.global_position
	var base_camera_position := _jumpscare_camera.position
	var base_camera_rotation := _jumpscare_camera.rotation
	var base_h_offset := _jumpscare_camera.h_offset
	var base_v_offset := _jumpscare_camera.v_offset
	var elapsed := 0.0
	var pos_shake := jumpscare_shake * 0.25
	var offset_shake := jumpscare_shake * 0.35
	while elapsed < jumpscare_time:
		await get_tree().process_frame
		_force_jumpscare_camera_current()
		elapsed += get_process_delta_time()
		var progress := clampf(elapsed / jumpscare_time, 0.0, 1.0)
		_ouz.global_position = start_position.lerp(target_position, jumpscare_lunge * progress)
		_jumpscare_camera.position = base_camera_position + Vector3(
			randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0
		) * pos_shake
		var angle := deg_to_rad(jumpscare_rotation_shake_deg)
		_jumpscare_camera.rotation = base_camera_rotation + Vector3(
			randf_range(-angle, angle), randf_range(-angle, angle), randf_range(-angle * 0.75, angle * 0.75)
		)
		if _jumpscare_camera != _player_camera:
			_jumpscare_camera.h_offset = base_h_offset + randf_range(-offset_shake, offset_shake)
			_jumpscare_camera.v_offset = base_v_offset + randf_range(-offset_shake, offset_shake)

	_jumpscare_camera.position = base_camera_position
	_jumpscare_camera.rotation = base_camera_rotation
	var scare_controller := _jumpscare_camera as PlayerCamera
	if scare_controller:
		scare_controller.reset_shake()
	else:
		_jumpscare_camera.h_offset = base_h_offset
		_jumpscare_camera.v_offset = base_v_offset


func _update_music_bus() -> void:
	var feed_active := _camera_ui.is_camera_feed_active()
	var camera_index := _camera_ui.get_current_camera_index()
	var is_echo_camera := camera_index == MUSIC_BOX_ECHO_CAMERA
	var is_remote_camera := MUSIC_BOX_REMOTE_CAMERAS.has(camera_index)
	var target_bus := "MusicBoxEcho" if is_echo_camera else "MusicBoxMuffledEcho"
	var target_db := AudioSettings.MUTED_DB
	if feed_active and is_echo_camera:
		target_db = AudioSettings.MUSIC_BOX_CAM11_DB
	elif feed_active and is_remote_camera:
		match camera_index:
			9:
				target_db = AudioSettings.MUSIC_BOX_CAM10_DB
			8:
				target_db = AudioSettings.MUSIC_BOX_CAM9_DB
			11:
				target_db = AudioSettings.MUSIC_BOX_CAM6B_DB
	if feed_active and _alt_song_active:
		match camera_index:
			10:
				target_db = AudioSettings.MUSIC_CHANGED_CAM11_DB
			9:
				target_db = AudioSettings.MUSIC_CHANGED_CAM10_DB
			8:
				target_db = AudioSettings.MUSIC_CHANGED_CAM9_DB
			11:
				target_db = AudioSettings.MUSIC_CHANGED_CAM6B_DB
	var active_player := _get_active_song_player()
	var other_player := _music_box_2 if active_player == _music_box else _music_box
	if active_player and is_instance_valid(active_player):
		active_player.bus = target_bus
		active_player.volume_db = target_db
	if other_player and is_instance_valid(other_player):
		other_player.bus = target_bus
		other_player.volume_db = AudioSettings.MUTED_DB


func _on_camera_system_opened() -> void:
	_set_office_ambience_reduced(true)


func _on_camera_system_closed() -> void:
	_set_office_ambience_reduced(false)


func _set_office_ambience_reduced(reduced: bool) -> void:
	if not _office_ambience or not is_instance_valid(_office_ambience):
		return
	_office_ambience.volume_db = AudioSettings.OFFICE_AMBIENCE_MONITOR_DB if reduced else AudioSettings.OFFICE_AMBIENCE_DB


func _ensure_music_buses() -> void:
	var late_echo_bus := _ensure_bus("MusicBoxLateEcho")
	if late_echo_bus >= 0 and AudioServer.get_bus_effect_count(late_echo_bus) == 0:
		var late_reverb := AudioEffectReverb.new()
		late_reverb.room_size = 0.9
		late_reverb.damping = 0.1
		late_reverb.wet = 0.5
		AudioServer.add_bus_effect(late_echo_bus, late_reverb)
	var echo_bus := _ensure_bus("MusicBoxEcho")
	if echo_bus >= 0 and AudioServer.get_bus_effect_count(echo_bus) == 0:
		var reverb := AudioEffectReverb.new()
		reverb.room_size = 0.72
		reverb.damping = 0.58
		reverb.wet = 0.4
		AudioServer.add_bus_effect(echo_bus, reverb)
	var muffled_echo_bus := _ensure_bus("MusicBoxMuffledEcho")
	if muffled_echo_bus >= 0 and AudioServer.get_bus_effect_count(muffled_echo_bus) == 0:
		var reverb := AudioEffectReverb.new()
		reverb.room_size = 0.72
		reverb.damping = 0.58
		reverb.wet = 0.3
		AudioServer.add_bus_effect(muffled_echo_bus, reverb)
		var low_pass := AudioEffectLowPassFilter.new()
		low_pass.cutoff_hz = 1750.0
		AudioServer.add_bus_effect(muffled_echo_bus, low_pass)


func _ensure_bus(bus_name: String) -> int:
	var index := AudioServer.get_bus_index(bus_name)
	if index >= 0:
		return index
	AudioServer.add_bus()
	index = AudioServer.get_bus_count() - 1
	AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, "Master")
	return index


func _on_game_finished() -> void:
	_ended = true
	_reset_animation_speed()
	_request_active = false
	_request_waiting_for_cameras = false
	_reset_dread_environment_and_lights()
	_camera_ui.set_song_request_state(false, 0.0)
	_camera_ui.set_music_box_late_active(false)
	_camera_ui.set_music_box_enabled(false)
	_music_box.stop()
	if _music_box_2:
		_music_box_2.stop()
	_music_box_late.stop()
	set_process(false)


func _on_lure_requested(cam_index: int) -> void:
	if cam_index < 0 or cam_index >= LURE_CAM_ROOMS.size() or _lure_sounds.is_empty():
		return
	var player: AudioStreamPlayer3D = _lure_sounds.pick_random()
	var spot := _monster_spots.get_node_or_null("Spot_" + LURE_CAM_ROOMS[cam_index]) as Node3D if _monster_spots else null
	if spot:
		player.global_position = spot.global_position
	player.stop()
	player.play()
