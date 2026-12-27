shader_type spatial;
render_mode unshaded;

uniform sampler2D brush : repeat_enable, filter_linear_mipmap;
uniform bool deep = false;
uniform float flow = 1.0;
varying vec2 world;
varying vec2 local;
varying vec3 positive;
varying vec3 negative;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xz;
	local = world - MODEL_MATRIX[3].xz;
	// The six bits follow BattleHexGrid.neighbors(). An open edge pushes
	// the foam profile beyond the tile, leaving one uninterrupted sea.
	int coast = int(INSTANCE_CUSTOM.x + .5);
	positive = vec3(float(coast & 1), float(coast & 2), float(coast & 4));
	negative = vec3(float(coast & 8), float(coast & 16), float(coast & 32));
}

void fragment() {
	float clock = TIME * flow * .028;
	float brushline = texture(brush, world * vec2(.146,.76) + vec2(clock,-clock*.6)).r;
	float wash = texture(brush, world * vec2(.069,.132) - vec2(clock*.6, clock*.1)).r;
	float swell = (wash - .5)*4. + (brushline - .5)*1.9;
	float line = sin(world.y * 16. + world.x * 1.6 + clock*42. + swell*4.4);
	float gleam = smoothstep(.68,.97,line) * smoothstep(.46,.61,brushline);
	vec3 base = deep ? vec3(.004,.019,.025) : vec3(.013,.062,.077);
	vec3 blue = deep ? vec3(.015,.078,.095) : vec3(.055,.19,.20);
	vec3 tide = mix(base,blue,smoothstep(-.44,.44,swell));
	float sun = smoothstep(.51,.62, wash + sin(world.x*.41)*.07);
	tide += mix(vec3(.085,.21,.23),vec3(.64,.29,.068),sun) * gleam * (deep ? .37 : .71);

	// Water touches actual stone and hull edges. Project in world space so
	// the outline follows rotated models as well as changes to the deck.
	vec3 projection = vec3(local.x, .5*local.x-.8660254*local.y, -.5*local.x-.8660254*local.y);
	vec3 sides = max(projection + min(positive,vec3(1.)), -projection + min(negative,vec3(1.)));
	float shore = 1.8660254 - max(max(sides.x,sides.y),sides.z);
	float wave = shore + swell * .109 - sin(clock*61. + world.x*1.7 + world.y)*.045;
	float foam = (1. - smoothstep(.018,.083,abs(wave - .21))) * smoothstep(.4,.62,brushline);
	tide *= .57 + .43*smoothstep(.09,.56,shore);
	ALBEDO = tide + vec3(.186,.382,.326) * foam * .84;
}
