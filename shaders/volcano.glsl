// Dioramarch, sixth scene: the life of a volcanic island, from a vent on the sea bed to
// a crater lake. One 4D signed distance field, f(x, y, z, t). Like the others it is a
// complete file: paste it into Shadertoy's Image tab.
//
// Here `age` counts chapters of the island's life, not years; the whole part picks the
// chapter. A quarter of the slab is cut away so that the inside of the volcano shows.

#define PI 3.14159265
#define TAU 6.2831853

// The host splits a frame into passes: 0 clock, 1 cone, 2 trace, 3 shade.
// Shadertoy does everything in one: 4.
#ifdef DIORAMARCH_HOST
  #define VIEW uView
#else
  #define PASS 4
  #define VIEW 0            // 0 beauty, 1 steps, 2 normals, 3 materials, 4 safety
  #define YEAR_SECONDS 90.0
  #define DAY_SECONDS  30.0
#endif

#define MAX_STEPS   140
#define SHADOW_STEPS 30
#define WATER_STEPS  48
#define STEP_SCALE  0.95

// ---- Material IDs ----------------------------------------------------------
#define M_LAND     1.
#define M_WATER    2.
#define M_TREE     3.
#define M_TRUNK    4.
#define M_TEMPLE   5.
#define M_HUT      6.
#define M_ROOF     7.
#define M_MOAI     8.
#define M_HULL     9.
#define M_SAIL     10.
#define M_SKIN     11.
#define M_GULL     12.
#define M_CLOUD    13.
#define M_PLINTH   14.
#define M_LAKE     15.
#define M_TENT     16.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_TREE       1.
#define O_TEMPLE     2.
#define O_HUT        3.
#define O_PERSON     4.
#define O_STONE_HEAD 5.
#define O_CANOE      6.
#define O_GULL       7.
#define O_CLOUD      8.
#define O_TENT       9.

// ---- Layout ----------------------------------------------------------------
// Local axes: x to the right, z towards the opening camera.
const vec2  D = vec2(.58104, .81388), R = vec2(.81388, -.58104);
vec3 loc(vec3 p){ return vec3(dot(p.xz, R), p.y, dot(p.xz, D)); }
vec3 wor(vec3 q){ vec2 w = q.x*R + q.z*D; return vec3(w.x, q.y, w.y); }
const float SEA_R   = 3.1;
const float TABLE_Y = -0.78;
const float BOUND_R = 3.35;
const float BOUND_Y = 3.10;
const float BED  = -.38;
const vec2  C    = vec2(0., -.30);               // axis of the volcano
const vec2  E1   = vec2(.9063, -.4226), E2 = vec2(.4226, .9063);     // the cut-away quarter lies between these
const vec2  SITE = vec2(-1.02, .36);             // shelf of the temple
const float SHELF = .20;
const float TREE_C = .17;

vec2  cutUV(vec2 q){ q -= C; return vec2(dot(q, E1), dot(q, E2)); }
float cutAway(vec2 q){ vec2 u = cutUV(q); return min(u.x, u.y); }      // positive in the missing quarter

// ---- Small tools -----------------------------------------------------------
float h11(float n){ n = fract(n*.1031); n *= n + 33.33; n *= n + n; return fract(n); }
float h21(vec2 p){ vec3 q = fract(vec3(p.xyx)*.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y)*q.z); }
vec2  h22(vec2 p){ vec3 q = fract(p.xyx*vec3(.1031,.1030,.0973)); q += dot(q, q.yzx + 33.33); return fract((q.xx + q.yz)*q.zy); }
vec3  h33(vec3 p){ p = fract(p*vec3(.1031,.1030,.0973)); p += dot(p, p.yxz + 33.33); return fract((p.xxy + p.yxx)*p.zyx); }
float noise(vec2 p){
  vec2 i = floor(p), f = fract(p); f = f*f*(3. - 2.*f);
  return mix(mix(h21(i), h21(i + vec2(1,0)), f.x), mix(h21(i + vec2(0,1)), h21(i + vec2(1,1)), f.x), f.y);
}
float smin(float a, float b, float k){ float h = clamp(.5 + .5*(b - a)/k, 0., 1.); return mix(b, a, h) - k*h*(1. - h); }

// A window on a circular clock: rises a..b, holds, falls c..d. Being periodic,
// it is continuous across New Year as long as d - a < 1.
float pulse(float s, float a, float b, float c, float d){
  float x = fract(s - a);
  return smoothstep(0., b - a, x)*(1. - smoothstep(c - a, d - a, x));
}

// ---- Primitives ------------------------------------------------------------
float sdBox(vec3 p, vec3 b){ vec3 q = abs(p) - b; return length(max(q, 0.)) + min(max(q.x, max(q.y, q.z)), 0.); }
float sdCyl(vec3 p, float r, float h, float e){ vec2 d = vec2(length(p.xz) - r + e, abs(p.y) - h + e); return min(max(d.x, d.y), 0.) + length(max(d, 0.)) - e; }
float sdCapsule(vec3 p, vec3 a, vec3 b, float ra, float rb){
  vec3 pa = p - a, ba = b - a;
  float h = clamp(dot(pa, ba)/dot(ba, ba), 0., 1.);
  return length(pa - ba*h) - mix(ra, rb, h);
}
// ---- Clock: everything below is a pure function of (t, age, day) -----------
float gT, gAge, gS, gHour;
float gNight, gRain, gTide;
vec3  gL, gLCol;
float gSea;                                     // 1: map() includes the water
float gH, gRim, gLava;                          // cone height above the bed, crater radius, floor of the crater
float gHeat, gPlume, gFlow, gReach, gDoom;      // activity, ash, glow and length of the flows, the one that takes the temple
float gMoss, gTree, gTemple, gRuin, gHuts, gFolk, gMoai, gLake, gCamp;
vec4  gBoat[3]; vec2 gBoatD[3];
vec3  gLook;

float span(float x, float a, float b, float c, float d){ return smoothstep(a, b, x)*(1. - smoothstep(c, d, x)); }
float flank(float r){ return gH*exp(-(sqrt(r*r + .09) - .3)/.85); }
float seaH(vec2 p){
  return gTide + .012*(.5*sin(3.1*p.x + 1.4*p.y - 1.3*gT) + .3*sin(4.9*p.y - 2.2*p.x - 1.9*gT + 1.) + .2*sin(8.7*p.x - 2.7*gT));
}
float ground(vec2 q){
  vec2 v = q - C; float r = length(v), a = atan(v.y, v.x), grown = min(gH, 1.);
  float env = grown*smoothstep(.20, .75, r)*smoothstep(2.2, 1.3, r);
  float h = BED + flank(r) + env*(.026*sin(7.*a + 1.3*sin(3.*a) + 2.*r) + .060*sin(3.*a + 1.));
  h = min(h, gLava + 1.5*max(r - gRim*.55, 0.));                                  // the crater
  float k = 1.3*max(length(q - SITE) - .47, 0.) + 3.*(1. - smoothstep(1.2, 1.55, gH + .3*gRuin));        // the shelf, cut and filled at a fixed slope
  h = clamp(h, SHELF - k, SHELF + k);
  return h + .008*sin(9.*q.x + 1.)*sin(8.*q.y);
}

