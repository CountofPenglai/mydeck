shader_type canvas_item;
// 整个透明视口只写一次。保留直通 alpha，交给地图在角色与标签之间合成。
render_mode unshaded, blend_disabled;

uniform sampler2D coverage : filter_nearest, repeat_disable;
uniform sampler2D brush : repeat_enable, filter_linear_mipmap;
uniform vec2 extent;
uniform float margin;
uniform float motion = 1.0;
#include "res://scripts/folio/ink_cloud.gdshaderinc"

// 奇数行右移半格。只读上下两行各两个云心，软边交叠时合并密度，不逐格叠色。
vec3 row_weight(vec2 p, int row) {
	ivec2 cells = textureSize(coverage, 0);
	if (row < 0 || row >= cells.y) {
		return vec3(0.);
	}
	float x = p.x / 1.7320508 - .5 * float(row & 1);
	int col = int(floor(x));
	vec2 d = vec2(fract(x), p.y / 1.5 - float(row));
	vec3 sum = vec3(0.);
	for (int i = 0; i < 2; i++) {
		if (col+i >= 0 && col+i < cells.x) {
			vec2 delta = d - vec2(float(i), 0.);
			float weight = 1. - smoothstep(.07, .96, dot(delta, delta));
			sum += texelFetch(coverage, ivec2(col+i, row), 0).rgb * weight;
		}
	}
	return sum;
}

// 点的坐标和亮度由风场决定。颗粒穿过相邻地格，不生成粒子节点。
float motes(vec2 drift) {
	vec2 p = drift * vec2(8., 12.);
	vec3 seed = fract(floor(p).xyx * vec3(.1031,.1030,.0973));
	seed += dot(seed, seed.yzx + 33.33);
	vec3 r = fract((seed.xxy + seed.yzz) * seed.zyx);
	vec2 d = fract(p) - (.26 + .48 * r.xy);
	return (1. - smoothstep(.04,.34,length(d))) * smoothstep(.44,.98,r.z);
}

// 分别采样各自流场再混合，避免两团雾的交界随游戏时间越拉越长。
vec4 plume(vec2 p, float t, vec2 wind, vec2 scale, vec3 low, vec3 high, float grit, float streaks) {
	vec2 flow = p - wind*t;
	flow.y += .14*flow.x + .16*sin(flow.x*2.1 + t*.64);
	vec3 fog = ink_cloud(flow*scale, t*.43);
	float body = fog.y + .65*fog.z - .23*fog.x;
	float soft = smoothstep(.30, 1.04, body);
	float fringe = smoothstep(.30, .65, fog.z - fog.x*.16);
	// 比雾身流得稍快的细砂，沿卷起的亮边时隐时现。
	vec2 drift = flow - wind*t*.61;
	float grain = textureLod(brush, drift*vec2(.055, .104), 0.).r;
	float dust = smoothstep(.53, .62, grain + (fog.z - .34)*.10);
	float speck = motes(drift) * smoothstep(.09, .43, fog.z) * grit;
	float curl = flow.y + fog.x*.78 + .14*fog.y;
	float ribbon = smoothstep(.71, 1., sin(7.6*curl + t*.5)) * streaks * (.23 + .77*fringe);
	float edge = 1. - smoothstep(.015, .14, abs(body - .85));
	float light = clamp(.64*soft + .28*fringe + .17*dust + .34*ribbon + .22*edge, 0., 1.);
	vec3 tint = mix(low, high, light) + speck*.45;
	float alpha = .023 + .17*soft + .056*fringe + .08*edge + .125*ribbon;
	alpha += grit*.075*dust + .35*speck;
	return vec4(tint, min(.36, alpha) * (1. + fog.x*.49));
}

void fragment() {
	vec2 p = SCREEN_UV * extent - margin;
	float t = TIME * motion;
	// 柔缓的起伏作用于雾的外缘，先于较快的内部气流。地面的元素符号不随之移动。
	vec2 air = p + vec2(.17*sin(1.9*p.y - .94*t), .15*sin(2.4*p.x - 1.3*t) + .07*sin(4.7*p.x - 2.*t));
	int row = int(floor(air.y / 1.5));
	vec3 weights = row_weight(air, row) + row_weight(air, row+1);
	float total = dot(weights, vec3(1.));
	COLOR = vec4(0.);
	if (total > .001) {
		vec4 haze = vec4(0.);
		if (weights.r > .0) {
			haze += weights.r * plume(p, t, vec2(.62,-.075), vec2(.76,2.4),
				vec3(.12,.60,.68), vec3(.79,1.,.96), .28, 1.);
		}
		if (weights.g > .0) {
			haze += weights.g * plume(p, t, vec2(.07,-.46), vec2(1.57,1.13),
				vec3(.51,.69,.79), vec3(1.,1.,1.), .04, 0.);
		}
		if (weights.b > .0) {
			haze += weights.b * plume(p, t, vec2(.99,-.12), vec2(.91,2.05),
				vec3(.66,.32,.095), vec3(1.,.78,.39), 1., .68);
		}
		haze /= total;
		haze.a = min(.36, haze.a) * smoothstep(.0, 1., total);
		COLOR = haze;
	}
}
