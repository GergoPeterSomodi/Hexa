// What the ground blend and the soft veil share (docs/design/map/map-blend-spec.md 3.3): the whole-number hash of
// ParchmentShape (the same 32-bit sums, so core and shader agree), the value noise that moves a point, the hex under a point
// (MapModes.hex_at_px) with its neighbours (GroundSplat.neighbour) and the pull of a hex (GroundSplat.pull). The numbers
// (blend, warp, wavelength) are uniforms of the including shader, set from GroundSplat's constants, never typed twice.

uint gb_hash32(int x, int y) {
	uint h = uint(x) * 0x27D4EB2Du + uint(y) * 0x165667B1u + 0x61C88647u;
	h = (h ^ (h >> 15u)) * 0x2C1B3C6Du;
	h = (h ^ (h >> 12u)) * 0x297A2D39u;
	return h ^ (h >> 15u);
}

float gb_hash01(int x, int y) {
	return float(gb_hash32(x, y)) / 4294967296.0;
}

// GroundSplat.noise: value noise of wavelength `wave` (map px), smooth between whole-number lattice points.
float gb_noise(vec2 px, int salt, float wave) {
	vec2 g = px / wave;
	vec2 i = floor(g);
	vec2 f = g - i;
	vec2 s = f * f * (3.0 - 2.0 * f);
	int ix = int(i.x) + salt;
	int iy = int(i.y);
	float v00 = gb_hash01(ix, iy);
	float v10 = gb_hash01(ix + 1, iy);
	float v01 = gb_hash01(ix, iy + 1);
	float v11 = gb_hash01(ix + 1, iy + 1);
	return mix(mix(v00, v10, s.x), mix(v01, v11, s.x), s.y);
}

// GroundSplat.warp: the point moved by up to `amount` map px along each axis.
vec2 gb_warp(vec2 px, float amount, float wave) {
	return vec2(gb_noise(px, 0, wave) * 2.0 - 1.0, gb_noise(px, 4099, wave) * 2.0 - 1.0) * amount;
}

// MapModes.hex_at_px: (column, row) of the cell under a map pixel.
ivec2 gb_hex_at(vec2 px) {
	vec2 u = px - vec2(52.0, 51.0);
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
	return ivec2(col, row);
}

// MapTiles.cell_centre
vec2 gb_centre(ivec2 h) {
	return vec2(104.0 * (float(h.x) + 0.5 + 0.5 * float(h.y & 1)), 51.0 + 76.5 * float(h.y));
}

// GroundSplat.neighbour: direction d (0 E, 1 NE, 2 NW, 3 W, 4 SW, 5 SE), odd rows shifted right.
ivec2 gb_neighbour(ivec2 h, int d) {
	bool odd = (h.y & 1) == 1;
	if (d == 0) { return h + ivec2(1, 0); }
	if (d == 1) { return h + (odd ? ivec2(1, -1) : ivec2(0, -1)); }
	if (d == 2) { return h + (odd ? ivec2(0, -1) : ivec2(-1, -1)); }
	if (d == 3) { return h + ivec2(-1, 0); }
	if (d == 4) { return h + (odd ? ivec2(0, 1) : ivec2(-1, 1)); }
	return h + (odd ? ivec2(1, 1) : ivec2(0, 1));
}

// The hex k of the seven near a point: 0 the hex itself, 1 to 6 its neighbours in direction k - 1.
ivec2 gb_near(ivec2 h, int k) {
	return k == 0 ? h : gb_neighbour(h, k - 1);
}

// GroundSplat.pull: `moved` is the warped point; the squash of the cell is taken out of the distance in y.
float gb_pull(vec2 moved, ivec2 h, float blend_px) {
	vec2 d = moved - gb_centre(h);
	float dist = length(vec2(d.x, d.y * 1.1773));
	float r = 52.0 + blend_px;
	if (dist >= r) { return 0.0; }
	float t = 1.0 - (dist / r) * (dist / r);
	return t * t;
}
