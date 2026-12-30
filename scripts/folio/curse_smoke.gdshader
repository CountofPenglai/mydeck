shader_type canvas_item;
render_mode unshaded;

// 同一缕墨烟。战场由顶点颜色传入错峰时间和浓度，黑市由牌面指定范围。
uniform bool still = false;
uniform bool battle = false;

#include "res://scripts/folio/ink_cloud.gdshaderinc"

void fragment() {
	float t = still ? 1.37 : TIME * (battle ? 0.43 : 0.56);
	if (battle) {
		t += COLOR.r * 9.0;
	}
	vec2 p = UV;
	float y = 1.0 - p.y;
	// 中心热流先升起，越远离源头越慢，边缘随两股不同速度的回流散开。
	float lift = y * y;
	float curl = sin(7.4 * y - t * 1.65) + 0.46 * sin(13.0 * y - t * 2.32 + 1.6);
	p.x += curl * (.012 + .077 * lift);
	vec2 base = p * vec2(5.4, 4.2) + vec2(.1 * t, t);
	vec3 layers = ink_cloud(base, t);
	float offset = p.x - .5 + layers.x * (.15 + .24 * lift);
	float width = .21 + y * .30;
	float body = 1. - smoothstep(.02, width, abs(offset));
	float tendril = offset - (layers.y - .5) * (.13 + y * .29);
	float strand = 1. - smoothstep(.02, .125, abs(abs(tendril) - y * .23));
	float vapor = .50 * body + .30 * strand + .53 * layers.y + .46 * layers.z;
	float edge = smoothstep(.0, .20, min(UV.x, 1. - UV.x));
	edge *= smoothstep(.0, .33, UV.y) * smoothstep(.0, .26, y);
	float weight = vapor - lift * .20 + (battle ? .08 : .045);
	float mist = smoothstep(.28, .89, weight);
	float core = smoothstep(.63, 1.10, weight);
	vec3 rim = battle ? vec3(.34,.15,.33) : vec3(.33,.17,.31);
	vec3 soot = mix(rim, vec3(.014,.008,.021), core);
	COLOR = vec4(soot, COLOR.a * edge * (.42 * mist + .56 * core));
}
