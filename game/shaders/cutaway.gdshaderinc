// 0.13.0 T4 "nothing hides" (DESIGN_NOTES 9.8): the cut-away of the 2.5D board's standing
// squares (walls, closed doors). Occlusion3D (scripts/view3d/occlusion.gd) decides which
// squares stand between the camera and a hero or the hovered square and eases each one's fade
// 0..1 into a small R8 texture, one texel per square; a faded square's quads sink to a stub
// (its top comes down to cut_stub_h, its faces show only their bottom rows), so what is behind
// shows and the wall's footprint still reads. One source of truth: the shader reads Occlusion3D's
// squares, it never decides them.
//
// Any spatial shader of a standing square's quads (T1's board.gdshader, or cutaway.gdshader)
// includes this and calls, first thing in vertex():
//     cutaway_vertex(VERTEX, UV, MODEL_MATRIX, NORMAL);
// The quads are per-square (view-contract.md 4): a top at the wall's height centred on its
// square, a face centred on the square's edge and facing away from it. MODEL_MATRIX includes a
// MultiMesh instance's transform, so chunked MultiMeshes work as well as single quads.

uniform sampler2D cut_tex : filter_nearest, repeat_disable;
uniform vec2 cut_origin = vec2(0.0);   // the square of texel (0, 0)
uniform vec2 cut_size = vec2(0.0);     // texels across and down (0: nothing faded)
uniform float cut_stub_h = 0.3;        // a faded square's height, world units (squares)
uniform float cut_wall_h = 2.6152;     // a standing square's full height: 1.5 / cos(pitch)

// The square a quad belongs to: a top's centre is its square's; a face steps back half a
// square against its normal.
vec2 cutaway_square(mat4 model, vec3 normal) {
	vec3 o = model[3].xyz;
	vec3 n = (model * vec4(normal, 0.0)).xyz;
	if (length(n.xz) > 0.001) {
		o.xz -= normalize(n.xz) * 0.5;
	}
	return floor(o.xz + vec2(0.5));
}

float cutaway_fade(vec2 sq) {
	vec2 i = sq - cut_origin;
	if (i.x < 0.0 || i.y < 0.0 || i.x >= cut_size.x || i.y >= cut_size.y) {
		return 0.0;
	}
	return texelFetch(cut_tex, ivec2(i), 0).r;
}

// Sinks the vertex of a faded square to its stub; returns the fade (0: untouched).
float cutaway_vertex(inout vec3 vertex, inout vec2 uv, mat4 model, vec3 normal) {
	float f = cutaway_fade(cutaway_square(model, normal));
	if (f <= 0.0) {
		return 0.0;
	}
	vec3 w = (model * vec4(vertex, 1.0)).xyz;
	float top = mix(cut_wall_h, cut_stub_h, f);
	if (w.y > top + 0.0001) {
		bool face = abs((model * vec4(normal, 0.0)).y) < 0.5;
		if (face) {
			uv.y = 1.0 - top / cut_wall_h;   // a face keeps its bottom rows (UV y 0 at its top)
		}
		w.y = top;
		vertex = (inverse(model) * vec4(w, 1.0)).xyz;
	}
	return f;
}
