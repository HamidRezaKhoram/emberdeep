shader_type spatial;
// 0.13.0 T4 "nothing hides": a figure behind a wall shows its outline through the wall.
// Occlusion3D puts this on a token's Sprite3D as its material_overlay (a second pass over the
// same quad) while the figure stands behind a standing square: the inverted depth test draws
// it only where something nearer covers the figure, so the visible part of the figure is left
// as drawn and the hidden part shows as a rim in the figure's colour (a hero's player colour,
// the foes' red) over a faint fill. The billboard matches a Sprite3D's BILLBOARD_FIXED_Y
// with its scale kept (view-contract.md 4: scale.y = 1 / cos(pitch)).
render_mode unshaded, depth_test_inverted, depth_draw_never, cull_disabled, blend_mix, shadows_disabled, fog_disabled;

uniform sampler2D sprite_tex : source_color, filter_nearest, repeat_disable;
uniform vec4 outline_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float fill_alpha = 0.28;
uniform float rim_texels = 1.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)), 0.0),
		vec4(0.0, 1.0, 0.0, 0.0),
		vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0),
		MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

float alpha_at(vec2 uv) {
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return 0.0;
	}
	return texture(sprite_tex, uv).a;
}

void fragment() {
	if (alpha_at(UV) < 0.5) {
		discard;
	}
	vec2 px = rim_texels / vec2(textureSize(sprite_tex, 0));
	float edge = min(min(alpha_at(UV + vec2(px.x, 0.0)), alpha_at(UV - vec2(px.x, 0.0))),
		min(alpha_at(UV + vec2(0.0, px.y)), alpha_at(UV - vec2(0.0, px.y))));
	ALBEDO = outline_color.rgb;
	ALPHA = edge < 0.5 ? outline_color.a : fill_alpha;
}
