shader_type canvas_item;
// Forces the whole low-res frame onto the game's palette with ordered dither,
// and does the lighting the references share: shadows go indigo, never grey,
// and every surface takes the colour of the nearest light.
const int NPAL = 33;
uniform vec3 pal[33];
uniform vec2 res = vec2(640.0, 360.0);
uniform float night = 0.0;
uniform float madness = 0.0;
uniform vec3 lights[8];       // xy = low-res pixel, z = radius
uniform vec3 light_cols[8];
uniform int light_count = 0;

const float BAYER[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

void fragment() {
	vec2 px = floor(UV * res);
	vec3 col = texture(TEXTURE, (px + 0.5) / res).rgb;
	float lum = dot(col, vec3(0.3, 0.5, 0.2));
	vec3 glow = vec3(0.0);
	float lit = 0.0;
	for (int i = 0; i < light_count; i++) {
		vec2 d = px - lights[i].xy;
		d.y *= 1.6;   // lights pool wider than tall on the iso ground
		float f = clamp(1.0 - length(d) / lights[i].z, 0.0, 1.0);
		f *= f;
		glow += light_cols[i] * f;
		lit = max(lit, f);
	}
	// day: overcast and slightly green. night: indigo, deep.
	vec3 ambient = mix(vec3(0.92, 1.0, 0.94), vec3(0.50, 0.44, 0.82), night);
	float strength = mix(0.25, 1.0, night);
	vec3 shaded = col * ambient * mix(1.0, 0.85, night);
	vec3 lit_col = (lum * 1.5 + 0.16) * glow + col * 0.35;
	col = mix(shaded, max(shaded, lit_col), clamp(lit * 1.6, 0.0, 1.0) * strength);
	float v = smoothstep(0.35, 0.9, distance(UV, vec2(0.38, 0.46)));
	col *= 1.0 - v * mix(0.25, 0.6, night);
	col = mix(col, col.brg * vec3(1.1, 0.7, 1.2), madness * 0.6);
	col += (BAYER[int(mod(px.x, 4.0)) + int(mod(px.y, 4.0)) * 4] / 16.0 - 0.5) * 0.09;
	vec3 best = pal[0];
	float bd = 99.0;
	for (int i = 0; i < NPAL; i++) {
		vec3 e = col - pal[i];
		float dist = dot(e, e);
		if (dist < bd) { bd = dist; best = pal[i]; }
	}
	COLOR = vec4(best, 1.0);
}
