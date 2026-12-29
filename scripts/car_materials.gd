extends RefCounted
# Shared realistic-PBR gloss tuning for imported car GLBs (GL Compatibility friendly).
#  - paint: v0.9.0 REAL clear-coat layer (clearcoat_enabled, clearcoat 0.92, clearcoat_roughness 0.08) over
#    softened metallic (0.42) + roughness 0.28-0.38 and a guaranteed
#    minimum body brightness so dark-navy / black cars read as painted metal with HDRI sky reflections instead of
#    a #000000 silhouette (real-device 6058 / 6061)
#  - glass: dark & glossy (roughness 0.06, metallic 0.6)
#  - tyres / matte trim / interior: stay properly matte (roughness >= 0.88)

const PAINT_MIN_LUM := 0.115
# v1.0.1 — Mobile-Vulkan Glow/Bloom guard: tevy GLBs carry KHR_materials_emissive_strength up to 12
# (sedan light_rear), 8 (police bar_blue), 6 (light_front), 3 (ambulance blue / lamp). Every emissive
# material duplicated onto a car is capped at 1.6 so no HDR pixel can trigger the screen-filling bloom.
const EMISSION_CAP := 1.6


static func _lift_dark(c: Color) -> Color:
	# Guarantee a minimum body value (sRGB) so a black car still shows form + sky reflection shading
	var mx: float = maxf(c.r, maxf(c.g, c.b))
	if mx >= PAINT_MIN_LUM:
		return c
	var k: float = (PAINT_MIN_LUM - mx) / maxf(PAINT_MIN_LUM, 0.001)
	var floor_c := Color(0.115, 0.128, 0.160)   # cool graphite — reads as dark blue-black paint under HDRI light
	return Color(c.r + (floor_c.r - c.r) * k * 0.92, c.g + (floor_c.g - c.g) * k * 0.92, c.b + (floor_c.b - c.b) * k * 0.92, c.a)


static func apply(inst: Node3D, tint: Color = Color(0.0, 0.0, 0.0, 0.0)) -> void:
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src = mi.mesh.surface_get_material(s)
			if src is StandardMaterial3D:
				var sm: StandardMaterial3D = src as StandardMaterial3D
				var mat: StandardMaterial3D = sm.duplicate()
				var nm := String(sm.resource_name).to_lower()
				mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				if nm.contains("glass"):
					mat.albedo_color = Color(0.06, 0.08, 0.11, 0.94)
					mat.roughness = 0.10
					mat.metallic = 0.45
				elif nm.contains("tyre") or nm.contains("tire") or nm.contains("rubber") \
						or nm.contains("trim_matte") or nm.contains("interior") or nm.contains("seat") \
						or nm.contains("panel_gap") or nm.contains("exhaust"):
					mat.roughness = maxf(mat.roughness, 0.88)
					mat.metallic = 0.0
				elif nm.contains("chrome") or nm.contains("rim"):
					mat.roughness = 0.18
					mat.metallic = 0.80
				elif nm.contains("paint"):
					mat.roughness = clampf(mat.roughness, 0.28, 0.38)
					mat.metallic = 0.42
					# v0.9.0 — automotive clear-coat: a glossy lacquer layer over the base paint makes the
					# sky, golden-hour sun and city / reflection-probe surroundings glint like glass.
					mat.clearcoat_enabled = true
					mat.clearcoat = 0.92
					mat.clearcoat_roughness = 0.08
					if tint.a > 0.0 and (nm == "paint" or nm == "paint_body"):
						mat.albedo_color = _lift_dark(tint)   # v0.7.0 realistic palette swap
					else:
						mat.albedo_color = _lift_dark(mat.albedo_color)
				elif nm.contains("trim_gloss"):
					mat.roughness = 0.14
					mat.metallic = 0.30
					mat.clearcoat_enabled = true
					mat.clearcoat = 0.60
					mat.clearcoat_roughness = 0.10
				elif sm.albedo_texture != null:
					# single-textured body (ambulance / truck / motorhome …): moderate gloss + light clear-coat
					mat.roughness = 0.34
					mat.metallic = 0.30
					mat.clearcoat_enabled = true
					mat.clearcoat = 0.55
					mat.clearcoat_roughness = 0.12
				else:
					mat.roughness = 0.34
					mat.metallic = 0.30
					mat.albedo_color = _lift_dark(mat.albedo_color)
					mat.clearcoat_enabled = true
					mat.clearcoat = 0.55
					mat.clearcoat_roughness = 0.12
				mat.metallic_specular = 0.55
				# v1.0.1 — emissive safety cap (beacons / strobes / lamps never exceed 1.6)
				if mat.emission_enabled and mat.emission_energy_multiplier > EMISSION_CAP:
					mat.emission_energy_multiplier = EMISSION_CAP
				mi.set_surface_override_material(s, mat)
