// Per-hex map mode overlay shader (Terrain tint, Owner, Relief, Yields, Food, Supply) and the sight veil, for Compatibility
// GLES 3.0. Mirrors MapModes.hex_at_px, MapModes.colour_of and MapModes.colour_at without any screen texture read.
shader_type canvas_item;

#include "res://shell/mapview/ground_noise.gdshaderinc"

uniform sampler2D owner_ids : filter_nearest, repeat_disable;
uniform sampler2D heights : filter_nearest, repeat_disable;
uniform sampler2D palette : filter_nearest, repeat_disable;
uniform sampler2D ramp : filter_nearest, repeat_disable;
uniform sampler2D yields : filter_nearest, repeat_disable;
uniform sampler2D yield_ramp : filter_nearest, repeat_disable;
uniform sampler2D food : filter_nearest, repeat_disable;
uniform sampler2D food_ramp : filter_nearest, repeat_disable;
uniform sampler2D supply : filter_nearest, repeat_disable;
uniform sampler2D supply_ramp : filter_nearest, repeat_disable;
uniform sampler2D sight : filter_nearest, repeat_disable;
uniform sampler2D occupiers : filter_nearest, repeat_disable;
uniform sampler2D areas : filter_nearest, repeat_disable;
uniform sampler2D discovered : filter_nearest, repeat_disable;

uniform int mode = 0;
uniform bool tint_on = true;
uniform int hot_id = 0;
uniform bool from_uv = false;
uniform vec2 map_size = vec2(0.0, 0.0);
uniform ivec2 grid_size = ivec2(0, 0);
uniform bool sight_veil_on = false;

uniform float tint_alpha = 0.14;
uniform float owner_alpha = 0.55;
uniform float relief_alpha = 0.65;
uniform float hot_alpha = 0.20;
uniform float hot_lighten = 0.15;
uniform float yield_alpha = 0.70;
uniform float food_alpha = 0.70;
uniform float supply_alpha = 0.70;
uniform float veil_alpha = 0.45;
uniform float sight_alpha = 0.25;
uniform float stripe_px = 6.0;
uniform float occupied_px = 8.0;
uniform float area_alpha = 0.12;
uniform bool area_on = false;
// The soft tint and veil of the blended ground (MapSceneLook sets them with the ground blend; the minimap keeps hex edges).
uniform bool soft_on = false;
uniform float soft_blend_px = 26.0;
uniform float soft_warp_px = 14.0;
uniform float soft_wave_px = 90.0;
uniform vec4 veil_colour = vec4(0.109804, 0.078431, 0.050980, 1.0);
uniform vec4 deep_fog_colour = vec4(0.239216, 0.211765, 0.176471, 1.0);

varying vec2 map_px;

// The sight veil laid over c by source-over (MapModes._veiled): a = av + am (1 - av), rgb = (VEIL av + c am (1 - av)) / a.
vec4 veiled(vec4 c) {
	float am = c.a;
	float a = sight_alpha + am * (1.0 - sight_alpha);
	vec3 rgb = (veil_colour.rgb * sight_alpha + c.rgb * am * (1.0 - sight_alpha)) / a;
	return vec4(rgb, a);
}

void vertex() {
	map_px = from_uv ? (UV * map_size) : VERTEX;
}

