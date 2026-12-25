// Dioramarch, fourteenth scene: inside a lost Maya temple, through eight ages.
// One 4D signed distance field, f(x, y, z, t). Like the others it is a complete file:
// paste it into Shadertoy's Image tab.
//
// The only scene seen from within: the hall surrounds the camera, which never leaves it.
// age counts chapters: 0 the builders, 1 the golden idol, 2 the sealing, 3 the jungle,
// 4 the lost expedition, 5 the professor, 6 the escape, 7 what he missed.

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

#define MAX_STEPS   160
#define SHADOW_STEPS 26
#define WATER_STEPS  8
#define STEP_SCALE  0.95
#define LENS        (1.75 + ZOOM)    // wide, for a room. The page needs the same number (lens in SCENES).

// ---- Material IDs ----------------------------------------------------------
#define M_ROCK     1.
#define M_WATER    2.
#define M_MASK     3.
#define M_GOLD     4.
#define M_BONE     5.
#define M_ROPE     6.
#define M_PLANK    7.
#define M_SPIKE    8.
#define M_SNAKE    9.
#define M_SPIDER   10.
#define M_EGG      11.
#define M_BOULDER  12.
#define M_LEAF     13.
#define M_TRUNK    14.
#define M_FOLK     16.
#define M_DART     17.
#define M_TORCH    18.
#define M_JADE     19.
#define M_CLOTH    20.
#define M_BRONZE   21.
#define M_BAT      22.
#define M_CAT      23.
#define M_VINE     24.
#define M_POT      25.
#define M_CROC     26.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_ALTAR         1.
#define O_SANDBAG       2.
#define O_STONE_FACE    3.
#define O_BRAZIER       4.
#define O_SPIKE         5.
#define O_SNAKE         6.
#define O_SKELETON      7.
#define O_ROPE_BRIDGE   8.
#define O_GIANT_SPIDER  9.
#define O_CROCODILE     10.
#define O_STONE_MASK    11.
#define O_DART          12.
#define O_EGG_SAC       13.
#define O_COCOON        14.
#define O_SPIDER        15.
#define O_FERN          16.
#define O_ROOTS         17.
#define O_VINE          18.
#define O_STONE_DOOR    19.
#define O_SARCOPHAGUS   20.
#define O_TREASURE      21.
#define O_POT           22.
#define O_ROLLING_STONE 23.
#define O_RUBBLE        24.
#define O_EXPLORER      25.
#define O_PERSON        26.
#define O_TORCH         27.
#define O_GOLDEN_IDOL   28.
#define O_JAGUAR        29.
#define O_BAT           30.

// ---- Layout ----------------------------------------------------------------
// Local axes: x to the right, z back towards the entrance. The altar is at the far end, z < 0.
const vec2  D = vec2(.58104, .81388), R = vec2(.81388, -.58104);
vec3 loc(vec3 p){ return vec3(dot(p.xz, R), p.y, dot(p.xz, D)); }
vec3 wor(vec3 q){ vec2 w = q.x*R + q.z*D; return vec3(w.x, q.y, w.y); }
const float TABLE_Y = -2.00;                     // under everything
const float BOUND_R = 6.70;
const float BOUND_Y = 3.90;
const float WALL   = 2.45;                       // half the width of the hall
const vec2  ENDS   = vec2(-5.5, 3.4);            // far wall, entrance wall
const float VAULT  = 3.36;                       // underside of the roof
const vec4  PIT    = vec4(-2.45, 1.45, -2.5, -.7);    // the chasm: x from, x to, z from, z to
const float DEEP   = -1.5;
const float POOL_X = -.95, POOL_Y = -1.55;       // black water left of this
const vec3  ALTAR  = vec3(0, .80, -4.62);
const float ALTAR_S = 1.4;
const vec4  HOLE   = vec4(0, -1.6, .42, .50);    // the fallen roof stones: centre x, z, half size
const vec4  SHAFT  = vec4(0, -4.62, .15, .15);   // the shaft over the altar
const vec2  GATE   = vec2(1.35, .40);            // the entrance: centre x, half width
const float LANE   = 1.88, BALL = .42;           // where the boulder runs
const vec3  TOMB   = vec3(-3.50, 0, .60);
const vec3  WEB    = vec3(-1.72, .70, 1.90);
const vec4  TORCH[6] = vec4[6](vec4(-1.50, .95, 2.60, 0.), vec4(2.27, 1.10, 1.20, 1.), vec4(-1.50, .95, -.20, 0.), vec4(2.27, 1.10, -3.00, 1.), vec4(-.90, 1.17, -4.12, 2.), vec4(.90, 1.17, -4.12, 2.));     // w: 0 left column, 1 right wall, 2 brazier
float gFree = 0.;                                // 1: the occlusion test asks, cell walls do not count
float gCoarse = 0.;                              // 1: shadow or occlusion asks, the smallest things are left out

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
float gSea;                                     // 1: map() includes the water (there is none here)
float gT, gAge, gS, gHour;
float gNight, gRain, gBuilt, gFresh, gWild, gBridge, gDarts, gBag, gDoor, gBroken, gQuake, gEyes, gPit, gHome, gTomb, gRoof;
vec3  gL, gLCol, gLook;
vec4  gFireA, gFireB;                           // six torches
vec4  gFolk[5], gKind;                          // place and heading; how much of each group is there
vec4  gIdol, gBall, gCat, gKey;                 // place and size, place and roll, place and heading, the light that casts shadows

vec4 loop_(float w, vec2 c, vec2 r, float y){ return vec4(c.x + r.x*cos(w), y, c.y + r.y*sin(w), atan(-r.x*sin(w), r.y*cos(w))); }
// The way in, from the entrance to the altar: time, x, y, z.
const vec4 WAY[9] = vec4[9](vec4(.00, 1.35, 0., 4.10), vec4(.07, 1.32, 0., 2.95), vec4(.17, .15, 0., 2.05), vec4(.42, 0., 0., -.66), vec4(.60, 0., 0., -2.54), vec4(.67, 0., 0., -3.22), vec4(.75, 0., .80, -4.02), vec4(.77, 0., .80, -4.16), vec4(.80, 0., .80, -4.17));
const float SAG = .125;                          // how far the bridge hangs down in the middle
vec3 way(float s){ s = clamp(s, 0., .7999); vec3 p = WAY[0].yzw; for (int i = 0; i < 8; i++) p = mix(p, WAY[i + 1].yzw, clamp((s - WAY[i].x)/(WAY[i + 1].x - WAY[i].x), 0., 1.)); return p - vec3(0, SAG*max(1. - abs(p.z + 1.6)/.9, 0.), 0); }
// The way out, in front of the boulder.
const vec4 OUT_[9] = vec4[9](vec4(.17, 0., .80, -4.17), vec4(.20, 0., .80, -4.02), vec4(.27, .20, 0., -3.22), vec4(.32, 1.30, 0., -2.98), vec4(.38, LANE, 0., -2.50), vec4(.60, LANE, 0., 1.60), vec4(.68, 1.42, 0., 2.90), vec4(.72, 1.35, 0., 3.70), vec4(.80, 1.35, 0., 5.20));
vec3 flee(float s){ vec3 p = OUT_[0].yzw; for (int i = 0; i < 8; i++) p = mix(p, OUT_[i + 1].yzw, clamp((s - OUT_[i].x)/(OUT_[i + 1].x - OUT_[i].x), 0., 1.)); return p; }
vec3 heroAt(float a){ return a < 6. ? way(a - 5.) : flee(a - 6.); }
float turn(vec3 a, vec3 b){ vec3 d = b - a; return atan(d.x + 1e-4, d.z); }
const float FOLK = 1.7;                          // people are about .36 tall
vec3 torchOf(vec4 a){ float c = cos(a.w), s = sin(a.w); vec3 b = FOLK*vec3(.044, .215, .066); return a.xyz + vec3(c*b.x + s*b.z, b.y, c*b.z - s*b.x); }
float span_(float a, float b, float c, float d, float x){ return smoothstep(a, b, x)*(1. - smoothstep(c, d, x)); }

