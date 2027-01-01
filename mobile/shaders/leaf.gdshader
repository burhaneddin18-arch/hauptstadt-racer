shader_type spatial;
render_mode cull_disabled, diffuse_burley, alpha_to_coverage;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
varying float var_t;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * 1.4 + w.x * 0.35 + w.z * 0.27;
	VERTEX += vec3(sin(t), sin(t * 1.7) * 0.4, cos(t * 1.3)) * 0.07 * UV.y;
	var_t = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.98, 78.23))) * 43758.5);
}
void fragment() {
	vec4 c = texture(albedo_tex, UV);
	ALBEDO = c.rgb * tint * mix(vec3(0.82, 0.88, 0.72), vec3(1.08, 1.0, 0.85), var_t) * 0.5;
	float g = dot(ALBEDO, vec3(0.3, 0.6, 0.1));
	ALBEDO = mix(vec3(g), ALBEDO, 0.82);
	ALPHA = clamp((c.a - 0.4) / max(fwidth(c.a), 0.0001) + 0.5, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.3;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	ROUGHNESS = 0.62;
	SPECULAR = 0.25;
	BACKLIGHT = c.rgb * vec3(0.2, 0.22, 0.08);
}
