shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never, shadows_disabled;

uniform vec4 zenith : source_color = vec4(0.34, 0.57, 0.68, 1.0);
uniform vec4 horizon : source_color = vec4(0.74, 0.77, 0.69, 1.0);
uniform vec4 sunlight : source_color = vec4(1.0, 0.83, 0.62, 1.0);
uniform vec3 sun_direction = vec3(0.6, 0.4, 0.48);
uniform float sun_strength = 1.0;

varying vec2 clip_xy;

void vertex() {
	clip_xy = VERTEX.xy;
	POSITION = vec4(clip_xy, CLIP_SPACE_FAR + 0.000004, 1.0);
}

void fragment() {
	vec4 view = INV_PROJECTION_MATRIX * vec4(clip_xy, 1.0, 1.0);
	vec3 direction = normalize(mat3(INV_VIEW_MATRIX) * view.xyz);
	float elevation = pow(max(0.0, direction.y), 0.46);
	float alignment = max(0.0, dot(direction, sun_direction));
	float halo = (pow(alignment, 22.0) * 0.17 + smoothstep(0.9995, 0.99986, alignment) * 0.65) * sun_strength;
	ALBEDO = mix(horizon.rgb, zenith.rgb, elevation) + sunlight.rgb * halo;
}