void setClock(float t, float age, float day){
  gT = t; gAge = age; gS = fract(age); gHour = fract(day)*24.;
  float h = gHour, a = (h - 6.)/12.*PI, high = sin(a), e = high; bool isDay = high > 0.; high = abs(high); if (!isDay) a -= PI;
  gNight = 1. - smoothstep(-.2, .22, e);
  gRain  = span_(3.52, 3.54, 3.70, 3.72, age);
  gL = wor(normalize(vec3(-cos(a)*.85, .45 + high*.90, .02)));                                   // straight down the shaft at noon
  gLCol = isDay ? mix(vec3(1., .45, .18), vec3(1., .93, .77), smoothstep(.05, .6, high))*2.6*smoothstep(0., .22, high) : vec3(.28, .42, .78)*.62*smoothstep(0., .25, high);
  gLCol *= 1. - .65*gRain;

  gBuilt  = mix(.30, 4.2, smoothstep(.05, .88, age));
  gRoof   = smoothstep(3.0, 3.5, gBuilt);                                                       // the sun only comes through the holes
  gFresh  = 1. - smoothstep(2.3, 3.4, age);
  gWild   = smoothstep(2.6, 3.7, age);
  gBridge = smoothstep(6.205, 6.25, age);
  gDarts  = span_(5.20, 5.22, 5.42, 5.44, age);
  gBag    = smoothstep(6.10, 6.13, age);
  gDoor   = smoothstep(6.235, 6.31, age);
  gBroken = smoothstep(6.36, 6.46, age);
  gQuake  = span_(6.17, 6.20, 6.72, 6.84, age);
  gEyes   = span_(6.14, 6.19, 6.90, 7.10, age);
  gPit    = smoothstep(2.05, 2.25, age);                                                        // spikes
  gHome   = smoothstep(2.8, 3.3, age);                                                          // snakes, spiders and bats have moved in
  gTomb   = 1. - smoothstep(2.18, 2.32, age) + smoothstep(7.56, 7.70, age);                     // the stone in front of the tomb is down
  float f[6]; for (int i = 0; i < 6; i++){                                                      // lit by priests, by the expedition, by the professor
    float k = float(i), o = i > 3 ? 2.46 : 2.72 - .07*k, l = i == 0 ? 5.10 : i == 1 ? 5.17 : i == 2 ? 5.40 : i == 3 ? 5.70 : 5.76;
    f[i] = span_(.92, 1., o, o + .05, age) + span_(l, l + .03, 7.0, 7.2, age) + (i == 0 || i == 2 ? span_(4.16 + .11*k, 4.19 + .11*k, 4.66, 4.82, age) : 0.); }
  gFireA = vec4(f[0], f[1], f[2], f[3]); gFireB = vec4(f[4], f[5], 0., 0.);

  // 0 is the professor. 1 to 4 are priests, later two members of the lost expedition, first of all builders.
  vec3 p = heroAt(age), q = heroAt(age + .006); gFolk[0] = vec4(p, turn(p, q)); if (age > 5.765 && age < 6.17) gFolk[0].w = PI; gKind = vec4(0.);
  gKind.x = span_(5.0, 5.03, 6.76, 6.80, age);
  gKind.y = span_(.04, .08, .90, .96, age);                                                     // builders
  gKind.z = span_(1.0, 1.04, 2.62, 2.68, age);                                                  // priests
  gKind.w = span_(4.05, 4.08, 4.86, 4.90, age);                                                 // expedition
  for (int i = 1; i < 5; i++){
    float g = float(i), s;
    if (age < .98) gFolk[i] = loop_(t*.13 + g*1.57, vec2(.1, 1.30), vec2(1.05, 1.15), 0.);
    else if (age < 4.){ s = age < 2.2 ? (age - 1.02)*1.05 - .045*(g - 1.) : .80 - (age - 2.2)*1.9 - .045*(g - 1.); float k = age < 2.2 ? 1. : -1.; p = way(s); q = way(s + .006*k); gFolk[i] = vec4(p, turn(p, q)); }
    else { s = (age - 4.08)*1.20 - .10*(g - 1.); p = way(min(s, .515)); q = way(min(s, .515) + .006); float fall = smoothstep(4.585, 4.625, age); if (i == 1) p.y = mix(p.y, DEEP + .10, fall*fall); else if (i == 2){ s = min(s, .39) - max(age - 4.63, 0.)*1.9; p = way(s); q = way(s + (age > 4.63 ? -.006 : .006)); } gFolk[i] = vec4(p, turn(p, q)); }
  }
  // The idol: carried in, twelve centuries of quiet, carried out.
  vec3 top = ALTAR + ALTAR_S*vec3(0, .165, 0); p = gFolk[1].xyz + FOLK*vec3(0, .252, 0); q = gFolk[0].xyz + FOLK*vec3(sin(gFolk[0].w)*.062, .100, cos(gFolk[0].w)*.062);
  gIdol = vec4(mix(mix(p, top, smoothstep(1.86, 1.91, age)), q, smoothstep(6.10, 6.15, age)), 1.5*span_(1.0, 1.05, 6.74, 6.78, age));

  // The boulder waits in its hole, drops, runs down the lane and plugs the entrance.
  float x = age - 6.; vec3 c = vec3(LANE, 1.25, -5.72); c = mix(c, vec3(LANE, 1.25, -5.30), smoothstep(.265, .285, x)); float dropped = clamp((x - .28)/.030, 0., 1.); c = mix(c, vec3(LANE, BALL, -4.80), vec3(dropped, dropped*dropped, dropped));
  c = mix(c, vec3(LANE, BALL, 1.25), clamp((x - .31)/.31, 0., 1.)); c = mix(c, vec3(1.42, BALL, 2.75), clamp((x - .62)/.085, 0., 1.)); c = mix(c, vec3(1.35, BALL, 3.32), smoothstep(.705, .750, x)); gBall = vec4(c, (c.z + 5.72)/BALL);

  bool late = age > 6.5; gCat = late ? vec4(top + vec3(.04, 0, 0), 1.9) : loop_(t*.10, vec2(.55, 1.55), vec2(.75, .95), 0.);
  float beg = max(gKind.x, gKind.w); gKey = beg > .001 ? vec4(gKind.x > .001 ? torchOf(gFolk[0]) : torchOf(gFolk[1]), .30*beg) : vec4(.90, 1.32, -4.05, .42*gFireB.y);

  // The camera's target follows the story.
  x = age; vec3 home = vec3(-1.05*(span_(2.10, 2.30, 2.70, 2.90, x) + span_(4.50, 4.66, 4.88, 4.97, x)), 1.05, -.90); p = home; q = vec3(0, .30, 0);      // step aside for people on their way out
  p = mix(p, vec3(0, .55, .60), .8*(1. - smoothstep(.30, .60, x)));
  p = mix(p, gFolk[1].xyz + q, .85*span_(1.0, 1.10, 1.92, 2.0, x));
  p = mix(p, vec3(-3.35, .40, .60), span_(1.96, 2.03, 2.22, 2.30, x)); p = mix(p, vec3(-.70, -.35, -1.5), span_(2.22, 2.36, 2.42, 2.72, x));
  p = mix(p, vec3(-.70, .75, -1.35), span_(3.26, 3.34, 3.48, 3.56, x));
  p = mix(p, gFolk[1].xyz + q, .92*span_(4.02, 4.10, 4.68, 4.78, x));
  p = mix(p, heroAt(clamp(x, 5., 6.70)) + q, .95*span_(4.99, 5.04, 6.70, 6.80, x));
  p = mix(p, ALTAR + vec3(0, .32, 0), .9*span_(7.20, 7.46, 7.50, 7.66, x)); p = mix(p, vec3(-3.35, .40, .60), smoothstep(7.50, 7.74, x));
  gLook = p;                                                                                     // local, unlike in the other scenes
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
// The host runs setClock in a vertex shader, captures these rows in a buffer, and
// every pass reads them back. Add a clock global here when you add one above.
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i == 0) return gFireA;
  if (i == 1) return gFireB;
  if (i == 2) return gFolk[0];
  if (i == 3) return gFolk[1];
  if (i == 4) return gFolk[2];
  if (i == 5) return gFolk[3];
  if (i == 6) return gFolk[4];
  if (i == 7) return gKind;
  if (i == 8) return gIdol;
  if (i == 9) return gBall;
  if (i == 10) return gCat;
  if (i == 11) return gKey;
  if (i == 12) return vec4(gL, gT);
  if (i == 13) return vec4(gLCol, gAge);
  if (i == 14) return vec4(gLook, gS);
  if (i == 15) return vec4(gHour, gNight, gRain, gBuilt);
  if (i == 16) return vec4(gFresh, gWild, gBridge, gDarts);
  if (i == 17) return vec4(gBag, gDoor, gBroken, gQuake);
  if (i == 18) return vec4(gEyes, gPit, gHome, gTomb);
  if (i == 19) return vec4(gRoof, 0., 0., 0.);
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gFireA = uClockRow[0];
  gFireB = uClockRow[1];
  gFolk[0] = uClockRow[2];
  gFolk[1] = uClockRow[3];
  gFolk[2] = uClockRow[4];
  gFolk[3] = uClockRow[5];
  gFolk[4] = uClockRow[6];
  gKind = uClockRow[7];
  gIdol = uClockRow[8];
  gBall = uClockRow[9];
  gCat = uClockRow[10];
  gKey = uClockRow[11];
  gL = uClockRow[12].xyz; gT = uClockRow[12].w;
  gLCol = uClockRow[13].xyz; gAge = uClockRow[13].w;
  gLook = uClockRow[14].xyz; gS = uClockRow[14].w;
  gHour = uClockRow[15].x; gNight = uClockRow[15].y; gRain = uClockRow[15].z; gBuilt = uClockRow[15].w;
  gFresh = uClockRow[16].x; gWild = uClockRow[16].y; gBridge = uClockRow[16].z; gDarts = uClockRow[16].w;
  gBag = uClockRow[17].x; gDoor = uClockRow[17].y; gBroken = uClockRow[17].z; gQuake = uClockRow[17].w;
  gEyes = uClockRow[18].x; gPit = uClockRow[18].y; gHome = uClockRow[18].z; gTomb = uClockRow[18].w;
  gRoof = uClockRow[19].x;
}
#endif
#endif

// ---- Tools for bodies ------------------------------------------------------
vec3 facing(vec3 q, vec4 at){ vec3 l = q - at.xyz; float c = cos(at.w), s = sin(at.w); return vec3(c*l.x - s*l.z, l.y, s*l.x + c*l.z); }     // z forward
// Leaves a bound b around an object, and says whether the point is too far away to look inside.
bool far(inout vec3 res, float b, float margin){ if (b < min(margin, res.x)) return false; if (b < res.x) res = vec3(b, 0., 0.); return true; }
void put(inout vec3 res, float d, float m, float id){ if (d < res.x) res = vec3(d, m, id); }
float egg(vec3 p, vec3 r){ return (length(p/r) - 1.)*min(r.x, min(r.y, r.z)); }

// ---- The temple --------------------------------------------------------------
float box2(vec2 p, vec2 b){ vec2 q = abs(p) - b; return length(max(q, 0.)) + min(max(q.x, q.y), 0.); }
// A straight gallery cut out of the rock: x from, x to, y from, y to, and z from, to.
float room(vec3 q, vec4 r, vec2 z){ return sdBox(q - vec3(.5*(r.x + r.y), .5*(r.z + r.w), .5*(z.x + z.y)), .5*vec3(r.y - r.x, r.w - r.z, z.y - z.x)); }
// Everything hollow. Inside, minus this is the distance to the nearest wall.
float hollow(vec3 q){
  float d = 1e3, x = abs(q.x); for (int i = 0; i < 5; i++){ float f = float(i), top = 2.0 + .34*f; d = min(d, box2(vec2(x, q.y - .5*top), vec2(WALL - .40*f, .5*top))); }      // the corbelled vault
  d = max(d, abs(q.z - .5*(ENDS.x + ENDS.y)) - .5*(ENDS.y - ENDS.x));
  d = min(d, room(q, vec4(PIT.x, PIT.y, DEEP, .3), PIT.zw)); d = min(d, room(q, vec4(PIT.x, POOL_X, DEEP - .35, .3), PIT.zw));
  d = min(d, room(q, vec4(GATE.x - GATE.y, GATE.x + GATE.y, 0., .84), vec2(3.0, 7.)));                                                       // the way in
  d = min(d, room(q, vec4(-4.20, -2.72, 0., 1.05), vec2(-.20, 1.40))); d = min(d, room(q, vec4(-3.0, -2.2, 0., .88), vec2(.18, 1.02)));      // the tomb and its door
  float o = 1. + .35*gBroken; d = min(d, room(q, vec4(HOLE.x - HOLE.z*o, HOLE.x + HOLE.z*o, 3., 5.), HOLE.y + vec2(-1, 1)*HOLE.w*o)); d = min(d, room(q, vec4(-SHAFT.z, SHAFT.z, 3., 5.), SHAFT.y + vec2(-1, 1)*SHAFT.w));
  return min(d, max(length(q.xy - vec2(LANE, 1.25)) - .47, abs(q.z + 5.5) - .75));                                                            // the boulder's hole
}
void rock(inout vec3 res, vec3 q){
  put(res, max(-hollow(q), q.y - gBuilt), M_ROCK, 0.);
  if (!far(res, sdBox(q - vec3(0, .30, -4.45), vec3(1.36, .52, 1.17)), .06)){                                                                 // the stairs to the altar
    float d = 1e3; for (int i = 0; i < 5; i++){ float f = float(i); d = min(d, sdBox(q - vec3(0, .08 + .08*f, -4.40 - .085*f), vec3(1.34 - .085*f, .08 + .08*f, 1.10 - .085*f))); } put(res, max(d, q.y - gBuilt), M_ROCK, 1.); }
  // Columns carry the gallery on the left, pilasters stand along the right wall.
  float n = clamp(floor((q.z - 1.2)/1.4 + .5), -4., 1.), top = q.y - gBuilt; vec3 l = vec3(q.x, q.y, q.z - 1.2 - 1.4*n), c = l - vec3(-1.72, 0, 0); if (q.z > -4.9 - .3){
    float d = sdBox(c - vec3(0, -.15, 0), vec3(.135, 1.50, .135)) - .015; d = min(d, sdBox(vec3(c.x, min(abs(c.y - .07), abs(c.y - 1.26)), c.z), vec3(.185, .07, .185)) - .010); put(res, max(d, top), M_ROCK, 2.); }
  c = l - vec3(WALL, 1.0, 0); put(res, max(min(sdBox(c, vec3(.125, 1.05, .15)), sdBox(vec3(c.x, abs(c.y) - .94, c.z), vec3(.15, .06, .19))), top), M_ROCK, 2.);
  float d = sdBox(q - vec3(-1.98, 1.41, -.95), vec3(.50, .07, 3.95)); vec3 m = q - vec3(-1.53, 1.54, 0); float k = clamp(floor(m.z/.35 + .5), -13., 8.); m.z -= .35*k; d = min(d, sdBox(m, vec3(.045, .075, .09))); put(res, max(d, top), M_ROCK, 3.);
}

