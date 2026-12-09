extends Node3D
## Shares the lens-only silhouette pass across actors and both local cameras.

const HEAT_SHADER := preload("res://assets/ui/rifle_heat.gdshader")
const HIGHLIGHT_RANGE := 18.0
static var heat_variants: Dictionary = {}
var scope_views := 0
var heat_surfaces: Array[Dictionary] = []

func set_scope_highlight(view_bit: int, enabled: bool) -> void:
	var previous := scope_views
	scope_views = (scope_views | view_bit) if enabled else (scope_views & ~view_bit)
	if (previous == 0) == (scope_views == 0): return
	if heat_surfaces.is_empty():
		for mesh: MeshInstance3D in find_children("*","MeshInstance3D",true,false):
			if mesh.mesh == null or mesh.material_override != null: continue
			for i in mesh.mesh.get_surface_count():
				var source := mesh.get_active_material(i) as BaseMaterial3D
				if source == null: continue
				if not heat_variants.has(source):
					var heat := ShaderMaterial.new()
					heat.shader = HEAT_SHADER
					heat.set_shader_parameter("fade_end", HIGHLIGHT_RANGE)
					if source.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and source.albedo_texture != null:
						heat.set_shader_parameter("coverage", source.albedo_texture)
						heat.set_shader_parameter("cutoff", source.alpha_scissor_threshold if source.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR else .4)
					var variant := source.duplicate() as BaseMaterial3D
					heat.next_pass = source.next_pass
					variant.next_pass = heat
					heat_variants[source] = variant
				heat_surfaces.append({"mesh":mesh, "surface":i, "original":mesh.get_surface_override_material(i), "warm":heat_variants[source]})
	for entry in heat_surfaces:
		entry.mesh.set_surface_override_material(entry.surface, entry.warm if scope_views else entry.original)