// The colour of one hex's ground for the mode at the pixel `px` (a map pixel; the stripes run with it): everything but the deep
// fog. Alpha 0 for the sea. The soft path below averages it over the hexes near a pixel.
vec4 cell_colour(ivec2 cell, vec2 px) {
	int height_byte = clamp(int(floor(texelFetch(heights, cell, 0).r * 255.0 + 0.5)), 0, 255);
	if (height_byte == 0) {
		return vec4(0.0);
	}
	int owner_id = clamp(int(floor(texelFetch(owner_ids, cell, 0).r * 255.0 + 0.5)), 0, 255);
	// true where the mode draws the veil itself (its byte 0 or past its colours): the sight veil does not go over it again
	bool by_mode_veil = false;
	vec4 out_col = vec4(0.0);
	if (mode == 0) {
		if (tint_on && owner_id > 0) {
			out_col = texelFetch(palette, ivec2(owner_id, 0), 0);
			out_col.a = tint_alpha;
			if (hot_id > 0 && owner_id == hot_id) {
				out_col.rgb = mix(out_col.rgb, vec3(1.0), hot_lighten);
				out_col.a += hot_alpha;
			}
		}
	} else if (mode == 1) {
		out_col = texelFetch(palette, ivec2(owner_id, 0), 0);
		out_col.a = owner_alpha;
		if (hot_id > 0 && owner_id == hot_id) {
			out_col.rgb = mix(out_col.rgb, vec3(1.0), hot_lighten);
			out_col.a += hot_alpha;
		}
	} else if (mode == 2) {
		out_col = texelFetch(ramp, ivec2(height_byte, 0), 0);
		out_col.a = relief_alpha;
		if (hot_id > 0 && owner_id == hot_id) {
			out_col.rgb = mix(out_col.rgb, vec3(1.0), hot_lighten);
			out_col.a += hot_alpha;
		}
	} else if (mode == 3) {
		// Yields: your land by its band (1 a loss, 2 to 9), the veil on every other hex.
		int yield_byte = clamp(int(floor(texelFetch(yields, cell, 0).r * 255.0 + 0.5)), 0, 255);
		out_col = vec4(veil_colour.rgb, veil_alpha);
		by_mode_veil = true;
		if (yield_byte >= 1 && yield_byte <= 9) {
			by_mode_veil = false;
			out_col = texelFetch(yield_ramp, ivec2(yield_byte, 0), 0);
			out_col.a = yield_alpha;
			if (yield_byte == 1) {
				// Stripes of madder and veil, measured from the hex's middle.
				vec2 mid = vec2(104.0 * (float(cell.x) + 0.5 + 0.5 * float(cell.y & 1)), 51.0 + 76.5 * float(cell.y));
				vec2 d = px - mid;
				if (mod(floor((d.x + d.y + 3.0) / stripe_px), 2.0) > 0.5) {
					out_col = vec4(veil_colour.rgb, veil_alpha);
				}
			}
		}
	} else if (mode == 4) {
		// Food: your land by food made less eaten (bytes 1 and 2 a shortfall, striped), the veil on every other hex.
		int food_byte = clamp(int(floor(texelFetch(food, cell, 0).r * 255.0 + 0.5)), 0, 255);
		out_col = vec4(veil_colour.rgb, veil_alpha);
		by_mode_veil = true;
		if (food_byte >= 1 && food_byte <= 8) {
			by_mode_veil = false;
			out_col = texelFetch(food_ramp, ivec2(food_byte, 0), 0);
			out_col.a = food_alpha;
			if (food_byte <= 2) {
				vec2 mid = vec2(104.0 * (float(cell.x) + 0.5 + 0.5 * float(cell.y & 1)), 51.0 + 76.5 * float(cell.y));
				vec2 d = px - mid;
				if (mod(floor((d.x + d.y + 3.0) / stripe_px), 2.0) > 0.5) {
					out_col = vec4(veil_colour.rgb, veil_alpha);
				}
			}
		}
	} else if (mode == 5) {
		// Supply: your land by what feeds the army (bytes 1 to 6, 1 the starving stripes), the veil on every other hex.
		int supply_byte = clamp(int(floor(texelFetch(supply, cell, 0).r * 255.0 + 0.5)), 0, 255);
		out_col = vec4(veil_colour.rgb, veil_alpha);
		by_mode_veil = true;
		if (supply_byte >= 1 && supply_byte <= 6) {
			by_mode_veil = false;
			out_col = texelFetch(supply_ramp, ivec2(supply_byte, 0), 0);
			out_col.a = supply_alpha;
			if (supply_byte == 1) {
				// Stripes of madder and veil, measured from the hex's middle.
				vec2 mid = vec2(104.0 * (float(cell.x) + 0.5 + 0.5 * float(cell.y & 1)), 51.0 + 76.5 * float(cell.y));
				vec2 d = px - mid;
				if (mod(floor((d.x + d.y + 3.0) / stripe_px), 2.0) > 0.5) {
					out_col = vec4(veil_colour.rgb, veil_alpha);
				}
			}
		}
	}
	// The occupied land (M7, MapModes._occupied_colour): in Owner mode and the Terrain tint a held hex takes its
	// occupier's colour in the bands of the stripes (the band is x + y over occupied_px, as MapModes.stripe_is_occupier).
	int occupier_id = clamp(int(floor(texelFetch(occupiers, cell, 0).r * 255.0 + 0.5)), 0, 255);
	if (occupier_id > 0 && occupier_id != owner_id && (mode == 1 || (mode == 0 && tint_on))) {
		float band = floor((floor(px.x) + floor(px.y)) / occupied_px);
		if (mod(band, 2.0) < 0.5) {
			out_col.rgb = texelFetch(palette, ivec2(occupier_id, 0), 0).rgb;
		}
	}
	// The castle-area tint (M7, MapModes._area_tint): the owner's colour at area_alpha over the land modes; Yields,
	// Food and Supply keep their own colour.
	int area_byte = clamp(int(floor(texelFetch(areas, cell, 0).r * 255.0 + 0.5)), 0, 255);
	if (area_on && area_byte > 0 && owner_id > 0 && mode != 3 && mode != 4 && mode != 5) {
		vec3 owner_rgb = texelFetch(palette, ivec2(owner_id, 0), 0).rgb;
		float a = area_alpha + out_col.a * (1.0 - area_alpha);
		if (a > 0.0) {
			out_col = vec4((owner_rgb * area_alpha + out_col.rgb * out_col.a * (1.0 - area_alpha)) / a, a);
		}
	}
	// The sight veil (A13): over every land hex the viewer does not see, in every mode, unless the mode drew its veil.
	if (sight_veil_on && !by_mode_veil && int(floor(texelFetch(sight, cell, 0).r * 255.0 + 0.5)) == 0) {
		out_col = veiled(out_col);
	}
	return out_col;
}