// ---- The far end: altar, idol and the rain god ---------------------------------
void idol(inout vec3 res, vec3 l, float z){                                                      // seated, hands on knees, grinning
  if (z < .02) return; l /= z; vec3 m = vec3(abs(l.x), l.yz); float d = min(sdBox(l - vec3(0, .008, 0), vec3(.036, .008, .030)), egg(l - vec3(0, .045, -.004), vec3(.026, .034, .021)));
  d = smin(d, egg(l - vec3(0, .092, .002), vec3(.029, .030, .025)), .008); d = min(d, sdCapsule(m, vec3(.014, .022, .010), vec3(.024, .048, .024), .010, .009)); d = min(d, sdCapsule(m, vec3(.028, .062, 0), vec3(.026, .046, .026), .0075, .006)); d = min(d, sdBox(l - vec3(0, .120, -.004), vec3(.034, .008, .016))); d = min(d, sdCapsule(m, vec3(.033, .090, .0), vec3(.036, .078, .0), .008, .006));
  put(res, d*.86*z, M_GOLD, 0.); put(res, (length(m - vec3(.011, .097, .024)) - .0062)*z, M_JADE, 1.);
}
float face(vec3 l){                                                                              // a rain god: goggle eyes, long nose, fangs. About 1 wide.
  vec3 m = vec3(abs(l.x), l.yz); float d = sdBox(l, vec3(.42, .38, .10)) - .04; d = min(d, max(abs(length(m.xy - vec2(.19, .12)) - .105) - .030, abs(l.z - .12) - .07)); d = min(d, sdCapsule(l, vec3(0, .14, .12), vec3(0, -.08, .26), .060, .050));
  d = min(d, sdCapsule(m, vec3(.10, .29, .13), vec3(.34, .26, .12), .040, .030)); d = max(d, -sdBox(l - vec3(0, -.22, .16), vec3(.22, .075, .12))); d = min(d, sdCapsule(m, vec3(.10, -.14, .14), vec3(.09, -.26, .15), .030, .008)); return min(d, sdBox(m - vec3(.45, -.02, .04), vec3(.05, .13, .06)));
}
void altar(inout vec3 res, vec3 q){
  own(res, O_ALTAR, 0.);
  if (gBuilt < 2.6 || far(res, sdBox(q - vec3(0, 1.95, -5.05), vec3(1.05, 1.20, 1.15)), .08)) return;
  vec3 l = (q - ALTAR)/ALTAR_S; put(res, (min(sdBox(l - vec3(0, .03, 0), vec3(.19, .03, .17)), min(sdBox(l - vec3(0, .085, 0), vec3(.145, .035, .13)), sdBox(l - vec3(0, .14, 0), vec3(.105, .025, .095)))) - .004)*ALTAR_S, M_MASK, 0.);
  own(res, O_SANDBAG, 0.); if (gBag > .02) put(res, egg(l - vec3(0, .187, 0), vec3(.034, .028, .032))*gBag*ALTAR_S, M_CLOTH, 1.);
  own(res, O_STONE_FACE, 0.); l = (q - vec3(0, 2.18, -5.5))/1.55; put(res, face(l)*.90*1.55, M_MASK, 1.); put(res, (length(vec3(abs(l.x) - .19, l.y - .12, l.z - .13)) - .062)*1.55, M_JADE, 2.);
  own(res, O_BRAZIER, sign(q.x)); l = vec3(abs(q.x) - .90, q.y - .80, q.z + 4.12); float r = length(l.xz); put(res, min(max(r - .035 - .25*l.y*l.y, abs(l.y - .13) - .13)*.85, max(abs(length(l - vec3(0, .37, 0)) - .125) - .012, l.y - .33)), M_BRONZE, 0.);      // braziers
}

// ---- The chasm --------------------------------------------------------------------
void pit(inout vec3 res, vec3 q){
  if (far(res, sdBox(q - vec3(.20, -1.22, -1.6), vec3(1.28, .36, .92)), .08)) return;
  if (gPit > .02){ vec3 v = q - vec3(-.05, DEEP, -2.36); vec2 c = vec2(clamp(floor(v.x/.17 + .5), 0., 8.), clamp(floor(v.z/.19 + .5), 0., 8.)); v.xz -= vec2(.17, .19)*c; own(res, O_SPIKE, c.x + 20.*c.y); float H = (.30 + .10*h21(c + 3.))*gPit; put(res, sdCapsule(v, vec3(0, -.02, 0), vec3(.016*sin(c.y*4.), H, 0), .028, .0025), M_SPIKE, 0.); }
  if (gHome > .02) for (int i = 0; i < 6; i++){ own(res, O_SNAKE, float(i));                                                  // why did it have to be
    float f = float(i), w = f*1.9 + .10*sin(gT*.23 + f); vec3 l = facing(q, vec4(-.50 + .24*sin(f*2.7), DEEP, -2.28 + .27*f, w)); if (length(l - vec3(0, .10, 0)) - .42 > res.x) continue; l /= 1.7*gHome; float x = clamp(l.z, -.17, .13), wv = .030*sin(x*24. - gT*2.2 + f), r = .0145*smoothstep(-.19, -.05, x) + .004;
    float d = length(vec3(l.x - wv, l.y - .016, l.z - x))*.78 - r*.78; vec3 a = vec3(.030*sin(.13*24. - gT*2.2 + f), .016, .13), b = vec3(.02*sin(gT*.9 + f*2.), .075 + .035*step(2.5, mod(f*3., 5.)), .150), c = b + vec3(.012*sin(gT*1.3 + f), .012, .045); d = min(d, min(sdCapsule(l, a, b, .0165, .013), sdCapsule(l, b, c, .0135, .0115))); put(res, d*1.7*gHome, M_SNAKE, mod(f, 5.) + clamp((l.z + .2)*2.5, 0., .99)); }
  own(res, O_SKELETON, 0.); float g = smoothstep(4.86, 4.90, gAge); if (g > .02){ vec3 l = (q - vec3(.10, -1.30, -1.66))/(1.7*g); float d = min(egg(l - vec3(0, .050, 0), vec3(.030, .032, .034)), sdCapsule(l, vec3(0, .03, 0), vec3(-.02, -.06, -.05), .008, .008)); d = min(d, max(max(abs(length(l.xz + vec2(.012, .03)) - .032) - .005, abs(fract((l.y + .06)*42.) - .5)/42. - .006), abs(l.y + .02) - .045)*.8); put(res, d*1.7*g*.8, M_BONE, 0.); }
}
void bridge(inout vec3 res, vec3 q){                                                             // two halves that meet in the middle, until they do not
  own(res, O_ROPE_BRIDGE, 0.);
  if (gBuilt < 2.2 || far(res, sdBox(q - vec3(0, -.36, -1.6), vec3(.24, .76, 1.12)), .08)) return;
  for (int i = 0; i < 2; i++){
    float s = i == 0 ? 1. : -1.; vec3 l = vec3(q.x, q.y + .01, 0.); l = vec3(s*(-q.z + (i == 0 ? -.70 : -2.50)), q.y + .008, q.x); float a = -.139 - gBridge*(1.34 + .10*sin(gT*1.7 + s)*exp(-6.*max(gAge - 6.25, 0.))), c = cos(a), n = sin(a); l.xy = vec2(c*l.x + n*l.y, c*l.y - n*l.x);
    float L = .905, N = floor(l.x/.075 + .5), x = clamp(N*.075, .03, L - .02), m = abs(l.z), k = clamp(l.x/L, 0., 1.), sag = .17 + .05*(1. - 3.2*k*(1. - k)); put(res, sdBox(l - vec3(x, 0, 0), vec3(.028, .007, .135))*.95, M_PLANK, N);
    float X = l.x - clamp(l.x, 0., L), d = length(vec3(X, l.y, m - .130)) - .008; d = min(d, length(vec3(X, l.y - sag, m - .150)) - .009); vec3 v = l; v.x -= clamp(floor(l.x/.15 + .5)*.15, 0., L); d = min(d, length(vec3(v.x, l.y - clamp(l.y, 0., .19), m - .142)) - .005); put(res, d*.86, M_ROPE, 0.); }
  put(res, length(vec3(abs(q.x) - .165, max(abs(q.y - .10) - .15, 0.), abs(q.z + 1.6) - .945)) - .024, M_PLANK, 40.);
}
float spider(vec3 l, float ph){                                                                  // about .5 across, y up, z forward
  float d = min(egg(l - vec3(0, .105, -.110), vec3(.080, .072, .098)), egg(l - vec3(0, .085, .030), vec3(.052, .040, .060))); vec3 m = vec3(abs(l.x), l.yz); d = min(d, sdCapsule(m, vec3(.018, .075, .080), vec3(.014, .035, .100), .013, .005));
  for (int i = 0; i < 4; i++){ float f = float(i), s = .018*sin(ph + f*2.4 + 1.6*sign(l.x)); vec3 k = vec3(.135, .165 - .010*f, .110 - .085*f + s), t = vec3(.235 - .02*abs(f - 1.5), .004 + max(s, 0.), .185 - .135*f + s*1.6); d = min(d, min(sdCapsule(m, vec3(.035, .085, .055 - .025*f), k, .013, .011), sdCapsule(m, k, t, .011, .0045))); } return d;
}
void lurker(inout vec3 res, vec3 q){                                                             // comes down on its thread beside the bridge
  own(res, O_GIANT_SPIDER, 0.);
  if (gHome < .02) return; vec3 c = vec3(-.86, 1.02 + .42*sin(gT*.19), -1.30); float th = length(q.xz - c.xz) - .004; put(res, max(th, max(c.y - q.y, q.y - 3.4)), M_EGG, 5.); if (far(res, length(q - c) - .50, .08)) return;
  vec3 l = q - c; float a = .5*sin(gT*.13), k = cos(a), s = sin(a); l.xz = vec2(k*l.x - s*l.z, s*l.x + k*l.z); l = vec3(l.x, l.z, -l.y)/(1.25*gHome); l.y += .09; put(res, (spider(l, gT*1.6) - .0025*sin(l.x*140.)*sin(l.y*150.)*sin(l.z*140.))*.86*1.25*gHome, M_SPIDER, 0.);      // head down
  vec3 m = vec3(abs(abs(l.x) - .018) - .009, l.y - .108, l.z - .078); put(res, (length(m) - .0085)*1.25*gHome, M_SPIDER, 1.);
}
void croc(inout vec3 res, vec3 q){
  own(res, O_CROCODILE, 0.);
  if (gHome < .02) return; float w = gT*.07; vec4 at = loop_(w, vec2(-1.68, -1.6), vec2(.34, .42), POOL_Y - .012); vec3 l = facing(q, at); if (far(res, length(l) - .44, .05)) return; l /= 1.6; vec3 m = vec3(abs(l.x), l.yz); float d = min(egg(l - vec3(0, 0, .02), vec3(.040, .022, .060)), sdCapsule(l, vec3(0, 0, .06), vec3(0, -.002, .150), .024, .014)); d = min(d, egg(l - vec3(0, -.010, -.11), vec3(.050, .026, .100))); d = min(d, length(m - vec3(.020, .020, .040)) - .013); put(res, (d - .002*sin(l.x*120.)*sin(l.z*110.))*.85*1.6*gHome, M_CROC, m.y > .022 && l.z > .03 && l.z < .055 ? 1. : 0.);
}

