extends RefCounted
# Hello City v1.0.1 — Mobile-Vulkan Glow/Bloom runaway guard (real-device 5639 s05 / s42 / s20).
#
# Several CC0 tevy.dev GLBs ship KHR_materials_emissive_strength far above display range
# (tevy_village_shop canopy_light = 20, police_patrol bar_blue = 8, tevy_hospital lamp_green = 6,
# tevy_sedan light_rear = 12, helicopter strobe/nav = 4, ambulance blue/beacon = 3/2) and the v0.9.0
# light bar / helicopter beacons were authored at 3.2-3.4. On the Forward Mobile (Vulkan) renderer the
# additive glow with wide mips and a 12.0 luminance cap turned any of those HDR pixels into a giant
# cyan/white cloud covering ~70% of the screen (ambulance at sunset, police helicopter at night).
#
# v1.0.1 rule: NO emissive surface may exceed EMISSION_CAP (1.6). The Environment glow threshold is
# 1.65-1.85, so lamps still read bright (emissive + albedo colour) but never bloom into a blowout.

const EMISSION_CAP := 1.6


static func clamp_material(mat: Material, cap: float = EMISSION_CAP) -> bool:
	if not (mat is StandardMaterial3D):
		return false
	var sm: StandardMaterial3D = mat
	if sm.emission_enabled and sm.emission_energy_multiplier > cap:
		sm.emission_energy_multiplier = cap
		return true
	return false


static func clamp_mesh_instance(mi: MeshInstance3D, cap: float = EMISSION_CAP) -> int:
	if mi == null or mi.mesh == null:
		return 0
	var n := 0
	for s in mi.mesh.get_surface_count():
		var ov: Material = mi.get_surface_override_material(s)
		if ov != null:
			if clamp_material(ov, cap):
				n += 1
		else:
			var src: Material = mi.mesh.surface_get_material(s)
			if src != null and clamp_material(src, cap):
				n += 1
	return n


static func clamp_tree(root: Node, cap: float = EMISSION_CAP) -> int:
	if root == null:
		return 0
	var n := 0
	for m in root.find_children("*", "MeshInstance3D", true, false):
		n += clamp_mesh_instance(m as MeshInstance3D, cap)
	return n


static func max_emission_in_tree(root: Node) -> float:
	# maximum emission_energy_multiplier across every surface material under root (selftest guard)
	if root == null:
		return 0.0
	var mx := 0.0
	for m in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var mat: Material = mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.mesh.surface_get_material(s)
			if mat is StandardMaterial3D:
				var sm: StandardMaterial3D = mat
				if sm.emission_enabled:
					mx = maxf(mx, sm.emission_energy_multiplier)
	return mx


static func clamp_multimesh_tree(root: Node, cap: float = EMISSION_CAP) -> int:
	# MultiMeshInstance3D (street props, windows, lamps): material_override + surface materials of the shared mesh
	if root == null:
		return 0
	var n := 0
	for m in root.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi: MultiMeshInstance3D = m
		if mmi.material_override != null:
			if clamp_material(mmi.material_override, cap):
				n += 1
		if mmi.multimesh == null or mmi.multimesh.mesh == null:
			continue
		var mesh: Mesh = mmi.multimesh.mesh
		for s in mesh.get_surface_count():
			var mat: Material = mesh.surface_get_material(s)
			if mat is StandardMaterial3D and clamp_material(mat, cap):
				n += 1
	return n
