shader_type canvas_item;
render_mode unshaded;

// 每格一张贴地画布。R 为基础元素位和地形标记，G/B 为地面及空气效果，
// B 的小数部分错开笔触，A 为短促的生成时刻，负号代表爆燃。
uniform sampler2D brush : repeat_enable, filter_linear_mipmap;
uniform float clock = 1.0;
uniform float motion = 1.0;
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
	if ((mask & 8) != 0) {
		vec2 a = vec2(p.x-.18-.06*sin(t*1.6),p.y+.26*p.x);
		float wind = max(gust(a),gust((a-vec2(-.13,.26))*1.37));
		ink = mix(ink, vec4(.18,.73,.66,.55*fade), ink.a > .0 ? .16 : 1.);
		ink = mix(ink,vec4(.88,1.,.92,.98),wind*fade);
	}
	if (air == STEAM || air == SANDSTORM) {
		// 空气覆盖允许辨认下方元素，不画成第二层不透明地板。
		vec3 haze;
		float opacity;
		if (air == STEAM) {
			// 错开的圆弧随热气上升，边缘亮、中心薄。
			float billow = sin(p.x*6.3+sin(t+3.*p.y))*.12 + sin(p.x*10.1-t*.58)*.055;
			float roll = fract(1.32*(p.y+billow+wash*.48)+t*.145);
			float fog = smoothstep(.05,.22,roll)*(1.-smoothstep(.23,.87,roll));
			float mist = clamp(fog*.78+light*.57,0.,1.);
			haze = mix(vec3(.51,.64,.71),vec3(.94,.98,1.),mist);
			opacity = .26 + .54*mist;
		} else {
			// 斜切的沙流和暗部砂粒。
			vec2 v = vec2(p.x,p.y+.33*p.x+.12*sin(t+p.x*4.)+wash*.21);
			float trail = stroke(v.y+.17,.028) + stroke(v.y+.31,.002);
			float grit = smoothstep(.67,.82,light);
			float sweep = smoothstep(.68,.97,sin(10.*v.y+1.3*t)) * (.25+.7*light);
			haze = mix(vec3(.62,.32,.10),vec3(1.,.81,.39),clamp(trail+sweep+grit,0.,1.));
			opacity = .39+.31*sweep+.25*trail+.12*grit;
		}
		ink = vec4(mix(ink.rgb,haze,ink.a > .0 ? opacity : 1.),max(ink.a,opacity*fade));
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
