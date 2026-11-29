// 武器スキン用シェーダー：もようをプログラムで描く（画像なし・動くもようもある）
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// 0=無地 1=ネオンパルス 2=ドラゴン 3=氷 4=デジタル迷彩 5=カーボン 6=ギャラクシー 7=マグマ 8=プリズム 9=森の迷彩
uniform int pattern = 0;
uniform vec4 color_a : source_color = vec4(0.05, 0.05, 0.06, 1.0);
uniform vec4 color_b : source_color = vec4(0.2, 0.2, 0.2, 1.0);
uniform vec4 color_c : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform vec4 color_d : source_color = vec4(0.1, 0.1, 0.1, 1.0);
uniform vec4 glow_color : source_color = vec4(0.0, 0.85, 1.0, 1.0);
uniform vec4 glow_color2 : source_color = vec4(1.0, 0.1, 0.7, 1.0);
uniform float glow_energy = 0.0;
uniform float metal = 0.5;
uniform float rough = 0.4;
uniform float scale = 20.0;
uniform float anim_speed = 1.0;

varying vec3 opos;
varying vec3 onrm;

void vertex() {
	opos = VERTEX;
	onrm = NORMAL;
}

float hash31(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash31(i), hash31(i + vec3(1, 0, 0)), f.x),
				   mix(hash31(i + vec3(0, 1, 0)), hash31(i + vec3(1, 1, 0)), f.x), f.y),
			   mix(mix(hash31(i + vec3(0, 0, 1)), hash31(i + vec3(1, 0, 1)), f.x),
				   mix(hash31(i + vec3(0, 1, 1)), hash31(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise3(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return v;
}

// x=いちばん近い点までの距離, y=さかい目までの距離, z=セルの番号
vec3 voronoi(vec3 p) {
	vec3 b = floor(p);
	vec3 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	float id = 0.0;
	for (int k = -1; k <= 1; k++) {
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec3 g = vec3(float(i), float(j), float(k));
				vec3 o = vec3(hash31(b + g), hash31(b + g + 17.1), hash31(b + g + 31.7));
				vec3 r = g + o - f;
				float d = dot(r, r);
				if (d < d1) {
					d2 = d1;
					d1 = d;
					id = hash31(b + g + 5.3);
				} else if (d < d2) {
					d2 = d;
				}
			}
		}
	}
	return vec3(sqrt(d1), sqrt(d2) - sqrt(d1), id);
}

vec2 plane_uv(vec3 p, vec3 n) {
	vec3 a = abs(n);
	if (a.x > a.y && a.x > a.z) return p.zy;
	if (a.y > a.z) return p.xz;
	return p.xy;
}

vec3 hsv2rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

void fragment() {
	vec3 p = opos * scale;
	vec3 alb = color_a.rgb;
	float m = metal;
	float r = rough;
	vec3 emi = vec3(0.0);
	float t = TIME * anim_speed;

	if (pattern == 1) {
		// ネオンパルス：回路みたいな線に光が流れる
		vec2 uv = plane_uv(p, onrm);
		vec2 cell = floor(uv);
		vec2 fc = fract(uv);
		float h = hash31(vec3(cell, 3.0));
		float line = h > 0.5 ? smoothstep(0.08, 0.0, abs(fc.y - 0.5)) : smoothstep(0.08, 0.0, abs(fc.x - 0.5));
		line *= step(0.35, hash31(vec3(cell, 9.0)));
		float node = smoothstep(0.16, 0.1, length(fc - 0.5)) * step(0.8, hash31(vec3(cell, 5.0)));
		float wave = pow(0.5 + 0.5 * sin(opos.x * 9.0 - t * 4.0), 6.0);
		vec3 gc = mix(glow_color.rgb, glow_color2.rgb, 0.5 + 0.5 * sin(opos.x * 4.0 + t));
		alb = mix(color_a.rgb, color_b.rgb, fbm(p * 0.3) * 0.6);
		emi = gc * (line + node) * (0.35 + 2.5 * wave) * glow_energy;
		alb = mix(alb, gc * 0.3, (line + node) * 0.5);
	} else if (pattern == 2) {
		// ドラゴンのうろこ＋赤い宝石
		vec3 v = voronoi(p);
		float edge = smoothstep(0.0, 0.12, v.y);
		float shade = 1.0 - v.x * 0.5;
		alb = mix(color_b.rgb, color_a.rgb * shade, edge);
		r = mix(0.55, rough, edge);
		float gem = step(0.94, v.z) * smoothstep(0.35, 0.15, v.x);
		alb = mix(alb, glow_color.rgb * 0.4, gem);
		emi = glow_color.rgb * gem * glow_energy * (0.7 + 0.3 * sin(t * 2.0 + v.z * 20.0));
		m = mix(metal, 0.2, gem);
	} else if (pattern == 3) {
		// 氷：くもり＋結晶のすじ＋キラキラ
		vec3 v = voronoi(p * 0.6);
		float cloud = fbm(p * 0.4);
		alb = mix(color_a.rgb, color_b.rgb, cloud);
		float crack = smoothstep(0.05, 0.0, v.y);
		alb = mix(alb, color_c.rgb, crack * 0.8);
		r = mix(rough, 0.05, crack);
		float sp = step(0.996, hash31(floor(opos * 220.0)));
		float tw = 0.5 + 0.5 * sin(t * 6.0 + hash31(floor(opos * 220.0) + 2.0) * 40.0);
		emi = glow_color.rgb * (sp * tw * 4.0 + crack * 0.25) * glow_energy;
	} else if (pattern == 4) {
		// デジタル迷彩（ピクセル）
		vec3 q = floor(p) / scale;
		float n = fbm(q * 9.0) + 0.15 * hash31(floor(p));
		alb = n < 0.42 ? color_a.rgb : (n < 0.55 ? color_b.rgb : (n < 0.66 ? color_c.rgb : color_d.rgb));
	} else if (pattern == 5) {
		// カーボン（あみ目）
		vec2 uv = plane_uv(p, onrm) * 2.0;
		vec2 fc = fract(uv);
		float ck = mod(floor(uv.x) + floor(uv.y), 2.0);
		float s = ck > 0.5 ? sin(fc.x * PI) : sin(fc.y * PI);
		alb = mix(color_a.rgb, color_b.rgb, s * 0.85);
		r = rough + (1.0 - s) * 0.15;
	} else if (pattern == 6) {
		// ギャラクシー：星雲＋またたく星
		float n1 = fbm(p * 0.25 + vec3(0.0, t * 0.05, 0.0));
		float n2 = fbm(p * 0.5 + 7.0);
		alb = mix(color_a.rgb, color_b.rgb, smoothstep(0.35, 0.75, n1));
		alb = mix(alb, color_c.rgb, smoothstep(0.55, 0.85, n2) * 0.7);
		vec3 cellp = floor(opos * 160.0);
		float star = step(0.985, hash31(cellp));
		float tw = 0.4 + 0.6 * sin(t * 3.0 + hash31(cellp + 4.0) * 50.0);
		emi = (vec3(1.0) * star * tw * 3.0 + alb * 0.25) * glow_energy;
	} else if (pattern == 7) {
		// マグマ：黒い岩の割れ目が光る
		vec3 v = voronoi(p * 0.7);
		float rock = fbm(p * 0.8);
		alb = mix(color_a.rgb, color_b.rgb, rock);
		float crack = smoothstep(0.06, 0.0, v.y);
		float pulse = 0.6 + 0.4 * sin(t * 2.0 + fbm(p * 0.3) * 8.0);
		vec3 hot = mix(glow_color.rgb, glow_color2.rgb, crack);
		emi = hot * crack * glow_energy * pulse;
		alb = mix(alb, hot * 0.5, crack);
		r = mix(rough, 0.3, crack);
	} else if (pattern == 8) {
		// プリズム：見る角度で虹色にかわる
		float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float hue = fract(fres * 1.2 + opos.x * 1.5 + opos.y * 2.0 + t * 0.08);
		alb = hsv2rgb(vec3(hue, 0.55, 0.95));
		emi = hsv2rgb(vec3(hue, 0.8, 1.0)) * pow(fres, 3.0) * glow_energy;
	} else if (pattern == 9) {
		// 森の迷彩
		float n = fbm(p * 0.35);
		float n2 = fbm(p * 0.35 + 11.0);
		alb = mix(color_a.rgb, color_b.rgb, smoothstep(0.45, 0.5, n));
		alb = mix(alb, color_c.rgb, smoothstep(0.55, 0.6, n2));
		alb = mix(alb, color_d.rgb, smoothstep(0.62, 0.66, n));
	} else {
		// 無地：ほんの少しムラ
		alb = color_a.rgb * (0.9 + 0.2 * fbm(p * 0.5));
	}
	ALBEDO = alb;
	METALLIC = m;
	ROUGHNESS = r;
	EMISSION = emi;
}
