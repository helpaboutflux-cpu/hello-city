extends RefCounted
# Shared realistic-PBR gloss tuning for imported car GLBs (GL Compatibility friendly).
#  - paint: glossy clear-coat feel (roughness 0.14–0.24, metallic 0.5–0.75)
#  - glass: dark & glossy (roughness 0.06, metallic 0.6)
#  - tyres / matte trim / interior: stay properly matte (roughness >= 0.88)
#  - Mint single-texture cars: moderate paint gloss (roughness 0.30, metallic 0.35)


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
				if nm.contains("glass"):
					mat.albedo_color = Color(0.05, 0.07, 0.10, 0.94)
					mat.roughness = 0.06
					mat.metallic = 0.60
				elif nm.contains("tyre") or nm.contains("tire") or nm.contains("rubber") \
						or nm.contains("trim_matte") or nm.contains("interior") or nm.contains("seat") \
						or nm.contains("panel_gap") or nm.contains("exhaust"):
					mat.roughness = maxf(mat.roughness, 0.88)
					mat.metallic = 0.0
				elif nm.contains("chrome") or nm.contains("rim"):
					mat.roughness = 0.14
					mat.metallic = 0.85
				elif nm.contains("paint"):
					mat.roughness = 0.20
					mat.metallic = 0.62
					if tint.a > 0.0 and nm == "paint":
						mat.albedo_color = tint   # v0.4.0 realistic body-colour palette swap
				elif nm.contains("trim_gloss"):
					mat.roughness = 0.10
					mat.metallic = 0.35
				elif sm.albedo_texture != null:
					# Mint single textured car: moderate glossy paint
					mat.roughness = 0.30
					mat.metallic = 0.35
				else:
					mat.roughness = 0.32
					mat.metallic = 0.35
				mat.metallic_specular = 0.55
				mi.set_surface_override_material(s, mat)
