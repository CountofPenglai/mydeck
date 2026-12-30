float cloud(vec2 at) {
	vec2 p = floor(at);
	vec2 f = fract(at);
	f = f * f * (3.0 - 2.0 * f);
	vec4 s = vec4(0.0, 1.0, 57.0, 58.0) + dot(p, vec2(1.0, 57.0));
	vec4 n = fract(sin(s) * 4375.415);
	return mix(mix(n.x, n.y, f.x), mix(n.z, n.w, f.x), f.y);
}

// x 让轮廓卷曲，y 是柔和的主体，z 叠加两种更细的纹理。坐标和时间由效果决定。
vec3 ink_cloud(vec2 base, float t) {
	float warp = cloud(base * 0.85 + t * 0.27) - 0.5;
	float soft = cloud(base + vec2(warp * 2.7, 0.35));
	float fine = 0.49 * cloud(base * 2.4 + vec2(1.0 - warp * 2.1, t * 0.53));
	fine += 0.18 * cloud(base * 5.8 + t);
	return vec3(warp, soft, fine);
}
