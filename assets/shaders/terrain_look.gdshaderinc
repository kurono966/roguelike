// The ground under the map's glyphs. The tiles stay the one-glyph-per-cell
// pictures they are; wherever a tile is dark (its backing), this paints the
// stuff the place is made of: flagstones, soil, basalt, water, the body of a
// wall. Everything is stepped on the glyphs' own 4 px cells, so it reads as
// the same drawing. TerrainLook fills in the uniforms.

const float TILE = 32.0;

const int NONE = 0;
const int WALL = 1;
const int FLOOR = 2;
const int STAIRS = 3;
const int WATER = 4;
const int GRASS = 5;
const int DOOR_SHUT = 6;
const int DOOR_OPEN = 7;
const int ICE = 8;
const int LAVA = 9;
const int ROAD = 10;
const int ASH = 11;
const int CRYSTAL = 12;
const int PIT = 13;
const int PLANK = 14;
const int TREE = 15;
const int ROCK = 16;
const int WOOD_WALL = 17;
const int SHALLOW = 18;
const int LAND = 24; // the world map's lands follow, SEA first
const int SEA = 24;

const int SLABS = 0;
const int DAMP = 1;
const int EARTH = 2;
const int ROOTS = 3;
const int BASALT = 4;
const int FACETS = 5;
const int IRON = 6;
const int MIRROR = 7;

uniform sampler2D cells : filter_nearest, repeat_disable; // r: what lies there, g: heat
uniform vec2 cells_from = vec2(0.0); // the tile of the first texel
uniform vec2 cells_size = vec2(50.0);
uniform float atlas_tiles = 156.0;
uniform vec3 ground[48];
uniform int floor_kind = 0;
uniform float remembered = 0.0;
uniform float climate_step = 0.0; // tiles from one texel of the climate to the next, 0: none
uniform sampler2D climate : filter_linear, repeat_disable; // out on the surface: the colour of the soil
uniform vec2 climate_from = vec2(0.0); // the tile of its first texel

varying vec2 world;
varying vec4 tint;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Shards: x = how far inside its shard a point lies, y = the shard's own number.
vec2 shards(vec2 p) {
	vec2 i = floor(p);
	float near = 9.0;
	float next = 9.0;
	float id = 0.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			vec2 c = i + vec2(float(x), float(y));
			float h = hash(c);
			float d = distance(p, c + 0.15 + 0.7 * vec2(h, hash(c + 19.7)));
			if (d < near) { next = near; near = d; id = h; }
			else if (d < next) { next = d; }
		}
	}
	return vec2(next - near, id);
}

vec4 cell_at(vec2 c) {
	vec2 t = c - cells_from;
	if (t.x < 0.0 || t.y < 0.0 || t.x >= cells_size.x || t.y >= cells_size.y) return vec4(0.0);
	return texelFetch(cells, ivec2(t), 0);
}

int kind_of(vec4 c) { return int(c.r * 255.0 + 0.5); }

bool is_solid(int k) { return k == WALL || k == WOOD_WALL || k == DOOR_SHUT; }

bool is_wet(int k) { return k == WATER || k == SEA; }

// Grounds that wear into one another instead of ending on a tile's edge.
bool is_loose(int k) {
	return k == FLOOR || k == STAIRS || k == GRASS || k == ROAD || k == ASH || k == SHALLOW || k == TREE || k == ROCK || k > SEA;
}

