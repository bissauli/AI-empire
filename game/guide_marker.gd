class_name GuideMarker
extends Node3D
## A bobbing arrow over the next thing to use. Drawn on top of everything.

var target: Hotspot
var _arrow := MeshInstance3D.new()
var _time := 0.0


func _ready() -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.022
	cone.bottom_radius = 0.0
	cone.height = 0.045
	cone.radial_segments = 4
	cone.rings = 0
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = Color("ffc933")
	paint.no_depth_test = true
	paint.render_priority = 10
	cone.material = paint
	_arrow.mesh = cone
	_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_arrow)


func _process(delta: float) -> void:
	visible = is_instance_valid(target) and target.is_inside_tree()
	if not visible:
		return
	_time += delta
	global_position = target.top()
	var camera := get_viewport().get_camera_3d()
	var far := clampf(global_position.distance_to(camera.global_position), 0.5, 4.0) if camera != null else 1.0
	_arrow.scale = Vector3.ONE * far * 0.62
	_arrow.position.y = far * (0.035 + 0.008 * sin(_time * 5.0))
	_arrow.rotation.y = _time * 1.5
