extends RefCounted
# Hello City v0.8.0 — shared soft billboard particle materials (real-device 6068 "연기가 사각형이네").
# v0.7.0 smoke / fire / explosion quads had NO texture (flat colour squares). Now every smoke, flame,
# spark and explosion particle uses a soft procedural RGBA puff / glow texture:
#   * smoke_puff.png — fBm smoke cloud (white RGB, radial-faded soft alpha, border alpha 0)
#   * fx_glow.png    — round soft gaussian glow (white RGB, alpha 0 at edges)
# StandardMaterial3D: unshaded + alpha + vertex colour ramp + BILLBOARD_PARTICLES (keeps particle scale).

const SMOKE_TEX := "res://assets/textures/fx/smoke_puff.png"
const GLOW_TEX := "res://assets/textures/fx/fx_glow.png"


static func smoke_material() -> StandardMaterial3D:
	return _make(SMOKE_TEX, false)


static func glow_material(additive: bool = true) -> StandardMaterial3D:
	return _make(GLOW_TEX, additive)


static func _make(tex_path: String, additive: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	if ResourceLoader.exists(tex_path):
		m.albedo_texture = load(tex_path) as Texture2D
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.disable_receive_shadows = true
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
	m.set_meta("fx_soft_billboard", true)
	return m