// How bright each 4 px cell of a ground is, 1 being its plain colour.
float grain_of(int kind, vec2 dot4, vec2 cell) {
	vec2 at = mod(dot4, 8.0); // 0 lies on the seam between tiles
	float speck = hash(dot4);
	float patch_ = noise(dot4 / 11.0);
	if (kind == SLABS || kind == DAMP || kind == IRON) {
		float id = hash(cell + 7.0);
		bool seam = at.x < 0.5 || at.y < 0.5;
		if (kind != IRON) {
			if (id < 0.2 && at.x > 3.5 && at.x < 4.5) seam = true;
			if (id > 0.82 && at.y > 3.5 && at.y < 4.5) seam = true;
		}
		float tone = 0.80 + 0.26 * fract(id * 7.3) + 0.34 * (patch_ - 0.5) + 0.16 * (speck - 0.5);
		if (seam) return tone * (0.52 + 0.2 * speck);
		if (at.y < 1.5) tone *= 1.16;
		else if (at.y > 6.5) tone *= 0.88;
		if (kind == IRON && (at.x < 1.5 || at.x > 6.5) && (at.y < 1.5 || at.y > 6.5)) tone *= 1.5;
		if (kind == DAMP) tone *= 0.72 + 0.5 * smoothstep(0.3, 0.6, noise(dot4 / 6.0 + 40.0));
		return tone;
	}
	if (kind == MIRROR) return 0.80 + 0.22 * patch_ + 0.16 * noise(dot4 / 26.0 + 12.0);
	if (kind == BASALT) {
		vec2 s = shards(dot4 / 5.5);
		float tone = 0.74 + 0.42 * s.y + 0.18 * (speck - 0.5);
		return s.x < 0.14 ? tone * 0.42 : tone;
	}
	if (kind == FACETS) {
		vec2 s = shards(dot4 / 6.0);
		float tone = 0.70 + 0.50 * s.y + 0.10 * (speck - 0.5);
		return s.x < 0.12 ? tone * 1.38 : tone;
	}
	// Soil: soft mottling, a few pebbles that catch the light.
	float tone = 0.66 + 0.40 * patch_ + 0.26 * noise(dot4 / 3.2 + 9.0) + 0.14 * (speck - 0.5);
	if (hash(dot4 + 31.0) > 0.978) tone *= 1.55;
	else if (hash(dot4 + vec2(31.0, 30.0)) > 0.978) tone *= 0.62;
	if (kind == ROOTS) {
		float vein = abs(noise(dot4 / 7.0 + 70.0) - 0.5);
		if (vein < 0.035) tone *= 1.42;
		else if (vein < 0.075) tone *= 0.76;
	}
	return tone;
}

// Still water with the night sky in it: no seams, hardly a swell, and here and
// there a small star that stays where it is.
vec3 mirror(vec2 dot4, float seconds) {
	float swell = noise(dot4 / vec2(13.0, 3.5) + vec2(seconds * 0.03, seconds * 0.012));
	vec3 water = ground[FLOOR] * (0.74 + 0.24 * swell + 0.24 * noise(dot4 / 26.0 + 12.0));
	float star = hash(dot4 + 113.0);
	return star > 0.9945 ? water + vec3(0.36, 0.42, 0.50) * (0.35 + 0.65 * fract(star * 977.0)) : water;
}

// Setts of a paved road: three by three cells and a joint, in running bond.
float setts(vec2 dot4) {
	float row = floor(dot4.y / 4.0);
	vec2 at = vec2(mod(dot4.x + 2.0 * mod(row, 2.0), 4.0), mod(dot4.y, 4.0));
	float id = hash(vec2(floor((dot4.x + 2.0 * mod(row, 2.0)) / 4.0), row) + 3.0);
	float tone = 0.78 + 0.40 * id + 0.12 * (hash(dot4) - 0.5) + 0.24 * (noise(dot4 / 14.0) - 0.5);
	if (at.x < 0.5 || at.y < 0.5) return tone * 0.58;
	return at.y < 1.5 ? tone * 1.12 : tone;
}

// Sand, snow and peat turn into one another over many tiles.
vec3 soil(vec2 dot4) {
	if (climate_step <= 0.0) return vec3(1.0);
	vec2 at = (dot4 * 4.0 / TILE - climate_from) / climate_step + 0.5;
	return textureLod(climate, at / vec2(textureSize(climate, 0)), 0.0).rgb;
}

vec3 loose_ground(int kind, vec2 dot4, vec2 cell, float seconds) {
	if (floor_kind == MIRROR && (kind == FLOOR || kind == STAIRS)) return mirror(dot4, seconds);
	vec3 base = ground[kind];
	if (kind == FLOOR) base *= soil(dot4);
	else if (kind == GRASS || kind == TREE || kind == ROCK) base *= mix(vec3(1.0), soil(dot4), 0.45);
	if (kind == FLOOR || kind == STAIRS) return base * grain_of(floor_kind, dot4, cell);
	if (kind == ROAD) return base * setts(dot4);
	if (kind == SHALLOW) return mix(ground[SHALLOW], ground[FLOOR] * soil(dot4) * grain_of(floor_kind, dot4, cell), 0.35);
	return base * grain_of(EARTH, dot4, cell);
}