// ---- The near hall: masks that spit darts, webs, what grows in the light --------------
void darts(inout vec3 res, vec3 q){
  own(res, O_STONE_MASK, sign(q.z - 1.2));
  if (gBuilt < 1.4 || far(res, sdBox(q - vec3(.55, .72, 1.2), vec3(1.92, .24, 1.0)), .08)) return;
  float s = q.z > 1.2 ? 1. : -1.; vec3 l = vec3(-(q.z - 1.2 - .70*s), q.y - .74, WALL - q.x)/.46; put(res, face(l)*.90*.46, M_MASK, 2.);
  if (gDarts > .02 && gCoarse < .5) for (int i = 0; i < 2; i++){ own(res, O_DART, float(i) + 2.*step(1.2, q.z)); float f = float(i), x = 2.25 - 3.5*fract(gT*1.05 + f*.5 + .3*s); vec3 v = q - vec3(x, .66 - .04*f, 1.2 + (.66 + .10*f)*s); put(res, min(sdCapsule(v, vec3(-.09, 0, 0), vec3(.09, 0, 0), .0045, .0060), egg(v - vec3(.08, 0, 0), vec3(.034, .018, .018)))*gDarts, M_DART, 0.); }
}
void nest(inout vec3 res, vec3 q){                                                               // behind the web, under the gallery
  if (gHome < .02 || far(res, sdBox(q - vec3(-2.03, .46, 1.90), vec3(.50, .50, .60)), .08)) return;
  for (int i = 0; i < 4; i++){ own(res, O_EGG_SAC, float(i)); float f = float(i); vec3 v = q - vec3(-2.24 + .10*sin(f*2.1), .07 + .10*f*step(f, 2.), 2.10 + .13*cos(f*2.7)); put(res, (length(v) - .105 + .007*sin(v.x*50.)*sin(v.y*53.)*sin(v.z*50.))*.75*gHome, M_EGG, f); }
  own(res, O_COCOON, 0.); vec3 l = q - vec3(-2.12, .36, 1.58); put(res, (egg(l, vec3(.085, .215, .082)) - .005*sin(l.y*66. + 6.*atan(l.z, l.x)))*.72*gHome, M_EGG, 5.);        // somebody was here before
  own(res, O_SPIDER, 10.); l = q - WEB - vec3(.03, 0, 0); l = vec3(l.z, l.x, l.y); put(res, spider(l/.62, gT*.7)*.86*.62*gHome, M_SPIDER, 2.);
}
void crawlers(inout vec3 res, vec3 q){                                                           // small ones on the walls and the floor
  if (gHome < .02 || gCoarse > .5) return;
  for (int i = 0; i < 4; i++){ own(res, O_SPIDER, float(i)); float f = float(i), w = gT*.14 + f*2.; vec3 c = i < 2 ? vec3(WALL, .55 + .9*f + .15*sin(w*1.7), .5 + .25*cos(w)) : vec3(-.9 + 1.7*(f - 2.) + .3*sin(w), 0., 1.7 - .9*(f - 2.) + .3*cos(w)); vec3 l = q - c; if (length(l) - .16 > res.x) continue; float a = i < 2 ? w*1.4 : w + 1.57 ; l = i < 2 ? vec3(l.z, -l.x, l.y) : l; l = vec3(cos(a)*l.x - sin(a)*l.z, l.y, sin(a)*l.x + cos(a)*l.z)/.40; put(res, spider(l, gT*9.)*.36*gHome, M_SPIDER, 2.); }
}
const float BUSH = .30;
void plants(inout vec3 res, vec3 q){                                                              // one fern per cell, where the light falls
  if (gWild < .02 || far(res, sdBox(q - vec3(.2, .15, -.10), vec3(1.30, .17, .60)), .06)) return;
  vec2 c = floor(q.xz/BUSH), e = abs(q.xz - (c + .5)*BUSH), r2 = h22(c + 7.); float wall = .5*BUSH - max(e.x, e.y) + .010; if (wall < res.x && gFree < .5) res = vec3(wall, 0., 0.);
  float k = h21(c + 3.), z = smoothstep(0., .25, gWild*.85 - k); vec2 m = (c + .5)*BUSH + (r2 - .5)*.03; if (z < .05 || abs(m.x) < .28 || m.x > 1.34 || m.x < -.95 || m.y < -.54 || m.y > .34) return;
  own(res, O_FERN, c.x + 257.*c.y); z *= 1.05*(.55 + .45*r2.x); vec3 l = (q - vec3(m.x, 0., m.y))/z; float n = 6. + floor(k*5.), a = atan(l.z, l.x) + k*30., s = a - TAU/n*floor(a/(TAU/n) + .5), r = length(l.xz), H = .10 + .13*r2.y; vec2 v = vec2(r*cos(s), r*sin(s));
  float t = clamp(v.x/.105, 0., 1.), y = H*sin(t*2.3), w = (.020 + .010*r2.x)*sqrt(max(t*(1.02 - t)*4., 0.) + .02); put(res, max(max(abs(l.y - y) - .004, abs(v.y) - w), v.x - .105)*.32*z, M_LEAF, k);
}
void roots(inout vec3 res, vec3 q){                                                               // the forest reaches in through the roof
  own(res, O_ROOTS, 0.);
  if (gWild < .02) return; float g = gWild;
  if (!far(res, sdBox(q - vec3(HOLE.x, 2.55, HOLE.y), vec3(.85, .98, .85)), .10)){
    float d = 1e3; for (int i = 0; i < 6; i++){ float f = float(i), w = f*1.047 + .4, L = (.75 + .75*h11(f + 2.))*g, s = .05*sin(gT*.5 + f); vec3 A = vec3(HOLE.x + .46*cos(w), 3.50, HOLE.y + .52*sin(w)), B = A + vec3(.10*cos(w), -.45*L, .10*sin(w)), C = A + vec3(.02*cos(w) + s, -L, .02*sin(w) + s*.6); d = min(d, smin(sdCapsule(q, A, B, .055*g, .036*g), sdCapsule(q, B, C, .036*g, .008*g), .02)); } put(res, d*.92, M_TRUNK, 9.); }
  if (far(res, sdBox(q - vec3(-1.45, 1.18, -.95), vec3(.09, .42, 3.95)), .06)) return;             // vines over the edge of the gallery
  float n = clamp(floor(q.z/.31 + .5), -15., 9.); for (int i = -1; i < 2; i++){ float k = n + float(i), h = h11(k + 40.); if (h > .62 || abs(k + 3.) > 12.5) continue; float z0 = k*.31 + .12*(h11(k + 9.) - .5), L = (.18 + .55*h11(k + 3.))*g, y = clamp(q.y, 1.48 - L, 1.49), v = 1.48 - y;
    own(res, O_VINE, k); vec3 l = q - vec3(-1.455 + .010*sin(gT*.8 + k)*v, y, z0 + .030*sin(v*9. + k)); put(res, (length(l) - .0095*(1.1 - .6*v/max(L, .01)))*.80, M_VINE, 0.);
    float V = 1.48 - q.y, c = clamp(floor(V/.06), 1., max(floor(L/.06), 1.)), a = c*2.4 + k; if (gCoarse < .5){ vec3 u = vec3(l.x - .008, V - (c + .5)*.06, l.z - .022*cos(a)); put(res, egg(u, vec3(.008, .016, .026)*g)*.70, M_LEAF, h); } }
}

// ---- The tomb nobody finds --------------------------------------------------------
void tomb(inout vec3 res, vec3 q){
  own(res, O_STONE_DOOR, 0.);
  if (gBuilt < 1.4) return; float in_ = smoothstep(.95, 1.05, gAge);
  put(res, sdBox(q - vec3(-2.58, .43 - .90*clamp(gTomb, 0., 1.), .60), vec3(.055, .445, .43)), M_MASK, 8.);          // the stone sinks into the floor
  if (in_ < .02 || far(res, sdBox(q - vec3(-3.46, .40, .60), vec3(.66, .42, .78)), .08)) return;
  own(res, O_SARCOPHAGUS, 0.); vec3 l = vec3(-(q.z - TOMB.z), q.y, q.x - TOMB.x)/1.3; put(res, (sdBox(l - vec3(0, .075, 0), vec3(.27, .075, .115)) - .004)*1.3, M_MASK, 6.); put(res, (sdBox(l - vec3(0, .172, 0), vec3(.29, .016, .130)) - .004)*1.3, M_MASK, 7.);
  vec3 v = l - vec3(0, .205, 0); put(res, min(egg(v - vec3(-.20, .006, 0), vec3(.030, .030, .036)), min(egg(v - vec3(-.07, -.006, 0), vec3(.110, .026, .052)), egg(v - vec3(.12, -.008, 0), vec3(.120, .020, .036))))*1.3*in_, M_JADE, 0.);      // jade mask and jade body
  own(res, O_TREASURE, 0.); float d = (length((l - vec3(.40, -.03, .02))*vec3(1., 1.5, 1.)) - .150)*.66; d = min(d, (length((l - vec3(-.41, -.05, -.02))*vec3(1., 1.4, 1.)) - .165)*.7); d -= .008*sin(l.x*95.)*sin(l.y*90.)*sin(l.z*92.) + .004*sin(l.x*170. + 1.)*sin(l.z*165.); put(res, d*.50*1.3, M_GOLD, 1.);
  for (int i = 0; i < 3; i++){ own(res, O_POT, float(i)); float f = float(i); vec3 u = l - vec3(.18 + .11*f, .055, .27 - .05*f*f); float r = length(u.xz), y = u.y/(1.05 - .15*f); put(res, max(abs(r - .040 - .014*cos(y*32.)) - .005, abs(y) - .055)*.80*1.3, M_POT, f); }
  idol(res, l - vec3(-.40, .068, .0), 1.4*in_*1.0);
}

// ---- The boulder and the stones ------------------------------------------------------
void boulder(inout vec3 res, vec3 q){
  own(res, O_ROLLING_STONE, 0.);
  if (gBuilt < 2.) return; vec3 l = q - gBall.xyz; if (!far(res, length(l) - BALL - .02, .08)){ float a = gBall.w; l.yz = vec2(cos(a)*l.y + sin(a)*l.z, cos(a)*l.z - sin(a)*l.y); put(res, (length(l) - BALL + .014 - .014*sin(l.x*12. + 1.)*sin(l.y*13.)*sin(l.z*11.5))*.86, M_BOULDER, 0.); }
  own(res, O_STONE_DOOR, 1.); put(res, sdBox(q - vec3(1.955, .60 - 1.24*gDoor, -2.66), vec3(.50, .62, .07)), M_MASK, 8.);          // a wall across the lane, until the idol is gone
  if (gBroken > .02) for (int i = 0; i < 6; i++){ own(res, O_RUBBLE, float(i)); float f = float(i), k = clamp(gBroken*1.6 - .10*f, 0., 1.); vec3 c = i < 3 ? vec3(.45 - .45*f, mix(3.4, DEEP + .10, k*k), -1.05 - .5*f) : vec3(-1.0 + .55*(f - 3.), mix(3.4, .06, k*k), -.42 + .30*sin(f*4.)); vec3 l = facing(q, vec4(c, f*1.3 + k)); put(res, sdBox(l, vec3(.12 + .04*sin(f*3.), .085, .11)*k), M_MASK, 9.); }
}

