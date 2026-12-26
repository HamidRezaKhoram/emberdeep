// STUB (0.13.0 T1): a stand-in so res://shaders/board.gdshader compiles before T4 ("nothing
// hides") lands. T4 REPLACES THIS WHOLE FILE with its cut-away (its branch's
// cutaway.gdshaderinc: the fade texture Occlusion3D writes, uniforms cut_tex, cut_origin,
// cut_size, cut_stub_h, cut_wall_h). Same entry point, doing nothing:
//   float cutaway_vertex(inout vec3 vertex, inout vec2 uv, mat4 model, vec3 normal)
//       first thing in vertex(): sinks a faded standing square to its stub (stub: never)
#define CUTAWAY_STUB

float cutaway_vertex(inout vec3 vertex, inout vec2 uv, mat4 model, vec3 normal) {
	return 0.0;
}
