// STUB (0.13.0 T1): a stand-in so res://shaders/board.gdshader compiles before T3 (light and
// fog) lands. T3 REPLACES THIS WHOLE FILE with the real fog (its branch's fog.gdshaderinc: the
// per-square data texture from Lighting, global uniforms fog_data, fog_origin, fog_size,
// fog_on, ... in project.godot's [shader_globals]). Godot's shader preprocessor can't guard an
// #include of a missing file, hence a stub with the same names, each doing nothing:
//   varyings fog_world, fog_normal (set in vertex()), fog_lit (set in fragment(), read in light())
//   vec4  fog_at(vec3 world_pos, vec3 world_normal)       overlay rgb + strength (stub: none)
//   float fog_seen_at(vec3 world_pos, vec3 world_normal)  torchlight share (stub: all)
//   float fog_albedo_scale(vec4 fog), vec3 fog_emission(vec4 fog)
//   vec3  fog_lambert(vec3 normal, vec3 light_dir, float attenuation, vec3 light_color)
#define FOG_STUB

varying vec3 fog_world;
varying vec3 fog_normal;
varying float fog_lit;

vec4 fog_at(vec3 world_pos, vec3 world_normal) {
	return vec4(0.0);
}

float fog_seen_at(vec3 world_pos, vec3 world_normal) {
	return 1.0;
}

float fog_albedo_scale(vec4 fog) {
	return 1.0 - fog.a;
}

vec3 fog_emission(vec4 fog) {
	return fog.rgb * fog.a;
}

vec3 fog_lambert(vec3 normal, vec3 light_dir, float attenuation, vec3 light_color) {
	return clamp(dot(normal, light_dir), 0.0, 1.0) * attenuation * light_color / PI;
}