// ---- People ------------------------------------------------------------------------------
// About .21 tall before scaling, z forward. id: tens tell who, units which part.
void person(inout vec3 res, vec3 q, vec4 at, float z, float who, float lift){
  if (z < .02) return; vec3 l = facing(q, at); if (far(res, length(l - FOLK*vec3(0, .123, 0)) - FOLK*.177, .05)) return; z *= FOLK; l /= z;
  float s = sin((at.x - at.y + at.z)*21.)*.8, g = sign(l.x); vec3 m = vec3(abs(l.x), l.yz);
  float d = min(sdCapsule(m, vec3(.013, .092, 0), vec3(.015, .050, .020*s*g + .008), .0125, .0105), sdCapsule(m, vec3(.015, .050, .020*s*g + .008), vec3(.015, .008, .034*s*g), .0105, .0085)); put(res, d*.92*z, M_FOLK, who*10. + 2.);
  d = smin(sdCapsule(l, vec3(0, .095, 0), vec3(0, .148, .004), .0205, .0235), sdCapsule(m, vec3(.010, .150, .002), vec3(.027, .146, .002), .014, .011), .01); put(res, d*z, M_FOLK, who*10. + 1.);
  vec3 a = vec3(.034, .142, 0), b = lift > .5 ? vec3(.034, .190, .020) : vec3(.041, .108, -.020*s*g + .008), c = lift > .5 ? vec3(.016, .245, .010) : vec3(.036, .088, -.034*s*g + .028); if (who < .5 && l.x > 0.){ b = vec3(.044, .128, .030); c = vec3(.040, .158, .058); }
  put(res, min(sdCapsule(m, a, b, .0098, .0085), sdCapsule(m, b, c, .0085, .0070))*z, M_FOLK, who*10. + 1.); d = min(length(l - vec3(0, .189, .005)) - .0195, sdCapsule(l, vec3(0, .160, .002), vec3(0, .18, .004), .009, .009)); put(res, d*z, M_FOLK, who*10.);
  if (who < .5 || who > 2.5){ float r = length(l.xz - vec2(0, .005)); d = min(max(r - .038, abs(l.y - .199 - 1.6*l.x*l.x) - .0022), max(r - .0205, abs(l.y - .210) - .013))*.85; put(res, d*z, M_FOLK, who*10. + 3.); put(res, sdBox(l - vec3(-.030, .098, .004), vec3(.007, .016, .018))*z, M_FOLK, who*10. + 3.); }
  else if (who > 1.5){ float w = atan(l.x, l.y - .195), n = floor(w/.36 + .5), e = w - .36*n, r = length(vec2(l.x, l.y - .195)); vec2 v = r*vec2(sin(e), cos(e)); d = max(length((v - vec2(0, .046))*vec2(1., .30)) - .0085, abs(l.z + .006) - .004)*.55; if (abs(n) < 4.) put(res, d*z, M_FOLK, who*10. + 5. + .1*abs(n)); }
  if (who < .5 || who > 2.5){ put(res, sdCapsule(l, vec3(.040, .150, .056), vec3(.044, .205, .066), .0045, .0055)*z, M_TORCH, 1.); }
}
void people(inout vec3 res, vec3 q){
  own(res, O_EXPLORER, 0.);
  person(res, q, gFolk[0], gKind.x, 0., 0.);
  float z = max(gKind.y, max(gKind.z, gKind.w)); if (z < .02) return;
  for (int i = 1; i < 5; i++){ own(res, O_PERSON, float(i)); if (gKind.w > .02 && i > 2) continue; float who = gKind.y > .02 ? 1. : gKind.z > .02 ? 2. : 3.; bool load = gKind.y > .02 && i < 4; person(res, q, gFolk[i], z, who, load || gKind.z > .02 && i == 1 && gAge < 1.9 ? 1. : 0.); if (load){ vec3 l = facing(q, gFolk[i]); put(res, sdBox(l - vec3(0, .472, .01), vec3(.105, .055, .08)*gKind.y) - .003, M_MASK, 9.); } }
}
void torches(inout vec3 res, vec3 q){
  if (gBuilt < 2.6 || gCoarse > .5) return;
  for (int i = 0; i < 4; i++){ own(res, O_TORCH, float(i)); vec4 a = TORCH[i]; vec3 l = q - a.xyz; if (length(l) - .19 > res.x) continue; l.x *= a.w > .5 ? 1. : -1.; put(res, min(sdCapsule(l, vec3(.06, -.15, 0), vec3(0, -.02, 0), .012, .017), max(length(l.xz) - .034, abs(l.y + .025) - .014)*.9), M_TORCH, 0.); }
}
void cat(inout vec3 res, vec3 q){                                                                 // a jaguar: prowls outside, sleeps on the altar in the end
  own(res, O_JAGUAR, 0.);
  float late = smoothstep(7.12, 7.2, gAge), z = max(late, smoothstep(3.05, 3.15, gAge)*(1. - smoothstep(3.90, 3.98, gAge))); if (z < .02) return; vec3 l = facing(q, gCat); if (far(res, length(l - vec3(0, .09, 0)) - .40, .05)) return; z *= 1.45; l /= z*(1. - .28*late);
  float s = sin(gT*3.2)*(1. - late), H = mix(.105, .045, late), g = sign(l.x); vec3 m = vec3(abs(l.x), l.yz); float d = smin(egg(l - vec3(0, H, .065), vec3(.040, .044, .068)), egg(l - vec3(0, H + .002, -.060), vec3(.038, .042, .072)), .03); d = smin(d, egg(l - vec3(0, H + mix(.030, .0, late), .150), vec3(.030, .028, .038)), .02); d = min(d, length(m - vec3(.020, H + mix(.058, .028, late), .145)) - .010); d = smin(d, sdCapsule(l, vec3(0, H + .02, -.12), vec3(.03*sin(gT*1.1), H + mix(.02, -.03, late), -.235), .011, .008), .01);
  if (late < .5){ d = smin(d, min(sdCapsule(m, vec3(.024, H, .080), vec3(.024, .010, .085 + .035*s*g), .017, .011), sdCapsule(m, vec3(.024, H, -.090), vec3(.024, .010, -.095 - .035*s*g), .019, .011)), .012); } else d = smin(d, min(sdCapsule(m, vec3(.028, .018, .10), vec3(.024, .012, .165), .014, .011), sdCapsule(m, vec3(.040, .022, -.08), vec3(.046, .012, -.02), .020, .012)), .012);
  put(res, d*.78*z*(1. - .28*late), M_CAT, 0.);
}
void bats(inout vec3 res, vec3 q){
  if (gHome < .02 || gCoarse > .5) return;
  for (int i = 0; i < 5; i++){ own(res, O_BAT, float(i)); float f = float(i), w = gT*(.42 + .05*f) + f*1.7; vec3 c = vec3(.72*sin(w), 2.62 + .16*sin(w*2.3 + f), -1.4 + 1.9*cos(w*.7 + f)), l = q - c; if (length(l) - .15 > res.x) continue; l = facing(l, vec4(0, 0, 0, w + 1.57))/1.6; vec3 m = vec3(abs(l.x), l.yz); float b = .7*sin(gT*13. + f*2.);
    float d = min(egg(l, vec3(.010, .010, .018)), max(max(abs(m.y - b*m.x) - .0022, abs(m.z + .25*m.x) - .024 + .16*abs(m.x - .035)), m.x - .072)*.70); put(res, d*1.6*gHome, M_BAT, 0.); }
}

// ---- f(x, y, z, t) -> distance, material, instance -------------------------
vec3 map(vec3 p){
  vec3 q = loc(p), res = vec3(1e3, 0., 0.);
  rock(res, q);
  own(res, 0., 0.);                             // the ground ends here
  altar(res, q);
  if (!far(res, sdBox(q - vec3(-.45, .1, -1.6), vec3(1.98, 3.4, 1.14)), .08)){
    pit(res, q);
    bridge(res, q);
    lurker(res, q);
    croc(res, q);
  }
  if (!far(res, -.75 - q.z, .08)){
    darts(res, q);
    nest(res, q);
    crawlers(res, q);
    plants(res, q);
  }
  tomb(res, q);
  roots(res, q);
  boulder(res, q);
  torches(res, q);
  people(res, q);
  own(res, O_GOLDEN_IDOL, 0.); if (length(q - gIdol.xyz - vec3(0, .09, 0)) - .16 < res.x) idol(res, q - gIdol.xyz, gIdol.w);
  cat(res, q);
  bats(res, q);
  return res;
}

// ---- Marching --------------------------------------------------------------
// Clip the ray to the capped cylinder that holds the temple. The camera is inside it.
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

// What rays() below found out about this pixel, for the shading that follows.
float gAO, gSun, gKeySh; vec4 gMirror;

