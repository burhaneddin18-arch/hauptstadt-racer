shader_type spatial;
// Glasierte Dachziegel des Stephansdoms
void fragment() {
	vec2 u = UV * vec2(1.0, 20.0);
	float row = floor(u.y * 2.0) / 2.0;
	float z = abs(fract(u.x * 2.0) - 0.5) * 6.0;
	float k = fract((row + z) / 5.0);
	vec3 c = vec3(0.50, 0.45, 0.30);
	if (k < 0.22) c = vec3(0.035, 0.035, 0.04);
	else if (k < 0.42) c = vec3(0.05, 0.20, 0.10);
	else if (k < 0.60) c = vec3(0.55, 0.50, 0.38);
	else if (k < 0.72) c = vec3(0.035, 0.035, 0.04);
	float e = fract(u.y * 2.0);
	float fade = clamp(1.0 - fwidth(u.y) * 2.0, 0.0, 1.0);
	ALBEDO = c * mix(0.9, 0.72 + 0.35 * e, fade);
	ROUGHNESS = 0.32;
}
