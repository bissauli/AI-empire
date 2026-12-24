class_name Toon
extends RefCounted
## The drawn look of the characters: two tones that follow the lights of the room, and a dark outline.
## Vertex colours, if a model has them, are sRGB values that multiply the picture; their alpha is how firm the point is.

const COMMON := "
uniform vec3 sway = vec3(0.0); // Where the loose points trail, in the model's space.
uniform float flutter = 0.0;
uniform bool folds = false; // The crew: their vertex colours are only how hidden each point is.
uniform bool faithful = false; // Shows the colours as they were painted, whatever the camera's tone curve does.
varying vec3 paint;
vec3 trail(vec3 at, float loose) {
	vec3 wave = vec3(sin(TIME * 2.3 + at.y * 21.0 + at.z * 9.0), 0.35 * sin(TIME * 1.7 + at.x * 17.0), cos(TIME * 1.9 + at.y * 17.0 + at.x * 12.0));
	return (sway + wave * flutter) * loose;
}
// The way back through Godot's AgX (tonemap_inc.glsl of 4.8) with the contrast and white of the garage. sRGB in, linear light out.
vec3 before_agx(vec3 shown) {
	const mat3 outset = mat3(vec3(0.57077452, 0.13061901, 0.08906698), vec3(0.37761592, 0.84296064, 0.18740467), vec3(0.05160956, 0.02642036, 0.72352835));
	const mat3 inset = mat3(vec3(2.11447339, -0.37050427, -0.16593140), vec3(-1.02737847, 1.55292618, -0.25471553), vec3(-0.08709492, -0.18242192, 1.42064693));
	vec3 y = clamp(outset * pow(shown, vec3(2.2)), vec3(0.0005), vec3(0.955));
	vec3 toe = pow(y * 0.53411156 / (1.0 - y), vec3(1.0 / 1.25));
	vec3 rise = y - 0.18;
	vec3 b = 1.02500000 * (1.0 - rise / 0.82);
	vec3 shoulder = 0.18 + (sqrt(max(b * b + 4.0 * 0.00315953 * rise, vec3(0.0))) - b) / (2.0 * 0.00315953);
	return max(inset * mix(shoulder, toe, lessThan(y, vec3(0.18))), vec3(0.0));
}
"
const SHADER := "
shader_type spatial;
render_mode cull_disabled, specular_disabled;
" + COMMON + "
uniform sampler2D picture : source_color, hint_default_white, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec2 cell = vec2(0.0); // Moves the picture, for faces with several expressions.
uniform bool features = false; // Blubi's face: `cell` moves only the eyes, and brows and mouth have their own cells of a 4 by 3 picture.
uniform vec2 brow = vec2(0.0);
uniform vec2 mouth = vec2(0.0);
uniform vec2 gaze = vec2(0.0); // How far the eyes turn, in 1/256 of a cell.
uniform float flat_light = 0.0; // Faces look better without shadows.
uniform vec3 usual_light = vec3(0.8); // The light on a lit side, for `faithful`.
uniform float rounded = 0.0; // Lights loose locks of hair as the single round shape they make around `core`.
uniform vec4 core = vec4(0.0); // x, z, and the lowest and highest y of that shape's axis.
void vertex() {
	vec3 out_from = normalize(VERTEX - vec3(core.x, clamp(VERTEX.y, core.z, core.w), core.y) + vec3(0.0, 0.0, 1e-5));
	NORMAL = normalize(mix(NORMAL, out_from * (dot(NORMAL, out_from) < 0.0 ? -1.0 : 1.0), rounded));
	VERTEX += trail(VERTEX, 1.0 - COLOR.a);
	paint = folds ? mix(vec3(0.72, 0.63, 0.76), vec3(1.0), smoothstep(0.30, 0.90, COLOR.r)) : COLOR.rgb;
}
void fragment() {
	vec3 drawn;
	if (features) {
		vec2 at = UV * vec2(4.0, 3.0) * 256.0;
		bool lips = abs(at.x - 128.0) < 30.0 && at.y > 157.0;
		vec2 from = UV + (lips ? mouth : at.y < 68.0 ? brow : cell);
		// The picture is read with the slopes of UV: the jump between cells would pick a tiny mipmap along the seams.
		vec2 across = dFdx(UV);
		vec2 down = dFdy(UV);
		vec4 still = textureGrad(picture, from, across, down);
		vec4 turned = textureGrad(picture, from - gaze / 256.0 / vec2(4.0, 3.0), across, down);
		drawn = mix(still.rgb, turned.rgb, smoothstep(0.75, 0.95, still.a) * smoothstep(0.75, 0.95, turned.a));
	} else {
		drawn = texture(picture, UV + cell).rgb;
	}
	ALBEDO = drawn * tint * paint;
	if (faithful) {
		ALBEDO = pow(before_agx(ALBEDO) / usual_light, vec3(1.0 / 2.2)); // This renderer takes ALBEDO in sRGB.
	}
	ROUGHNESS = 1.0;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
void light() {
	float facing = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float lit = mix(smoothstep(0.44, 0.56, facing), 0.8, flat_light);
	// Each lamp is capped, or one close by washes the drawing out.
	DIFFUSE_LIGHT += min(LIGHT_COLOR * ATTENUATION / PI, vec3(0.2)) * mix(0.28, 0.92, lit);
	if (faithful) {
		DIFFUSE_LIGHT = min(DIFFUSE_LIGHT, usual_light); // Several lamps at once do not burn the colours.
	}
}"
const OUTLINE := "
shader_type spatial;
render_mode cull_front, unshaded, shadows_disabled;
" + COMMON + "
uniform sampler2D picture : source_color, hint_default_white;
uniform vec3 tint : source_color = vec3(1.0);
uniform float width = 0.0016;
void vertex() {
	VERTEX += trail(VERTEX, 1.0 - COLOR.a);
	paint = folds ? vec3(1.0) : COLOR.rgb;
	float far = clamp(-(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z, 0.4, 5.0);
	VERTEX += NORMAL * width * (0.55 + 0.45 * far);
}
void fragment() {
	ALBEDO = texture(picture, UV).rgb * tint * paint;
	if (faithful) {
		ALBEDO = pow(before_agx(mix(ALBEDO * ALBEDO * 0.35, vec3(0.10, 0.09, 0.21), 0.55)), vec3(1.0 / 2.2));
	} else {
		ALBEDO *= 0.22;
	}
}"

static var _look: Shader
static var _line: Shader


static func make(texture: Texture2D, tint: Color = Color.WHITE, flat: bool = false, outline: float = 0.0016, folds: bool = false) -> ShaderMaterial:
	if _look == null:
		_look = Shader.new()
		_look.code = SHADER
		_line = Shader.new()
		_line.code = OUTLINE
	var result := ShaderMaterial.new()
	result.shader = _look
	result.set_shader_parameter("tint", tint)
	result.set_shader_parameter("flat_light", 1.0 if flat else 0.0)
	result.set_shader_parameter("folds", folds)
	if texture != null:
		result.set_shader_parameter("picture", texture)
	if outline > 0.0:
		var line := ShaderMaterial.new()
		line.shader = _line
		line.set_shader_parameter("tint", tint)
		line.set_shader_parameter("width", outline)
		line.set_shader_parameter("folds", folds)
		if texture != null:
			line.set_shader_parameter("picture", texture)
		result.next_pass = line
	return result
