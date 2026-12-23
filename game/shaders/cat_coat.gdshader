shader_type canvas_item;

// 100% Original OysterCat Sleek Volumetric Coat Shader (.ocskin v1.0)
// v0.8.0: Soft 3D dome shading, bodyShade contour depth, clean dark-coat preservation,
// crisp organic markings & subtle top specular sheen inspired by modern illustrated desktop cats.

uniform vec4 base_color : source_color = vec4(0.96, 0.62, 0.26, 1.0);
uniform vec4 shade_color : source_color = vec4(0.82, 0.48, 0.18, 1.0);
uniform vec4 belly_color : source_color = vec4(1.0, 0.96, 0.92, 1.0);
uniform vec4 pattern_primary : source_color = vec4(0.76, 0.36, 0.08, 1.0);
uniform vec4 pattern_secondary : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform int pattern_type = 0; // 0:solid 1:tabby 2:calico 3:tuxedo 4:siamese 5:spotted 6:starlight
uniform float pattern_scale = 1.0;
uniform float pattern_seed = 1.0;
uniform int part_kind = 0; // 0:torso 1:head 2:tail 3:ear 4:paw
uniform int pose_kind = 0; // 0:horizontal side-profile 1:upright sit/typing 2:supine belly_up
uniform float yaw_scroll = 0.0; // Module 1: 2.5D cylindrical yaw UV roll during 5-viewpoint turnaround!

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21) + pattern_seed * 0.137);
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 uv) {
	vec2 i = floor(uv);
	vec2 f = fract(uv);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 uv) {
	return value_noise(uv) * 0.65 + value_noise(uv * 2.1 + vec2(3.1, 1.7)) * 0.35;
}

