shader_type canvas_item;
render_mode unshaded;

// 每格一张贴地画布。R 为基础元素位和地形标记，G/B 为地面及空气效果，
// B 的小数部分错开笔触，A 为短促的生成时刻，负号代表爆燃。
uniform sampler2D brush : repeat_enable, filter_linear_mipmap;
uniform float clock = 1.0;
uniform float motion = 1.0;
uniform vec2 view_origin;
varying vec2 mist_pos;
#include "res://scripts/folio/ink_cloud.gdshaderinc"
varying flat vec4 state;

// 和 BattleSurfaceState.Element 保持一致。爆燃、传播中的烈焰只在生成时闪现。
const int STEAM = 5;
const int LAVA = 6;
const int BLAZE = 7;
const int POISON_BOG = 8;
const int ICE = 9;
const int SANDSTORM = 10;

void vertex() {
	state = INSTANCE_CUSTOM;
	// 相邻格共用以六角格半径为单位的坐标，平移和缩放时云层跟着地面。
	vec2 pitch = vec2(MODEL_MATRIX[0].x, MODEL_MATRIX[1].y);
	mist_pos = (MODEL_MATRIX[3].xy - view_origin) / pitch + VERTEX;
}

float stroke(float d, float width) {
	return 1.0 - smoothstep(width, width + .035, abs(d));
}

