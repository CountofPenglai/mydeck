shader_type spatial;
render_mode specular_disabled;

// Ground, cover and edge modules share one brush plate in world space. The map
// supplies accent directions only. None of the shading changes the logical hex.
uniform sampler2D brush : repeat_enable, filter_linear_mipmap;
uniform int surface_kind = 0; // 0 prop, 1 tidal rock, 2 paving, 3 cliff, 4 lava, 5 deck
uniform vec2 stage_size = vec2(22.0, 16.0);
uniform float sunlight = 1.0;
varying vec3 paint;
varying vec3 world;
varying vec3 facing;
varying vec2 local;
varying vec2 contact;
varying vec2 beacon;
varying float seed;

void vertex() {
	paint = COLOR.rgb;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	local = world.xz - MODEL_MATRIX[3].xz;
	contact = INSTANCE_CUSTOM.xy;
	beacon = INSTANCE_CUSTOM.zw;
	seed = fract(dot(floor(MODEL_MATRIX[3].xz*1.3), vec2(0.75488, 0.56984)));
}

void fragment() {
	vec2 plane = world.xz + vec2(.37, .85) * world.y;
	float pigment = texture(brush, plane * 0.235).r - 0.5;
	float brushmark = texture(brush, plane * vec2(.62,-.72)).r - 0.5;
	float wash = texture(brush, plane * .043).r - .5;
	vec3 color = paint;
	float relief = clamp(facing.y,0.,1.);
	vec2 uv = world.xz / stage_size;
	float pool = (1.0 - smoothstep(.22, .74, length(uv - vec2(.5)))) * .42;
	float sun = clamp(.5 + (uv.x-.5)*sunlight - uv.y * .45, 0., 1.);
	float high = smoothstep(.09,.31,world.y);
	if (surface_kind == 1 || surface_kind == 2) {
		bool shore = surface_kind == 1;
		float v = dot(paint, vec3(.3, .57, .13));
		float tint = clamp(.5 + wash*2.2 + pigment*.36 + (seed-.5)*.25 + sun*.22,0.,1.);
		vec3 iron = shore ? vec3(.068,.139,.146) : vec3(.127,.152,.189);
		vec3 ochre = shore ? vec3(.248,.244,.16) : vec3(.34,.305,.222);
		color = mix(iron,ochre,tint);
		float detail = clamp((v - (shore ? .083 : .135)) * 1.75,-.14,.21);
		float shade = 1.0 - .29 * smoothstep(.04,.98, dot(contact,local));
		color *= (.98 + detail * .6 + (seed-.5)*.081) * shade * (.66 + .34*relief);
		float flare = step(.01, dot(beacon, beacon)) * (1.0-smoothstep(.0,1.92,length(local - beacon)));
		EMISSION = vec3(.33,.111,.026) * flare * flare * (1.+pigment);
	} else if (surface_kind == 3) {
		color = mix(vec3(.032,.04,.05),paint, .87) * (.64+.46*relief);
		color *= .92 + .53 * smoothstep(-.33, .98, world.y);
		color *= vec3(.94,.94,.96) + vec3(.31,.16,.045)*smoothstep(.65,.98,relief);
	} else if (surface_kind == 4) {
		float fissure = smoothstep(.085,.29,paint.r - paint.g);
		color = mix(vec3(.061,.046,.05) + paint * 0.22,vec3(.93,.115,.01),fissure);
		EMISSION = vec3(1.,.105,.009) * fissure * .72;
	} else if (surface_kind == 0) {
		float ember = smoothstep(.83,.97,paint.r) * smoothstep(.19,.36,paint.g) * (1.-smoothstep(.24,.47,paint.b));
		EMISSION = vec3(1.,.34,.03)*ember*.92;
	} else {
		float grain = texture(brush, world.xz * vec2(.16,1.8)).r;
		color *= .66 + grain*.63;
	}
	float marks = clamp(.99 + pigment*1.06 + brushmark*.52 + wash*.40, .67, 1.48);
	vec3 light = mix(vec3(.69,.79,.94),vec3(1.34,1.1,.82), sun + .16*high);
	ALBEDO = color * marks * light * (.80 + pool + .24*high);
	if (surface_kind == 0 || surface_kind == 3) {
		float mist = smoothstep(.24,2.96,-world.y);
		EMISSION += vec3(.024,.045,.072)*mist;
	}
	ROUGHNESS = .94;
}

void light() {
	float side = dot(NORMAL, LIGHT);
	float cut = smoothstep(.06,.19,side)*.31 + smoothstep(.36,.82,side)*.31 + max(0.,side)*.36;
	DIFFUSE_LIGHT += ALBEDO * (LIGHT_COLOR / PI) * cut * ATTENUATION;
}
