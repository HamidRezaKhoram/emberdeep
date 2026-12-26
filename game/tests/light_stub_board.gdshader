// STUB (0.13.0 T3's tests only, not the game's board shader): a minimal floor and wall shader
// that calls game/shaders/fog.gdshaderinc exactly as T1's game/shaders/board.gdshader must, so the
// fog and the torches can be rendered and checked before T1's board merges.
// stub_mode 0: the real look (the tile's art, fogged and torch-lit).
// stub_mode 1: ids, unlit: each fragment painted with one bit (stub_bit 0..3) of the square
//              fog.gdshaderinc gives it (fog_square: r = a bit of x mod 16, g = of y mod 16) and of
//              the class its texel reads as (b: bit 0 and 1 of Lighting.Seen in passes 0 and 1;
//              1 in passes 2 and 3, marking a surface), all 0 or 1 so no colour conversion can
//              blur them, for the render check (tests/light_3d_render_check.gd) to read back.
shader_type spatial;

#include "res://shaders/fog.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_nearest;
uniform bool use_tex = true;
uniform vec4 tint : source_color = vec4(1.0);
uniform int stub_mode = 0;
uniform int stub_bit = 0;

void vertex() {
	fog_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	fog_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 c = tint.rgb;
	if (use_tex) {
		c *= texture(albedo_tex, UV).rgb;
	}
	if (stub_mode == 1) {
		ivec2 sq = fog_square(fog_world, fog_normal);
		vec4 t = fog_texel(sq);
		int cls = t.r < 0.5 ? 0 : (t.g < 0.5 ? 1 : 2);
		int mx = ((sq.x % 16) + 16) % 16;
		int my = ((sq.y % 16) + 16) % 16;
		int mb = stub_bit < 2 ? (cls >> stub_bit) & 1 : 1;
		ALBEDO = vec3(0.0);
		EMISSION = vec3(float((mx >> stub_bit) & 1), float((my >> stub_bit) & 1), float(mb));
		fog_lit = 0.0;
	} else {
		ALBEDO = c;
		vec4 fog = fog_at(fog_world, fog_normal);
		fog_lit = fog_seen_at(fog_world, fog_normal);
		ALBEDO *= fog_albedo_scale(fog);
		EMISSION += fog_emission(fog);
	}
}

void light() {
	DIFFUSE_LIGHT += fog_lambert(NORMAL, LIGHT, ATTENUATION, LIGHT_COLOR) * fog_lit;
}
