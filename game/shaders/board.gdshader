// The 2.5D board's floors, wall tops and standing faces (0.13.0 T1, DESIGN_NOTES 9.8).
// Three ShaderMaterials (BoardMeshes: flat, face, dressing) on one atlas of every picture the
// level uses; every quad is a MultiMesh instance whose INSTANCE_CUSTOM is its picture's
// rectangle in the atlas, in pixels (x, y, width, height: a floor, a wall autotile sheet's
// piece, a 32x48 face) and whose instance colour tints it (a side face a shade darker).
//
// Two parts of other tracks plug in by include (stubs until they land; see each file):
//   fog.gdshaderinc (T3)      what the party sees: unexplored, remembered and dusk, and
//                             torchlight only on seen squares (light() below)
//   cutaway.gdshaderinc (T4)  walls between the camera and a hero or the hovered square sink
//                             to a stub
//
// Pixel art at an angle: the floor is foreshortened (a 32 px square shows 32 * sin(pitch) *
// zoom px deep, not a whole number), so plain nearest sampling repeats texel rows unevenly.
// With aa_pixels on, the texture is sampled with linear filtering at texel centres and only
// the one-screen-pixel seam between texels blends ("fat pixel" sampling): crisp and even.
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform sampler2D albedo_tex : source_color, filter_linear, repeat_disable;
// discard transparent texels (the floor dressing drawn over a floor)
uniform bool cutout = false;
// the "fat pixel" sampling above; off = plain nearest
uniform bool aa_pixels = true;
// the dev panel's fog off (Board3D._fog_visible_changed), for this material
uniform bool fog_enabled = true;

#include "res://shaders/fog.gdshaderinc"
#include "res://shaders/cutaway.gdshaderinc"

varying vec4 region;

void vertex() {
	cutaway_vertex(VERTEX, UV, MODEL_MATRIX, NORMAL);
	fog_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;   // MultiMesh: includes the instance
	fog_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	region = INSTANCE_CUSTOM;   // pixels in the atlas
	if (region.z <= 0.0 || region.w <= 0.0) {
		region = vec4(vec2(0.0), vec2(textureSize(albedo_tex, 0)));
	}
}

vec4 sample_region(vec2 uv) {
	vec2 tex_size = vec2(textureSize(albedo_tex, 0));
	vec2 lo = region.xy;
	vec2 span = region.zw;
	vec2 px = lo + clamp(uv, 0.0, 1.0) * span;   // texel space
	if (aa_pixels) {
		vec2 seam = floor(px + 0.5);
		vec2 d = max(fwidth(px), vec2(1e-4));
		vec2 t = seam + clamp((px - seam) / d, -0.5, 0.5);
		t = clamp(t, lo + 0.5, lo + span - 0.5);   // never bleed into the next picture
		return texture(albedo_tex, t / tex_size);
	}
	vec2 n = clamp(floor(px) + 0.5, lo + 0.5, lo + span - 0.5);
	return texture(albedo_tex, n / tex_size);
}

void fragment() {
	vec4 c = sample_region(UV) * COLOR;
	if (cutout && c.a < 0.5) {
		discard;
	}
	vec4 fog = fog_enabled ? fog_at(fog_world, fog_normal) : vec4(0.0);
	fog_lit = fog_enabled ? fog_seen_at(fog_world, fog_normal) : 1.0;
	ALBEDO = c.rgb * fog_albedo_scale(fog);
	EMISSION = fog_emission(fog);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	METALLIC = 0.0;
}

void light() {
	DIFFUSE_LIGHT += fog_lambert(NORMAL, LIGHT, ATTENUATION, LIGHT_COLOR) * fog_lit;
}