void setClock(float t, float age, float day){
  gT = t; gAge = age; gS = fract(age); gHour = fract(day)*24.;
  float A = min(age, 7.999), h = gHour, a = (h - 6.)/12.*PI, up = sin(a), e = up;
  bool isDay = up > 0.;
  gNight = 1. - smoothstep(-.2, .22, e); up = abs(up); if (!isDay) a -= PI;
  gL = normalize(vec3(-cos(a), .12 + up*1.10, .62));
  gLCol = isDay ? mix(vec3(1., .40, .15), vec3(1., .92, .78), smoothstep(.05, .6, up))*1.85*smoothstep(0., .22, up)
                : vec3(.30, .42, .75)*.62*smoothstep(0., .25, up);
  gTide = .015*sin(2.*TAU*day);

  gH    = .03 + .30*smoothstep(.05, .95, A) + .62*smoothstep(1.08, 1.60, A) + .67*smoothstep(2.05, 2.80, A) - .34*smoothstep(6.42, 6.66, A);
  gRim  = .20 + .22*smoothstep(6.42, 6.66, A);
  gHeat = max(max(.55*span(A, .05, .3, .95, 1.1), span(A, 1.02, 1.15, 1.75, 2.)), max(.85*span(A, 2.02, 2.2, 2.75, 3.3), max(.30*span(A, 5.55, 5.95, 6.2, 6.35), span(A, 6.22, 6.36, 6.72, 6.95))));
  gPlume= max(max(span(A, 1.05, 1.2, 1.7, 1.95), .40*span(A, 2.05, 2.2, 2.7, 3.2)), max(.22*span(A, 5.6, 5.9, 6.2, 6.4), span(A, 6.24, 6.38, 6.70, 6.92)));
  gFlow = max(.9*span(A, 1.36, 1.46, 1.72, 1.92), max(span(A, 2.12, 2.24, 2.72, 2.98), span(A, 6.32, 6.40, 6.74, 6.98)));
  gReach= .2 + 1.75*(A < 2. ? smoothstep(1.36, 1.70, A)*.75 : A < 4. ? smoothstep(2.12, 2.50, A) : smoothstep(6.32, 6.56, A));
  gDoom = smoothstep(6.36, 6.60, A);
  gLava = BED + flank(gRim) - .20*smoothstep(.1, 1., gH) + .06*gHeat - .10*smoothstep(6.42, 6.66, A);
  gMoss = smoothstep(3.05, 3.85, A) - .92*smoothstep(6.44, 6.64, A) + .85*smoothstep(7.02, 7.55, A);
  gTree = smoothstep(3.55, 4.40, A) - smoothstep(6.42, 6.60, A) + .85*smoothstep(7.15, 7.80, A);
  gHuts = span(A, 4.60, 4.78, 6.38, 6.50);
  gFolk = span(A, 4.62, 4.72, 6.26, 6.34);
  gTemple = smoothstep(4.80, 5.35, A);
  gMoai = smoothstep(5.12, 5.45, A);
  gRuin = smoothstep(6.46, 6.62, A);
  gLake = smoothstep(6.96, 7.20, A);
  gCamp = smoothstep(7.42, 7.52, A);
  gRain = max(span(A, 3.40, 3.46, 3.56, 3.62), .8*span(A, 4.20, 4.25, 4.32, 4.37));
  gLCol *= 1. - .60*max(gRain, .75*gPlume);

  for (int i = 0; i < 3; i++){                   // canoes come with the people, and carry them away
    float f = float(i), off = max(1. - span(A, 4.46, 4.64, 6.28, 6.46), 0.);
    if (i == 0) off = min(off, 1. - smoothstep(7.30, 7.44, A));
    float w = 2.62 + .78*f + .26*sin(t*.10 + f*2.), r = 2.05 + .12*f + .75*off, v = .026*cos(t*.10 + f*2.);
    vec2 q = C*.4 + r*vec2(cos(w), sin(w));
    gBoat[i] = vec4(q.x, seaH(q), q.y, 1. - smoothstep(.55, 1., off));
    gBoatD[i] = normalize(vec2(-sin(w), cos(w))*(v < 0. ? -1. : 1.)*smoothstep(0., .008, abs(v)) + off*2.*vec2(cos(w), sin(w)) + vec2(.02, .03));
  }
  gLook = wor(mix(mix(vec3(0, .55, -.20), vec3(SITE.x + .25, .32, SITE.y), span(A, 4.5, 4.8, 6.10, 6.30)), vec3(0, .75, -.2), smoothstep(7., 7.3, A)));
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
// The host runs setClock in a vertex shader, captures these rows in a buffer, and
// every pass reads them back. Add a clock global here when you add one above.
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i == 0) return vec4(gBoat[0]);
  if (i == 1) return vec4(gBoat[1]);
  if (i == 2) return vec4(gBoat[2]);
  if (i == 3) return vec4(gL, gT);
  if (i == 4) return vec4(gLCol, gAge);
  if (i == 5) return vec4(gLook, gS);
  if (i == 6) return vec4(gBoatD[0], gBoatD[1]);
  if (i == 7) return vec4(gBoatD[2], gHour, gNight);
  if (i == 8) return vec4(gRain, gTide, gH, gRim);
  if (i == 9) return vec4(gLava, gHeat, gPlume, gFlow);
  if (i == 10) return vec4(gReach, gDoom, gMoss, gTree);
  if (i == 11) return vec4(gTemple, gRuin, gHuts, gFolk);
  if (i == 12) return vec4(gMoai, gLake, gCamp, 0.);
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gBoat[0] = uClockRow[0].xyzw;
  gBoat[1] = uClockRow[1].xyzw;
  gBoat[2] = uClockRow[2].xyzw;
  gL = uClockRow[3].xyz;
  gT = uClockRow[3].w;
  gLCol = uClockRow[4].xyz;
  gAge = uClockRow[4].w;
  gLook = uClockRow[5].xyz;
  gS = uClockRow[5].w;
  gBoatD[0] = uClockRow[6].xy;
  gBoatD[1] = uClockRow[6].zw;
  gBoatD[2] = uClockRow[7].xy;
  gHour = uClockRow[7].z;
  gNight = uClockRow[7].w;
  gRain = uClockRow[8].x;
  gTide = uClockRow[8].y;
  gH = uClockRow[8].z;
  gRim = uClockRow[8].w;
  gLava = uClockRow[9].x;
  gHeat = uClockRow[9].y;
  gPlume = uClockRow[9].z;
  gFlow = uClockRow[9].w;
  gReach = uClockRow[10].x;
  gDoom = uClockRow[10].y;
  gMoss = uClockRow[10].z;
  gTree = uClockRow[10].w;
  gTemple = uClockRow[11].x;
  gRuin = uClockRow[11].y;
  gHuts = uClockRow[11].z;
  gFolk = uClockRow[11].w;
  gMoai = uClockRow[12].x;
  gLake = uClockRow[12].y;
  gCamp = uClockRow[12].z;
}
#endif
#endif

// ---- The island ------------------------------------------------------------
// Lava streams: distance across the nearest one (x) and how much of it is there (y).
vec2 stream(vec2 q){
  vec2 v = q - C, best = vec2(1., 0.); float r = length(v), a = atan(v.y, v.x);
  if (r > 2.1) return best;
  for (int i = 0; i < 4; i++){
    float f = float(i), at = i == 0 ? 1.62 : i == 1 ? 3.62 : i == 2 ? -1.35 : 2.58, w = a - at;
    w -= TAU*floor(w/TAU + .5); w = (w + .09*sin(r*7. + f*2.) + .04*sin(r*16. + f))*r;
    float len = i == 3 ? .2 + .62*gDoom : gReach, m = smoothstep(.055 + .035*r, .020 + .015*r, abs(w))*smoothstep(len, len - .16, r)*smoothstep(gRim*.6, gRim*.9, r);
    if (m > best.y) best = vec2(w, m);
  }
  return best;
}

