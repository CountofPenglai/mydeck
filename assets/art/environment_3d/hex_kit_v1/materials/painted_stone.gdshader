shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// World-space stains cross tile boundaries; the GLB retains portable vertex paint.
uniform bool paving = false;
varying vec3 paint;
varying vec3 world_position;

float hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float grain(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x),
		mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x),
		mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}

void vertex() {
	paint = COLOR.rgb;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float broad = grain(world_position * vec3(4.0, 7.0, 4.0));
	float fine = grain(world_position * 42.0);
	// Subdue repeated paving so the six playable edges read before brick seams.
	vec3 base = paving ? mix(vec3(0.31, 0.28, 0.22), paint, 0.42) : paint;
	ALBEDO = base * (0.88 + broad * 0.22 + fine * 0.06);
	ROUGHNESS = 0.91;
	SPECULAR = 0.22;
}
