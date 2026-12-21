shader_type spatial;
// A winding Golf-Fu hole's fairway (golf_fu.gd _ribbon), drawn per pixel so
// every edge stays crisp at any camera distance: mown pattern, the rough
// strip along the rails, the tee, the green and its collar and rings,
// bunkers, lost-ball water, the white edge line, height contours, and a fine
// grain and speckle that fade out before they could shimmer.
// Per vertex: UV (s along the path, across), UV2 (m inside the edge, slope),
// CUSTOM0 (bunker distance, lost-water distance, rail on the left, on the right;
// distances in m, above 0 inside).
render_mode diffuse_lambert_wrap;

uniform vec3 rough_colour : source_color;
uniform vec3 mown_colour : source_color;
uniform vec3 sand_colour : source_color;
uniform vec3 water_colour : source_color;
uniform vec3 line_colour : source_color;
uniform vec3 speck_colour : source_color;
uniform vec2 cup;
uniform float green_radius = 3.4;
uniform float tee_s = 4.0;
// 0 bands across the path, 1 a chequer, 2 waved bands, 3 slanted bands.
uniform int pattern = 0;
uniform float band = 2.2;
uniform float contrast = 0.06;
uniform float grain = 0.04;
uniform float specks = 0.0;
// Lost-ball circles: (x, z, radius), count used.
uniform vec3 lost_circles[8];
uniform int lost_count = 0;

varying vec2 world_xz;
varying float world_y;
varying vec4 fields;

void vertex() {
	vec4 w = MODEL_MATRIX * vec4(VERTEX, 1.0);
	world_xz = w.xz;
	world_y = w.y;
	fields = CUSTOM0;
}

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec3 lighter(vec3 c, float k) { return mix(c, vec3(1.0), k); }
vec3 darker(vec3 c, float k) { return c * (1.0 - k); }

// 1 where x > edge, antialiased over a pixel.
float over(float x, float edge) {
	float fw = max(fwidth(x), 1e-4);
	return smoothstep(edge - fw * 0.75, edge + fw * 0.75, x);
}

// Alternating bands of period 2*len along x, 0..1, fading to 0.5 when too fine.
float bands(float x, float len) {
	float t = x / len;
	float tri = abs(fract(t * 0.5) * 2.0 - 1.0);
	float fw = max(fwidth(t), 1e-4);
	float b = smoothstep(0.5 - fw, 0.5 + fw, tri);
	return mix(b, 0.5, clamp(fw * 2.0 - 0.5, 0.0, 1.0));
}

// How strongly a detail of this world size shows here (fades as pixels grow).
float detail(float size) {
	float px = length(fwidth(world_xz));
	return 1.0 - smoothstep(size * 0.25, size * 0.6, px);
}

void fragment() {
	float s = UV.x;
	float off = UV.y;
	float edge = UV2.x;  // m inside the fairway's edge
	float slope = UV2.y;

	// The mown pattern.
	float m;
	if (pattern == 1) {
		float a = bands(s, band);
		float b = bands(off + 50.0, band);
		m = a * b + (1.0 - a) * (1.0 - b);
	} else if (pattern == 2) {
		m = bands(s + sin(off * 0.7) * 0.6, band);
	} else if (pattern == 3) {
		m = bands(s + off * 0.8, band);
	} else {
		m = bands(s, band);
	}
	vec3 mown = mix(darker(mown_colour, contrast * 1.4), lighter(mown_colour, contrast), m);
	vec3 c = mown;
	// The rough along the rails.
	float mottle = value_noise(world_xz * 0.9) - 0.5;
	vec3 rough = lighter(rough_colour, 0.08 * mottle);
	float in_rough = 1.0 - over(edge, 0.8);
	c = mix(c, rough, in_rough);
	// The tee.
	float tee = (1.0 - over(abs(s - tee_s), 1.4)) * (1.0 - in_rough);
	c = mix(c, lighter(mown_colour, 0.1), tee);
	// The green: collar, felt, two rings.
	float d = distance(world_xz, cup);
	c = mix(c, darker(mown_colour, 0.04), 1.0 - over(d, green_radius + 0.45));
	c = mix(c, lighter(mown_colour, 0.16), 1.0 - over(d, green_radius));
	float ring = (1.0 - over(abs(d - 1.3), 0.12)) + (1.0 - over(abs(d - 2.3), 0.12));
	c = mix(c, lighter(mown_colour, 0.24), clamp(ring, 0.0, 1.0) * (1.0 - over(d, green_radius)));
	// Bunkers: a darker lip, raked sand.
	float sand_d = fields.x;
	c = mix(c, darker(sand_colour, 0.3), over(sand_d, -0.15));
	float rake = bands(s, 0.5);
	c = mix(c, darker(sand_colour, 0.08 * rake), over(sand_d, 0.0));
	// Lost-ball water.
	float lost_d = fields.y;
	for (int i = 0; i < lost_count; i++) {
		lost_d = max(lost_d, lost_circles[i].z - distance(world_xz, lost_circles[i].xy));
	}
	vec3 water = lighter(water_colour, 0.1 * sin(world_xz.x * 2.1 + world_xz.y * 1.3));
	c = mix(c, water, over(lost_d, 0.0));
	// Fine grain and specks (petals, frost, ash), faded before they could shimmer.
	float fine = (value_noise(world_xz * 5.0) - 0.5) * detail(0.25);
	c *= 1.0 + grain * 2.0 * fine + grain * mottle;
	if (specks > 0.0) {
		vec2 cell = floor(world_xz * 3.0);
		float h = hash(cell);
		vec2 centre = cell + 0.25 + 0.5 * vec2(hash(cell + 7.1), hash(cell + 3.3));
		float dot_d = length(world_xz * 3.0 - centre);
		float speck = (1.0 - over(dot_d, 0.12)) * step(1.0 - specks, h) * detail(0.12);
		c = mix(c, speck_colour, speck * 0.7 * (1.0 - over(lost_d, 0.0)));
	}
	// A faint contour every half metre of height, only where the ground slopes.
	float y = world_y / 0.5;
	float cy = abs(fract(y + 0.5) - 0.5);
	float contour = (1.0 - over(cy, 0.035)) * smoothstep(0.01, 0.03, slope) * detail(0.3);
	c = lighter(c, 0.12 * contour);
	// The white line along a railed edge.
	float railed = off < 0.0 ? fields.z : fields.w;
	c = mix(c, line_colour, (1.0 - over(edge, 0.12)) * step(0.5, railed));
	ALBEDO = c;
	ROUGHNESS = 0.75;
	RIM = 0.35;
	RIM_TINT = 0.6;
}