float flame(vec2 p, float t) {
	float h = clamp(.5 - p.y, 0., 1.);
	float x = p.x + h * (.14*sin(t + 6.*p.y) - .18*h);
	float w = .37 * (1. - h) * smoothstep(-.03,.22,h);
	float d = max(abs(x) - w, abs(p.y)-.5);
	return 1. - smoothstep(-.018,.023,d);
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

float gust(vec2 p) {
	// 两道横风的末端回卷，起笔较轻。
	float line = stroke(p.y - .08*sin(5.*p.x), .014) * smoothstep(-.7,-.1,p.x) * step(p.x,0.);
	float curl = stroke(length(p - vec2(0.,-.16))-.16,.015) * smoothstep(-.15,.0,max(p.x,-p.y-.16));
	return max(line, curl);
}

void fragment() {
	// QuadMesh 的纹理纵轴与屏幕相反，画布坐标向下为正。
	vec2 p = vec2(UV.x, 1.0 - UV.y) * 2.0 - 1.0;
	vec2 q = abs(p);
	float edge = .8660254 - max(q.x, dot(q, vec2(.5,.8660254)));
	int mask = int(state.r+.5);
	int ground = int(state.g+.5);
	int air = int(state.b);
	float seed = fract(state.b);
	float t = TIME * motion + seed * 6.28;
	float grain = texture(brush, p * .57 + seed).r - .5;
	float wash = texture(brush, p * vec2(.38,.92) + vec2(seed, t*.024)).r - .5;
	float fade = smoothstep(.01,.17,edge + grain*.12);
	float rim = stroke(edge-.11 + grain*.07, .006);
	float light = clamp(.5+grain*2.8+wash*1.45,0.,1.);
	vec4 ink = vec4(0.);
	// 被消耗的水域保持原来的岸线，水面换成裸露的潮湿石底。
	if ((mask & 32) != 0) {
		ink = vec4(mix(vec3(.16,.18,.18),vec3(.40,.36,.29),light),.96);
	}
	if ((mask & 2) != 0 && ground == 0) {
		float wave = sin(18.*p.y+2.3*p.x+1.6*sin(p.x*4.+t*.65)+wash*6.-t*1.3);
		float glint = smoothstep(.80,1.,wave) * smoothstep(.42,.74,light);
		vec3 water = mix(vec3(.028,.23,.36),vec3(.11,.67,.80),light) + vec3(.55,.38,.23)*glint;
		// 原生浅滩已有水体和岸线，只加微光。
		float density = (mask & 64) != 0 ? .16 : .76;
		ink = vec4(water,density*fade);
	}
	if ((mask & 4) != 0) {
		vec2 rock = vec2(p.x, p.y * (seed < .5 ? -1. : 1.));
		float seam = abs(rock.y + .2*abs(rock.x+.15) + .10*sin(rock.x*8.+seed*12.));
		seam = min(seam,abs(rock.x+.22-.4*seed - rock.y*.52 + .115*sin(rock.y*6.)));
		float crack = stroke(seam + .09*grain,.017);
		bool charred = (mask & 16) != 0;
		vec3 mud = mix(vec3(.18,.085,.035),vec3(.74,.50,.22),light);
		mud = mix(mud,vec3(.13,.07,.04),crack);
		if (charred) {
			mud = mud*.56 + vec3(.68,.17,.045)*crack;
		}
		ink = vec4(mud, .88*fade);
	}
	if (ground == ICE) {
		// 冰面。冷光沿碎裂的冰片和交叉裂缝掠过。
		vec2 f = vec2(p.x+.38*p.y,p.y-.32*p.x) + (seed-.5)*vec2(.6,-.48);
		f.x *= seed > .5 ? -1. : 1.;
		float vein = min(abs(f.x-.25*abs(f.y)-.11),abs(f.y+.6*abs(f.x+.16)-.24));
		float split = stroke(vein,.009);
		float prism = step(.0,f.x-.25*abs(f.y)-.11)*.15 + step(.0,f.y+.6*abs(f.x+.16)-.24)*.12;
		vec3 ice = vec3(.23,.52,.68) + prism*.86 + grain*.52 + split*vec3(.54,.37,.20);
		ink = vec4(ice,.83*smoothstep(.0,.10,edge));
	} else if (ground == POISON_BOG) {
		// 毒沼。起泡的黄绿色浮渣。
		vec2 b = fract(p*vec2(2.,2.8)+seed+.12*sin(p.yx*6.+seed))-.5;
		float bubble = stroke(length(b) - (.15 + .055*sin(2.*t+floor(p.x*2.+seed))),.033);
		float scum = max(smoothstep(.72,.95,light),bubble*step(.37,light));
		ink = vec4(mix(vec3(.10,.28,.08),vec3(.73,.90,.21),scum),.87*fade);
	} else if (ground == LAVA) {
		float fissure = stroke(wash + .19*sin(5.*p.x+sin(7.*p.y)),.022);
		ink = vec4(mix(vec3(.30,.055,.03),vec3(1.,.57,.07),fissure),.91*fade);
	}
	if ((mask & 1) != 0 || air == BLAZE) {
		float w = t*3.;
		vec2 a = p + vec2(-.045,.04+.04*sin(w));
		a.x += (.05+.3*(seed-.5))*a.y + wash*.23;
		a.y = a.y*(.95+.12*sin(w+.8)) + grain*.22;
		float fire = max(flame(a,w),max(flame((a-vec2(.28,.15))*(1.57+.22*sin(w)),w+2.),flame((a-vec2(-.30,.17))*(1.67+.2*cos(w)),w+4.)));
		float core = flame((a-vec2(.0,.16))*1.84,w+1.);
		float coals = smoothstep(.64,.82,light) * (1.-smoothstep(.3,.65,length(a)));
		vec3 c = mix(vec3(.60,.10,.028),vec3(1.,.43,.052),fire) + core*vec3(.18,.48,.29) + .52*grain;
		c += coals*vec3(.6,.33,.10);
		ink = vec4(mix(ink.rgb,c,max(.72,fire)), max(ink.a,fade*(.42+.43*fire+.14*light)));
	}
	// 一片空气只算一次卷云。暖沙横扫，蒸汽上升，基础风保留两道辨识用的回卷。
	bool breeze = (mask & 8) != 0;
	if (breeze || air == STEAM || air == SANDSTORM) {
		float seconds = TIME * motion;
		bool steam = air == STEAM;
		bool sand = air == SANDSTORM;
		vec2 wind = steam ? vec2(.08, -.31) : (sand ? vec2(.77, -.19) : vec2(.52, -.10));
		vec2 flow = mist_pos - wind * seconds;
		flow.y += (sand ? .28 : .12) * flow.x + .17*sin(flow.x * 2.0 + seconds * .7);
		vec3 layers = ink_cloud(flow * (steam ? vec2(1.13, 1.45) : vec2(.72, 1.95)), seconds * .36);
		float soft = smoothstep(.05, 1.16, layers.y + .47 * layers.z);
		// 细砂比云身流动得快，在背风面聚成断续的亮点。
		vec2 drift = flow - wind * seconds * .68;
		float grit = texture(brush, drift * vec2(.055, .104)).r;
		float dust = smoothstep(.548, .614, grit + (layers.z - .34)*.10);
		float speck = motes(drift) * (.18 + .82 * smoothstep(.19,.49,layers.z));
		float crest = smoothstep(.36, .60, layers.z - layers.x * .14);
		vec3 haze;
		float opacity;
		if (sand) {
			float band = smoothstep(.58, .98, sin(7.4*flow.y+layers.x*3.5+seconds*.5));
			float light_sand = .51*soft + .15*crest + .17*band + .33*dust;
			haze = mix(vec3(.49,.24,.09), vec3(1.,.77,.40), light_sand);
			haze += vec3(.40,.43,.41)*speck;
			opacity = min(.94, .39 + .29*soft + .09*band + .12*dust + .35*speck);
		} else if (steam) {
			haze = mix(vec3(.41,.55,.65), vec3(.97,1.,1.), min(1.,soft+.18*crest+.13*dust))+.10*speck;
			opacity = .25 + .51*soft + .10*crest + .05*dust;
		} else {
			haze = mix(vec3(.045,.49,.56), vec3(.73,1.,.92), .60*soft + .18*crest + .22*dust)+.25*speck;
			opacity = .24 + .32*soft + .07*crest + .13*dust + .15*speck;
		}
		float cover = (steam || sand) ? opacity : opacity * .42;
		ink = vec4(mix(ink.rgb,haze,ink.a > .0 ? cover : 1.),max(ink.a,opacity*fade));
		if (breeze) {
			vec2 a = vec2(p.x-.18-.06*sin(t*1.6),p.y+.26*p.x);
			float wind_mark = max(gust(a),gust((a-vec2(-.13,.26))*1.37));
			ink = mix(ink,vec4(.88,1.,.92,.98),wind_mark*fade);
		}
	}
	ink.rgb += rim * .17;
	// 瞬时反应只加强同一格的一次波纹，无需独立粒子或等待。
	float age = clock - abs(state.a);
	if (state.a != 0. && age < 1. && motion > .0) {
		float dist = length(p);
		float ring = stroke(dist-.91*age,.045)*(1.-age);
		float flash = state.a < 0. ? (1.-age)*(1.-smoothstep(.0,.9,dist)) : 0.;
		ink.rgb += vec3(.95,.66,.30) * (ring*.64+flash*.58)*fade;
		ink.a = min(1., ink.a + (ring*.34+flash*.5)*fade);
	}
	ink.a *= smoothstep(.01,.052,edge);
	COLOR = ink;
}
