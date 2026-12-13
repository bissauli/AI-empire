class_name CableMaterialCache
extends RefCounted

static var _cache: Dictionary = {}


static func get_mat(
	color: Color,
	metallic: float = 0.15,
	roughness: float = 0.65,
	emissive: bool = false,
	emission_energy: float = 1.0
) -> StandardMaterial3D:
	var key := "%d_%d_%d_%d_%d_%d_%d_%d" % [
		int(round(color.r * 255.0)),
		int(round(color.g * 255.0)),
		int(round(color.b * 255.0)),
		int(round(color.a * 255.0)),
		int(round(metallic * 100.0)),
		int(round(roughness * 100.0)),
		1 if emissive else 0,
		int(round(emission_energy * 100.0))
	]
	if _cache.has(key):
		var existing := _cache[key] as StandardMaterial3D
		if existing != null:
			return existing

	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = roughness
	if color.a < 0.999:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emissive:
		mat.emission_enabled = true
		mat.emission = Color(color.r, color.g, color.b)
		mat.emission_energy_multiplier = emission_energy
	_cache[key] = mat
	return mat


static func clear_cache() -> void:
	_cache.clear()
