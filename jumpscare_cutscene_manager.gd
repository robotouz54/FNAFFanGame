class_name JumpscareCutsceneManager
extends Node3D

enum JumpscareContext {
	OFFICE,
	CAMERAS,
	DESK,
}

@export var cutscene_camera_path: NodePath = NodePath("CutsceneCamera")
@export var animation_player_path: NodePath = NodePath("AnimationPlayer")
@export var fallback_duration: float = 1.2

@onready var _cutscene_camera: Camera3D = get_node_or_null(cutscene_camera_path) as Camera3D
@onready var _animation_player: AnimationPlayer = get_node_or_null(animation_player_path) as AnimationPlayer


static func resolve_context(is_concealed: bool, is_watching_cameras: bool) -> JumpscareContext:
	if is_concealed:
		return JumpscareContext.DESK
	if is_watching_cameras:
		return JumpscareContext.CAMERAS
	return JumpscareContext.OFFICE


static func context_to_string(context: JumpscareContext) -> String:
	match context:
		JumpscareContext.DESK:
			return "desk"
		JumpscareContext.CAMERAS:
			return "cameras"
		_:
			return "office"


func get_animation_name(character_id: String, context: JumpscareContext) -> String:
	return "%s_%s" % [character_id.to_lower(), context_to_string(context)]


func has_cutscene(character_id: String, context: JumpscareContext) -> bool:
	if _animation_player == null or not is_instance_valid(_animation_player):
		return false
	return _animation_player.has_animation(get_animation_name(character_id, context))


func play_cutscene(character_id: String, context: JumpscareContext, player_camera: Camera3D = null) -> bool:
	var anim_name := get_animation_name(character_id, context)
	if not has_cutscene(character_id, context):
		return false

	_activate_cutscene_camera(player_camera)
	_animation_player.play(anim_name)
	await _animation_player.animation_finished
	return true


func _activate_cutscene_camera(player_camera: Camera3D) -> void:
	if player_camera and is_instance_valid(player_camera):
		if player_camera.has_method("set_frozen"):
			player_camera.call("set_frozen", true)
		player_camera.current = false

	if _cutscene_camera == null or not is_instance_valid(_cutscene_camera):
		return

	_cutscene_camera.current = true
	_cutscene_camera.make_current()
	var viewport := _cutscene_camera.get_viewport()
	if viewport and viewport.get_camera_3d() != _cutscene_camera:
		_cutscene_camera.call_deferred("make_current")
