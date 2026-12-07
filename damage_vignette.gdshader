shader_type canvas_item;

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec4 vignette_color : source_color = vec4(0.88, 0.04, 0.08, 1.0);
uniform float inner_radius : hint_range(0.0, 1.0) = 0.30;
uniform float outer_radius : hint_range(0.0, 1.5) = 0.78;

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered * vec2(1.05, 1.0));
	float vig = smoothstep(inner_radius, outer_radius, dist);
	COLOR = vec4(vignette_color.rgb, vig * intensity * vignette_color.a);
}