// ---- Shading ---------------------------------------------------------------
vec3 backdrop(vec3 rd){                                                                        // steam over the jungle, seen through the holes
  float a = atan(rd.x, rd.z), tr = noise(vec2(a*6., 1.))*.6 + noise(vec2(a*15., 5.))*.4, y = smoothstep(-.35, .5, rd.y);
  vec3 day = mix(vec3(.20, .26, .12), vec3(.62, .78, .62), y)*(.78 + .4*smoothstep(.35, .65, tr)), dusk = mix(vec3(.62, .30, .13), vec3(.40, .26, .30), y);
  vec3 night = mix(vec3(.016, .022, .030), vec3(.030, .050, .092), y)*(.7 + .5*tr); day = mix(day, dusk, smoothstep(0., .45, gNight)); return mix(day*(1. - .35*gRain), night, smoothstep(.45, 1., gNight));
}
vec3 table(vec3 p, vec3 rd, float t){ return backdrop(rd); }                                      // there is no table in here
vec3 skyLight(){ return mix(vec3(.34, .42, .36), vec3(.060, .085, .16), gNight)*(1. - .15*gRain); }
float fire(int i){ return i < 4 ? gFireA[i] : gFireB[i - 4]; }
float flick(float k){ return .86 + .10*sin(gT*11. + k*5.)*sin(gT*7.3 + k*3.) + .06*sin(gT*23. + k); }
// How much of the sun gets to a point through the two holes in the roof. The rest is shadow, no ray needed.
float opening(vec3 q){
  vec3 L = loc(gL); vec2 u = q.xz + L.xz*(VAULT - q.y)/L.y; float o = 1. + .35*gBroken, e = .02 + .018*max(VAULT - q.y, 0.); vec2 a = abs(u - HOLE.xy) - HOLE.zw*o, b = abs(u - SHAFT.xy) - SHAFT.zw;
  return mix(1., max(smoothstep(e, -e, max(a.x, a.y)), smoothstep(e, -e, max(b.x, b.y))), gRoof);
}
struct Surf { vec3 col, glow; float spec, gloss; };
float crust(vec3 q, vec3 n, float f){ n = abs(n); n /= n.x + n.y + n.z; return noise(q.zy*f + 5.)*n.x + noise(q.xz*f)*n.y + noise(q.xy*f + 9.)*n.z; }
// Glyphs: one carved sign per cell. Returns how deep the line is.
float glyphs(vec2 u){
  vec2 c = floor(u), f = fract(u) - .5; float k = h21(c + 3.), j = h21(c + 17.), a = max(abs(f.x), abs(f.y)), l = smoothstep(.035, .0, abs(length(max(abs(f) - .24, 0.)) - .14)); vec2 e = f - vec2(.10*(k - .5), .06);
  l = max(l, smoothstep(.030, .0, abs(length(e*vec2(1., 1.2)) - .10 - .06*j))); l = max(l, k < .33 ? smoothstep(.03, .0, abs(f.y + .18))*step(abs(f.x), .26) : k < .66 ? smoothstep(.045, .02, length(vec2(abs(fract(f.x*6.) - .5)/6., f.y + .21)))*step(abs(f.x), .25) : smoothstep(.03, 0., abs(f.y - .5*abs(f.x) + .16))*step(abs(f.x), .28)); return l*step(a, .47);
}
vec3 blocks(vec2 u, float nz, out float gap){ float r = floor(u.y); u.x += .5*mod(r, 2.) + .3*h11(r); vec2 c = vec2(floor(u.x), r), f = abs(fract(u) - .5); gap = smoothstep(.41, .485, max(f.x, f.y + .02)); float k = h21(c + 5.); return mix(vec3(.31, .275, .21), vec3(.54, .49, .38), k*.6 + .4*nz)*(.66 + .6*nz)*(1. - .42*gap)*(1. - .25*step(.86, h21(c + 2.))); }
void stone(vec3 n, vec3 q, float id, inout Surf s){
  float nz = crust(q, n, 9.)*.55 + crust(q, n, 31.)*.45, gap; bool level = abs(n.y) > .6, side = abs(n.x) > abs(n.z); vec2 u = level ? q.xz : side ? q.zy : q.xy; vec3 c;
  bool hall = q.z > ENDS.x - .05 && q.z < ENDS.y + .05 && abs(q.x) < WALL + .05; float tiles = level && n.y > 0. && id < .5 && q.y > -.05 && q.z > -.7 && hall ? 1. : 0.;
  u += .012*vec2(noise(u*9.), noise(u*9. + 7.)); c = blocks(u*(id > 1.5 && id < 2.5 ? vec2(4.6, 5.) : vec2(2.1, 3.4)), nz, gap); c = mix(c, vec3(.52, .46, .35)*(.6 + .6*nz), .55*smoothstep(.50, .62, crust(q + 3., n, 2.3)));
  c *= vec3(.98, .88, .74);
  if (tiles > .5){                                                                               // do not step on the red ones
    vec2 g = q.xz*3.2, t = floor(g), f = abs(fract(g) - .5); float k = h21(t + 2.), line = smoothstep(.43, .475, max(f.x, f.y)); c = mix(vec3(.30, .26, .20), vec3(.44, .39, .30), k)*(.55 + .75*nz); c = mix(c, vec3(.34, .10, .055)*(.6 + .7*nz), .85*step(.66, k)); c *= 1. - .30*glyphs(g + .5)*step(.40, k); c *= 1. - .60*line; }
  float g = 0.;
  if (!level && hall && q.y > 0.){
    if (id < .5) g = glyphs(u*vec2(5.9, 5.88) + vec2(0, .24))*step(1.66, q.y)*step(q.y, 2.0);
    if (id > .5 && id < 1.5) g = glyphs(vec2(u.x*6.25 + .5, q.y*6.25)); if (id > 1.5 && id < 2.5) g = glyphs(vec2(side ? q.z*3.6 - .82 : q.x*3.6 + .69, q.y*3.6))*step(.16, q.y)*step(q.y, 1.18);
    vec3 paint = mix(vec3(.50, .11, .05), vec3(.08, .30, .31), id > .5 && id < 1.5 ? 0. : step(1.66, q.y)*step(q.y, 2.0)); c = mix(c, paint*(.65 + .6*nz), (id < .5 ? .60 : .75)*gFresh*(1. - g)*(1. - .5*gap)); }
  c *= 1. - .50*g;
  float lit = exp(-dot(q.xz - HOLE.xy, q.xz - HOLE.xy)*.22), moss = gWild*smoothstep(.46, .80, .22*n.y + .62*crust(q, n, 3.5) + .42*lit - .16*tiles); c = mix(c, mix(vec3(.040, .080, .018), vec3(.16, .23, .050), nz), clamp(moss, 0., .92));
  if (q.y < -.05){ c *= mix(vec3(1.), vec3(.55, .60, .56), smoothstep(-.2, -1.4, q.y)); float w = smoothstep(.12, .0, q.y - POOL_Y); s.spec = .25*w; s.gloss = 30.; c *= 1. - .4*w; }
  c *= .55 + .45*smoothstep(3.6, 2.4, q.y); s.col = c;                                          // twelve centuries of soot
}
Surf surface(vec4 hit, vec3 p, vec3 n){
  float m = hit.y, id = hit.z; vec3 q = loc(p), ln = loc(n); Surf s = Surf(vec3(.5), vec3(0), .03, 12.); float nz = crust(q, ln, 26.);
  if (m == M_ROCK) stone(ln, q, id, s);
  else if (m == M_MASK){ float gap; s.col = mix(vec3(.33, .29, .22), vec3(.52, .46, .35), nz)*(.8 + .3*crust(q, ln, 9.)); if (id == 7. || id == 8. || id == 0.) s.col *= 1. - .6*glyphs((abs(ln.y) > .7 ? q.xz : abs(ln.x) > .7 ? q.zy : q.xy)*(id == 8. ? 4.7 : 9.) + .1); s.col = mix(s.col, (id == 1. ? vec3(.12, .36, .34) : vec3(.60, .14, .06))*(.7 + .5*nz), .60*gFresh*step(id, 6.5)); s.col = mix(s.col, vec3(.09, .14, .035), .7*gWild*smoothstep(.50, .75, crust(q, ln, 6.) + .2*ln.y)); }
  else if (m == M_GOLD){ s.col = vec3(.80, .47, .085)*(id > .5 ? .45 + .8*nz : .75 + .4*nz); s.spec = 1.6; s.gloss = 40.; s.glow = vec3(1., .50, .08)*(id > .5 ? .018 : .045); if (id > .5 && nz > .74) s.col = vec3(.10, .55, .38); }
  else if (m == M_JADE){ s.col = vec3(.08, .46, .30)*(.75 + .5*nz); s.spec = 1.; s.gloss = 50.; if (id > 1.5) s.glow = vec3(1., .16, .03)*gEyes*2.4*flick(3.); if (id > .5 && id < 1.5) s.glow = vec3(.05, .5, .3)*.25; }
  else if (m == M_BONE) s.col = vec3(.80, .74, .60)*(.7 + .4*nz);
  else if (m == M_ROPE) s.col = vec3(.50, .38, .21)*(.7 + .5*sin(q.x*260. + q.y*200.)*.5);
  else if (m == M_PLANK) s.col = mix(vec3(.20, .125, .070), vec3(.38, .26, .15), h11(id + 3.))*(.65 + .6*noise(vec2(q.z*9., q.x*90.)));
  else if (m == M_SPIKE){ s.col = mix(vec3(.36, .27, .17), vec3(.62, .54, .40), smoothstep(-1.4, -1.1, q.y))*(.7 + .5*nz); s.col = mix(s.col, vec3(.30, .03, .02), .7*smoothstep(-1.25, -1.14, q.y)*step(.55, h11(floor(q.x*5.9) + 3.*floor(q.z*5.3)))); }
  else if (m == M_SNAKE){ float i = floor(id), k = fract(id); vec3 a = i == 0. ? vec3(.10, .10, .09) : i == 1. ? vec3(.72, .10, .04) : i == 2. ? vec3(.24, .36, .08) : i == 3. ? vec3(.50, .34, .13) : vec3(.12, .16, .07), b = i == 1. ? (fract(k*9.) < .75 ? vec3(.04) : vec3(.92, .80, .30)) : a*.35 + vec3(.28, .22, .06)*step(1.5, i); s.col = mix(a, b, i == 1. ? step(.5, fract(k*9.)) : smoothstep(.35, .6, abs(fract(k*13.) - .5)*2.)*.8); s.spec = .8; s.gloss = 35.; }
  else if (m == M_SPIDER){ s.col = id == 1. ? vec3(.9, .1, .05) : mix(vec3(.10, .062, .045), vec3(.46, .25, .13), nz*nz); if (id == 1.) s.glow = vec3(1., .12, .04)*.7; s.spec = .3; s.gloss = 20.; }
  else if (m == M_EGG) s.col = vec3(.72, .70, .62)*(.65 + .5*nz);
  else if (m == M_BOULDER){ s.col = mix(vec3(.27, .24, .19), vec3(.50, .45, .36), nz)*(.75 + .4*crust(q - gBall.xyz, ln, 4.)); }
  else if (m == M_LEAF) s.col = mix(vec3(.035, .13, .020), mix(vec3(.18, .38, .055), vec3(.34, .44, .07), step(.75, id)), nz*.8 + .1);
  else if (m == M_TRUNK) s.col = id == 9. ? mix(vec3(.30, .26, .20), vec3(.50, .45, .36), nz) : mix(vec3(.13, .095, .060), vec3(.34, .27, .19), noise(vec2(atan(q.z, q.x)*40., q.y*9.)));
  else if (m == M_FOLK){ float w = floor(id/10. + .01), k = id - 10.*w; s.col = k < .5 ? (w < .5 || w > 2.5 ? vec3(.72, .47, .32) : vec3(.46, .25, .14)) : k < 1.5 ? (w < .5 ? vec3(.40, .23, .115) : w < 1.5 ? vec3(.46, .25, .14) : w < 2.5 ? vec3(.86, .80, .66) : vec3(.62, .60, .52)) : k < 2.5 ? (w < .5 ? vec3(.46, .39, .27) : w < 2.5 ? vec3(.78, .70, .54) : vec3(.24, .20, .15)) : k < 4.5 ? (w < .5 ? vec3(.20, .115, .055) : vec3(.64, .58, .42)) : mix(vec3(.04, .42, .30), vec3(.80, .12, .06), step(.15, fract(k)*step(fract(k), .25))); }
  else if (m == M_DART) s.col = vec3(.62, .50, .30);
  else if (m == M_TORCH) s.col = vec3(.24, .15, .08);
  else if (m == M_CLOTH) s.col = id > .5 ? vec3(.58, .47, .30)*(.8 + .3*nz) : vec3(.60, .55, .41)*(.85 + .2*nz);
  else if (m == M_BRONZE){ s.col = mix(vec3(.20, .12, .05), vec3(.10, .22, .17), .6*nz); s.spec = .8; s.gloss = 24.; }
  else if (m == M_BAT) s.col = vec3(.075, .055, .050);
  else if (m == M_CAT){ vec3 l = facing(q, gCat); vec2 g = vec2(l.z, l.x*1.2 + l.y)*36., f = fract(g + .5*floor(g.yx*.0)) - .5; float r = length(f + .15*sin(floor(g) + 2.)); s.col = mix(vec3(.80, .50, .16), vec3(.90, .84, .70), smoothstep(-.2, -.8, ln.y)); s.col = mix(s.col, vec3(.06, .035, .02), smoothstep(.12, .05, abs(r - .24))); }
  else if (m == M_VINE) s.col = vec3(.15, .17, .065)*(.7 + .5*nz);
  else if (m == M_POT){ s.col = mix(vec3(.55, .25, .11), vec3(.16, .08, .05), step(.5, fract(q.y*22.))*step(.4, abs(fract(atan(q.z - .4, q.x + .7)*9.) - .5)*2.)); s.spec = .3; }
  else if (m == M_CROC){ s.col = id > .5 ? vec3(.85, .70, .10) : vec3(.13, .16, .075)*(.6 + .7*nz); s.spec = .7; s.gloss = 30.; }
  return s;
}

