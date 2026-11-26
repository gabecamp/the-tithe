shader_type canvas_item;

// Caustics for the sea. Two Voronoi webs slide past each other; light is a * b, so it shows only where
// the webs cross (the reel "Simple water light effect for games"). Adds a little wobble, glints, and foam
// in a band round the lighthouse shore. Paints the sea base colour under everything.

uniform sampler2D web_a : repeat_enable, filter_nearest;
uniform sampler2D web_b : repeat_enable, filter_nearest;
uniform vec2 off_a = vec2(0.0);
uniform vec2 off_b = vec2(0.0);
uniform float t = 0.0;
uniform vec2 shore = vec2(0.0);
uniform float shore_on = 0.0;
uniform vec3 water : source_color = vec3(0.051, 0.169, 0.2);
uniform vec3 glow : source_color = vec3(0.66, 0.94, 0.91);

varying vec2 wp;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	wp = VERTEX;
}

void fragment() {
	vec2 wob = vec2(sin(wp.y * 0.05 + t * 1.3), cos(wp.x * 0.04 - t * 1.1)) * 1.5;
	float a = texture(web_a, (wp + wob + off_a) / 128.0).a;
	float b = texture(web_b, (wp - wob + off_b) / 128.0).a;
	float light = a * b;
	float glint = step(0.997, hash(floor(wp / 3.0) + floor(t * 2.0)));
	float foam = 0.0;
	if (shore_on > 0.5) {
		float band = 1.0 - smoothstep(0.0, 3.0, abs(distance(wp, shore) - 48.0));
		foam = band * step(0.45, hash(floor(wp / 2.0) + floor(t * 3.0)));
	}
	float lv = step(0.2, light) * 0.55 + step(0.55, light) * 0.45;   // two brightness levels keep it pixel art
	float k = clamp(lv + glint * 0.7 + foam * 0.9, 0.0, 1.0);
	COLOR = vec4(water + glow * k * 0.55, 1.0);
}
