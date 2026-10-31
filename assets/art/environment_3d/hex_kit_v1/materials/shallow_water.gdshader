shader_type spatial;
render_mode diffuse_burley;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Static, opaque trial water: no refraction, screen reads or per-tile textures.
	float ripple = sin(world_position.x * 12.0 + world_position.z * 8.0
		+ sin(world_position.z * 4.0) * 0.8);
	float glint = pow(max(ripple, 0.0), 12.0);
	ALBEDO = mix(vec3(0.024, 0.088, 0.092), vec3(0.046, 0.14, 0.14), glint * 0.32);
	ROUGHNESS = 0.39;
	SPECULAR = 0.38;
}