vec3 lamp(vec3 q, vec3 m, vec3 at, vec3 c, float soft){ vec3 d = at - q; float r = dot(d, d); return c*(.22 + .78*max(dot(m, d)*inversesqrt(r), 0.))/(r + soft); }
bool inTomb(vec3 q){ return q.x < -2.60 && q.y < 1.1 && q.y > -.1; }
// Fires, daylight falling in, and light thrown back by the patch the sun makes. Only gKey casts shadows.
vec3 localLight(vec3 p, vec3 n){
  vec3 lit = vec3(0), q = loc(p), m = loc(n), warm = vec3(1., .50, .17); float door = clamp(gTomb, 0., 1.);
  if (inTomb(q)){ lit += lamp(q, m, vec3(-3.05, .78, .60), vec3(1., .66, .22)*.17*(.35 + .65*gFresh + 1.1*smoothstep(7.56, 7.72, gAge)), .08); if (door < .01) return lit; }
  float reach = inTomb(q) ? door*.25 : 1.;
  for (int i = 0; i < 6; i++){ float f = fire(i); if (f < .01 || i == 5 && gKind.x + gKind.w < .001) continue; vec4 a = TORCH[i]; lit += lamp(q, m, a.xyz + vec3(a.w < .5 ? .10 : a.w < 1.5 ? -.10 : 0., .12, 0.), warm*(i > 3 ? .42 : .30)*f*flick(float(i))*reach, .05); }
  if (gKey.w > .001) lit += lamp(q, m, gKey.xyz + vec3(0, .03, 0), warm*gKey.w*flick(9.)*reach, .035)*mix(.12, 1., gKeySh);
  if (gKind.w > .02){ vec3 a = torchOf(gFolk[2]); lit += lamp(q, m, a, warm*.14*gKind.w*reach, .03); }
  vec3 L = loc(gL), sky = skyLight(); float day = gRoof*(1. - .4*gRain);
  lit += lamp(q, m, vec3(HOLE.x, 3.30, HOLE.y), sky*2.6*gRoof*(1. + .5*gBroken)*reach, .30);
  float run = min(4.4, 2.2/max(abs(L.x)/L.y, .01)); vec3 spot = vec3(HOLE.x, VAULT, HOLE.y) - L*min(run/max(L.y, .3), 4.6); lit += lamp(q, m, spot + L*.35, gLCol*vec3(.95, .86, .62)*.34*day*reach, .35);     // the bright patch
  float plug = 1. - smoothstep(6.70, 6.75, gAge); if (q.z > .5) lit += lamp(q, m, vec3(GATE.x, .50, 3.9), (sky*1.6 + gLCol*.10)*plug*gRoof*reach, .12)*(q.z > 3.4 ? 1. : smoothstep(-.25, .5, normalize(q - vec3(GATE.x, .5, 4.2)).z*-1.));
  if (gEyes > .02) lit += lamp(q, m, vec3(0, 2.3, -4.95), vec3(1., .14, .03)*.55*gEyes*flick(3.)*reach, .10);
  if (gIdol.w > .5) lit += lamp(q, m, gIdol.xyz + vec3(0, .10, .07), vec3(1., .62, .16)*.030, .03);
  if (!inTomb(q) && door > .01 && gAge > .98 && q.x < -1.) lit += lamp(q, m, vec3(-2.45, .45, .60), vec3(1., .62, .20)*.045*door*(1. + smoothstep(7.5, 7.7, gAge)), .05);      // gold, through the open door
  return lit;
}
bool isThin(float m){ return m == M_LEAF || m == M_CLOTH; }     // light shines through
vec3 shadeSolid(vec3 rd, vec4 hit, vec3 p, vec3 n){
  Surf s = surface(hit, p, n); vec3 q = loc(p); float raw = dot(n, gL), ndl = max(raw, 0.); bool thin = isThin(hit.y);
  float leafy = thin ? .50*max(-raw, 0.) + .15 : 0., ao = gAO, sh = gSun*opening(q); vec3 sun = gLCol*1.25, amb = skyLight()*mix(.95, .17 + .04*gFresh, gRoof) + vec3(.020, .015, .011)*gRoof;
  if (inTomb(q)) amb *= .5;
  vec3 near_ = localLight(p, n), lit = sun*(ndl + leafy*vec3(.9, 1.2, .5))*sh + amb*(.65 + .35*n.y)*ao + near_*(.35 + .65*ao);
  return s.col*lit + sun*s.spec*pow(max(dot(n, normalize(gL - rd)), 0.), s.gloss)*sh + s.spec*(near_*.55)*(.06 + .5*pow(1. - max(dot(n, -rd), 0.), 3.))*ao*mix(vec3(1.), s.col*4., step(1.2, s.spec)) + s.glow;
}
// map() has no water, so nothing calls this. The frame needs the name.
vec3 shadeWater(vec3 rd, vec3 p, out vec3 n){ n = vec3(0, 1, 0); return vec3(0); }

// ---- Air --------------------------------------------------------------------
float gFlake = 0.;                                      // rain in front of this pixel
// It rains through the hole in the roof: three sheets of streaks inside the opening.
vec3 weather(vec3 col, vec3 ro, vec3 rd, vec3 right, vec3 up, vec3 fwd, float dist, vec2 lim, float tHit, float px){
  if (gRain <= 0.) return col; vec3 o = loc(ro), v = loc(rd); bool side = abs(v.x) > abs(v.z); float a = 0.;
  for (int i = 0; i < 9; i++){
    float f = float(i), k = (f - 4.)*.105, t = side ? (HOLE.x + k*.84 - o.x)/v.x : (HOLE.y + k - o.z)/v.z; if (t < .05 || t > tHit) continue; vec3 q = o + v*t; float x = side ? q.z - HOLE.y : q.x - HOLE.x, in_ = step(abs(x), side ? HOLE.w : HOLE.z)*step(q.y, VAULT + .3);
    vec2 g = vec2(x, q.y + gT*(3.4 + .1*f))*vec2(17., 2.2) + f*17.3; g.y += 7.*h11(floor(g.x) + f*5.); vec2 c = floor(g); float h = h21(c + f*31.), w = max(.055, .55*17.*px*t); vec2 u = fract(g) - vec2(.2 + .6*h21(c + 3.), .5);
    a += .42*sqrt(.055/w)*smoothstep(h, h + .1, gRain*.42)*smoothstep(1.64*w, .36*w, abs(u.x))*smoothstep(.42, .1, abs(u.y))*in_;
  }
  gFlake = a; return mix(col, vec3(.68, .78, .80)*mix(vec3(1.), vec3(.30, .38, .52), gNight), min(a, 1.)*.8);
}

// The black water at the bottom: a flat skin over the hollow, with one short mirror ray.
bool skin(vec3 ro, vec3 rd, float tHit, out vec3 p, out vec3 n, out vec3 r){
  float t = (POOL_Y - ro.y)/rd.y; p = n = r = vec3(0); if (rd.y > 0. || t < 0. || t > tHit) return false; p = ro + rd*t; vec3 q = loc(p); if (q.x > POOL_X || q.x < PIT.x || q.z < PIT.z || q.z > PIT.w) return false;
  vec2 g = .010*vec2(sin(9.*q.x + 5.*q.z + gT*1.1), cos(8.*q.z - 6.*q.x + gT*.9)); vec2 d = q.xz - vec2(-1.68, -1.6) - vec2(.34, .42)*vec2(cos(gT*.07), sin(gT*.07)); float cr = length(d) + 1e-4; g += d/cr*.05*sin(cr*40. - gT*3.)*exp(-cr*6.)*gHome;
  n = normalize(wor(vec3(-g.x, 1., -g.y))); r = reflect(rd, n); r.y = abs(r.y); return true;
}
vec3 puddle(vec3 col, vec3 ro, vec3 rd, float tHit, vec3 p, vec3 n, vec3 r){
  float t = (POOL_Y - ro.y)/rd.y; vec3 sky = vec3(.010); float fr = .04 + .96*pow(1. - max(dot(n, -rd), 0.), 5.); vec4 h = gMirror;
  if (h.x > 0.){ vec3 y = p + n*.01 + r*h.x, m = normalize(vec3(-r.x, .3, -r.z)); Surf s = surface(h, y, m); sky = s.col*(localLight(y, m) + gLCol*opening(loc(y))*.5 + .015) + s.glow; }
  vec3 through = exp(-(tHit - t)*vec3(5.0, 2.6, 3.0)), here = localLight(p, vec3(0, 1, 0)); col = col*through + vec3(.012, .050, .040)*here*(1. - through);
  return mix(col, sky, min(fr*1.8 + .16, .95));
}
// A slanting shaft of light. In coordinates that lean with the sun it is a box, so this is exact.
float shaft(vec3 o, vec3 v, vec3 L, vec4 h, float tHit, out float t0){
  vec2 k = L.xz/L.y, a = o.xz + k*(VAULT - o.y) - h.xy, b = v.xz - k*v.y; b += step(abs(b), vec2(1e-4))*2e-4; vec2 p = (-h.zw - a)/b, q = (h.zw - a)/b, lo = min(p, q), hi = max(p, q); float y0 = (-1.6 - o.y)/v.y, y1 = (VAULT + .3 - o.y)/v.y;
  t0 = max(max(max(lo.x, lo.y), min(y0, y1)), 0.); return max(min(min(min(hi.x, hi.y), max(y0, y1)), tHit) - t0, 0.);
}
// Flames, shafts of light, dust that shakes loose, and the spider's curtain.
vec3 glowing(vec3 col, vec3 ro, vec3 rd, float tHit, float jitter, float px){
  vec3 o = loc(ro), v = loc(rd), L = loc(gL); float t0;
  col = mix(col, vec3(.030, .026, .020)*(.4 + dot(gFireA + gFireB, vec4(.3))) + skyLight()*.045, (1. - exp(-.030*min(tHit, 12.)))*gRoof);
  for (int i = 0; i < 2; i++){ vec4 h = i == 0 ? HOLE*vec4(1., 1., vec2(1. + .35*gBroken)) : SHAFT; float len = shaft(o, v, L, h, tHit, t0); if (len < .001) continue; vec3 c = o + v*(t0 + .5*len);
    col += gLCol*gRoof*(1. - exp(-len*(i == 0 ? .24 : .8)))*(i == 0 ? .30 : .42)*(1. - .62*gNight)*smoothstep(.0, 2.2, t0 + .5*len)*(.62 + .55*noise(vec2(c.x*5. + gT*.10, c.y*3.5 - gT*.13 + c.z*4.)) + .25*noise(vec2(c.z*17. - gT*.2, c.y*13. + gT*.1)))*smoothstep(-1.8, .6, c.y); }
  for (int i = 0; i < 9; i++){
    float f = i < 6 ? fire(i) : i == 6 ? gKind.x : gKind.w; if (f < .02) continue; vec3 c = i < 4 ? TORCH[i].xyz : i < 6 ? TORCH[i].xyz - vec3(0, .06, 0) : torchOf(gFolk[i - 6]);
    vec3 d = c + vec3(0, .03, 0) - o; float t = dot(d, v); if (t < .02 || t > tHit + .03) continue; vec3 e = o + v*t - c; float side = length(e.xz), y = e.y, z = i < 4 ? 1.9 : i < 6 ? 3.0 : 1.35; y /= z; side /= z;
    float k = float(i), wd = .019*smoothstep(-.012, .012, y)*smoothstep(.085 + .012*sin(gT*9. + k*2.), .01, y), lick = side + .30*wd*sin(y*90. - gT*13. + k*3.)*smoothstep(0., .05, y); col += f*(vec3(2.2, .95, .24)*smoothstep(wd, wd*.35, lick)*step(.0005, wd) + vec3(1., .42, .10)*.0011*flick(k)/(side*side + y*y + .006)); }
  if (gQuake > .01) for (int i = 0; i < 18; i++){ float f = float(i), k = fract(gT*.55 + f*.37), n = floor(gT*.55 + f*.37); vec3 c = vec3(-1.6 + 3.4*h11(f + n), 2.7 - 2.7*k*k, -4.6 + 7.4*h11(f*3. + n + 5.)); vec3 d = c - o; float t = dot(d, v), R = .05 + .20*k; if (t > 0. && t < tHit + R) col = mix(col, vec3(.40, .33, .24)*(gLCol*.05 + skyLight()*.3 + .10), gQuake*.42*(1. - k)*exp(-(dot(d, d) - t*t)/(R*R)*2.)*smoothstep(.2, .9, t)); }
  if (gHome > .02){ float t = (WEB.x - o.x)/v.x; if (t > 0. && t < tHit){ vec3 w3 = o + v*t - WEB; vec2 u = w3.zy; float r = length(u), a = atan(u.y, u.x), n = 15., q = abs(fract(a*n/TAU) - .5), w = max(.0022, .75*px*t); if (r < .56){ float l = smoothstep(w*1.5, w*.4, (.5 - q)*TAU/n*r), g = smoothstep(w*1.5, w*.4, abs(fract(r*(1. - .10*cos((q - .5)*3.))/.052 + a/TAU) - .5)*.052)*smoothstep(.55, .52, r); col = mix(col, vec3(.75, .77, .76)*(skyLight()*.25 + localLight(wor(WEB + w3 + vec3(.05, 0, 0)), wor(vec3(1, 0, 0)))*.6), max(l, g)*min(1., .0040/w)*.65*gHome); } } }
  return col;
}

