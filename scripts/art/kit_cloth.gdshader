shader_type spatial;
// The Quaternius outfits' painted textures, recoloured: each slot takes the pixels in a
// range of hue, saturation and brightness and paints them a new colour, keeping the
// texture's own light and shade (folds, stitching, wear). See KitFigure3D.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic;
uniform bool has_normal = false;
uniform bool has_orm = false;
uniform vec4 tint : source_color = vec4(1.0);
uniform float roughness_min = 0.55;
uniform float specular = 0.3;
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
// The figure's hit flash, and its fade (dithered out, so it needs no sorting)
uniform vec3 flash = vec3(0.0);
uniform float fade = 1.0;

// Slots: x = hue centre (0-1), y = hue half-width (over 0.5 takes any hue),
// z = saturation min, w = saturation max; range = value min, value max;
// to = the new colour, at the brightness `ref` (the texture's typical brightness there)
uniform int slots = 0;
uniform vec4 pick[4];
uniform vec2 range[4];
uniform vec4 to[4] : source_color;
uniform float ref[4];

vec3 hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1e-6)), d / (q.x + 1e-6), q.x);
}

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	// Picked by the colours as painted (sRGB), the way they look in the texture
	vec3 h = hsv(pow(c, vec3(1.0 / 2.2)));
	vec3 outc = c;
	for (int i = 0; i < slots; i++) {
		vec4 p = pick[i];
		float dh = abs(h.x - p.x);
		dh = min(dh, 1.0 - dh);
		float m = (p.y >= 0.5 ? 1.0 : 1.0 - smoothstep(p.y * 0.7, p.y, dh));
		m *= smoothstep(p.z - 0.05, p.z + 0.05, h.y) * (1.0 - smoothstep(p.w - 0.05, p.w + 0.05, h.y));
		m *= smoothstep(range[i].x - 0.04, range[i].x + 0.04, h.z) * (1.0 - smoothstep(range[i].y - 0.04, range[i].y + 0.04, h.z));
		vec3 painted = to[i].rgb * pow(clamp(h.z / max(ref[i], 0.02), 0.0, 1.8), 2.2);
		outc = mix(outc, painted, m);
	}
	ALBEDO = outc * tint.rgb;
	if (has_orm) {
		vec3 orm = texture(orm_tex, UV).rgb;
		AO = orm.r;
		ROUGHNESS = max(orm.g, roughness_min);
		METALLIC = orm.b * 0.7;
	} else {
		ROUGHNESS = max(0.8, roughness_min);
	}
	SPECULAR = specular;
	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = 0.7;
	}
	EMISSION = emission.rgb + flash;
	if (fade < 0.999 && fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) > fade) {
		discard;
	}
}
