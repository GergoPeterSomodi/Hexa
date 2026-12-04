// The blended ground of the close map (docs/design/map/map-blend-spec.md section 3), for Compatibility GLES 3.0.
// One quad over the map. Per pixel: the hexes near the (wobbled) point pull by distance, the covers' weights come out as
// GroundSplat.weights_at works them out, and the painted texture of each cover (one layer of a Texture2DArray, read at two
// sizes and mixed by slow noise, no visible tiling) is mixed by them. Each texture carries its grain in alpha: a cover's
// weight is scaled by 0.5 + grain and what is not within edge_soft of the strongest is dropped, so grass creeps between
// stones instead of fading like fog. The fog is masked in the bytes (cells: cover 253 sea, 254 unknown): an unknown or sea
// hex pulls nothing, and a pixel whose own hex is not known land is left clear.
shader_type canvas_item;

#include "res://shell/mapview/ground_noise.gdshaderinc"

// RG8, one texel a hex: R the cover (0 to 7, 253 sea, 254 unknown), G the height tone (GroundSplat.tone_bytes).
uniform sampler2D cells : filter_nearest, repeat_disable;
uniform sampler2DArray ground : source_color, filter_linear_mipmap, repeat_enable;
uniform ivec2 grid_size = ivec2(1, 1);
uniform float blend_px = 26.0;
uniform float warp_px = 14.0;
uniform float wave_px = 90.0;
uniform float edge_soft = 0.2;
// Map px one texture spans (1,024 texels over 512 px: two texels a px).
uniform float tex_px = 512.0;
// The season as a colour factor of each cover (summer: white).
uniform vec3 cover_mul[8];
// Today's height bands: green ground goes paler with height, open ground is half stone above 1,700 m.
uniform vec3 high_tint = vec3(0.745, 0.808, 0.502);
uniform vec3 alpine_tint = vec3(0.675, 0.627, 0.541);
// The picture test: the weights as colours (debug_colours mixed by the weights, before the grain step).
uniform bool debug_weights = false;
uniform vec3 debug_colours[8];

varying vec2 map_px;

void vertex() {
	map_px = VERTEX;
}

// The cover byte (-1: none) and the tone of a hex of the grid.
int cover_of(ivec2 h, out float tone) {
	tone = 0.0;
	if (h.x < 0 || h.y < 0 || h.x >= grid_size.x || h.y >= grid_size.y) {
		return -1;
	}
	vec4 t = texelFetch(cells, h, 0);
	int c = int(floor(t.r * 255.0 + 0.5));
	if (c >= 8) {
		return -1;
	}
	tone = t.g;
	return c;
}

void fragment() {
	vec2 p = map_px;
	float lod = max(0.0, log2(max(fwidth(p.x), 0.0001) * float(textureSize(ground, 0).x) / tex_px));
	float own_tone;
	if (cover_of(gb_hex_at(p), own_tone) < 0) {
		COLOR = vec4(0.0);
	} else {
		vec2 moved = p + gb_warp(p, warp_px, wave_px);
		ivec2 at = gb_hex_at(moved);
		float w[8];
		for (int k = 0; k < 8; k++) {
			w[k] = 0.0;
		}
		float tone_sum = 0.0;
		float total = 0.0;
		for (int k = 0; k < 7; k++) {
			ivec2 h = gb_near(at, k);
			float tone;
			int c = cover_of(h, tone);
			if (c >= 0) {
				float pull = gb_pull(moved, h, blend_px);
				w[c] += pull;
				tone_sum += pull * tone;
				total += pull;
			}
		}
		if (total <= 0.0) {
			w[cover_of(gb_hex_at(p), own_tone)] = 1.0;
			total = 1.0;
			tone_sum = own_tone;
		}
		for (int k = 0; k < 8; k++) {
			w[k] /= total;
		}
		float tone = tone_sum / total;
		if (debug_weights) {
			vec3 d = vec3(0.0);
			for (int k = 0; k < 8; k++) {
				d += w[k] * debug_colours[k];
			}
			COLOR = vec4(d, 1.0);
		} else {
			// Two reads of each cover that shows, at two sizes and an angle, mixed by slow noise (no visible tiling).
			vec2 uv1 = p / tex_px;
			vec2 uv2 = vec2(p.x * 0.8 - p.y * 0.6, p.x * 0.6 + p.y * 0.8) / (tex_px * 0.63) + vec2(0.37, 0.11);
			float mixer = smoothstep(0.2, 0.8, gb_noise(p, 17, 310.0));
			vec3 rgb[8];
			float scaled[8];
			float strongest = 0.0;
			for (int k = 0; k < 8; k++) {
				rgb[k] = vec3(0.0);
				scaled[k] = 0.0;
				if (w[k] > 0.003) {
					vec4 a = textureLod(ground, vec3(uv1, float(k)), lod);
					vec4 b = textureLod(ground, vec3(uv2, float(k)), lod);
					vec4 s = mix(a, b, mixer);
					rgb[k] = s.rgb * cover_mul[k];
					scaled[k] = w[k] * (0.5 + s.a);
					strongest = max(strongest, scaled[k]);
				}
			}
			vec3 col = vec3(0.0);
			float kept = 0.0;
			float green = 0.0;
			float woods = 0.0;
			for (int k = 0; k < 8; k++) {
				if (scaled[k] > 0.0) {
					float a = clamp(1.0 - (strongest - scaled[k]) / edge_soft, 0.0, 1.0);
					col += a * rgb[k];
					kept += a;
					green += (k < 4) ? a : 0.0;
					woods += (k == 2) ? a : 0.0;
				}
			}
			col /= max(kept, 0.0001);
			green /= max(kept, 0.0001);
			woods /= max(kept, 0.0001);
			// The height bands: paler with height up to tone 191/255, stone above (not on woods).
			float pale = min(tone / 0.749, 1.0);
			col = mix(col, high_tint, 0.3 * pale * green);
			col = mix(col, alpine_tint, 0.55 * smoothstep(0.75, 1.0, tone) * (green - woods));
			COLOR = vec4(col, 1.0);
		}
	}
}
