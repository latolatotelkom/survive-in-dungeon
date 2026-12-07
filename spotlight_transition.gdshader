shader_type canvas_item;

uniform vec2 player_screen_pos = vec2(0.5, 0.5);
uniform float spotlight_radius : hint_range(0.0, 2.5) = 0.085;
uniform float feather : hint_range(0.0, 0.2) = 0.03;
uniform float darkness_alpha : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 resolution = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 diff = SCREEN_UV - player_screen_pos;
	diff.x *= resolution.x / resolution.y;
	float dist = length(diff);

	float mask = smoothstep(spotlight_radius - feather, spotlight_radius, dist);
	COLOR = vec4(0.0, 0.0, 0.0, mask * darkness_alpha);
}