vec4 terrain(sampler2D tiles, vec2 uv, float seconds, float coarse) {
	vec2 cell = floor(world / TILE);
	vec2 local = world - cell * TILE;
	vec2 dot4 = floor((world + 2.0) / 4.0); // the glyphs' cells start 2 px into a tile
	vec2 mid = clamp(dot4 * 4.0 - cell * TILE, vec2(0.0), vec2(TILE)); // middle of that cell, in the tile
	vec4 here = cell_at(cell);
	int kind = kind_of(here);
	float index = floor(uv.x * atlas_tiles);
	if (kind == NONE) return textureLod(tiles, uv, 0.0);

	// What stands around: walls throw a shadow, water a wet edge, fire a glow,
	// and the unknown closes in as darkness.
	float shade = 0.0;
	float unseen = 0.0;
	float warmth = here.g;
	float gleam = kind == CRYSTAL ? 1.0 : 0.0;
	float bank = 99.0; // distance to the other side of a water's edge
	float brink = 99.0; // distance to firm ground, for pits and molten rock
	float image = 0.0; // of the stone that stands over still water
	bool open_n = false; bool open_s = false; bool open_w = false; bool open_e = false;
	bool exposed = false;
	bool wet = is_wet(kind) || kind == SHALLOW;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			if (x == 0 && y == 0) continue;
			vec2 off = vec2(float(x), float(y));
			vec4 other = cell_at(cell + off);
			int k = kind_of(other);
			vec2 gap = max(max(off * TILE - mid, mid - off * TILE - TILE), vec2(0.0));
			float d = length(gap);
			if (k == NONE) { unseen = max(unseen, 1.0 - d / 24.0); continue; }
			bool solid = is_solid(k);
			if (solid) {
				float reach = y < 0 ? 15.0 : 9.0; // light falls from the top of the picture
				shade = max(shade, (1.0 - d / reach) * (y < 0 ? 0.62 : 0.42));
				if (y < 0 && x == 0) image = max(image, 1.0 - d / 20.0);
			} else {
				exposed = true;
				if (x == 0) { if (y < 0) open_n = true; else open_s = true; }
				if (y == 0) { if (x < 0) open_w = true; else open_e = true; }
			}
			warmth = max(warmth, other.g * (1.0 - d / 34.0));
			if (k == CRYSTAL) gleam = max(gleam, 0.8 * (1.0 - d / 26.0));
			if ((is_wet(k) || k == SHALLOW) != wet) bank = min(bank, d);
			if (k != kind && !(kind == PIT && k == PIT)) brink = min(brink, d);
		}
	}

	// The tile's own picture: grass is turned and shifted so a meadow is not one
	// stamp, water and molten rock creep along, one cell at a time.
	vec2 pick = local;
	if (kind == GRASS) {
		if (hash(cell + 3.0) > 0.5) pick.x = TILE - pick.x;
		pick -= vec2(floor(hash(cell + 11.0) * 3.0) - 1.0, floor(hash(cell + 17.0) * 3.0) - 1.0) * 4.0;
	} else if (is_wet(kind)) {
		pick.x = mod(pick.x - 4.0 * floor(seconds * 0.8), TILE);
	} else if (kind == LAVA) {
		pick.x = mod(pick.x - 4.0 * floor(seconds * 0.35), TILE);
	}
	vec3 tile = vec3(0.0);
	float ink = 0.0;
	if (pick.x >= 0.0 && pick.y >= 0.0 && pick.x < TILE && pick.y < TILE) {
		tile = textureLod(tiles, vec2((index + clamp(pick.x, 0.5, 31.5) / TILE) / atlas_tiles, pick.y / TILE), 0.0).rgb;
		ink = smoothstep(0.13, 0.30, max(tile.r, max(tile.g, tile.b)));
	}
	vec2 behind = pick - 3.0;
	float cast = 0.0;
	if (behind.x >= 0.0 && behind.y >= 0.0 && behind.x < TILE && behind.y < TILE) {
		vec3 t = textureLod(tiles, vec2((index + clamp(behind.x, 0.5, 31.5) / TILE) / atlas_tiles, behind.y / TILE), 0.0).rgb;
		cast = smoothstep(0.13, 0.30, max(t.r, max(t.g, t.b)));
	}

	vec3 under;
	float speck = hash(dot4);
	if (kind == WALL || kind == WOOD_WALL) {
		float tone;
		vec2 at = mod(dot4, 8.0);
		if (kind == WOOD_WALL) {
			tone = 0.82 + 0.3 * hash(vec2(floor(dot4.x / 2.0), cell.y)) + 0.16 * (speck - 0.5);
			if (mod(dot4.x, 2.0) < 0.5) tone *= 0.72;
		} else if (floor_kind == SLABS || floor_kind == DAMP || floor_kind == IRON || floor_kind == MIRROR) {
			// Courses of cut stone, running on from wall to wall.
			float course = floor(dot4.y / 4.0);
			float along = dot4.x + 4.0 * mod(course, 2.0);
			tone = 0.84 + 0.30 * hash(vec2(floor(along / 8.0), course)) + 0.16 * (speck - 0.5);
			if (mod(dot4.y, 4.0) < 0.5 || mod(along, 8.0) < 0.5) tone *= 0.62;
		} else {
			tone = 0.70 + 0.44 * noise(dot4 / 5.0) + 0.24 * noise(dot4 / 2.3 + 5.0) + 0.14 * (speck - 0.5);
		}
		// A block with height: lit along the top edge, dark down its near side.
		if (open_n && mid.y < 2.0) tone *= 1.7;
		else if (open_s && mid.y > 26.0) tone *= 0.55;
		if (open_w && mid.x < 2.0) tone *= 1.35;
		if (open_e && mid.x > 30.0) tone *= 0.7;
		under = ground[kind] * tone;
		if (!exposed) { ink *= 0.55; under *= 0.7; }
		shade = 0.0;
	} else if (is_wet(kind)) {
		float deep = smoothstep(0.0, 30.0, min(bank, 30.0));
		float swell = noise(dot4 / vec2(9.0, 5.0) + vec2(seconds * 0.10, seconds * 0.04));
		under = mix(ground[kind] * 1.9 + vec3(0.0, 0.02, 0.01), ground[kind], deep) * (0.78 + 0.44 * swell);
		if (bank < 3.0 && speck > 0.35) under *= 1.7;
		ink *= mix(0.42, 1.0, smoothstep(0.30, 0.68, swell)) * mix(0.7, 1.0, deep);
	} else if (kind == LAVA) {
		vec2 s = shards(dot4 / 6.0 + vec2(seconds * 0.02, 0.0));
		float crust = smoothstep(0.05, 0.42, s.x);
		under = mix(vec3(1.05, 0.34, 0.05), ground[LAVA] * (0.8 + 0.9 * s.y), crust);
		if (brink < 3.0) under *= 0.55;
		tile = vec3(1.35, 0.78, 0.24); // it gives its own light, so the dark must not swallow it
	} else if (kind == PIT) {
		float deep = smoothstep(0.0, 20.0, min(brink, 20.0));
		under = mix(ground[PIT] * (0.85 + 0.3 * speck), ground[PIT] * 0.10, deep);
		if (open_n && brink > 0.0) {
			// The far side of the hole, stone going down into the dark.
			vec4 above = cell_at(cell + vec2(0.0, -1.0));
			float down = mid.y / 18.0;
			if (kind_of(above) != PIT && down < 1.0) under = mix(ground[FLOOR] * (mod(dot4.y, 2.0) < 0.5 ? 0.55 : 0.95) * (0.9 + 0.3 * speck), under, down);
		}
		ink = 0.0;
		cast = 0.0;
	} else if (kind == CRYSTAL) {
		vec2 s = shards(dot4 / 5.0);
		float sweep = noise(dot4 / 12.0 + vec2(seconds * 0.07, -seconds * 0.05));
		under = ground[CRYSTAL] * (0.62 + 0.55 * s.y + (s.x < 0.12 ? 0.55 : 0.0) + 0.5 * (sweep - 0.5));
		ink *= 0.62 + 0.5 * sweep;
	} else if (kind == ICE || kind == PLANK) {
		under = tile * (kind == ICE ? 1.3 : 2.2) * (0.86 + 0.28 * noise(dot4 / 7.0));
		ink = kind == PLANK ? ink : 0.0;
		cast = 0.0;
	} else if (kind == DOOR_SHUT || kind == DOOR_OPEN) {
		under = ground[FLOOR] * grain_of(floor_kind, dot4, cell) * (kind == DOOR_SHUT ? 0.62 : 0.9);
	} else {
		// Loose ground: near a border each cell may already belong to the next one.
		int stuff = kind;
		vec2 from = cell;
		vec2 stray = (vec2(speck, hash(dot4 + 57.0)) - 0.5) * 14.0;
		vec2 next = floor((dot4 * 4.0 + 0.01 + stray) / TILE);
		if (next != cell) {
			int k = kind_of(cell_at(next));
			if (is_loose(k)) { stuff = k; from = next; }
		}
		under = loose_ground(stuff, dot4, from, seconds);
		if (!wet && bank < 6.0) under *= 0.68; // damp by the water
		if (kind == SHALLOW) {
			float swell = noise(dot4 / vec2(8.0, 4.0) + vec2(seconds * 0.09, 0.0));
			under *= 0.82 + 0.36 * swell;
		}
		if (kind == TREE || kind == ROCK) {
			vec2 heart = kind == TREE ? vec2(16.0, 14.0) : vec2(16.0, 18.0);
			float r = length((mid - heart) * (kind == TREE ? vec2(1.0) : vec2(0.95, 1.15))) + (speck - 0.5) * 3.5;
			float size = kind == TREE ? 14.5 : 12.0;
			if (r < size) {
				float lit = clamp(0.5 - (mid.x - heart.x + 1.4 * (mid.y - heart.y)) / 44.0, 0.0, 1.0);
				under = ground[kind] * (0.55 + 0.9 * lit + 0.2 * (speck - 0.5));
			} else if (length(mid - heart - vec2(3.0, 5.0)) < size) shade = max(shade, 0.5);
		}
		if (floor_kind == MIRROR && (kind == FLOOR || kind == STAIRS)) {
			float along = dot4.x + 4.0 * mod(floor(dot4.y / 4.0), 2.0);
			float course = mod(dot4.y, 4.0) < 0.5 || mod(along, 8.0) < 0.5 ? 0.7 : 1.0;
			under = mix(under, ground[WALL] * 1.3 * course, 0.6 * image);
			shade *= 0.6;
		}
		if (kind == STAIRS) under += (floor_kind == MIRROR ? vec3(0.10, 0.14, 0.20) : vec3(0.20, 0.15, 0.06)) * max(0.0, 1.0 - length(mid - 16.0) / 18.0);
	}
	if (coarse < 1.0) under = mix(ground[kind] * 0.9, under, coarse); // too far out to show single cells

	under *= 1.0 - clamp(shade, 0.0, 1.0);
	under *= 1.0 - (is_solid(kind) ? 0.32 : 0.5) * cast * (1.0 - ink);
	under += vec3(0.46, 0.165, 0.04) * warmth * warmth * (kind == LAVA ? 0.4 : 1.0);
	if (kind != CRYSTAL) under += vec3(0.05, 0.11, 0.19) * gleam * gleam;

	// The unknown closes in softly; a wall keeps its body, it is the last thing seen.
	float fade = clamp(unseen, 0.0, 1.0);
	fade *= fade * (is_solid(kind) ? 0.55 : 0.85);
	under *= 1.0 - fade;
	ink *= 1.0 - 0.4 * fade;
	under *= mix(1.0, 0.62, remembered);
	vec3 seen = mix(under, tile, ink);
	return vec4(seen, 1.0);
}

float cell_sharpness(vec2 step_) { return clamp((4.2 - step_.x) / 1.8, 0.0, 1.0); }