// The soft tint and veil (Terrain, while the ground is blended): the colours of the hexes near the wobbled pixel averaged by
// their pull (GroundSplat's rule, ground_noise.gdshaderinc), so the owner tint and the veil fade into each other over an
// uneven band instead of ending on a hex edge. A hex that is not discovered, or is sea, pulls nothing: no tint or veil of an
// undiscovered hex shows on known land.
vec4 soft_colour(vec2 px, ivec2 own) {
	vec2 moved = px + gb_warp(px, soft_warp_px, soft_wave_px);
	ivec2 at = gb_hex_at(moved);
	vec4 sum = vec4(0.0);
	float total = 0.0;
	for (int k = 0; k < 7; k++) {
		ivec2 h = gb_near(at, k);
		if (h.x < 0 || h.y < 0 || h.x >= grid_size.x || h.y >= grid_size.y) {
			continue;
		}
		if (int(floor(texelFetch(discovered, h, 0).r * 255.0 + 0.5)) == 0 || int(floor(texelFetch(heights, h, 0).r * 255.0 + 0.5)) == 0) {
			continue;
		}
		float pull = gb_pull(moved, h, soft_blend_px);
		if (pull > 0.0) {
			vec4 c = cell_colour(h, px);
			sum += pull * vec4(c.rgb * c.a, c.a);
			total += pull;
		}
	}
	if (total <= 0.0) {
		return cell_colour(own, px);
	}
	sum /= total;
	return sum.a > 0.0 ? vec4(sum.rgb / sum.a, sum.a) : vec4(0.0);
}

void fragment() {
	vec2 u = map_px - vec2(52.0, 51.0);
	float r = u.y / 76.5;
	float q = u.x / 104.0 - 0.5 * r;
	float s = -q - r;
	float rq = floor(q + 0.5);
	float rr = floor(r + 0.5);
	float rs = floor(s + 0.5);
	float dq = abs(rq - q);
	float dr = abs(rr - r);
	float ds = abs(rs - s);
	if (dq > dr && dq > ds) {
		rq = -rr - rs;
	} else if (dr > ds) {
		rr = -rq - rs;
	}
	int row = int(floor(rr + 0.5));
	int col = int(floor(rq + 0.5)) + int(floor(rr * 0.5));
	// Deep fog (R36): a hex the viewer has never discovered is one flat fill in every mode, sea included; nothing under it shows.
	// Past the grid (a row's end half hex, the rim) the hex of the grid beside the pixel decides (MapModes.fog_hex_at).
	ivec2 beside = clamp(ivec2(col, row), ivec2(0), max(grid_size - ivec2(1), ivec2(0)));
	bool fogged = int(floor(texelFetch(discovered, beside, 0).r * 255.0 + 0.5)) == 0;

	if (col < 0 || row < 0 || col >= grid_size.x || row >= grid_size.y) {
		COLOR = vec4(0.0);
	} else {
		ivec2 cell = ivec2(col, row);
		if (soft_on && !from_uv && mode == 0 && int(floor(texelFetch(heights, cell, 0).r * 255.0 + 0.5)) > 0) {
			COLOR = soft_colour(map_px, cell);
		} else {
			COLOR = cell_colour(cell, map_px);
		}
	}
	if (fogged) {
		COLOR = deep_fog_colour;
	}
}
