// Emberdeep 0.13.0 T3, light and fog: what the 2.5D board's floor and wall shader calls so the
// 3D view shades exactly the squares the top-down view does (scripts/view/lighting.gd's
// explored / remembered / unexplored sets), from one data texture that scripts/view3d/light_3d.gd
// (BoardLight3D) keeps up to date. View only.
//
// The data: `fog_data`, one texel per square, the square (fog_origin.x + i, fog_origin.y + j) at
// texel (i, j); outside it every square is unexplored. Channels (RGBA8):
//   r  255 = explored (DungeonGenerator.revealed), 0 = unexplored
//   g  255 = the party sees it now (Lighting.visible_from), 0 = out of sight
//   b  how far toward the edge of sight a seen square is (Lighting.shade's dusk, 0..255)
// The colours are the top-down overlay's (Lighting.UNKNOWN_COLOR, the biome's remembered tint
// BiomeLook.remembered_color, Lighting.DUSK_COLOR), given straight (rgb, alpha = strength).
//
// Global uniforms (project.godot [shader_globals]; BoardLight3D sets them, so no board material
// needs a per-material parameter): fog_data, fog_origin, fog_size, fog_on, fog_remembered,
// fog_unknown, fog_dusk. With fog_on false (no BoardLight3D yet, or the dev panel's fog off)
// every function here leaves the surface as it is.
//
// How a board shader uses it (game/shaders/board.gdshader, T1; tests/stub_board_3d.gdshader is
// a working copy):
//
//   shader_type spatial;
//   #include "res://shaders/fog.gdshaderinc"
//   void vertex() {
//       fog_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;     // MultiMesh: includes the instance
//       fog_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
//   }
//   void fragment() {
//       ALBEDO = <the tile's texel>;
//       vec4 fog = fog_at(fog_world, fog_normal);
//       fog_lit = fog_seen_at(fog_world, fog_normal);   // read in light(): torches light only what is seen
//       ALBEDO *= fog_albedo_scale(fog);
//       EMISSION += fog_emission(fog);
//   }
//   void light() {
//       DIFFUSE_LIGHT += fog_lambert(NORMAL, LIGHT, ATTENUATION, LIGHT_COLOR) * fog_lit;
//   }
//
// The torches cast no shadows (PERFORMANCE.md: none in 0.13.0), so light() is what keeps a torch
// from lighting the room behind a wall: a square out of the party's sight gets no torchlight.

global uniform sampler2D fog_data;
global uniform ivec2 fog_origin;
global uniform ivec2 fog_size;
global uniform bool fog_on;
global uniform vec4 fog_remembered;
global uniform vec4 fog_unknown;
global uniform vec4 fog_dusk;

varying vec3 fog_world;   // set in vertex(): the fragment's world position
varying vec3 fog_normal;  // set in vertex(): the surface's world normal
varying float fog_lit;    // set in fragment(): fog_seen_at(), read in light()

// The square a point of a surface belongs to. Square (x, y) is centred on world (x, 0, y) and
// spans +-0.5; a wall's face lies on the edge between two squares, so the point is moved a
// quarter square against the face's normal, into the wall that owns the face.
ivec2 fog_square(vec3 world_pos, vec3 world_normal) {
	vec2 p = world_pos.xz - world_normal.xz * 0.25;
	return ivec2(floor(p + vec2(0.5)));
}

// The raw texel of a square (r explored, g seen, b dusk); 0 (unexplored) outside the texture.
vec4 fog_texel(ivec2 sq) {
	ivec2 t = sq - fog_origin;
	if (t.x < 0 || t.y < 0 || t.x >= fog_size.x || t.y >= fog_size.y) {
		return vec4(0.0);
	}
	return texelFetch(fog_data, t, 0);
}

// The top-down overlay of one texel (Lighting.shade): rgb the colour, a its strength. The dusk
// falloff goes from nothing over the square (Lighting.NEAR_COLOR) to fog_dusk.
vec4 fog_overlay(vec4 t) {
	if (t.r < 0.5) {
		return fog_unknown;
	}
	if (t.g < 0.5) {
		return fog_remembered;
	}
	return vec4(fog_dusk.rgb, fog_dusk.a * t.b);
}

// What the surface at world_pos shows: vec4(overlay rgb, overlay strength). Floors and wall tops
// (normal up) blend between square centres, as the top-down overlay's linear filtering does
// (soft edges); a standing face takes its own wall's square, hard (no bleeding round a corner).
vec4 fog_at(vec3 world_pos, vec3 world_normal) {
	if (!fog_on) {
		return vec4(0.0);
	}
	if (world_normal.y < 0.5) {
		return fog_overlay(fog_texel(fog_square(world_pos, world_normal)));
	}
	vec2 p = world_pos.xz;
	vec2 b = floor(p);
	vec2 f = p - b;
	ivec2 i = ivec2(b);
	vec4 o00 = fog_overlay(fog_texel(i));
	vec4 o10 = fog_overlay(fog_texel(i + ivec2(1, 0)));
	vec4 o01 = fog_overlay(fog_texel(i + ivec2(0, 1)));
	vec4 o11 = fog_overlay(fog_texel(i + ivec2(1, 1)));
	return mix(mix(o00, o10, f.x), mix(o01, o11, f.x), f.y);
}

// The share of torchlight a surface takes: 1 where the party sees, 0 elsewhere, blended at the
// edges like fog_at. Needs the world position again, so it is its own call.
float fog_seen_at(vec3 world_pos, vec3 world_normal) {
	if (!fog_on) {
		return 1.0;
	}
	if (world_normal.y < 0.5) {
		return step(0.5, fog_texel(fog_square(world_pos, world_normal)).g);
	}
	vec2 p = world_pos.xz;
	vec2 b = floor(p);
	vec2 f = p - b;
	ivec2 i = ivec2(b);
	float s00 = step(0.5, fog_texel(i).g);
	float s10 = step(0.5, fog_texel(i + ivec2(1, 0)).g);
	float s01 = step(0.5, fog_texel(i + ivec2(0, 1)).g);
	float s11 = step(0.5, fog_texel(i + ivec2(1, 1)).g);
	return mix(mix(s00, s10, f.x), mix(s01, s11, f.x), f.y);
}

// The top-down overlay blends `colour * (1 - a) + overlay * a`. The Compatibility renderer the
// game uses keeps 3D colour in sRGB (docs: "colors are tonemapped and stored in sRGB format"; the
// render check measured a lit square's art and a uniform's value coming out unchanged), so the
// same blend is done here, in the renderer's own colour space: the surface (ALBEDO, so its ambient
// light and its torchlight both) scaled by (1 - a), the overlay's colour added as emission. Where
// no torch reaches, the 3D square is the top-down square's colour.
float fog_albedo_scale(vec4 fog) {
	return 1.0 - fog.a;
}

vec3 fog_emission(vec4 fog) {
	return fog.rgb * fog.a;
}

// Godot's own Lambert term for one light (the default light() for omni lights).
vec3 fog_lambert(vec3 normal, vec3 light_dir, float attenuation, vec3 light_color) {
	return clamp(dot(normal, light_dir), 0.0, 1.0) * attenuation * light_color / PI;
}