// ---- Safety view -----------------------------------------------------------
// f(p) claims a ball of radius f(p) around p is empty. So for any solid point q,
// f(p) <= |p - q| must hold. Returns the violation, 0 if safe, -1 if no sample.
bool safetyAt(vec2 px, float seed, int i, out vec3 q){
  vec3 a = h33(vec3(px, seed + float(i)*13.)), b = h33(vec3(px + 7., seed + float(i)*5.)); vec3 c, w = vec3(.6, .5, .6);
  if (h11(px.y + seed) < .35){ q = wor(mix(vec3(-2.6, -1.7, -5.7), vec3(2.6, 3.5, 3.6), a)); return true; }      // anywhere in the hall, walls included
  int k = int(a.x*19.99), j = int(a.y*4.99);                                                      // the rest aim at small and moving things
  c = k == 0 ? ALTAR + vec3(0, .15, 0) : k == 1 ? vec3(-.6 + 1.2*a.y, 2.2, -5.35) : k == 2 ? vec3(-.5, DEEP + .1, -2.4 + 1.6*a.y) : k == 3 ? vec3(0, -.05 - .5*a.z*gBridge, -2.5 + 1.8*a.y) : k == 4 ? TOMB + vec3(0, .2, 0) : k == 5 ? vec3(-.86, 1., -1.30)
    : k == 6 ? gBall.xyz : k == 7 ? gFolk[0].xyz + vec3(0, .2, 0) : k == 8 ? gFolk[j].xyz + vec3(0, .2, 0) : k == 9 ? gCat.xyz : k == 10 ? vec3(-1.68, POOL_Y, -1.6) : k == 11 ? WEB : k == 12 ? vec3(WALL, .74, 1.2 + (a.y < .5 ? .7 : -.7)) : k == 13 ? vec3(-1.5, 1.2, -4.5 + 7.*a.y)
    : k == 14 ? vec3(HOLE.x, 2.7, HOLE.y) : k == 15 ? TORCH[j].xyz : k == 16 ? vec3(-2.1, .3, 1.9) : k == 17 ? vec3(-1. + 2.3*a.y, .1, -.1) : k == 18 ? vec3(.6*sin(a.y*TAU), 2.6, -1.4 + 1.8*cos(a.y*TAU)) : vec3(.3 + 1.*a.y, DEEP + .2, -1.6);
  q = wor(c + (b - .5)*w); return true;
}

// ---- Camera and primary rays -----------------------------------------------
// The page's photo mode moves the camera: it brings its own target, tilt and zoom. Elsewhere these do nothing.
#ifndef ZOOM
  #define ZOOM 0.
  #define AIM(target)
  #define TILT(right, up)
  #define REACH(ro, dist) (dist)
#endif
// The camera looks at the story from cam.z away, but walls, floor and vault stop it. The target
// moves along by the same amount, so the direction stays the one that was asked for.
vec3 cameraTarget(vec3 cam){
  vec3 back = cam.z*vec3(cos(cam.y)*sin(cam.x), sin(cam.y), cos(cam.y)*cos(cam.x)), q = loc(wor(gLook) + back); q.z = clamp(q.z, -4.30, 3.05); q.x = clamp(q.x, -1.22 - 1.10*(1. - smoothstep(.10, .42, abs(q.z - TOMB.z))), 1.30 - 1.75*smoothstep(1.0, 2.5, q.z));      // into the doorway of the tomb, but out of the way at the entrance
 
  float low = .40 + .75*smoothstep(-3.0, -3.9, q.z); q.y = clamp(q.y, low, 2.35); return wor(q) - back;
}
vec3 cameraRay(vec2 frag, vec2 res, vec3 cam, out vec3 ro, out vec3 f, out vec3 right, out vec3 up){
  vec2 uv = (2.*frag - res)/min(res.y*.9, res.x*.9);
  vec3 ta = cameraTarget(cam); AIM(ta)
  ro = ta + cam.z*vec3(cos(cam.y)*sin(cam.x), sin(cam.y), cos(cam.y)*cos(cam.x));
  f = normalize(ta - ro); right = normalize(cross(f, vec3(0, 1, 0))); up = cross(right, f); TILT(right, up)
  return normalize(f*LENS + right*uv.x + up*uv.y);
}

#if PASS > 2
// Everything the shading asks of map() goes through this one loop: the normal, occlusion, the
// sun's shadow, the mirror in the puddle, and the safety test. The compiler copies map() into
// every place that calls it. See the undergrowth scene.
// A point the sun can reach asks for the sun; any other asks for the light that casts shadows, gKey.
// Returns the normal; the rest is left in gAO, gSun, gKeySh and gMirror. x is where to start.
#define NORMAL 0
#define OCCLUSION 1
#define SUN 2
#define MIRROR 3
#define SAFETY 4
#define SAFETY2 5
vec3 rays(int ask, vec3 rd, vec3 p, float tHit, float mat, bool wet, vec3 mo, vec3 md, vec2 px, out float bad){
  bool thin = isThin(mat); float e = max(.0008, .00035*tHit), o = 0., w = 1., k = 1., t = 0., len = 0.; vec2 lim = vec2(0);
  vec3 n = ask == NORMAL ? vec3(0) : vec3(0, 1, 0), way_ = gL, from = vec3(0), at = vec3(0); int i = 0; gAO = gSun = gKeySh = 1.; bool sunny = false; gMirror = vec4(-1.); bad = -1.;
  for (int c = 0; c < SHADOW_STEPS + 46; c++){
    if (ask == SUN && i == 0){                                                                 // does the sun reach this side at all?
      vec3 key = wor(gKey.xyz) - p; float D = length(key); sunny = dot(gLCol, vec3(1)) > .01 && (dot(n, gL) > 0. || thin) && opening(loc(p)) > .002; way_ = sunny ? gL : key/D; float raw = dot(n, way_);
      bool sees = sunny || gKey.w > .01 && raw > 0. && D < 3.4; from = p + n*(raw < 0. ? -.006 : .006); lim = vec2(0., sunny ? 5. : D - .10); t = .012; if (!sunny) gSun = 0.;
      if (!sees || lim.y < t) ask = MIRROR;
    }
    if (ask == MIRROR && i == 0){ if (!wet) break; t = 0.; }
    if (ask == SAFETY && !safetyAt(px, floor(gT*10.), i, at)){ if (++i > 7) break; continue; }
    vec3 s = .5773*(2.*vec3(((i + 3) >> 1) & 1, (i >> 1) & 1, i & 1) - 1.), x = ask == NORMAL ? p + s*e : ask == OCCLUSION ? p + n*.04*float(i + 1) : ask == SUN ? from + way_*t : ask == MIRROR ? mo + md*t : at;
    gFree = ask == OCCLUSION ? 1. : 0.; gCoarse = ask == OCCLUSION || ask == SUN || ask == MIRROR ? 1. : 0.;
    vec3 m = map(x); float h = m.x; i++;
    if (ask == NORMAL){ n += s*h; if (i > 3){ n = normalize(n); n = normalize(n - rd*max(dot(n, rd), 0.)); i = 0; ask = OCCLUSION; } }
    else if (ask == OCCLUSION){ o += w*(.04*float(i) - h); w *= .7; if (i > 3){ gAO = clamp(1. - 2.6*o, 0., 1.); i = 0; ask = SUN; } }
    else if (ask == SUN){
      if (m.y > 0.) k = min(k, .5 + .5*h/(.045*t + .002));                                     // the edge of an empty cell casts no shadow
      t += clamp(h, .014 + .022*t, .7);
      if (k < 0. || t > lim.y || i >= SHADOW_STEPS){ k = max(k, 0.); k = k*k*(3. - 2.*k); if (sunny) gSun = k; else gKeySh = mix(k, 1., smoothstep(2.4, 3.4, lim.y)); i = 0; ask = MIRROR; }
    }
    else if (ask == MIRROR){ if (h < .0010*t + .0003){ if (m.y > 0.) gMirror = vec4(t, m.yz, h); break; } t += h*STEP_SCALE; if (t > 2.6 || i > 33) break; }
    else if (ask == SAFETY){
      if (h > 0.){ if (i > 7) break; continue; }
      vec3 b = h33(vec3(px.yx, floor(gT*10.) + 57.)); float z = 2.*b.x - 1., a = b.y*TAU; len = .02 + .9*b.z; at += len*vec3(sqrt(1. - z*z)*vec2(cos(a), sin(a)), z).xzy; ask = SAFETY2;
    }
    else { bad = max(h - len, 0.); break; }
  }
  gFree = gCoarse = 0.; return n;
}
#endif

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

#if PASS > 2
vec4 render(vec2 frag, vec2 res, vec3 cam){              // cam = yaw, pitch, distance
  if (VIEW == 4){
    float bad; gSea = mod(floor(frag.x), 2.); rays(SAFETY, vec3(0), vec3(0), 0., 0., false, vec3(0), vec3(0), floor(frag), bad);   // red unsafe, green tested, black no sample
    return vec4(bad > .0008 ? vec3(1., 0., 0.) : bad < 0. ? vec3(0.) : vec3(0., .4, .25), 0.);
  }
  vec3 ro, f, right, up, rd = cameraRay(frag, res, cam, ro, f, right, up);

  vec2 lim = clipBound(ro, rd, 0.);
  float steps = 0., tHit = 1e5;
  vec3 col = backdrop(rd);
  vec4 hit = vec4(-1.);
  gSea = 1.;
  if (lim.y > lim.x) hit = primary(frag, ro, rd, lim, steps);

  bool solid = hit.x > 0., wet = false; vec3 p, n, mp, mn, mr; float bad;
  if (solid || rd.y < 0.){
    tHit = solid ? hit.x : (TABLE_Y - ro.y)/rd.y; p = ro + rd*tHit;
    if (VIEW == 3 && solid) return vec4(.5 + .5*cos(hit.y*2.4 + hit.z*.35 + vec3(0, 2.1, 4.2)), 0.);
    gSea = 0.; wet = lim.y > lim.x && skin(ro, rd, tHit, mp, mn, mr);
    n = rays(solid ? NORMAL : SUN, rd, p, tHit, solid ? hit.y : 0., wet, mp + mn*.01, mr, frag, bad);
    if (VIEW == 2 && solid) return vec4(n*.5 + .5, 0.);
    if (VIEW == 0) col = solid ? shadeSolid(rd, hit, p, n) : table(p, rd, tHit);
  }
  if (VIEW == 1){
    float x = steps/float(MAX_STEPS);
    return vec4(clamp(vec3(3.*x - 1., 1.6*x*(2.2 - 2.*x), .25 + .9*x - 2.*x*x), 0., 1.), 0.);
  }
  if (VIEW > 1) return vec4(.05, .05, .06, 0.);

  float px = 2./(.9*LENS*min(res.x, res.y));
  if (lim.y > lim.x){
    if (wet) col = puddle(col, ro, rd, tHit, mp, mn, mr);
    col = glowing(col, ro, rd, tHit, h21(frag), px);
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
#endif

#ifndef DIORAMARCH_HOST
void mainImage(out vec4 o, in vec2 frag){
  vec2 m = iMouse.z > 0. ? iMouse.xy/iResolution.xy : vec2(.5 + .04*sin(iTime*.1), .45);
  setClock(iTime, .06 + iTime/YEAR_SECONDS, .36 + iTime/DAY_SECONDS);
  o = vec4(render(frag, iResolution.xy, vec3((m.x - .5)*TAU + .62, mix(-.6, .9, m.y), 2.6)).rgb, 1.);
  o.rgb += (h21(frag) - .5)/255.;
}
#endif
