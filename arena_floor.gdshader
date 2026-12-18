shader_type canvas_item;
render_mode unshaded;

uniform vec4 deep : source_color = vec4(0.102, 0.117, 0.278, 1.0);
uniform vec4 shallow : source_color = vec4(0.047, 0.057, 0.143, 1.0);
uniform vec4 grid : source_color = vec4(0.024, 0.035, 0.065, 1.0);
uniform vec4 speck : source_color = vec4(0.105, 0.169, 0.257, 1.0);
uniform int world = 0;

void fragment() {
	vec2 p = UV * vec2(1264.0, 704.0);
	vec2 cell = abs(fract(p / 32.0 + 0.5) - 0.5) * 32.0;
	float line = 1.0 - smoothstep(0.25, 1.0, min(cell.x, cell.y));
	float dot_light = 1.0 - smoothstep(0.3, 1.8, length(cell));
	float edge = smoothstep(0.16, 0.7, length((UV - vec2(0.51, 0.51)) * vec2(1.0, 0.82)));
	vec3 floor_color = mix(deep.rgb, shallow.rgb, edge);
	// Each floor has a distinct surface, kept subdued behind the action.
	float grain = fract(sin(dot(floor(p), vec2(127.1, 311.7))) * 43758.5453);
	floor_color += vec3(grain * 0.018);
	if (world == 0) {
		float panel = 1.0 - smoothstep(0.0, 2.5, abs(fract(p.x / 128.0) - 0.5) * 128.0);
		floor_color += grid.rgb * panel * 0.18;
	} else if (world == 1) {
		float sheen = pow(0.5 + 0.5 * sin(p.x * 0.023 + p.y * 0.045), 8.0);
		floor_color += vec3(0.04, 0.08, 0.10) * sheen;
	} else if (world == 2) {
		float heat = sin(p.x * 0.017 + sin(p.y * 0.04)) * sin(p.y * 0.023);
		floor_color += vec3(0.08, 0.018, 0.003) * max(heat, 0.0);
	} else {
		float pulse = pow(0.5 + 0.5 * sin((p.x + p.y) * 0.035 - TIME * 0.9), 10.0);
		floor_color += vec3(0.07, 0.015, 0.11) * pulse;
	}
	COLOR = vec4(floor_color + grid.rgb * line + speck.rgb * dot_light, 1.0);
}