void fragment() {
	vec2 uv = UV;
	if (part_kind == 0 && abs(yaw_scroll) > 0.001) {
		float cyl_curve = 1.0 - abs(uv.y - 0.5) * 0.65;
		uv.x = clamp(uv.x + yaw_scroll * cyl_curve, 0.0, 1.0);
	}
	vec3 col = base_color.rgb;

	// Pose-aware sculpted belly/chest tonal blend on torso (horizontal vs upright chest bib vs supine belly-up!)
	if (part_kind == 0) {
		float belly_mask = 0.0;
		if (pose_kind == 1) {
			// Upright sit: soft creamy chest bib flowing smoothly from neck down center torso
			belly_mask = (1.0 - smoothstep(0.14, 0.42, abs(uv.x - 0.50))) * smoothstep(0.04, 0.24, uv.y) * (1.0 - smoothstep(0.82, 0.98, uv.y));
		} else if (pose_kind == 2) {
			// Supine belly_up: plush belly faces UPWARD toward the sky!
			belly_mask = (1.0 - smoothstep(0.32, 0.78, uv.y)) * (1.0 - smoothstep(0.16, 0.50, abs(uv.x - 0.50)));
		} else {
			// Horizontal side profile: soft underside & front chest ruff
			belly_mask = smoothstep(0.46, 0.88, uv.y) * (1.0 - smoothstep(0.14, 0.54, abs(uv.x - 0.54)));
		}
		col = mix(col, belly_color.rgb, belly_mask * 0.78);
	}

	// Lower cheek/muzzle glow for non-solid patterned breeds
	if (part_kind == 1 && pattern_type != 4 && pattern_type != 0) {
		float muzzle = (1.0 - smoothstep(0.08, 0.34, length((uv - vec2(0.5, 0.72)) * vec2(1.1, 1.5))));
		col = mix(col, belly_color.rgb, muzzle * 0.42);
	}

	if (pattern_type == 1) {
		// Tabby curved mackerel stripes aligned organically to torso posture!
		if (part_kind == 0) {
			if (pose_kind == 1) {
				// Upright sitting tabby: wrap mackerel stripes around left & right flanks framing the soft chest bib
				float flank = smoothstep(0.16, 0.36, abs(uv.x - 0.50));
				float wave = sin((uv.y * 11.0 * pattern_scale) + abs(uv.x - 0.50) * 5.0 + pattern_seed);
				float stripe = smoothstep(0.38, 0.76, wave) * flank;
				col = mix(col, pattern_primary.rgb, stripe * 0.68);
			} else if (pose_kind == 2) {
				// Supine belly_up: tabby stripes visible along lower back/flanks below soft upturned belly
				float back_m = smoothstep(0.46, 0.84, uv.y);
				float wave = sin((uv.x * 10.0 * pattern_scale) + sin(uv.y * 4.0) * 0.6 + pattern_seed);
				col = mix(col, pattern_primary.rgb, smoothstep(0.42, 0.78, wave) * back_m * 0.65);
			} else {
				float curve = sin(uv.y * 4.2) * 0.7;
				float wave = sin((uv.x * 10.5 * pattern_scale) + curve + pattern_seed);
				float top_mask = 1.0 - smoothstep(0.32, 0.70, uv.y);
				float stripe = smoothstep(0.42, 0.78, wave) * top_mask;
				col = mix(col, pattern_primary.rgb, stripe * 0.72);
			}
		} else if (part_kind == 1) {
			float fh = (1.0 - smoothstep(0.24, 0.48, uv.y)) * smoothstep(0.12, 0.25, uv.y) * (1.0 - smoothstep(0.10, 0.28, abs(uv.x - 0.5)));
			float m_wave = smoothstep(0.32, 0.72, cos((uv.x - 0.5) * 38.0 * pattern_scale));
			col = mix(col, pattern_primary.rgb, fh * m_wave * 0.78);
			float cheek = smoothstep(0.22, 0.42, abs(uv.x - 0.5)) * (1.0 - smoothstep(0.10, 0.22, abs(uv.y - 0.64)));
			float c_stripe = smoothstep(0.45, 0.78, sin(uv.y * 46.0));
			col = mix(col, pattern_primary.rgb, cheek * c_stripe * 0.45);
		}
	} else if (pattern_type == 2) {
		// Organic painterly calico patches via FBM
		float n1 = fbm(uv * 2.8 * pattern_scale + vec2(1.4, 2.3));
		float n2 = fbm(uv * 3.1 * pattern_scale + vec2(6.7, 3.9));
		float m1 = smoothstep(0.55, 0.61, n1);
		float m2 = smoothstep(0.57, 0.63, n2) * (1.0 - m1);
		col = mix(col, pattern_primary.rgb, m1 * 0.94);
		col = mix(col, pattern_secondary.rgb, m2 * 0.94);
	} else if (pattern_type == 3) {
		// Tuxedo coat & crisp V-bib / dorsal cape aligned to posture!
		if (part_kind == 0) {
			float cape = 0.0;
			if (pose_kind == 1) {
				// Upright sit: tailored dark jacket on shoulders & flanks with crisp white V-chest bib!
				float v_bib = 1.0 - smoothstep(0.14, 0.28, abs(uv.x - 0.50) + uv.y * 0.14);
				cape = 1.0 - v_bib;
			} else if (pose_kind == 2) {
				// Supine: dark back on bottom, snowy white belly facing up!
				cape = smoothstep(0.42, 0.62, uv.y);
			} else {
				cape = 1.0 - smoothstep(0.44, 0.60, uv.y);
			}
			col = mix(col, pattern_primary.rgb, cape * 0.96);
		} else if (part_kind == 1) {
			float mask = 1.0 - smoothstep(0.48, 0.59, uv.y - abs(uv.x - 0.5) * 0.52);
			col = mix(col, pattern_primary.rgb, mask * 0.96);
		}
	} else if (pattern_type == 4) {
		// Siamese plush toasted-point gradient
		if (part_kind == 1) {
			float snout_d = length((uv - vec2(0.5, 0.66)) * vec2(1.3, 1.5));
			float point_m = 1.0 - smoothstep(0.18, 0.52, snout_d);
			float ear_top = 1.0 - smoothstep(0.05, 0.34, uv.y);
			col = mix(col, pattern_primary.rgb, max(point_m * 0.88, ear_top * 0.75));
		} else if (part_kind == 0) {
			float back_shade = (pose_kind == 2) ? smoothstep(0.48, 0.95, uv.y) : (1.0 - smoothstep(0.05, 0.52, uv.y));
			col = mix(col, pattern_secondary.rgb, back_shade * 0.28);
		}
	} else if (pattern_type == 5) {
		// Bengal rosettes
		vec2 grid = uv * 5.2 * pattern_scale;
		vec2 cell = floor(grid);
		vec2 local = fract(grid) - 0.5;
		float jx = (hash21(cell) - 0.5) * 0.30;
		float jy = (hash21(cell + 19.1) - 0.5) * 0.30;
		float dist = length(local - vec2(jx, jy));
		float ring = (1.0 - smoothstep(0.17, 0.25, dist));
		float core = (1.0 - smoothstep(0.08, 0.14, dist));
		float show = step(0.42, hash21(cell + 7.7));
		col = mix(col, pattern_primary.rgb, ring * show * 0.82);
		col = mix(col, pattern_secondary.rgb, core * show * 0.55);
	} else if (pattern_type == 6) {
		// Starlight nebula gradient + twinkling stars
		float grad = smoothstep(0.1, 0.92, uv.y);
		col = mix(base_color.rgb, pattern_primary.rgb, grad * 0.55);
		vec2 sgrid = floor(uv * 15.0);
		float sr = hash21(sgrid);
		if (sr > 0.90) {
			vec2 sf = fract(uv * 15.0) - 0.5;
			float tw = 0.55 + 0.45 * sin(TIME * 3.2 + sr * 40.0);
			float star = (1.0 - smoothstep(0.07, 0.22, length(sf))) * tw;
			col = mix(col, pattern_secondary.rgb, star);
		}
	}
	// Soft 3D Dome Volumetric Shading with seamless head-to-neck & shoulder-to-neck falloff (eliminates cutout seam!)
	float radial_d = length((uv - vec2(0.46, 0.34)) * vec2(1.15, 1.05));
	float dome_rim = smoothstep(0.40, 0.94, radial_d);
	float bot_shade = smoothstep(0.64, 1.0, uv.y);
	float seam_soften = 0.0;
	if (part_kind == 1) {
		// Soften lower chin/throat rim so head fuses organically into neck bridge instead of floating like a cutout disc
		seam_soften = (1.0 - smoothstep(0.16, 0.44, abs(uv.x - 0.50))) * smoothstep(0.56, 0.96, uv.y);
	} else if (part_kind == 0) {
		if (pose_kind == 1) {
			seam_soften = (1.0 - smoothstep(0.16, 0.38, abs(uv.x - 0.50))) * (1.0 - smoothstep(0.04, 0.24, uv.y));
		} else if (pose_kind == 0) {
			seam_soften = smoothstep(0.70, 0.96, uv.x) * (1.0 - smoothstep(0.18, 0.62, uv.y));
		}
	}
	float shade_amt = clamp((dome_rim * 0.44 + bot_shade * 0.42) * (1.0 - seam_soften * 0.82), 0.0, 0.68);
	col = mix(col, shade_color.rgb, shade_amt);

	// Crisp subtle dome top specular sheen + soft studio rim light (faded at neck join for unified body volume)
	float lum = dot(base_color.rgb, vec3(0.299, 0.587, 0.114));
	float spec = (1.0 - smoothstep(0.04, 0.36, length((uv - vec2(0.44, 0.26)) * vec2(1.3, 1.8))));
	col += vec3(0.055, 0.065, 0.075) * spec * mix(0.55, 1.0, lum);
	float top_rim = smoothstep(0.20, 0.0, uv.y) * smoothstep(0.08, 0.45, uv.x) * (1.0 - smoothstep(0.68, 0.94, uv.x)) * (1.0 - seam_soften * 0.75);
	col += vec3(0.10, 0.12, 0.16) * top_rim * mix(0.45, 0.70, lum);


	COLOR = vec4(col, COLOR.a);
}