// One tree per cell. It stays .010 inside, so the wall plus that gap bounds all others.
void jungle(inout vec3 res, vec3 q){
  if (gTree < .01) return;
  float r = length(q.xz - C), b = max(max(r - 1.66, (q.y - (BED + flank(r) + .36))*.60), cutAway(q.xz) + .04);      // none in the cut
  b = max(b, 0.);
  if (b > min(.07, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  const mat2 W = mat2(.86, .51, -.51, .86)/.99985;                 // the rows run across the view
  vec2 g = W*q.xz, c = floor(g/TREE_C), r2 = h22(c + 19.), m = (c + .5 + (r2 - .5)*.06)*TREE_C, e = abs(g - (c + .5)*TREE_C); own(res, O_TREE, c.x + 257.*c.y); m = m*W;
  float wall = .5*TREE_C - max(e.x, e.y) + .008;
  if (wall < res.x) res = vec3(wall, 0., 0.);
  float k = h21(c + 5.), z = clamp(gTree*1.5 - .5*k, 0., 1.)*(.72 + .28*r2.x);
  if (z < .05 || cutAway(m) > -.12 || length(m - SITE) < .56 || length(m - C) < .42) return;
  float h = ground(m); if (h < .055 + .05*k || h > .74 + .10*k) return;
  vec2 s = stream(m); if (s.y > .02 && gFlow > .0) return;
  vec3 t = q - vec3(m.x, h - .01, m.y); float tall = z*(k > .72 ? .16 : .075);
  float d = sdCapsule(t, vec3(0), vec3(0, tall, 0), .010*z, .007*z);
  if (d < res.x) res = vec3(d, M_TRUNK, k);
  t.y -= tall; float w = .064*z;
  d = min(length(t*vec3(1., 1.35, 1.)) - w, length((t - z*vec3(.022, .032, -.012))*vec3(1., 1.3, 1.)) - .040*z);
  d = (d + .007*z*sin(70.*t.x)*sin(70.*t.y + k*9.)*sin(70.*t.z))/1.75;
  if (d < res.x) res = vec3(d, M_TREE, k);
}

void temple(inout vec3 res, vec3 q){
  own(res, O_TEMPLE, 0.);
  if (gTemple < .01 && gHuts < .01) return;
  vec3 l = q - vec3(SITE.x, SHELF, SITE.y); float b = length(max(vec2(length(l.xz) - .56, abs(l.y - .2) - .36), 0.));
  if (b > min(.10, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float d;
  if (gTemple > .01){
    vec3 t = vec3(.94*l.x + .34*l.z, l.y + .55*(1. - gTemple), .94*l.z - .34*l.x), v = vec3(abs(t.x), t.y, abs(t.z)); t.z -= .0;
    float wreck = gRuin*(.013*sin(31.*t.x + 2.)*sin(27.*t.y)*sin(29.*t.z + 1.) + .012*sin(13.*t.x)*sin(15.*t.z)); d = 1e3;
    for (int i = 0; i < 5; i++){ float f = float(i); d = min(d, sdBox(v - vec3(0, .028 + .056*f - .022*f*gRuin*step(2.5, f), 0), vec3(.225 - .036*f, .028, .225 - .036*f) - .003) - .003); }
    float ramp = max(max(v.x - .045, dot(vec2(t.y - .29, t.z - .075), vec2(.6139, .7894))), max(-t.y, .02 - t.z));                      // stairs
    d = min(d, ramp);
    if (gRuin < .99){
      vec3 u = v - vec3(0, .325 - .2*gRuin, 0);
      d = min(d, max(sdBox(u, vec3(.055, .045, .050)), -sdBox(vec3(u.x, u.y + .012, t.z - .05), vec3(.018, .033, .03))));
      d = min(d, sdBox(u - vec3(0, .053, 0), vec3(.068, .010, .062)));
    }
    d = (d + wreck)*mix(1., .62, step(.001, gRuin));
    if (d < res.x) res = vec3(d, M_TEMPLE, 0.);
  }
  if (gHuts > .01) for (int i = 0; i < 5; i++){ own(res, O_HUT, float(i));
    float a = 1.15 + .62*float(i), z = gHuts; vec3 u = l - vec3(.44*cos(a), 0, .44*sin(a)); float r = length(u.xz);
    if (i == 4) z *= .9;
    b = length(u - vec3(0, .05, 0)) - .12; if (b > min(.05, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    u /= z; r /= z;
    d = sdCyl(u - vec3(0, .025, 0), .045, .030, .004)*z; if (d < res.x) res = vec3(d, M_HUT, float(i));
    d = (max(dot(vec2(r, u.y - .125), vec2(.7071)), .045 - u.y) - .003)*z; if (d < res.x) res = vec3(d, M_ROOF, float(i));
  }
  if (gFolk > .01) for (int i = 0; i < 6; i++){ own(res, O_PERSON, float(i));                    // a feast in front of the stairs
    float f = float(i), a = gT*.25 + f*TAU/6.; vec3 u = l - vec3(.09 + .085*cos(a), .010*abs(sin(gT*3. + f)), .335 + .085*sin(a)); float z = gFolk;
    d = min(sdCapsule(u, vec3(0, .008, 0), vec3(0, .034, 0)*z, .0085*z, .007*z), length(u - vec3(0, .050, 0)*z) - .0085*z);
    if (d < res.x) res = vec3(d, M_SKIN, u.y > .038 ? 9. : f);
  }
}

// Stone heads on the shore. They outlive everybody.
vec2 headAt(int i){ float a = 1.92 + .27*float(i); return C + 1.44*vec2(cos(a), sin(a)); }
void moai(inout vec3 res, vec3 q){
  if (gMoai < .01) return;
  float b = max(abs(length(q.xz - C) - 1.44) - .10, q.y - .50); if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  for (int i = 0; i < 4; i++){ own(res, O_STONE_HEAD, float(i));
    vec2 m = headAt(i), n = normalize(m - C); vec3 l = q - vec3(m.x, ground(m) - .03 - .3*(1. - gMoai), m.y);
    b = length(l - vec3(0, .12, 0)) - .17; if (b > min(.05, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    l = vec3(dot(l.xz, vec2(n.y, -n.x)), l.y, dot(l.xz, n)); l.xy += (i == 2 ? .16*gRuin : 0.)*vec2(-l.y, l.x);
    vec3 v = vec3(abs(l.x), l.yz);
    float d = sdBox(l - vec3(0, .115, -.004), vec3(.024, .090, .018)) - .012;
    d = smin(d, sdBox(l - vec3(0, .172, .026), vec3(.030, .008, .010)) - .004, .012);                        // brow
    d = min(d, sdCapsule(l, vec3(0, .165, .030), vec3(0, .118, .042), .006, .010));                          // nose
    d = min(d, sdBox(l - vec3(0, .088, .030), vec3(.014, .004, .006)) - .003);
    d = min(d, sdBox(v - vec3(.038, .135, -.002), vec3(.003, .030, .006)) - .002)*.92;
    if (d < res.x) res = vec3(d, M_MOAI, float(i));
  }
}

void canoes(inout vec3 res, vec3 q){
  for (int i = 0; i < 3; i++){ own(res, O_CANOE, float(i));
    float z = gBoat[i].w; if (z < .02) continue;
    vec3 l = q - gBoat[i].xyz; float b = length(l - vec3(0, .12, 0)) - .27; if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    vec2 d2 = gBoatD[i]; l = vec3(dot(l.xz, vec2(d2.y, -d2.x)), l.y, dot(l.xz, d2))/z;
    float s = l.z/.17, d = length(vec2(l.x, l.y - .018 - .030*s*s)) - .026*(1. - .6*s*s);
    d = max(d, abs(l.z) - .17)*.72; d = max(d, l.y - .030 - .035*s*s);
    d = min(d, sdCapsule(l, vec3(.085, .008, -.09), vec3(.085, .008, .09), .008, .008));
    d = min(d, min(sdCapsule(l, vec3(0, .032, .05), vec3(.085, .012, .05), .004, .004), sdCapsule(l, vec3(0, .032, -.05), vec3(.085, .012, -.05), .004, .004)));
    d = min(d, sdCapsule(l, vec3(0, .02, .02), vec3(0, .25, -.01), .005, .003))*.95*z;
    if (d < res.x) res = vec3(d, M_HULL, float(i));
    d = max(dot(l.zy - vec2(.02, .05), vec2(.857, -.514)), max(dot(l.zy - vec2(.02, .05), vec2(-.832, -.555)), dot(l.zy - vec2(-.10, .23), vec2(.141, .990))));   // crab-claw sail
    d = max(d, abs(l.x - .012) - .0025)*.95*z;
    if (d < res.x) res = vec3(d, M_SAIL, float(i));
  }
}

void birds(inout vec3 res, vec3 q){
  float show = smoothstep(3.02, 3.15, gAge)*(1. - smoothstep(.10, .24, gPlume))*(1. - gNight); if (show < .02) return;
  for (int i = 0; i < 5; i++){ own(res, O_GULL, float(i));
    float f = float(i), a = gT*(.34 + .03*f) + f*1.3, rr = .75 + .13*f; vec3 c = vec3(C.x + rr*cos(a), 1.20 + .10*f + .05*sin(gT*.6 + f), C.y + rr*sin(a));
    float b = length(q - c) - .10; if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    vec3 l = (q - c)/show, s = vec3(cos(a), 0, sin(a)); l = vec3(abs(dot(l, s)), l.y, dot(l, vec3(-s.z, 0, s.x)));
    float fl = .026*sin(gT*7. + f*2.), d = min(sdCapsule(l, vec3(0, 0, -.022), vec3(0, 0, .022), .007, .009), min(sdCapsule(l, vec3(0), vec3(.038, .012 + fl*.5, .004), .006, .005), sdCapsule(l, vec3(.038, .012 + fl*.5, .004), vec3(.078, fl, -.012), .005, .003)))*show;
    if (d < res.x) res = vec3(d, M_GULL, f);
  }
}
void clouds(inout vec3 res, vec3 p){
  for (int i = 0; i < 2; i++){ own(res, O_CLOUD, float(i));
    float f = float(i), a = gT*.04 + f*2.7 + 1.9, z = .70 + .25*gRain - .12*f; vec3 q = p - vec3(2.0*cos(a), 1.72 + .22*f, 2.0*sin(a));
    float b = length(q) - .56; if (b > min(.12, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    q = vec3(q.x*cos(a) + q.z*sin(a), q.y, -q.x*sin(a) + q.z*cos(a))/z;
    float d = smin(length(q - vec3(0, .02, 0)) - .20, length(q - vec3(.02, -.03, .21)) - .145, .08);
    d = smin(smin(d, length(q - vec3(-.03, -.03, -.22)) - .155, .08), length(q - vec3(.13, -.05, -.06)) - .120, .08);
    d = (d + .018*sin(13.*q.x + gT*.3)*sin(13.*q.y)*sin(13.*q.z))/1.24*z;
    if (d < res.x) res = vec3(d, M_CLOUD, f);
  }
}
void camp(inout vec3 res, vec3 q){                          // somebody came back to look
  own(res, O_TENT, 0.);
  if (gCamp < .01) return;
  vec3 l = q - vec3(SITE.x + .30, SHELF, SITE.y + .26); float b = length(l) - .20; if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  l /= gCamp; float d = max(max(dot(vec2(abs(l.x), l.y - .075), vec2(.7682, .6402)), abs(l.z) - .06), -l.y)*gCamp; if (d < res.x) res = vec3(d, M_TENT, 0.);
  for (int i = 0; i < 2; i++){ own(res, O_PERSON, 10. + float(i)); vec3 u = l - vec3(.10 + .03*float(i), 0, .03 - .06*float(i)); d = min(sdCapsule(u, vec3(0, .008, 0), vec3(0, .034, 0), .0085, .007), length(u - vec3(0, .050, 0)) - .0085)*gCamp; if (d < res.x) res = vec3(d, M_SKIN, u.y > .038 ? 9. : 2.*float(i)); }
}

// ---- f(x, y, z, t) -> distance, material, instance -------------------------
vec3 seaMap(vec3 p, vec3 q){                     // all that a ray under water can meet
  vec3 res = vec3(sdCyl(p - vec3(0, -.64, 0), 3.28, .14, .035), M_PLINTH, 0.);
  // ground() is never steeper than 1.75, hence 1/sqrt(1 + 1.75^2).
  float d = max(sdCyl(p - vec3(0, ground(q.xz) - .90, 0), SEA_R, .90, .01)*.49, cutAway(q.xz));
  if (d < res.x) res = vec3(d, M_LAND, 0.);
  own(res, 0., 0.);
  canoes(res, q);
  own(res, 0., 0.);                             // the water comes next
  return res;
}
vec3 map(vec3 p){
  vec3 q = loc(p), res = seaMap(p, q);
  if (gSea > .5){
    float d = max(sdCyl(p - vec3(0, seaH(q.xz) - .30, 0), SEA_R - .004, .30, .010)*.95, cutAway(q.xz) + .002);
    if (d < res.x) res = vec3(d, M_WATER, 0.);
  }
  own(res, 0., 0.);                             // the ground ends here
  jungle(res, q);
  temple(res, q);
  moai(res, q);
  camp(res, q);
  if (gLake > .01){ own(res, 0., 0.); float d = sdCyl(q - vec3(C.x, gLava - .02 + .07*gLake, C.y), gRim*1.2, .02, .001); d = max(d, cutAway(q.xz) + .002); if (d < res.x) res = vec3(d, M_LAKE, 0.); }
  float b = p.y - 1.02;                          // birds and clouds live above this
  if (-b > min(.15, res.x)){ if (-b < res.x) res = vec3(-b, 0., 0.); }
  else { birds(res, q); clouds(res, p); }
  return res;
}

// ---- Marching --------------------------------------------------------------
// Clip the ray to the capped cylinder that holds the diorama. Most of the screen
// misses it and never evaluates map() at all.
vec2 clipBound(vec3 ro, vec3 rd, float grow){
  float a = dot(rd.xz, rd.xz), b = dot(ro.xz, rd.xz), c = dot(ro.xz, ro.xz) - (BOUND_R + grow)*(BOUND_R + grow), D = b*b - a*c;
  if (D < 0.) return vec2(1., -1.);
  D = sqrt(D);
  vec2 s = vec2(-b - D, -b + D)/max(a, 1e-6);
  float y0 = (TABLE_Y - grow - ro.y)/rd.y, y1 = (BOUND_Y + grow - ro.y)/rd.y;
  return vec2(max(max(s.x, min(y0, y1)), 0.), min(s.y, max(y0, y1)));
}

vec4 march(vec3 ro, vec3 rd, vec2 lim, int count, out float steps){
  float t = lim.x; steps = 0.; vec3 last = vec3(1e3);
  for (int i = 0; i < count; i++){
    vec3 h = map(ro + rd*t);
    steps += 1.;
    if (h.x < .0003*t) return vec4(t, h.yz, h.x);      // tolerance = pixel cone, not a constant
    t += h.x*STEP_SCALE;
    last = h;
    if (t > lim.y) return vec4(-1.);
  }
  // Out of steps while skimming a silhouette: take the surface if it is within a few
  // pixels. Reporting a miss here leaves dark specks along edges.
  return last.x < .004*t ? vec4(t, last.yz, last.x) : vec4(-1.);
}

vec3 normalAt(vec3 p, float e){
  // The loop keeps the compiler from inlining map() four times.
  vec3 n = vec3(0);
  for (int i = 0; i < 4; i++){
    vec3 k = .5773*(2.*vec3(((i + 3) >> 1) & 1, (i >> 1) & 1, i & 1) - 1.);
    n += k*map(p + k*e).x;
  }
  return normalize(n);
}

float shadow(vec3 ro, vec3 rd){
  vec2 lim = clipBound(ro, rd, 0.);
  if (lim.y < lim.x) return 1.;
  float t = max(lim.x, .012), k = 1.;
  for (int i = 0; i < SHADOW_STEPS; i++){
    vec3 m = map(ro + rd*t); float h = m.x;
    if (m.y > 0.) k = min(k, .5 + .5*h/(.045*t + .002));      // the edge of an empty cell casts no shadow
    if (k < 0.) break;
    t += clamp(h, .015, .4);
    if (t > lim.y) break;
  }
  k = max(k, 0.);
  return k*k*(3. - 2.*k);
}

float occlusion(vec3 p, vec3 n){
  float o = 0., w = 1.;
  for (int i = 1; i <= 4; i++){ float h = .04*float(i); o += w*(h - map(p + n*h).x); w *= .7; }
  return clamp(1. - 2.6*o, 0., 1.);
}

// ---- Shading ---------------------------------------------------------------
vec3 backdrop(vec3 rd){
  vec3 day = mix(vec3(.74, .76, .74), vec3(.22, .46, .64), smoothstep(-.25, .45, rd.y));
  day = mix(day, vec3(.40, .36, .34), .75*max(gPlume, .6*gRain));
  vec3 dusk = mix(vec3(1., .44, .22), vec3(.36, .22, .36), smoothstep(-.2, .35, rd.y));
  vec3 night = mix(vec3(.050, .055, .095), vec3(.014, .018, .045), smoothstep(-.2, .4, rd.y)) + gPlume*vec3(.10, .025, .008);
  vec3 c = mix(day, dusk, smoothstep(0., .45, gNight));
  return mix(c, night, smoothstep(.45, 1., gNight));
}
vec3 skyLight(){ return mix(vec3(.40, .50, .60), vec3(.075, .095, .18), gNight)*(1. - .35*gPlume); }

// Molten rock: x runs across, y along the flow. Dark crust drifts over bright cracks.
vec3 molten(vec2 u, float heat){
  float n = noise(u*vec2(15., 9.) - vec2(0, gT*.55))*.65 + noise(u*vec2(37., 23.) - vec2(0, gT*.8))*.35;
  float hot = smoothstep(.62, .28, n);
  return heat*mix(vec3(.75, .055, .006), vec3(3.6, 1.25, .18), hot)*(.55 + .65*hot);
}
float lightning(){ float k = floor(gT*2.3), x = fract(gT*2.3); return gPlume*step(.80, h11(k + 3.))*step(.55, gPlume)*exp(-7.*x)*(.6 + .4*sin(x*60.)); }

struct Surf { vec3 col, glow; float spec, gloss; };

void landColor(vec3 p, vec3 n, inout Surf s){
  vec3 q = loc(p); vec2 u = cutUV(q.xz), v = q.xz - C; float r = length(v), h = ground(q.xz);
  float nz = noise(q.xz*9.)*.6 + noise(q.xz*37.)*.4;
  bool face = min(u.x, u.y) > -.006 && h - p.y > .004, rim = length(p.xz) > SEA_R - .02 && n.y < .6;
  if (face || rim){                              // the section: layers, conduit, magma chamber
    float x = max(u.x, u.y), y = h - p.y, w = face ? x : atan(p.z, p.x)*3.;
    float lay = y*(1. + .25*sin(w*2.)) + .03*noise(vec2(w*7., 2.)) + .012*noise(vec2(w*30., y*30.));
    float k = h11(floor(lay*17.) + 3.);
    s.col = mix(vec3(.16, .135, .13), mix(vec3(.42, .21, .13), vec3(.36, .32, .29), h11(k*31.)), k)*(.80 + .35*noise(vec2(w*42., p.y*42.)));
    s.col = mix(s.col, vec3(.33, .27, .20), smoothstep(BED - .015, BED - .04, p.y)*smoothstep(1.4, 2., r)*.8);
    if (face && gH > .02){
      float up = smoothstep(gLava + .02, gLava - .02, p.y), wob = .018*sin(p.y*17. + 1.) + .010*sin(p.y*39.);
      float tube = abs(x + wob*.4) - (.050 + .035*smoothstep(gLava - .22, gLava, p.y)*smoothstep(.1, .8, gH));
      float room = (length(vec2(x, (p.y + .27)*3.4)) - .62 - .03*sin(x*13.))*.5;
      float dike = max(abs(p.y + .13 - x*.75 + .02*sin(x*21.)) - .013, max(x - .42*smoothstep(.6, 1.5, gH), .0 - x));
      float m = min(min(tube, room), dike), a = smoothstep(.012, -.004, m)*up;
      float heat = .42 + .85*gHeat + .06*sin(gT*1.7);
      s.col = mix(s.col, vec3(.05, .025, .02), smoothstep(.07, .0, m)*up*.8);
      s.glow = a*molten(vec2(x*.8, p.y*(room < .0 ? .5 : 1.) - (room < 0. ? 0. : .0)), heat) + up*exp(-max(m, 0.)*26.)*vec3(.42, .06, .01)*heat*(1. - a);
    }
    return;
  }
  vec3 rock = mix(vec3(.050, .046, .050), vec3(.150, .125, .115), noise(vec2(p.y*26. + nz, atan(v.y, v.x)*3.)))*(.7 + .6*nz);
  rock = mix(rock, vec3(.25, .105, .060)*(.7 + .5*nz), smoothstep(.62, .95, p.y + .3*(nz - .5))*smoothstep(.55, 1.3, gH)*.8);       // rusty summit
  vec3 sand = mix(vec3(.13, .115, .11), vec3(.46, .38, .27), .75*gMoss)*(.85 + .3*nz);
  vec3 col = mix(rock, sand, smoothstep(.075, .035, p.y + .04*(nz - .5))*smoothstep(.45, .8, n.y));
  vec3 grass = mix(vec3(.12, .25, .05), vec3(.27, .34, .085), nz)*(.8 + .4*noise(q.xz*60.));
  float green = smoothstep(.30, .62, n.y + .2*(nz - .5))*smoothstep(.045, .10, p.y)*smoothstep(.98, .62, p.y + .25*(nz - .5))*smoothstep(1. - 1.25*gMoss, 1.25 - 1.25*gMoss, .25 + .75*noise(q.xz*5.3) + .1*nz);
  vec2 st = stream(q.xz);
  green *= 1. - st.y*.95;
  col = mix(col, grass, green);
  float yard = smoothstep(.54, .40, length(q.xz - SITE) + .05*nz)*max(gHuts, gTemple)*(1. - .7*gRuin);
  col = mix(col, vec3(.40, .30, .19)*(.8 + .4*nz), yard*.85);
  col = mix(col, vec3(.21, .20, .195), .55*max(gPlume - .4, 0.)*smoothstep(.35, .8, n.y));                                            // ash fall
  float fresh = st.y*max(gFlow, smoothstep(6.4, 6.6, gAge)*.9);
  s.col = mix(col, vec3(.030, .027, .030)*(.6 + nz), fresh);
  s.glow = molten(vec2(st.x*2.2, r), 1.)*smoothstep(.15, .75, st.y)*gFlow;
  float pool = smoothstep(gRim*.75, gRim*.55, r)*smoothstep(gLava + .06, gLava + .02, p.y);
  s.glow += pool*molten(v*1.3 + vec2(0, gT*.4), gHeat*1.2)*(1. - gLake);
  s.glow += vec3(.5, .09, .015)*gHeat*smoothstep(gRim*1.1, gRim*.5, r)*.8;
  float wet = smoothstep(.022, .0, p.y - gTide); s.col *= mix(1., .55, wet); s.spec = .3*wet + .10*fresh; s.gloss = 40.;
}

vec3 cloth(float k){ return k < .5 ? vec3(.80, .16, .08) : k < 1.5 ? vec3(.88, .60, .12) : k < 2.5 ? vec3(.08, .42, .46) : k < 3.5 ? vec3(.75, .72, .62) : vec3(.55, .12, .30); }
Surf surface(vec4 hit, vec3 p, vec3 n){
  float m = hit.y, id = hit.z; vec3 q = loc(p);
  Surf s = Surf(vec3(.5), vec3(0), .03, 12.);
  if (m == M_LAND) landColor(p, n, s);
  else if (m == M_TREE){ s.col = mix(vec3(.060, .20, .035), vec3(.23, .36, .06), id)*(.62 + .75*noise(q.xz*55. + q.y*47.)); vec3 g = floor(q*38.); if (id > .55 && id < .68) s.col = mix(s.col, vec3(.90, .16, .07), step(.62, h21(g.xz + g.y*7.))); }
  else if (m == M_TRUNK) s.col = vec3(.24, .17, .11);
  else if (m == M_TEMPLE){
    vec3 l = q - vec3(SITE.x, SHELF, SITE.y); l = vec3(.94*l.x + .34*l.z, l.y, .94*l.z - .34*l.x);
    float side = abs(n.y) > .6 ? l.z : abs(l.x) > abs(l.z) ? l.z : l.x; vec2 g = vec2(side*34. + .5*mod(floor(l.y*54.), 2.), l.y*54.), f = abs(fract(g) - .5);
    s.col = mix(vec3(.50, .42, .31), vec3(.62, .53, .39), h21(floor(g)))*(1. - .4*smoothstep(.40, .49, max(f.x, f.y)));
    if (abs(l.x) < .046 && l.z > .02) s.col *= .62 + .5*step(.5, fract(l.y*62.));
    if (l.y > .275 && gRuin < .5){ s.col = mix(s.col, vec3(.62, .15, .07), step(l.y, .368)*.8); if (abs(l.x) < .02 && l.z > .0 && l.y < .345) s.glow = vec3(1., .50, .14)*2.2*gNight*gTemple; }
    float vine = gRuin*smoothstep(.35, .7, noise(vec2(side*11., l.y*5.) + 3.) + .35*n.y)*gMoss; s.col = mix(s.col*(1. - .45*gRuin), vec3(.13, .27, .06), vine);
  }
  else if (m == M_HUT) s.col = vec3(.52, .37, .20)*(.75 + .4*smoothstep(.2, .4, abs(fract(atan(q.z, q.x)*40.) - .5)));
  else if (m == M_ROOF) s.col = vec3(.58, .45, .23)*(.65 + .6*noise(vec2(q.x*70. + q.z*50., q.y*25.)));
  else if (m == M_MOAI){ s.col = vec3(.27, .255, .24)*(.65 + .7*noise(q.xz*50. + q.y*38.)); s.col = mix(s.col, vec3(.17, .26, .08), .7*gRuin*gMoss*smoothstep(.3, .8, n.y + noise(q.xz*30.)*.5)); }
  else if (m == M_HULL) s.col = vec3(.36, .20, .10);
  else if (m == M_SAIL) s.col = gAge > 7. ? vec3(.92, .92, .88) : mix(vec3(.80, .66, .42), vec3(.70, .17, .07), step(.6, fract(q.y*13.)));
  else if (m == M_SKIN) s.col = id > 8.5 ? vec3(.33, .19, .11) : cloth(mod(id, 5.));
  else if (m == M_GULL) s.col = vec3(.86);
  else if (m == M_CLOUD) s.col = mix(vec3(.94), vec3(.26, .27, .30), max(.8*gRain, gPlume));
  else if (m == M_TENT){ s.col = vec3(.95, .42, .05); s.glow = vec3(1., .5, .12)*.9*gNight; }
  else if (m == M_LAKE){ s.col = mix(vec3(.10, .62, .58), vec3(.45, .82, .62), smoothstep(gRim*.5, gRim*1.05, length(q.xz - C) + .05*noise(q.xz*20.))); s.spec = 1.; s.gloss = 120.; }
  else if (m == M_PLINTH){
    float a = atan(p.z, p.x), brass = smoothstep(.022, .018, abs(p.y + .60))*step(3.2, length(p.xz));
    s.col = mix(vec3(.060, .050, .048)*(.65 + .7*noise(vec2(a*5., p.y*60.))), vec3(.62, .40, .14), brass); s.spec = mix(.25, .9, brass); s.gloss = 40.;
  }
  return s;
}

// The crater, two spots on the front stream, and the feast fire. No shadow rays.
vec3 localLight(vec3 p, vec3 n){
  vec3 q = loc(p), m = loc(n), lit = vec3(0); float fl = .88 + .08*sin(gT*5.1) + .04*sin(gT*11.);
  for (int i = 0; i < 4; i++){
    float a = 1.62, w; vec3 c, tone = vec3(1., .30, .06);
    if (i == 0){ c = vec3(C.x, gLava + .16, C.y); w = gHeat*.30; }
    else if (i == 3){ c = vec3(SITE.x + .09, SHELF + .05, SITE.y + .335); w = gFolk*gNight*.030; tone = vec3(1., .48, .15); }
    else { float r = i == 1 ? .62 : 1.20; if (gReach < r) continue; c = vec3(C.x + r*cos(a), 0., C.y + r*sin(a)); c.y = max(BED + flank(r), 0.) + .10; w = gFlow*.055; }
    if (w < .002) continue;
    vec3 d = c - q; float k = dot(d, d); lit += tone*w*fl*(.3 + .7*max(dot(m, d)*inversesqrt(k), 0.))/(k + .03);
  }
  return lit + vec3(.55, .60, 1.)*lightning()*.9;
}

vec3 shadeSolid(vec3 rd, vec4 hit, vec3 p, vec3 n){
  Surf s = surface(hit, p, n); bool cloud = hit.y == M_CLOUD;
  float ndl = dot(n, gL); ndl = cloud ? .5 + .5*ndl : max(ndl, 0.);
  float sh = cloud ? 1. : ndl > 0. && dot(gLCol, vec3(1)) > .01 ? shadow(p + n*.006, gL) : 0.;
  float ao = cloud ? .75 + .25*n.y : occlusion(p, n);
  if (hit.y == M_SAIL || hit.y == M_TREE) ndl = max(ndl, .25);
  vec3 lit = gLCol*ndl*sh + skyLight()*(.65 + .35*n.y)*ao*.95 + gLCol*.12*max(.4 - .5*n.y, 0.)*ao + localLight(p, n)*ao;
  vec3 col = s.col*lit + gLCol*s.spec*pow(max(dot(n, normalize(gL - rd)), 0.), s.gloss)*sh + s.glow;
  if (hit.y == M_LAKE) col = mix(col, backdrop(reflect(rd, n)), .04 + .7*pow(1. - max(dot(n, -rd), 0.), 4.));
  return col;
}

// The march and normal for refracted rays. Sharing map() here cost 20 ms a frame.
vec4 marchSea(vec3 ro, vec3 rd, float far){
  float t = .002; vec3 h = vec3(1., 0., 0.);
  for (int i = 0; i < WATER_STEPS && t < far; i++){
    vec3 p = ro + rd*t; h = seaMap(p, loc(p));
    if (h.x < .0012 && h.y > 0.) return vec4(t, h.yz, 0.);
    t += max(h.x*STEP_SCALE, .0008);
  }
  return vec4(-1.);
}
vec3 seaNormal(vec3 p){
  vec3 n = vec3(0);
  for (int i = 0; i < 4; i++){
    vec3 e = vec3((i + 3 >> 1) & 1, i >> 1 & 1, i & 1)*2. - 1., x = p + e*.003;
    n += e*seaMap(x, loc(x)).x;
  }
  return normalize(n + 1e-7);
}

// Water: a refracted ray to the bed, the sky mirrored on top, foam around anything solid.
vec3 shadeWater(vec3 rd, vec3 p, out vec3 n){
  vec3 q0 = loc(p); float level = seaH(q0.xz), e = .012; vec2 u0 = cutUV(q0.xz); bool top = p.y > level - .012;
  if (top){
    vec2 w = p.xz*21.;
    vec3 g = vec3(level - seaH(q0.xz + vec2(e, 0)), e, level - seaH(q0.xz + vec2(0, e)))/e;
    n = normalize(wor(g) + (.045 + .05*gRain)*vec3(sin(w.x + .6*w.y + gT*1.9) + sin(w.y*1.7 - gT*1.3), 0, cos(w.y - .5*w.x + gT*1.6)));
  } else if (min(u0.x, u0.y) > -.02){ vec2 k = u0.x < u0.y ? E1 : E2; n = wor(vec3(k.x, 0, k.y)); }
  else n = normalize(vec3(p.x, 0, p.z));
  if (dot(n, rd) > -.02) n = normalize(n - rd*(dot(n, rd) + .02));
  float sh = dot(gLCol, vec3(1)) > .01 ? shadow(p + vec3(0, .01, 0) + n*.01, gL) : 0.;
  vec3 sun = gLCol*sh*max(gL.y, 0.), amb = skyLight(), lamp = localLight(p, vec3(0, 1, 0));
  vec3 deep = vec3(.008, .115, .175)*(sun*1.1 + amb*1.5 + .6*lamp);
  vec3 rf = refract(rd, n, 1./1.33), q = p - n*.012, back = (sun*.5 + amb)*vec3(.16, .26, .30);
  float b = dot(q.xz, rf.xz), a = dot(rf.xz, rf.xz), c = dot(q.xz, q.xz) - (SEA_R - .01)*(SEA_R - .01), far = (-b + sqrt(max(b*b - a*c, 0.)))/max(a, 1e-5);
  vec3 lq = loc(q), lr = loc(rf); vec2 uo = cutUV(lq.xz), ud = vec2(dot(lr.xz, E1), dot(lr.xz, E2));       // or out through the cut
  vec2 tt = vec2(uo.x > 0. ? 0. : ud.x > 0. ? -uo.x/ud.x : 1e3, uo.y > 0. ? 0. : ud.y > 0. ? -uo.y/ud.y : 1e3);
  far = min(far, max(max(tt.x, tt.y), .004));
  vec4 h = marchSea(q, rf, far);
  float run = h.x > 0. ? h.x : far;
  if (h.x > 0.){
    vec3 x = q + rf*h.x, m = seaNormal(x); Surf s = surface(h, x, m);
    vec2 k = x.xz*13. + .8*sin(x.zx*8. + gT); float caustic = pow(1. - abs(sin(k.x + gT*.7)*cos(k.y - gT*.6)), 5.)*exp(-2.*max(level - x.y, 0.));
    back = s.col*(sun*(.60 + .6*caustic)*(.4 + .6*max(dot(m, gL), 0.)) + amb*(.55 + .3*m.y) + .5*lamp) + s.glow;
  }
  vec3 through = exp(-run*vec3(3.6, .95, .65));
  vec3 col = back*through + deep*(1. - through);
  // The young vent boils the sea above it.
  float boil = gHeat*smoothstep(.55, .0, length(q0.xz - C))*smoothstep(1.35, .9, gAge);
  if (top) col += vec3(.9, .16, .03)*boil*.5;
  float fr = .02 + .98*pow(1. - max(dot(n, -rd), 0.), 5.);
  col = mix(col, backdrop(reflect(rd, n)), fr*(top ? .9 : .5));
  vec3 hv = normalize(gL - rd);
  col += gLCol*sh*(1.1*pow(max(dot(n, hv), 0.), 220.) + .06*pow(max(dot(n, hv), 0.), 24.));
  if (top){
    float nz = noise(p.xz*13. + vec2(gT*.35, -gT*.2))*.6 + noise(p.xz*31. - gT*.3)*.4; vec3 solid = seaMap(p, q0);
    float foam = solid.y > 0. ? smoothstep(.050, .010, solid.x + .05*(nz - .35))*.75 : 0.;
    foam = max(foam, boil*smoothstep(.40, .62, noise(p.xz*24. - gT*1.7)));
    col = mix(col, vec3(.88, .92, .93)*(sun + amb + lamp), min(foam, 1.)*.85);
  }
  return col;
}

vec3 table(vec3 p, vec3 rd, float t){
  float r = length(p.xz), plank = floor(p.x*.55), g = noise(vec2(p.x*9., p.z*.7 + plank*7.))*.6 + noise(vec2(p.x*34., p.z*1.6))*.4;
  vec3 c = mix(vec3(.085, .075, .070), vec3(.20, .17, .15), g)*(.85 + .3*h11(plank + 40.));   // charred boards
  c *= .55 + .45*smoothstep(0., .018, .5 - abs(fract(p.x*.55) - .5));
  float sh = r < 9. ? shadow(p + vec3(0, .002, 0), gL) : 1.;
  float ao = 1. - .7*exp(-3.2*max(r - 3.28, 0.));
  vec3 col = c*(gLCol*max(gL.y, 0.)*sh + skyLight()*ao + localLight(p, vec3(0, 1, 0))*smoothstep(3.2, 3.8, r));
  return mix(backdrop(normalize(vec3(rd.x, -.10, rd.z))), col, exp(-.0009*t*t)*smoothstep(26., 9., r));
}

// ---- Air --------------------------------------------------------------------
float gFlake = 0.;                                      // rain in front of this pixel
vec3 weather(vec3 col, vec3 ro, vec3 rd, vec3 right, vec3 up, vec3 fwd, float dist, vec2 lim, float tHit, float px){
  if (gRain <= 0. || lim.y < lim.x) return col;
  float a = 0.;
  for (int i = 0; i < 6; i++){
    float f = float(i), t = (dist + (f - 3.)*1.1)/dot(rd, fwd);    // flat slices, each at one constant speed
    if (t > tHit) break;
    vec3 p = ro + rd*t; vec2 g = vec2(dot(p, right), dot(p, up));
    g = vec2(g.x + .42*g.y, g.y + gT*(2.7 + .1*f))*vec2(15., 2.6) + f*17.3;
    g.y += 7.*h11(floor(g.x) + f*5.);
    vec2 c = floor(g); float h = h21(c + f*31.); vec2 q = fract(g) - vec2(.2 + .6*h21(c + 3.), .5);
    float w = max(.055, .55*15.*px*t);                      // thinner than a pixel, a slanted streak breaks into dots
    a += .5*sqrt(.055/w)*smoothstep(h, h + .1, gRain*.85)*smoothstep(1.64*w, .36*w, abs(q.x))*smoothstep(.42, .1, abs(q.y))*smoothstep(BOUND_R, 2.6, length(p.xz))*smoothstep(BOUND_Y, 1.7, p.y);
  }
  gFlake = a;
  return mix(col, mix(vec3(.80, .86, .90), vec3(.36, .42, .60), gNight), min(a, 1.)*.8);
}


// The ash column: a short march through a widening cone of rising noise.
vec3 plume(vec3 col, vec3 ro, vec3 rd, vec2 lim, float tHit, float jitter){
  float k = max(gPlume, .16*gHeat); if (k < .01) return col;
  float y0 = max(gLava, gTide) - .02; vec3 o = loc(ro) - vec3(C.x, 0, C.y), d = loc(rd);
  float a = dot(d.xz, d.xz), b = dot(o.xz, d.xz), c = dot(o.xz, o.xz) - 2.20, D2 = b*b - a*c; if (D2 < 0.) return col;
  D2 = sqrt(D2); float ya = (y0 - o.y)/d.y, yb = (BOUND_Y - o.y)/d.y;
  float t0 = max(max((-b - D2)/a, min(ya, yb)), 0.), t1 = min(min((-b + D2)/a, max(ya, yb)), tHit); if (t1 <= t0) return col;
  const int N = 30; float dt = (t1 - t0)/float(N), clear = 1.; vec3 sum = vec3(0), L = loc(gL); float zap = lightning();
  for (int i = 0; i < N; i++){
    vec3 p = o + d*(t0 + dt*(float(i) + jitter)); float y = p.y - y0;
    p.x += .11*y*y*k; p.z += .04*y*y;                                          // the wind takes it
    float r = length(p.xz), R = .075 + .34*y + .22*smoothstep(.75, 1.35, y); if (r > R*1.35) continue;
    vec2 u = vec2(atan(p.z, p.x)*1.9, y*3.4 - gT*.42);                        // rises at one constant speed
    float n = noise(vec2(p.x*6.5, y*5.5 - gT*.8))*.38 + noise(vec2(p.z*6.5 + 9., y*5.5 - gT*.8))*.38 + noise(vec2((p.x + p.z)*13., y*12. - gT*1.7))*.24;
    float dens = smoothstep(1.12, .45, r/R + .95*(n - .5) + 1.1*smoothstep(1.45, BOUND_Y - y0, y))*smoothstep(0., .06, y)*smoothstep(BOUND_Y - y0, BOUND_Y - y0 - 1.0, y)*k;
    if (dens < .004) continue;
    float al = 1. - exp(-dens*dt*13.); vec3 dir = vec3(p.x, .25*R, p.z)/max(R, .05);
    float sun = clamp(.45 + .55*dot(normalize(dir + 1e-4), L) + .7*(n - .5), 0., 1.);
    vec3 c = mix(vec3(.55), mix(vec3(.17, .155, .15), vec3(.42, .39, .37), n), min(gPlume*1.6, 1.))*(gLCol*sun*1.1 + skyLight()*.9);
    c += vec3(1.5, .32, .05)*gHeat*exp(-y*3.6)*(.5 + n) + vec3(.8, .75, 1.6)*zap*smoothstep(.45, .62, n)*3.;
    sum += clear*al*c; clear *= 1. - al; if (clear < .02) break;
  }
  return col*clear + sum;
}

// Glowing blocks on ballistic arcs. Each repeats its flight, falling back into the cone.
vec3 bombs(vec3 col, vec3 ro, vec3 rd, float tHit){
  float k = smoothstep(.55, .9, gPlume)*gHeat; if (k < .01) return col;
  for (int i = 0; i < 16; i++){
    float f = float(i), per = 1.5 + .9*h11(f + 2.), x = gT/per + h11(f*3.), u = fract(x), id = floor(x)*7. + f, a = TAU*h11(id), v = .16 + .52*h11(id + 5.), T = u*per;
    vec3 c = vec3(C.x + v*cos(a)*T, gLava + .08 + (1.05 + .55*h11(id + 9.))*T - .80*T*T, C.y + v*sin(a)*T), d = wor(c) - ro; float t = dot(d, rd);
    if (t < 0. || t > tHit + .03) continue;
    float e = dot(d, d) - t*t; col += k*smoothstep(1., .85, u)*smoothstep(0., .03, u)*mix(vec3(3., 1.1, .2), vec3(1., .12, .02), u)*(smoothstep(.00022, .00008, e) + .00016/(e + .0005));
  }
  return col;
}

// Steam where lava meets the sea: soft balls that rise, widen and thin out.
vec3 steam(vec3 col, vec3 ro, vec3 rd, float tHit){
  float shore = smoothstep(1.35, 1.60, gReach)*gFlow, vent = gHeat*smoothstep(1.3, 1., gAge)*smoothstep(.3, .9, gAge); if (max(shore, vent) < .01) return col;
  vec3 tone = gLCol*.55 + skyLight()*.95 + vec3(.55, .13, .03)*gHeat*.6;
  for (int i = 0; i < 21; i++){
    float f = float(i), k = fract(gT*.17 + h11(f + 3.)), g = mod(f, 3.), a = g < .5 ? 1.62 : g < 1.5 ? 3.62 : -1.35, w = shore; vec2 b = C + 1.50*vec2(cos(a), sin(a));
    if (vent > shore){ b = C + .25*vec2(cos(f*2.4), sin(f*2.4)); w = vent; }
    vec3 c = vec3(b.x + .16*(h11(f + 8.) - .5) - .22*k*k, .02 + .62*k, b.y + .16*(h11(f + 6.) - .5)), d = wor(c) - ro; float t = dot(d, rd), s = .050 + .17*k;
    if (t < 0. || t > tHit + s) continue;
    col = mix(col, tone, w*.62*exp(-(dot(d, d) - t*t)/(s*s)*2.2)*smoothstep(0., .12, k)*(1. - k)*smoothstep(-s, s, tHit - t));
  }
  return col;
}

// ---- Safety view -----------------------------------------------------------
// f(p) claims a ball of radius f(p) around p is empty. So for any solid point q,
// f(p) <= |p - q| must hold. Half the samples test objects with the water removed,
// half test the water surface. Returns the violation, 0 if safe, -1 if no sample.
float safetyTest(vec2 px, float seed){
  bool wet = mod(px.x, 2.) > .5;
  gSea = wet ? 1. : 0.;
  for (int i = 0; i < 8; i++){
    vec3 a = h33(vec3(px, seed + float(i)*13.));
    float r = 3.05*sqrt(a.x), g = a.y*TAU;
    vec3 q = vec3(r*cos(g), wet ? mix(-.1, .1, a.z) + gTide : mix(-.4, 2.0, a.z), r*sin(g));
    if (wet && mod(px.y, 2.) > .5) q.y = ground(loc(q).xz) - .05*a.z;     // half of the wet samples test dry land
    if (!wet && h11(px.y + seed) > .5){          // half of these aim at the small, moving things
      int k = int(a.x*5.99); vec2 u = headAt(int(a.y*3.99));
      vec3 c = k == 0 ? gBoat[int(a.y*2.99)].xyz + vec3(0, .1, 0) : k == 1 ? vec3(u.x, .12, u.y) : k < 4 ? vec3(SITE.x, SHELF + .15, SITE.y) + (h33(a.yzx) - .5)*vec3(.7, .1, .7) : vec3(C.x, 0, C.y) + vec3(cos(a.y*TAU), .25, sin(a.y*TAU))*1.05;
      q = wor(c + (h33(vec3(px + 7., seed + float(i)*5.)) - .5)*vec3(.5, .4, .5));
    }
    if ((!wet && q.y < ground(loc(q).xz) + .02) || map(q).x > 0.) continue;
    vec3 b = h33(vec3(px.yx, seed + 57.));
    float z = 2.*b.x - 1., w = b.y*TAU, len = .02 + .9*b.z;
    vec3 v = vec3(sqrt(1. - z*z)*vec2(cos(w), sin(w)), z).xzy;
    return max(map(q + v*len).x - len, 0.);
  }
  return -1.;
}

// ---- Camera and primary rays -----------------------------------------------
// The page's photo mode moves the camera: it brings its own target, tilt and zoom. Elsewhere these do nothing.
#ifndef ZOOM
  #define ZOOM 0.
  #define AIM(target)
  #define TILT(right, up)
  #define REACH(ro, dist) (dist)
#endif
#define LENS (2.7 + ZOOM)
vec3 cameraTarget(float dist){ return mix(gLook, vec3(0, .32, 0), smoothstep(4.6, 7.6, dist)); }   // closer means closer to the story
vec3 cameraRay(vec2 frag, vec2 res, vec3 cam, out vec3 ro, out vec3 f, out vec3 right, out vec3 up){
  vec2 uv = (2.*frag - res)/min(res.y*.9, res.x*.9);
  vec3 ta = cameraTarget(cam.z); AIM(ta)
  ro = ta + cam.z*vec3(cos(cam.y)*sin(cam.x), sin(cam.y), cos(cam.y)*cos(cam.x));
  f = normalize(ta - ro); right = normalize(cross(f, vec3(0, 1, 0))); up = cross(right, f); TILT(right, up)
  return normalize(f*LENS + right*uv.x + up*uv.y);
}

#if PASS == 1
// One cone per CONE_TILE x CONE_TILE pixels, wide enough to hold all their rays.
// Returns how far they can all travel before anything is near, or 1e4 for a miss.
float coneStart(vec2 tile, vec2 res, vec3 cam){
  gSea = 1.;
  vec3 ro, f, right, up, rd = cameraRay((tile + .5)*float(CONE_TILE), res, cam, ro, f, right, up);
  float k = .7072*float(CONE_TILE)*2./(min(res.x, res.y)*.9*LENS)*1.05;
  vec2 lim = clipBound(ro, rd, k*(max(cam.z, length(ro)) + 5.));
  if (lim.y < lim.x) return 1e4;
  float t = lim.x;
  for (int i = 0; i < 48; i++){
    float s = (map(ro + rd*t).x*STEP_SCALE - k*t)/(1. + k);   // the whole cone clears this step
    if (s < .004) return t;
    t += s;
    if (t > lim.y) return 1e4;
  }
  return t;
}
#endif

vec4 primary(vec2 frag, vec3 ro, vec3 rd, vec2 lim, out float steps){
#if PASS == 3
  vec4 h = texelFetch(uTrace, ivec2(frag), 0);
  steps = h.w;
  return h.x > 0. ? h : vec4(-1.);
#else
#if PASS == 2
  lim.x = max(lim.x, texelFetch(uCone, ivec2(frag)/CONE_TILE, 0).x);
  if (lim.x > lim.y){ steps = 0.; return vec4(-1.); }
#endif
  return march(ro, rd, lim, MAX_STEPS, steps);
#endif
}

#if PASS == 2
vec4 trace(vec2 frag, vec2 res, vec3 cam){               // distance, material, instance, steps
  gSea = 1.;
  vec3 ro, f, right, up, rd = cameraRay(frag, res, cam, ro, f, right, up);
  vec2 lim = clipBound(ro, rd, 0.);
  if (lim.y < lim.x) return vec4(-1., 0., 0., 0.);
  float steps;
  vec4 h = primary(frag, ro, rd, lim, steps);
  return vec4(h.xyz, steps);
}
#endif

vec4 render(vec2 frag, vec2 res, vec3 cam){              // cam = yaw, pitch, distance
  if (VIEW == 4){
    float bad = safetyTest(floor(frag), floor(gT*10.));   // red unsafe, green tested, black no sample
    return vec4(bad > .0008 ? vec3(1., 0., 0.) : bad < 0. ? vec3(0.) : vec3(0., .4, .25), 0.);
  }
  vec3 ro, f, right, up, rd = cameraRay(frag, res, cam, ro, f, right, up);

  vec2 lim = clipBound(ro, rd, 0.);
  float steps = 0., tHit = 1e5;
  vec3 col = backdrop(rd);
  vec4 hit = vec4(-1.);
  gSea = 1.;
  if (lim.y > lim.x) hit = primary(frag, ro, rd, lim, steps);

  if (hit.x > 0.){
    tHit = hit.x;
    vec3 p = ro + rd*tHit, n;
    if (VIEW == 3) return vec4(.5 + .5*cos(hit.y*2.4 + hit.z*.35 + vec3(0, 2.1, 4.2)), 0.);
    bool water = hit.y == M_WATER;
    if (!water) n = normalAt(p, max(.0008, .00035*tHit));
    gSea = 0.;                                           // light and refraction pass through water
    if (water) col = shadeWater(rd, p, n);
    else {
      n = normalize(n - rd*max(dot(n, rd), 0.));
      if (VIEW == 0) col = shadeSolid(rd, hit, p, n);
    }
    if (VIEW == 2) return vec4(n*.5 + .5, 0.);
  } else if (rd.y < 0.){
    gSea = 0.;
    tHit = (TABLE_Y - ro.y)/rd.y;
    if (VIEW == 0) col = table(ro + rd*tHit, rd, tHit);
  }
  if (VIEW == 1){
    float x = steps/float(MAX_STEPS);
    return vec4(clamp(vec3(3.*x - 1., 1.6*x*(2.2 - 2.*x), .25 + .9*x - 2.*x*x), 0., 1.), 0.);
  }
  if (VIEW > 1) return vec4(.05, .05, .06, 0.);

  if (lim.y > lim.x){
    col = steam(col, ro, rd, tHit);
    col = plume(col, ro, rd, lim, tHit, h21(frag));
    col = bombs(col, ro, rd, tHit);
  }
  col = weather(col, ro, rd, right, up, f, REACH(ro, cam.z), lim, tHit, 2./(.9*LENS*min(res.x, res.y)));
  col *= mix(.95, 1.35, gNight);
#if PASS == 3
  // The host develops light and distance itself. A minus marks flakes and drops, which
  // move too fast to average with earlier frames.
  return vec4(clamp(col, 0., 64.), min(tHit, 1e3)*(gFlake > .1 ? -1. : 1.));
#endif
  col = col*(2.51*col + .03)/(col*(2.43*col + .59) + .14);
  col = pow(clamp(col, 0., 1.), vec3(1./2.2));
  vec2 v = frag/res - .5; col *= 1. - .45*dot(v, v);
  float blur = clamp(abs(min(tHit, 40.) - cam.z)*.16 - .30, 0., 1.);
  return vec4(col, blur);
}

#ifndef DIORAMARCH_HOST
void mainImage(out vec4 o, in vec2 frag){
  vec2 m = iMouse.z > 0. ? iMouse.xy/iResolution.xy : vec2(.5 + .04*sin(iTime*.1), .45);
  setClock(iTime, .06 + iTime/YEAR_SECONDS, .36 + iTime/DAY_SECONDS);
  o = vec4(render(frag, iResolution.xy, vec3((m.x - .5)*TAU + .5, mix(.12, 1.2, m.y), 8.2)).rgb, 1.);
  o.rgb += (h21(frag) - .5)/255.;
}
#endif
