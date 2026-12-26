shader_type spatial;
// 0.13.0 T4: a standing square's quads (wall tops, wall and door faces) that sink to a stub
// where Occlusion3D fades them (cutaway.gdshaderinc). Usable as is for the 2.5D board's wall
// materials; T1's board.gdshader can include cutaway.gdshaderinc instead to add its own fog
// and lighting. The art is nearest-filtered (pixel art); with no texture, the colour alone
// (a missing wall_face.png is drawn from the wall's colour, view-contract.md 6).
render_mode cull_back, specular_disabled;

#include "res://shaders/cutaway.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_disable;
uniform bool use_texture = false;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform bool lit = false;   // false: unshaded-looking (the colour as drawn); true: torches light it

varying float v_fade;

void vertex() {
	v_fade = cutaway_vertex(VERTEX, UV, MODEL_MATRIX, NORMAL);
}

void fragment() {
	vec4 c = albedo_color;
	if (use_texture) {
		c *= texture(albedo_tex, UV);
	}
	if (lit) {
		ALBEDO = c.rgb;
	} else {
		ALBEDO = vec3(0.0);
		EMISSION = c.rgb;
	}
}
