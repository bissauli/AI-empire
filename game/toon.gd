class_name Toon
extends RefCounted
## The drawn look of the characters: two tones that follow the lights of the room, and a dark outline.

const SHADER := "
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D picture : source_color, hint_default_white, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec2 cell = vec2(0.0); // Moves the picture, for faces with several expressions.
uniform float flat_light = 0.0; // Faces look better without shadows.
void fragment() {
	ALBEDO = texture(picture, UV + cell).rgb * tint;
	ROUGHNESS = 1.0;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
void light() {
	float facing = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float lit = mix(smoothstep(0.44, 0.56, facing), 0.8, flat_light);
	// Each lamp is capped, or one close by washes the drawing out.
	DIFFUSE_LIGHT += min(LIGHT_COLOR * ATTENUATION / PI, vec3(0.2)) * mix(0.28, 0.92, lit);
}"
const OUTLINE := "
shader_type spatial;
render_mode cull_front, unshaded, shadows_disabled;
uniform sampler2D picture : source_color, hint_default_white;
uniform vec3 tint : source_color = vec3(1.0);
uniform float width = 0.0016;
void vertex() {
	float far = clamp(-(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z, 0.4, 5.0);
	VERTEX += NORMAL * width * (0.55 + 0.45 * far);
}
void fragment() {
	ALBEDO = texture(picture, UV).rgb * tint * 0.22;
}"

static var _look: Shader
static var _line: Shader


static func make(texture: Texture2D, tint: Color = Color.WHITE, flat: bool = false, outline: float = 0.0016) -> ShaderMaterial:
	if _look == null:
		_look = Shader.new()
		_look.code = SHADER
		_line = Shader.new()
		_line.code = OUTLINE
	var result := ShaderMaterial.new()
	result.shader = _look
	result.set_shader_parameter("tint", tint)
	result.set_shader_parameter("flat_light", 1.0 if flat else 0.0)
	if texture != null:
		result.set_shader_parameter("picture", texture)
	if outline > 0.0:
		var line := ShaderMaterial.new()
		line.shader = _line
		line.set_shader_parameter("tint", tint)
		line.set_shader_parameter("width", outline)
		if texture != null:
			line.set_shader_parameter("picture", texture)
		result.next_pass = line
	return result
