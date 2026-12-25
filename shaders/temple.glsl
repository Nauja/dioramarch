// Dioramarch, seventh scene: a temple on a mountain, through the seasons.
// One 4D signed distance field, f(x, y, z, t). Like the others it is a complete file:
// paste it into Shadertoy's Image tab.
//
// The year starts on 1 March: s = 0 spring, 0.25 summer, 0.50 autumn, 0.75 winter.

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
#define SHADOW_STEPS 26
#define WATER_STEPS  26
#define STEP_SCALE  0.95

// ---- Material IDs ----------------------------------------------------------
#define M_LAND     1.
#define M_WATER    2.
#define M_WALL     3.
#define M_RED      4.
#define M_ROOF     5.
#define M_STONE    6.
#define M_LAMP     7.
#define M_BARK     8.
#define M_LEAF     9.
#define M_CANE     10.
#define M_CANELEAF 11.
#define M_KOI      12.
#define M_SKIN     13.
#define M_CLOTH    14.
#define M_BRELLA   15.
#define M_CLOUD    16.
#define M_PLINTH   17.
#define M_CLIFF    18.
#define M_FALL     19.
#define M_CRANE    20.
#define M_WOOD     21.
#define M_PLASTER  22.
#define M_CEDAR    23.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_PAGODA        1.
#define O_HALL          2.
#define O_STAIRS        3.
#define O_GATE          4.
#define O_STONE_LANTERN 5.
#define O_BRIDGE        6.
#define O_CLIFF         7.
#define O_TREE          8.
#define O_BAMBOO        9.
#define O_PERSON        10.
#define O_CARP          11.
#define O_CRANE         12.
#define O_CLOUD         13.
#define O_BELL          14.
#define O_STAGE         15.
#define O_WALL          16.
#define O_CEDAR         17.

// ---- Layout ----------------------------------------------------------------
// Local axes: x to the right, z towards the opening camera.
const vec2  D = vec2(.58104, .81388), R = vec2(.81388, -.58104);
vec3 loc(vec3 p){ return vec3(dot(p.xz, R), p.y, dot(p.xz, D)); }
vec3 wor(vec3 q){ vec2 w = q.x*R + q.z*D; return vec3(w.x, q.y, w.y); }
const float SEA_R   = 3.1;
const float TABLE_Y = -0.78;
const float BOUND_R = 3.35;
const float BOUND_Y = 3.80;
const float POND   = .03;                        // water level
const float gTide  = POND;
const vec2  PC     = vec2(1.55, .20), PR = vec2(1.45, 1.85);          // pond
const vec2  ISLET  = vec2(1.55, 1.05);
// Three terraces, one above the other, joined by one straight stair. The hall stands on the second.
const float T1 = .72, T2 = 1.35, T3 = 1.95;
const float PATH_X = -1.15;
const vec2  PAGODA = vec2(PATH_X, -1.60);
const vec2  HALL   = vec2(-.12, -.80);
const vec2  PILLAR = vec2(2.05, -1.20);          // the bell stands on it
const vec2  GARDEN = vec2(.26, 2.24);            // raked gravel and three stones
const float CANE_C = .15;
const float FALL_X = 1.12, FALL_Z = -1.60;       // foot of the fall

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
float gNight, gRain, gSnow, gFall, gWind;
vec3  gL, gLCol;
float gSea;                                     // 1: map() includes the water
float gBloom, gGreen, gMaple, gRed;             // blossom, cherry leaves, maple leaves, autumn colour
float gPetal, gLeaves, gFlies, gFloat, gFolk, gMist;
vec4  gTree[12];                                // foot and size
vec4  gCedar[18];                               // foot and height
vec4  gCloud[2];                                // centre and size
vec4  gCloudD[2];                               // cosine and sine of its place
vec4  gKoi[5];
vec4  gWalk[4];                                 // visitors: place and heading
vec3  gLook;

float built(float a, float b){ return smoothstep(a, b, gAge); }
float seaH(vec2 q){
  float r = length(q - vec2(FALL_X, FALL_Z + .10));
  return POND + .0030*sin(9.*q.x + 5.*q.y - 1.1*gT) + .0025*sin(13.*q.y - 6.*q.x + 1.5*gT) + .010*sin(34.*r - 5.*gT)*exp(-3.6*r);
}
float pond(vec2 q){ return (length((q - PC)/PR) - 1.)*PR.x; }                   // never changes faster than 1
float ground(vec2 q){
  float h = .12 + .012*sin(3.*q.x + 1.)*sin(2.6*q.y);
  h = max(min(h, .10 + .85*pond(q)), -.24 + .02*sin(5.*q.x)*sin(4.*q.y));
  return max(h, .15 - .95*max(length(q - ISLET) - .24, 0.));
}
float stair(float z){ return .12 + .60*clamp((1.15 - z)/.75, 0., 1.) + .63*clamp((.28 - z)/.64, 0., 1.) + .60*clamp((-.50 - z)/.52, 0., 1.); }
// Up the path and the first two flights, along the second terrace to the hall, and back.
vec3 walk(float u){
  float k = 1. - abs(2.*fract(u) - 1.), side = fract(u) < .5 ? -.06 : .06, z = mix(2.60, -.44, min(k/.84, 1.));
  return vec3(PATH_X + side + .62*smoothstep(.85, 1., k), stair(z), z);
}

void setClock(float t, float age, float day){
  gT = t; gAge = age; gS = fract(age); gHour = fract(day)*24.;
  float s = gS, h = gHour;
  gSnow  = pulse(s, .77, .84, .94, 1.02);
  gFall  = pulse(s, .76, .79, .91, .95);
  gRain  = pulse(s, .255, .275, .335, .355);
  gBloom = pulse(s, .040, .070, .110, .140);
  gGreen = pulse(s, .085, .140, .660, .740);
  gMaple = pulse(s, .070, .130, .730, .790);
  gRed   = pulse(s, .560, .650, .800, .900);
  gPetal = pulse(s, .085, .105, .130, .150);
  gLeaves= pulse(s, .665, .690, .750, .780);
  gWind  = .012*sin(t*.9) + .006*sin(t*2.3);

  float len = 12. + 2.4*cos(TAU*(s - .31)), rise = 12. - .5*len, set = 12. + .5*len;
  bool isDay = h > rise && h < set;
  float a = isDay ? (h - rise)/len*PI : mod(h - set, 24.)/(24. - len)*PI, up = sin(a), e = isDay ? up : -up;
  gNight = 1. - smoothstep(-.2, .22, e);
  gL = normalize(vec3(-cos(a), .12 + up*(isDay ? 1. + .2*cos(TAU*(s - .31)) : .9), .62));
  gLCol = isDay ? mix(vec3(1., .42, .16), vec3(1., .92, .78), smoothstep(.05, .6, up))*1.9*smoothstep(0., .22, up)
                : vec3(.30, .42, .75)*.65*smoothstep(0., .25, up);
  gLCol *= 1. - .62*max(gRain, .55*gFall);
  gMist = .85*smoothstep(4.2, 5.4, h)*(1. - smoothstep(7.2, 9.4, h)) + .40*gRain;

  // In the garden: 0 to 3 cherries, 4 a maple. On the terraces: 5 and 6 maples, 7 a cherry, 8 to 11 pines.
  vec4 spot[12] = vec4[12](vec4(-1.95, .11, 2.05, 1.), vec4(-.38, .11, 1.80, .95), vec4(-.30, .11, .86, .78), vec4(1.02, .11, 2.42, .74), vec4(ISLET.x, .14, ISLET.y, .74),
                           vec4(-2.10, T1, .02, .74), vec4(-1.86, T2, -.62, .60), vec4(-.44, T3, -1.36, .56),
                           vec4(2.36, T2, -1.34, .50), vec4(1.52, T3, -2.02, .60), vec4(-1.92, T3, -1.26, .52), vec4(.40, T1, .16, .46));
  float grown = .34 + .66*smoothstep(0., 1.3, age);
  // Cedars: 0 to 6 at the foot of the mountain, 7 to 17 on its shoulders.
  vec4 cedar[18] = vec4[18](vec4(-2.50, .10, -.55, .62), vec4(-2.72, .10, -.25, .50), vec4(-2.66, .10, -.92, .70), vec4(-.72, .10, .72, .44), vec4(.36, .08, .52, .40), vec4(2.72, .08, -1.12, .52), vec4(2.52, .06, -1.66, .60), vec4(-1.72, 1.93, -1.92, .52), vec4(-1.52, 1.93, -2.12, .62), vec4(-.62, 1.93, -1.90, .56), vec4(-.42, 1.93, -1.72, .40), vec4(-.84, 1.93, -2.14, .66), vec4(.32, 1.80, -1.62, .46), vec4(.56, 1.70, -1.76, .52), vec4(.70, 1.92, -2.02, .56), vec4(.60, 2.30, -2.29, .40), vec4(1.72, 1.93, -2.28, .46), vec4(1.44, 1.93, -2.28, .52));
  for (int i = 0; i < 2; i++){ float f = float(i), a = t*.045 + f*1.3 + 1.9; gCloud[i] = vec4(2.45*cos(a), 3.22 - .50*f, 2.45*sin(a), .62 + .38*gRain - .12*f); gCloudD[i] = vec4(cos(a), sin(a), 0., 0.); }
  for (int i = 0; i < 18; i++) gCedar[i] = vec4(cedar[i].xyz, cedar[i].w*(.35 + .65*smoothstep(0., 1.4, age)));
  for (int i = 0; i < 12; i++) gTree[i] = vec4(spot[i].xyz - vec3(0, .01, 0), spot[i].w*grown);
  for (int i = 0; i < 5; i++){
    float f = float(i), w = t*(.16 + .02*f) + f*1.4; vec2 c = vec2(.92 + .16*f, .08 + .12*f), d = vec2(.36, .24);
    vec2 q = c + d*vec2(cos(w), sin(w)), v = d*vec2(-sin(w), cos(w));
    gKoi[i] = vec4(q.x, POND - .075 - .012*f, q.y, atan(v.x, v.y));
  }
  gFolk = smoothstep(6.5, 7.5, h)*(1. - smoothstep(20.5, 21.5, h))*built(.46, .52);
  for (int i = 0; i < 4; i++){
    float u = t*.009 + .26*float(i) + .1; vec3 q = walk(u), v = walk(u + .002) - q;
    gWalk[i] = vec4(q, atan(v.x, v.z));
  }
  gFlies = pulse(s, .30, .345, .40, .43)*smoothstep(.85, 1., gNight)*(1. - gRain);
  gFloat = pulse(s, .435, .445, .468, .478)*smoothstep(.55, .9, gNight);
  gLook  = wor(vec3(-.45, 1.30, -.40));
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
// The host runs setClock in a vertex shader, captures these rows in a buffer, and
// every pass reads them back. Add a clock global here when you add one above.
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i == 0) return gTree[0];
  if (i == 1) return gTree[1];
  if (i == 2) return gTree[2];
  if (i == 3) return gTree[3];
  if (i == 4) return gTree[4];
  if (i == 5) return gTree[5];
  if (i == 6) return gTree[6];
  if (i == 7) return gTree[7];
  if (i == 8) return gTree[8];
  if (i == 9) return gTree[9];
  if (i == 10) return gTree[10];
  if (i == 11) return gTree[11];
  if (i == 12) return gKoi[0];
  if (i == 13) return gKoi[1];
  if (i == 14) return gKoi[2];
  if (i == 15) return gKoi[3];
  if (i == 16) return gKoi[4];
  if (i == 17) return gWalk[0];
  if (i == 18) return gWalk[1];
  if (i == 19) return gWalk[2];
  if (i == 20) return gWalk[3];
  if (i == 21) return vec4(gL, gT);
  if (i == 22) return vec4(gLCol, gAge);
  if (i == 23) return vec4(gLook, gS);
  if (i == 24) return vec4(gHour, gNight, gRain, gSnow);
  if (i == 25) return vec4(gFall, gWind, gBloom, gGreen);
  if (i == 26) return vec4(gMaple, gRed, gPetal, gLeaves);
  if (i == 27) return vec4(gFlies, gFloat, gFolk, gMist);
  if (i < 46) return gCedar[i - 28];
  if (i < 48) return gCloud[i - 46];
  if (i < 50) return gCloudD[i - 48];
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gL = uClockRow[21].xyz;
  gT = uClockRow[21].w;
  gLCol = uClockRow[22].xyz;
  gAge = uClockRow[22].w;
  gLook = uClockRow[23].xyz;
  gS = uClockRow[23].w;
  gHour = uClockRow[24].x;
  gNight = uClockRow[24].y;
  gRain = uClockRow[24].z;
  gSnow = uClockRow[24].w;
  gFall = uClockRow[25].x;
  gWind = uClockRow[25].y;
  gBloom = uClockRow[25].z;
  gGreen = uClockRow[25].w;
  gMaple = uClockRow[26].x;
  gRed = uClockRow[26].y;
  gPetal = uClockRow[26].z;
  gLeaves = uClockRow[26].w;
  gFlies = uClockRow[27].x;
  gFloat = uClockRow[27].y;
  gFolk = uClockRow[27].z;
  gMist = uClockRow[27].w;
}
#endif
#endif

// Read long lists straight from the buffer. Copied into globals and indexed in a loop, they fall out of the
// registers of the GPU, and a frame takes several times as long.
#if defined(DIORAMARCH_HOST) && PASS > 0
  #define TREE(i)  uClockRow[i]
  #define KOI(i)   uClockRow[12 + (i)]
  #define WALK(i)  uClockRow[17 + (i)]
  #define CEDAR(i) uClockRow[28 + (i)]
  #define CLOUD(i) uClockRow[46 + (i)]
  #define CLOUDD(i) uClockRow[48 + (i)]
#else
  #define TREE(i)  gTree[i]
  #define KOI(i)   gKoi[i]
  #define WALK(i)  gWalk[i]
  #define CEDAR(i) gCedar[i]
  #define CLOUD(i) gCloud[i]
  #define CLOUDD(i) gCloudD[i]
#endif

// ---- Buildings -------------------------------------------------------------
// Hipped roof: half size b at the eaves, ridge half length r, corners turned up.
float roof(vec3 p, vec2 b, float r, float pitch){
  p.xz = abs(p.xz); vec2 e = min(p.xz/b, vec2(1.05)); p.y -= .20*b.y*e.x*e.x*e.y*e.y;
  vec2 n = normalize(vec2(pitch, 1.));
  float d = max(dot(vec2(p.z - b.y, p.y), n), dot(vec2(p.x - b.x, p.y), normalize(vec2(pitch*b.y/(b.x - r), 1.))));
  return (max(d, -p.y - .014) - .004)*.80;
}
void pagoda(inout vec3 res, vec3 q){
  own(res, O_PAGODA, 0.);
  vec3 l = q - vec3(PAGODA.x, T3, PAGODA.y); l.xz = vec2(.94*l.x - .34*l.z, .34*l.x + .94*l.z);
  float b = length(max(vec2(length(l.xz) - .50, abs(l.y - .75) - .85), 0.));
  if (b > min(.12, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float d = sdBox(l - vec3(0, .02, 0), vec3(.30, .03, .30)); if (d < res.x) res = vec3(d, M_STONE, 1.);
  float top = 5.*built(.10, .50), hi = clamp(floor((l.y - .03)/.225), 0., max(ceil(top) - 1., 0.));
  for (int j = -1; j <= 1; j++){
    float k = hi + float(j); if (k < 0. || k > 4.) continue;
    float up = smoothstep(k, k + 1., top); if (up < .02) continue;
    vec3 u = l - vec3(0, .05 + .225*k, 0); float w = (.205 - .021*k)*(.2 + .8*up);
    d = sdBox(u - vec3(0, .075*up, 0), vec3(w, .075*up, w)); if (d < res.x) res = vec3(d, M_WALL, k);
    d = sdBox(u - vec3(0, .014, 0), vec3(w + .030, .008, w + .030)); if (d < res.x) res = vec3(d, M_RED, 1.);           // balcony
    d = roof(u - vec3(0, .150*up, 0), vec2(w + .125), .0, .52); if (d < res.x) res = vec3(d, M_ROOF, k);
  }
  float sp = smoothstep(4.6, 5., top);
  if (sp > .02){
    vec3 u = l - vec3(0, 1.24, 0); d = sdCapsule(u, vec3(0), vec3(0, .30*sp, 0), .008, .003);
    float k = clamp(floor(u.y/.034 + .5), 1., 6.); d = min(d, length(vec2(length(u.xz) - .022 + .0018*k, u.y - .034*k)) - .005);
    if (d < res.x) res = vec3(d, M_LAMP, 9.);
  }
}
void hall(inout vec3 res, vec3 q){                          // two roofs, on the edge of the second terrace
  own(res, O_HALL, 0.);
  float up = built(.28, .44); if (up < .01) return;
  vec3 l = q - vec3(HALL.x, T2 - .9*(1. - up), HALL.y); float b = sdBox(l - vec3(0, .35, 0), vec3(.62, .40, .46));
  if (b > min(.12, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float d = sdBox(l - vec3(0, .035, .02), vec3(.46, .035, .32)); if (d < res.x) res = vec3(d, M_WOOD, 0.);
  d = sdBox(l - vec3(0, .15, -.03), vec3(.36, .10, .20)); if (d < res.x) res = vec3(d, M_WALL, 8.);
  d = sdCyl(vec3(min(abs(abs(l.x) - .12), abs(abs(l.x) - .40)), l.y - .15, l.z - .27), .013, .11, .002); if (d < res.x) res = vec3(d, M_RED, 1.);
  d = roof(l - vec3(0, .262, 0), vec2(.58, .42), .30, .50); if (d < res.x) res = vec3(d, M_ROOF, 8.);
  d = sdBox(l - vec3(0, .40, 0), vec3(.27, .075, .145)); if (d < res.x) res = vec3(d, M_RED, 1.);
  d = roof(l - vec3(0, .455, 0), vec2(.46, .30), .24, .74); if (d < res.x) res = vec3(d, M_ROOF, 8.);
  d = sdCapsule(vec3(abs(l.x), l.yz), vec3(0, .678, 0), vec3(.245, .684, 0), .012, .016); if (d < res.x) res = vec3(d, M_ROOF, 9.);
}
// The stage in front of the hall hangs over the drop on a lattice of timber.
void stage(inout vec3 res, vec3 q){
  own(res, O_STAGE, 0.);
  float up = built(.20, .34); if (up < .01) return;
  vec3 l = q - vec3(HALL.x, T2 - .90*(1. - up), -.24); float b = sdBox(l - vec3(0, -.27, 0), vec3(.56, .40, .38));
  if (b > min(.10, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float d = sdBox(l - vec3(0, .004, 0), vec3(.54, .016, .36)); if (d < res.x) res = vec3(d, M_WOOD, 1.);
  vec2 e = abs(l.xz) - vec2(.525, .345); float f = abs(max(e.x, e.y)), s = abs(fract((l.x + l.z)/.105) - .5)*.105;     // railing
  d = max(length(vec2(f, l.y - .095)) - .0065, -.12 - l.z); d = min(d, max(max(f - .005, (.0525 - s - .006)*.7071), max(abs(l.y - .05) - .045, -.12 - l.z)));
  if (d < res.x) res = vec3(d, M_RED, 1.);
  vec2 g = vec2(l.x - .16*clamp(floor(l.x/.16 + .5), -3., 3.), l.z - .06 - .20*clamp(floor((l.z - .06)/.20 + .5), -1., 1.));
  d = max(max(abs(g.x), abs(g.y)) - .015, abs(l.y + .34) - .335);
  float y = l.y + .12 + .19*clamp(floor((-l.y - .12)/.19 + .5), 0., 2.);
  d = min(d, max(max(abs(g.y), abs(y)) - .010, abs(l.x) - .52)); d = min(d, max(max(abs(g.x), abs(y - .020)) - .010, abs(l.z - .06) - .24));
  if (d < res.x) res = vec3(d, M_WOOD, 2.);
}

void torii(inout vec3 res, vec3 g){                         // g.x is already folded
  float d = sdCapsule(g, vec3(.185, 0, 0), vec3(.165, .43, 0), .017, .015); d = min(d, sdBox(g - vec3(0, .345, 0), vec3(.205, .013, .009)));
  if (d < res.x) res = vec3(d, M_RED, 0.);
  g.y -= .30*g.x*g.x; d = sdBox(g - vec3(0, .442, 0), vec3(.245, .014, .018))*.9; if (d < res.x) res = vec3(d, M_RED, 0.);
  d = sdBox(g - vec3(0, .464, 0), vec3(.262, .009, .024))*.9; if (d < res.x) res = vec3(d, M_ROOF, 9.);
}
const float GATE_C = .235;                                  // between two gates of the stair
void approach(inout vec3 res, vec3 q){                      // steps, gates and stone lanterns
  own(res, O_STAIRS, 0.);
  vec3 l = vec3(q.x - PATH_X, q.yz); float high = stair(l.z), b = max(max(max(abs(l.x) - .36, abs(l.z - .85) - 2.0), (l.y - high - .56)*.65), (.05 - l.y));
  if (b > min(.10, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float ax = abs(l.x), up = built(.16, .30), d = max(max(ax - .20, (l.y - high - .012)*.65), max(-1.06 - l.z, l.z - 1.18));
  if (d < res.x) res = vec3(d, M_STONE, 2.);
  d = max(max(abs(ax - .225) - .024, (l.y - high - .050)*.65), max(-1.03 - l.z, l.z - 1.20)); if (d < res.x) res = vec3(d, M_STONE, 1.);
  // Two gates on the path, then a row of smaller ones up the first two flights.
  float k = clamp(floor((l.z - 1.62)/.52 + .5), 0., 1.); own(res, O_GATE, k);
  torii(res, vec3(ax, l.y - .10 + .8*(1. - up), l.z - 1.62 - .52*k));
  float at = (l.z + .33)/GATE_C, lo = clamp(floor(at), 0., 5.);
  for (int i = 0; i < 2; i++){ k = min(lo + float(i), 5.); own(res, O_GATE, 2. + k); float z = -.33 + GATE_C*k; vec3 r = vec3(res.x/.80, res.yz), g = vec3(ax, l.y - stair(z) + .5*(1. - up), l.z - z)/.80; torii(r, g); if (r.x*.80 < res.x) res = vec3(r.x*.80, r.yz); }
  k = clamp(floor((l.z - 1.36)/.52 + .5), 0., 2.); own(res, O_STONE_LANTERN, k + 10.*sign(l.x)); vec3 g = vec3(ax - .30, l.y - .11 + .5*(1. - up), l.z - 1.36 - .52*k);
  float r = length(g.xz);
  d = min(sdCyl(g - vec3(0, .008, 0), .032, .014, .003), sdCyl(g - vec3(0, .06, 0), .012, .05, .002)); d = min(d, sdCyl(g - vec3(0, .112, 0), .028, .007, .002));
  d = min(d, max(dot(vec2(r - .042, g.y - .158), vec2(.6, .8)), .158 - g.y) - .002);
  if (d < res.x) res = vec3(d, M_STONE, 1.);
  d = sdBox(g - vec3(0, .138, 0), vec3(.015, .020, .015)); if (d < res.x) res = vec3(d, M_LAMP, 0.);
}

// An arched bridge along x, half as long as w.
void arch(inout vec3 res, vec3 l, float w, float rise){
  float b = sdBox(l - vec3(0, .10, 0), vec3(w + .03, .20, .12)); if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float arc = rise*(1. - l.x*l.x/(w*w)); vec3 v = vec3(l.x, l.y - arc, abs(l.z));
  float d = max(sdBox(v, vec3(w, .010, .085)), abs(l.x) - w)*.78; if (d < res.x) res = vec3(d, M_WOOD, 1.);
  d = sdBox(v - vec3(0, .085, .083), vec3(w - .03, .006, .006)); float k = clamp(floor(l.x/.125 + .5), -4., 4.);
  d = min(d, sdBox(v - vec3(.125*k, .045, .083), vec3(.007, .055, .007)));
  d = min(d, sdBox(v - vec3(0, -.014, .078), vec3(w, .010, .007)))*.78; if (d < res.x) res = vec3(d, M_RED, 0.);
}
void bridge(inout vec3 res, vec3 q){                         // one to the islet, one high over the gorge
  float up = built(.30, .40); if (up < .01) return;
  own(res, O_BRIDGE, 0.); arch(res, q - vec3(.80, .10 - .5*(1. - up), 1.04), .55, .15);
}
void highBridge(inout vec3 res, vec3 q){
  float up = built(.36, .46); if (up < .01) return;
  own(res, O_BRIDGE, 1.); arch(res, q - vec3(1.14, T2 - .02 - .5*(1. - up), -1.02), .56, .13);
}
void bell(inout vec3 res, vec3 q){
  own(res, O_BELL, 0.);
  float up = built(.40, .50); if (up < .01) return;
  vec3 l = q - vec3(PILLAR.x, T2 - .7*(1. - up), PILLAR.y); float b = sdBox(l - vec3(0, .24, 0), vec3(.27, .27, .27));
  if (b > min(.10, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float d = sdBox(l - vec3(0, .015, 0), vec3(.19, .018, .19)); if (d < res.x) res = vec3(d, M_STONE, 1.);
  vec3 a = vec3(abs(l.x), l.y, abs(l.z)); d = sdCapsule(a, vec3(.150, .02, .150), vec3(.125, .27, .125), .013, .012);
  d = min(d, sdBox(vec3(a.x, l.y - .245, a.z) - vec3(0, 0, .127), vec3(.14, .009, .008))); d = min(d, sdBox(vec3(a.x, l.y - .245, a.z) - vec3(.127, 0, 0), vec3(.008, .009, .14)));
  if (d < res.x) res = vec3(d, M_RED, 1.);
  d = roof(l - vec3(0, .27, 0), vec2(.25), .02, .74); if (d < res.x) res = vec3(d, M_ROOF, 8.);
  float r = length(l.xz); d = max(abs(l.y - .155) - .058, r - .050 - .10*max(.12 - l.y, 0.))*.9; d = min(d, sdCapsule(l, vec3(0, .21, 0), vec3(0, .27, 0), .012, .006));
  if (d < res.x) res = vec3(d, M_LAMP, 8.);
}

// ---- Rock and plants -------------------------------------------------------
float round_(vec2 q, vec2 c, vec2 b, float r){ vec2 e = abs(q - c) - b; return length(max(e, 0.)) + min(max(e.x, e.y), 0.) - r; }
float facet(vec2 q, vec2 c, vec2 b, vec2 a){                 // eight-sided, turned by the angle whose cosine and sine are a
  q -= c; vec2 e = abs(vec2(a.x*q.x - a.y*q.y, a.y*q.x + a.x*q.y)) - b; return max(max(e.x, e.y), (e.x + e.y)*.7071);
}
// A mass of rock: footprint f at its top, widening by k per unit of depth. side() is its smooth flank; mass()
// roughens that by n and cuts it level at the top. The roughness adds a slope of about .75 in practice, hence .56.
float side(float f, float y, float top, float k){ return (f - k*(top - y))*inversesqrt(1. + k*k); }
float mass(float s, float y, float top, float n){ return max((s + n)*.56, y - top); }
float rough(vec3 q){
  float a = 6.*q.x + 2.6*q.z + .9*sin(2.7*q.y), b = 6.*q.z - 2.6*q.x + .8*sin(3.1*q.y + 1.);
  return .040*(abs(sin(a)) + abs(sin(b))) + .016*sin(15.*q.y + 2.*sin(3.*q.x + q.z)) + .007*sin(25.*q.x)*sin(21.*q.y)*sin(23.*q.z) - .03;
}
void wall(inout vec3 res, float f, float y, float gap){       // plaster with a small tiled roof, just inside an edge
  vec2 c = vec2(abs(f + .055), y); float d = max(max(c.x - .012, abs(c.y - .045) - .047), gap); if (d < res.x) res = vec3(d, M_PLASTER, 0.);
  d = max(max(dot(vec2(c.x - .036, c.y - .088), vec2(.55, .835)), .084 - c.y), gap)*.95; if (d < res.x) res = vec3(d, M_ROOF, 9.);
}
void cliff(inout vec3 res, vec3 q){                          // the mountain, its walls and its waterfall
  float b = max(q.z - .78, q.y - 3.68); if (b > min(.12, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  own(res, O_CLIFF, 0.);
  vec3 f = q - vec3(FALL_X, 0., FALL_Z + .02); float w = .100 + .016*sin(f.y*7.);                                      // the fall leans out
  float d = sdBox(vec3(f.x, f.y - .97, f.z + .075*f.y/T3), vec3(w, .985, .014))*.90 - .008;
  d = min(d, sdBox(q - vec3(FALL_X, T3 + .004, FALL_Z - .30), vec3(.095, .010, .24)) - .006);
  if (d < res.x) res = vec3(d, M_FALL, 0.);
  // First the smooth shapes, swollen by all that roughness and walls can add. Most points stop here.
  float f1 = round_(q.xz, vec2(-1.00, -.55), vec2(1.12, .62), .30), f2 = round_(q.xz, vec2(-.75, -1.20), vec2(1.10, .55), .30), f3 = round_(q.xz, vec2(-1.10, -1.68), vec2(.75, .42), .25);
  float s1 = side(f1, q.y, T1, .16), s2 = side(f2, q.y, T2, .13), s3 = side(f3, q.y, T3, .13), s4 = side(round_(q.xz, PILLAR, vec2(.26, .24), .20), q.y, T2, .10), s5 = side(round_(q.xz, vec2(1.12, -2.10), vec2(.44, .27), .12), q.y, T3, .06);
  float s6 = side(facet(q.xz, vec2(.22, -2.36), vec2(.03, .02), vec2(.92, .39)), q.y, 3.62, .47); s6 = min(s6, side(facet(q.xz, vec2(-.42, -2.62), vec2(.03, .03), vec2(.70, .71)), q.y, 3.22, .42));   // the peaks
  s6 = min(s6, side(facet(q.xz, vec2(-2.05, -2.05), vec2(.04, .02), vec2(.80, .60)), q.y, 3.00, .42)); s6 = min(s6, side(facet(q.xz, vec2(1.30, -2.72), vec2(.03, .02), vec2(.97, .24)), q.y, 2.95, .46));
  float gorge = -max(abs(q.x - 1.13) - .47, -1.76 - q.z), rim = length(q.xz) - SEA_R + .02;                              // the gorge stays open for the fall
  float t1 = q.y - T1 - .12, t2 = q.y - T2 - .12, t3 = q.y - T3 - .12;
  b = min(min(max(s1 - .06, t1), max(s2 - .06, t2)), min(max(s3 - .06, t3), max(s4 - .06, t2))); b = max(min(b, min(max(s5 - .06, t3), max(s6 - .085, gorge))), rim);
  if (b > min(.03, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  // Under each edge the rock is dressed: the roughness fades into a straight wall of blocks.
  float n = rough(q);
  d = mass(s1, q.y, T1, n*smoothstep(.12, .40, T1 - q.y)); d = min(d, mass(s2, q.y, T2, n*smoothstep(.12, .40, T2 - q.y))); d = min(d, mass(s3, q.y, T3, n*smoothstep(.12, .40, T3 - q.y)));
  d = min(d, mass(s4, q.y, T2, n*smoothstep(.02, .25, T2 - q.y))); d = min(d, mass(s5, q.y, T3, n*.8*smoothstep(.0, .2, T3 - q.y) + .05*smoothstep(.24, .08, abs(q.x - FALL_X))));
  d = min(d, max((s6 + n*1.4)*.56, gorge)); d = max(d, rim);
  if (d < res.x) res = vec3(d, M_CLIFF, 0.);
  float up = built(.18, .30); if (up < .02) return;
  own(res, O_WALL, 0.); float x = abs(q.x - PATH_X), low = .15*(1. - up);
  wall(res, f1, q.y - T1 + low, .26 - x);
  wall(res, f2, q.y - T2 + low, max(max(.26 - x, .60 - abs(q.x - HALL.x)), min(.14 - abs(q.z + 1.02), q.x)));
  wall(res, f3, q.y - T3 + low, .26 - x);
}

// Crowns never overlap, so only the nearest tree is computed and the next is a bound.
void trees(inout vec3 res, vec3 q){
  // No point is near both the garden and the high terraces, so most skip one half of the list or all of it.
  float lim = min(.10, res.x), low = max(q.y - .98, .34 - q.z), high = max(max(q.z - .50, .64 - q.y), q.y - 2.62); int from = low > lim ? 5 : 0, to = high > lim ? 5 : 12;
  float best = 1e3, next = 1e3, far = min(low > lim ? low : 1e3, high > lim ? high : 1e3); int id = 0;
  if (far < res.x) res = vec3(far, 0., 0.);
  if (from >= to) return;
  for (int i = from; i < to; i++){
    vec4 t = TREE(i); float b = length(q - t.xyz - vec3(0, .38*t.w, 0)) - .47*t.w;
    if (b < best){ next = best; best = b; id = i; } else next = min(next, b);
  }
  if (best > min(.10, res.x)){ if (best < res.x) res = vec3(best, 0., 0.); return; }
  if (next < res.x) res = vec3(max(next, .004), 0., 0.);
  vec4 t = TREE(id); own(res, O_TREE, float(id)); vec3 l = (q - t.xyz)/t.w; float f = float(id), a = f*2.1, c = cos(a), s = sin(a); l.xz = vec2(c*l.x - s*l.z, s*l.x + c*l.z); l.x += gWind*l.y;
  bool pine = id > 7, maple = id > 3 && id < 7; float d;
  if (pine){                                                 // trained like a bonsai, in flat clouds
    d = min(sdCapsule(l, vec3(0), vec3(.07, .24, .02), .034, .024), sdCapsule(l, vec3(.07, .24, .02), vec3(-.05, .56, 0), .024, .012));
    d = min(d, min(sdCapsule(l, vec3(.06, .22, .02), vec3(.24, .33, .06), .014, .009), sdCapsule(l, vec3(.02, .36, 0), vec3(-.21, .44, -.05), .013, .008)));
    if (d*t.w < res.x) res = vec3(d*t.w, M_BARK, f);
    d = length((l - vec3(.24, .36, .06))*vec3(1., 2.5, 1.)) - .15; d = min(d, length((l - vec3(-.21, .47, -.05))*vec3(1., 2.5, 1.)) - .15);
    d = min(d, length((l - vec3(.05, .52, .14))*vec3(1., 2.5, 1.)) - .12); d = min(d, length((l - vec3(-.04, .63, 0))*vec3(1., 2.2, 1.)) - .15);
    d = (d + .012*sin(40.*l.x)*sin(40.*l.y)*sin(40.*l.z))*.36;
  } else {
    d = min(sdCapsule(l, vec3(0), vec3(.03, .20, 0), .040, .028), sdCapsule(l, vec3(.03, .20, 0), vec3(.16, .43, .06), .024, .008));
    d = min(d, min(sdCapsule(l, vec3(.03, .19, 0), vec3(-.15, .45, .05), .024, .008), sdCapsule(l, vec3(.02, .22, 0), vec3(.02, .52, -.05), .022, .007)));
    d = min(d, min(sdCapsule(l, vec3(.02, .28, 0), vec3(.05, .43, .18), .015, .006), sdCapsule(l, vec3(.02, .30, -.01), vec3(-.02, .43, -.18), .015, .006)));
    if (d*t.w < res.x) res = vec3(d*t.w, M_BARK, f);
    float w = maple ? gMaple : max(gBloom, gGreen); if (w < .02) return;
    d = length(l - vec3(.01, .53, -.01)) - .165*w; d = min(d, length(l - vec3(.18, .45, .06)) - .135*w); d = min(d, length(l - vec3(-.17, .47, .06)) - .140*w);
    d = min(d, length(l - vec3(.06, .44, .19)) - .125*w); d = min(d, length(l - vec3(-.02, .45, -.19)) - .130*w); d = min(d, length(l - vec3(.12, .57, -.12)) - .100*w);
    d = (d + .014*w*sin(38.*l.x + f)*sin(38.*l.y)*sin(38.*l.z))/1.45;
  }
  d *= t.w; if (d < res.x) res = vec3(d, M_LEAF, f);
}

void garden(inout vec3 res, vec3 q){
  own(res, 0., 0.); vec3 l = q - vec3(GARDEN.x, .10, GARDEN.y); float b = length(l) - .34; if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float d = length((l - vec3(-.18, .02, -.04))*vec3(1., .62, 1.15)) - .075; d = min(d, length((l - vec3(-.10, .0, .03))*vec3(1., 1.3, 1.)) - .055); d = min(d, length((l - vec3(.17, .0, .05))*vec3(.9, 1.1, 1.2)) - .070);
  d = (d + .010*sin(31.*l.x)*sin(27.*l.y + 1.)*sin(33.*l.z))/1.42; if (d < res.x) res = vec3(d, M_STONE, 0.);
}
// Cedars on the slopes, evergreen. As with the trees, only the nearest is computed and the next is a bound.
void cedars(inout vec3 res, vec3 q){
  float lim = min(.05, res.x), low = max(max(q.y - .82, q.z - .84), min(min(q.x + 2.34, 2.38 - q.x), .40 - q.z)), high = max(max(q.z + 1.48, 1.68 - q.y), q.y - 2.72); int from = low > lim ? 7 : 0, to = high > lim ? 7 : 18;
  float best = 1e3, next = 1e3, far = min(low > lim ? low : 1e3, high > lim ? high : 1e3); int id = 0;
  if (far < res.x) res = vec3(far, 0., 0.);
  if (from >= to) return;
  for (int i = from; i < to; i++){
    vec4 c = CEDAR(i); vec3 l = q - c.xyz; float b = max(length(l.xz) - .24*c.w, max(-l.y, l.y - c.w));
    if (b < best){ next = best; best = b; id = i; } else next = min(next, b);
  }
  if (best > min(.05, res.x)){ if (best < res.x) res = vec3(best, 0., 0.); return; }
  if (next < res.x) res = vec3(max(next, .004), 0., 0.);
  own(res, O_CEDAR, float(id)); vec4 c = CEDAR(id); vec3 l = q - c.xyz; float h = c.w, r = length(l.xz), y = l.y/h, tier = fract(y*6.), a = atan(l.z, l.x);
  float d = sdCapsule(l, vec3(0), vec3(0, .3*h, 0), .020*h + .004, .010); if (d < res.x) res = vec3(d, M_BARK, 0.);
  d = max(r - .235*h*(1.02 - y)*(1.05 - .38*tier) - .010*h*sin(a*7. + float(id) + 9.*floor(y*6.)), max(.12*h - l.y, l.y - h))*.42; if (d < res.x) res = vec3(d, M_CEDAR, float(id));
}

void bamboo(inout vec3 res, vec3 q){
  float b = max(max(max(q.x + 1.80, q.y - 1.38), length(q.xz) - 3.02), max(.62 - q.z, q.z - 1.62)); if (b > min(.07, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  vec2 c = floor(q.xz/CANE_C), r2 = h22(c + 7.), m = (c + .5 + (r2 - .5)*.16)*CANE_C, e = abs(q.xz - (c + .5)*CANE_C); own(res, O_BAMBOO, c.x + 257.*c.y);
  float wall = .5*CANE_C - max(e.x, e.y) + .009; if (wall < res.x) res = vec3(wall, 0., 0.);
  float k = h21(c + 2.); if (k > .86 || m.x > -1.88 || m.y < .70 || m.y > 1.54 || length(m) > 2.94) return;
  float hh = (.72 + .42*r2.x)*(.4 + .6*smoothstep(0., .9, gAge)); vec3 l = q - vec3(m.x, ground(m), m.y);
  float d = sdCapsule(l, vec3(0), vec3(0, hh, 0), .0095, .005); if (d < res.x) res = vec3(d, M_CANE, k);
  l.xz += vec2(cos(k*40.), sin(k*40.))*.012;
  d = min(length((l - vec3(0, hh*.98, 0))*vec3(1., .42, 1.)) - .036, min(length((l - vec3(0, hh*.78, 0))*vec3(1., .5, 1.)) - .043, length((l - vec3(0, hh*.60, 0))*vec3(1., .6, 1.)) - .034));
  d = (d + .010*sin(75.*l.x)*sin(60.*l.y + k*20.)*sin(75.*l.z))/1.65; if (d < res.x) res = vec3(d, M_CANELEAF, k);
}

// ---- The living ------------------------------------------------------------
void person(inout vec3 res, vec3 l, float turn, float id, float brella){
  float b = length(l - vec3(0, .08, 0)) - .14; if (b > min(.05, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  l.xz = vec2(cos(turn)*l.x - sin(turn)*l.z, sin(turn)*l.x + cos(turn)*l.z);
  float d = sdCapsule(l, vec3(0, .018, 0), vec3(0, .082, 0), .023, .015); d = min(d, sdCapsule(vec3(abs(l.x), l.yz), vec3(.014, .080, 0), vec3(.026, .052, .022), .009, .010));
  if (d < res.x) res = vec3(d, M_CLOTH, id);
  d = length(l - vec3(0, .112, .002)) - .0145; if (d < res.x) res = vec3(d, M_SKIN, l.z < -.001 || l.y > .118 ? 1. : 0.);
  if (brella > .02){
    vec3 u = l - vec3(.018, 0, .012); d = sdCapsule(u, vec3(0, .06, 0), vec3(0, .160, 0), .002, .002); if (d < res.x) res = vec3(d, M_WOOD, 0.);
    d = (max(dot(vec2(length(u.xz), u.y - .168), normalize(vec2(.42, 1.))), .150 - u.y - .022) - .001); d = max(d, length(u.xz) - .062*brella); if (d < res.x) res = vec3(d, M_BRELLA, id);
  }
}
void folk(inout vec3 res, vec3 q){
  float all_ = max(max(abs(q.x + 1.12) - .82, q.z - 2.80), max((q.y - stair(q.z) - .24)*.65, .05 - q.y)); if (all_ > min(.08, res.x)){ if (all_ < res.x) res = vec3(all_, 0., 0.); return; }   // stair, second terrace, sweeper
  if (gFolk > .01) for (int i = 0; i < 4; i++){ own(res, O_PERSON, float(i) + 1.); person(res, (q - WALK(i).xyz)/gFolk, WALK(i).w, float(i) + 1., max(gRain, step(.05, gFall)*gFall)); }
  float up = built(.44, .5)*smoothstep(5., 5.6, gHour)*(1. - smoothstep(18.5, 19.2, gHour))*(1. - gRain); if (up < .02) return;
  vec3 l = q - vec3(-1.66, T1, .10); l.xz -= .10*vec2(cos(gT*.13), sin(gT*.13));             // the monk sweeps
  float b = length(l) - .20; if (b > min(.05, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  l /= up; float sw = .35*sin(gT*2.2); vec3 u = l; u.xz = vec2(cos(sw)*l.x - sin(sw)*l.z, sin(sw)*l.x + cos(sw)*l.z);
  own(res, O_PERSON, 0.); vec3 r = vec3(res.x/up, res.yz); person(r, l, sw, 0., 0.);
  float d = sdCapsule(u, vec3(.02, .085, .02), vec3(.0, .015, .075), .0028, .0028); if (d < r.x) r = vec3(d, M_WOOD, 0.);
  d = sdCapsule(u, vec3(0, .018, .072), vec3(0, .004, .090), .005, .011); if (d < r.x) r = vec3(d, M_WOOD, 0.);
  res = vec3(r.x*up, r.yz);
}
void koi(inout vec3 res, vec3 q){
  float b = max(q.y - POND, max(abs(q.x - 1.2) - .85, abs(q.z - .3) - .65)); if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  for (int i = 0; i < 5; i++){ own(res, O_CARP, float(i));
    vec3 l = q - KOI(i).xyz; float f = float(i); b = length(l) - .11; if (b > min(.04, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    float c = cos(KOI(i).w), s = sin(KOI(i).w); l = vec3(c*l.x - s*l.z, l.y, s*l.x + c*l.z); l.x += .010*sin(gT*4. + f*2. + l.z*26.);
    float d = sdCapsule(l, vec3(0, 0, .040), vec3(0, 0, -.045), .019, .009); d = min(d, length(l*vec3(1., 1.2, .8) - vec3(0, 0, .010)) - .023);
    d = min(d, sdCapsule(vec3(abs(l.x), l.yz), vec3(.004, 0, -.050), vec3(.018, .0, -.082), .006, .003)); d = min(d, sdCapsule(vec3(abs(l.x), l.yz), vec3(.012, 0, .022), vec3(.036, -.004, .008), .006, .003))*.80;
    if (d < res.x) res = vec3(d, M_KOI, f);
  }
}
void crane(inout vec3 res, vec3 q){
  own(res, O_CRANE, 0.);
  vec3 l = q - vec3(2.10, POND - .12, .10); float b = length(l - vec3(0, .18, 0)) - .22; if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float dip = smoothstep(.75, .95, sin(gT*.32)), nod = .02*sin(gT*.8); l = vec3(.5*l.x + .866*l.z, l.y, -.866*l.x + .5*l.z);
  float d = sdCapsule(l, vec3(0, .185, .035), vec3(0, .170, -.060), .027, .020); d = min(d, sdCapsule(l, vec3(0, .175, -.06), vec3(0, .145, -.105), .018, .008));
  vec3 e = mix(vec3(0, .300, .075 + nod), vec3(0, .105, .150), dip), m = mix(vec3(0, .245, .105), vec3(0, .215, .125), dip);
  d = min(d, min(sdCapsule(l, vec3(0, .195, .05), m, .013, .008), sdCapsule(l, m, e, .008, .007))); d = min(d, length(l - e) - .0125);
  d = min(d, sdCapsule(l, e, e + mix(vec3(0, -.006, .048), vec3(0, -.040, .022), dip), .005, .0015));
  d = min(d, sdCapsule(vec3(abs(l.x), l.yz), vec3(.010, .16, 0), vec3(.012, 0, .005), .0036, .003));
  if (d < res.x) res = vec3(d, M_CRANE, l.y > e.y + .003 ? 1. : 0.);
}
void clouds(inout vec3 res, vec3 p){
  for (int i = 0; i < 2; i++){ own(res, O_CLOUD, float(i));
    float f = float(i), z = CLOUD(i).w; vec3 q = p - CLOUD(i).xyz;
    float b = length(q) - .56;
    if (b > min(.12, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    vec2 a = CLOUDD(i).xy; q = vec3(q.x*a.x + q.z*a.y, q.y, -q.x*a.y + q.z*a.x)/z;
    float d = length(q - vec3(0, .02, 0)) - .20;
    d = smin(d, length(q - vec3(.02, -.03, .21)) - .145, .08);
    d = smin(d, length(q - vec3(-.03, -.03, -.22)) - .155, .08);
    d = smin(d, length(q - vec3(.13, -.05, -.06)) - .120, .08);
    d = (d + .018*sin(13.*q.x + gT*.3)*sin(13.*q.y)*sin(13.*q.z))/1.24*z;
    if (d < res.x) res = vec3(d, M_CLOUD, f);
  }
}


// ---- f(x, y, z, t) -> distance, material, instance -------------------------
vec3 seaMap(vec3 p, vec3 q){                     // all that a ray under water can meet
  vec3 res = vec3(sdCyl(p - vec3(0, -.64, 0), 3.28, .14, .035), M_PLINTH, 0.);
  // ground() is never steeper than 1.25, hence 1/sqrt(1 + 1.25^2).
  float d = sdCyl(p - vec3(0, ground(q.xz) - .62, 0), SEA_R, .62, .01)*.62;
  if (d < res.x) res = vec3(d, M_LAND, 0.);
  own(res, 0., 0.);
  cliff(res, q);
  bridge(res, q);
  koi(res, q);
  crane(res, q);
  own(res, 0., 0.);                             // the water comes next
  return res;
}
vec3 map(vec3 p){
  vec3 q = loc(p), res = seaMap(p, q);
  if (gSea > .5){
    float d = max(sdCyl(p - vec3(0, seaH(q.xz) - .20, 0), SEA_R - .004, .20, .010)*.93, pond(q.xz) - .02);
    if (d < res.x) res = vec3(d, M_WATER, 0.);
  }
  own(res, 0., 0.);                             // the ground ends here
  float b = max(max(.38 - q.y, q.z - .16), max(-1.82 - q.x, q.x - 2.38));       // all buildings on the mountain
  if (b > min(.15, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
  else {
  pagoda(res, q);
  hall(res, q);
  stage(res, q);
  highBridge(res, q);
  bell(res, q);
  }
  approach(res, q);
  trees(res, q);
  cedars(res, q);
  b = max(.60 - q.z, q.y - 1.40);                // the front garden
  if (b > min(.10, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
  else {
  garden(res, q);
  bamboo(res, q);
  }
  folk(res, q);
  clouds(res, p);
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

// Steps are a third longer than is known to be safe. If the balls round two points in a row do not touch,
// something may lie between them: go back and take the safe step.
vec4 march(vec3 ro, vec3 rd, vec2 lim, int count, out float steps){
  float t = lim.x, safe = 0., gone = 0., far = 1.32; steps = 0.; vec3 last = vec3(1e3);
  for (int i = 0; i < count; i++){
    vec3 h = map(ro + rd*t);
    steps += 1.;
    if (far > 1. && h.x + safe < gone){ t += safe*STEP_SCALE - gone; gone = safe*STEP_SCALE; far = 1.; continue; }
    if (h.x < .0006*t) return vec4(t, h.yz, h.x);      // tolerance: below a pixel at full HD
    safe = h.x; gone = h.x*STEP_SCALE*far; far = 1.32; t += gone;
    last = h;
    if (t > lim.y && h.x*STEP_SCALE + t - gone > lim.y) return vec4(-1.);
  }
  // Out of steps while skimming a silhouette: take the surface if it is within a few
  // pixels. Reporting a miss here leaves dark specks along edges.
  return last.x < .004*t ? vec4(t, last.yz, last.x) : vec4(-1.);
}

// Everything the shading asks of map() goes through this one loop, as in the undergrowth: the normal, occlusion,
// the sun's shadow, and the mirror in the pond with its normal. The compiler copies map() into every place that
// calls it, and pixels that wait in different copies cannot share the work. Do not add a second call.
// Returns the normal; the rest is left in gAO, gSun, gMirror and gMirrorN.
#define NORMAL 0
#define OCCLUSION 1
#define SUN 2
#define MIRROR 3
#define MIRROR_N 4
float gAO, gSun; vec4 gMirror; vec3 gMirrorN;
vec3 rays(int ask, vec3 rd, vec3 p, vec3 n, float e, vec3 from, bool cloud, bool wet, vec3 md){
  bool solid = ask == NORMAL; float o = 0., w = 1., k = 1., t = 0.; vec2 lim = vec2(0); int i = 0;
  vec3 mo = p + vec3(0, .012, 0); if (solid) n = vec3(0); gAO = gSun = 1.; gMirror = vec4(-1.); gMirrorN = vec3(0);
  for (int c = 0; c < SHADOW_STEPS + 40; c++){
    if (ask == SUN && i == 0){                              // does the sun reach this side at all?
      bool sees = dot(gLCol, vec3(1)) > .01 && (!solid || dot(n, gL) > 0.); if (solid) from = p + n*.006; lim = clipBound(from, gL, 0.); t = max(lim.x, .012);
      if (!sees || lim.y < lim.x){ gSun = sees ? 1. : 0.; ask = MIRROR; }
    }
    if (ask == MIRROR && i == 0){ if (!wet) break; t = .01; }
    vec3 s = .5773*(2.*vec3(((i + 3) >> 1) & 1, (i >> 1) & 1, i & 1) - 1.);
    vec3 x = ask == NORMAL ? p + s*e : ask == OCCLUSION ? p + n*.04*float(i + 1) : ask == SUN ? from + gL*t : ask == MIRROR ? mo + md*t : mo + md*gMirror.x + s*.003;
    vec3 m = map(x); float h = m.x; i++;
    if (ask == NORMAL){ n += s*h; if (i > 3){ n = normalize(n); n = normalize(n - rd*max(dot(n, rd), 0.)); if (cloud) break; i = 0; ask = OCCLUSION; } }
    else if (ask == OCCLUSION){ o += w*(.04*float(i) - h); w *= .7; if (i > 3){ gAO = clamp(1. - 2.6*o, 0., 1.); i = 0; ask = SUN; } }
    else if (ask == SUN){
      if (m.y > 0.) k = min(k, .5 + .5*h/(.045*t + .002));  // the edge of an empty cell casts no shadow
      // small steps near an edge: a longer one can jump over a thin roof, and that draws stripes
      float soft = .045*t + .002; t += max(h, abs(h) < soft ? max(.4*soft, .0035) : .012 + .012*t);                           // no upper limit: the air above a mountain is tall
      if (k < 0. || t > lim.y || i >= SHADOW_STEPS){ k = max(k, 0.); gSun = k*k*(3. - 2.*k); i = 0; ask = MIRROR; }
    }
    else if (ask == MIRROR){                                // ripples blur it, so it needs little precision
      if (h < .003 + .003*t && m.y > 0.){ gMirror = vec4(t, m.yz, h); i = 0; ask = MIRROR_N; continue; }
      t += max(h, .004); if (t > 4.2 || i > 25) break;
    }
    else { gMirrorN += s*h; if (i > 3){ gMirrorN = normalize(gMirrorN + 1e-7); break; } }
  }
  return n;
}

// ---- Shading ---------------------------------------------------------------
vec3 backdrop(vec3 rd){
  vec3 day = mix(vec3(.78, .77, .72), vec3(.36, .56, .68), smoothstep(-.25, .45, rd.y));
  day = mix(day, vec3(.56, .61, .65), .75*max(gRain, gSnow));
  vec3 dusk = mix(vec3(1., .50, .32), vec3(.42, .28, .46), smoothstep(-.2, .35, rd.y));
  vec3 night = mix(vec3(.045, .060, .115), vec3(.013, .020, .055), smoothstep(-.2, .4, rd.y));
  vec3 c = mix(day, dusk, smoothstep(0., .45, gNight));
  return mix(c, night, smoothstep(.45, 1., gNight));
}
vec3 skyLight(){ return mix(vec3(.42, .50, .58), vec3(.075, .10, .20), gNight); }
float lampsOn(){ return smoothstep(.25, .75, gNight)*built(.30, .34); }
vec3 lampPos(int i){ int k = i/2; return vec3(PATH_X + (i % 2 == 0 ? -.30 : .30), .248, 1.36 + .52*float(k)); }

struct Surf { vec3 col, glow; float spec, gloss; };

vec3 fallen(vec3 col, vec3 q){
  // What has fallen from the trees stays on the ground for a while.
  float drop = 0.; vec3 tint = vec3(0);
  for (int i = 0; i < 8; i++) if (abs(q.y - TREE(i).y) < .15){
    bool maple = i > 3 && i < 7; float w = smoothstep(.55, .15, length(q.xz - TREE(i).xz)/TREE(i).w)*(maple ? pulse(gS, .68, .74, .84, .90) : max(pulse(gS, .10, .13, .16, .20), .6*pulse(gS, .67, .72, .82, .88)));
    if (w > drop){ drop = w; tint = maple ? vec3(.62, .10, .035) : gS < .4 ? vec3(.92, .62, .70) : vec3(.55, .30, .08); }
  }
  return mix(col, tint, step(1. - .62*drop, noise(q.xz*47.))*.9);
}
void landColor(vec3 p, vec3 n, vec3 q, inout Surf s){
  float nz = noise(q.xz*9.)*.6 + noise(q.xz*37.)*.4, pd = pond(q.xz);
  if (length(p.xz) > SEA_R - .02 && n.y < .6){                                     // cut edge
    float y = ground(q.xz) - p.y + .03*noise(vec2(atan(p.z, p.x)*9., 2.));
    s.col = mix(vec3(.17, .115, .070), mix(vec3(.36, .27, .18), vec3(.30, .285, .27), smoothstep(.30, .42, y)), smoothstep(.05, .10, y))*(.8 + .35*noise(vec2(atan(p.z, p.x)*20., p.y*34.)));
    return;
  }
  vec3 moss = mix(vec3(.070, .135, .038), vec3(.150, .215, .062), nz*.6 + .4*noise(q.xz*2.3))*(.8 + .4*noise(q.xz*60.));
  moss = mix(moss, vec3(.30, .26, .13)*(.8 + .4*nz), .65*pulse(gS, .62, .74, 1.00, 1.08));
  vec3 col = moss;
  float x = q.x - PATH_X; vec2 g = vec2(x*9. + .5*mod(floor(q.z*7.), 2.), q.z*7.), f = abs(fract(g) - .5);
  col = mix(col, vec3(.42, .40, .37)*(.72 + .4*h21(floor(g)))*(1. - .5*smoothstep(.38, .49, max(f.x, f.y))), smoothstep(.155, .135, abs(x)));
  float y = abs(q.z - 1.04 - .04*sin(q.x*5.)); if (q.x > PATH_X && q.x < .5) col = mix(col, vec3(.36, .33, .28)*(.8 + .4*nz), smoothstep(.085, .06, y)*smoothstep(PATH_X + .1, PATH_X + .2, q.x));
  col = mix(col, vec3(.30, .28, .25)*(.55 + .7*noise(q.xz*23.)), smoothstep(.10, .03, pd)*smoothstep(.13, .08, p.y));
  vec2 z = (q.xz - GARDEN)*vec2(1., 1.45); float zen = length(z);
  if (zen < .56){
    float a = length(q.xz - GARDEN - vec2(-.16, -.03)), b = length(q.xz - GARDEN - vec2(.17, .05)), k = min(a, b), rake = min(a, b) < .19 ? k*110. : q.z*110.;
    col = mix(col, vec3(.64, .61, .54)*(.88 + .12*sin(rake))*(.92 + .12*nz), smoothstep(.47, .455, zen)); col = mix(col, vec3(.30, .29, .27)*(.7 + .5*h11(floor(atan(z.y, z.x)*9.))), smoothstep(.45, .46, zen)*smoothstep(.505, .49, zen));
  }
  col = fallen(col, q);
  s.col = col*mix(.55, 1., smoothstep(.0, .03, p.y - POND)); s.spec = .22*gRain; s.gloss = 40.;
}

vec3 kimono(float k){ return k < .5 ? vec3(.78, .36, .04) : k < 1.5 ? vec3(.62, .07, .10) : k < 2.5 ? vec3(.10, .17, .42) : vec3(.40, .22, .48); }
Surf surface(vec4 hit, vec3 p, vec3 n){
  float m = hit.y, id = hit.z, snowy = 1.; vec3 q = loc(p), ln = loc(n);
  Surf s = Surf(vec3(.5), vec3(0), .03, 12.);
  if (m == M_LAND) landColor(p, n, q, s);
  else if (m == M_WALL){
    vec3 l = q - vec3(id > 7. ? HALL.x : PAGODA.x, id > 7. ? T2 : T3, id > 7. ? HALL.y : PAGODA.y); float w = .36, u;
    if (id < 7.){ l.xz = vec2(.94*l.x - .34*l.z, .34*l.x + .94*l.z); w = .205 - .021*id; l.y -= .05 + .225*id; u = abs(l.x) > abs(l.z) ? l.z : l.x; }
    else { l.y -= .05; u = abs(ln.x) > .6 ? l.z : l.x; }
    s.col = vec3(.80, .76, .66);
    float cell = id < 7. ? w*.6667 : .12, k = fract(u/cell + .5) - .5, post = abs(abs(k) - .5)*cell;
    bool door = id > 7. ? abs(ln.z) > .6 : abs(u) < cell*.5;
    if (door && l.y < .125){ vec2 g = abs(fract(vec2(u*62., l.y*48.)) - .5); s.col = max(g.x, g.y) > .42 ? vec3(.17, .10, .06) : vec3(.84, .79, .66); if (max(g.x, g.y) <= .42) s.glow = vec3(1., .60, .24)*1.15*lampsOn()*(id > 7. ? 1. : .75); }
    if (post < .010 || l.y > .128) s.col = vec3(.60, .085, .040), s.glow *= 0.;
  }
  else if (m == M_RED){ s.col = id < .5 ? vec3(.80, .115, .035) : vec3(.58, .085, .040); if (id < .5 && q.x < -.8 && q.y - stair(q.z) < .055) s.col = vec3(.06); s.spec = .12; s.gloss = 30.; }
  else if (m == M_ROOF){ float u = abs(ln.x) > abs(ln.z) ? q.z : q.x; s.col = mix(vec3(.105, .125, .145), vec3(.20, .225, .24), noise(q.xz*14.))*(.60 + .55*smoothstep(.08, .32, abs(fract(u*30.) - .5))); s.spec = .25 + .3*gRain; s.gloss = 30.; if (ln.y < -.5) s.col = vec3(.34, .13, .07); }
  else if (m == M_STONE){
    s.col = vec3(.40, .385, .36)*(.70 + .45*noise(q.xz*40. + q.y*31.));
    if (id > 1.5) s.col *= .62 + .5*smoothstep(.08, .22, fract(q.y*22.));
    s.col = mix(s.col, vec3(.20, .28, .09), .5*smoothstep(.6, .8, noise(q.xz*9. + q.y*7.)));
  }
  else if (m == M_LAMP){ s.col = id > 8.5 ? vec3(.62, .42, .12) : id > 5. ? vec3(.17, .24, .18) : vec3(.85, .78, .62); if (id < 5.) s.glow = vec3(1., .58, .20)*3.*lampsOn(); s.spec = id > 5. ? .8 : 0.; s.gloss = 40.; }
  else if (m == M_BARK) s.col = mix(vec3(.17, .11, .085), vec3(.29, .21, .16), noise(q.xz*30. + q.y*15.));
  else if (m == M_LEAF){
    int i = int(id); float k = noise(q.xz*31. + q.y*27.), v = h11(id + 4.);
    if (i > 7) s.col = mix(vec3(.045, .12, .045), vec3(.12, .22, .07), k);
    else if (i > 3 && i < 7) s.col = mix(mix(vec3(.17, .30, .05), vec3(.30, .40, .08), k), mix(vec3(.42, .012, .010), vec3(.80, .075, .014), k*.8 + .25*v), gRed);
    else { s.col = mix(mix(vec3(.12, .26, .05), vec3(.24, .36, .08), k), mix(vec3(.55, .25, .05), vec3(.72, .42, .08), k), gRed); s.col = mix(s.col, mix(vec3(.80, .27, .42), vec3(.95, .58, .69), k), gBloom*(1. - .75*smoothstep(.10, .14, gS)*step(gS, .5))); }
  }
  else if (m == M_CEDAR) s.col = mix(vec3(.028, .080, .040), vec3(.085, .165, .060), noise(q.xz*34. + q.y*41.))*(.85 + .3*h11(id));
  else if (m == M_CANE){ s.col = mix(vec3(.24, .38, .09), vec3(.46, .50, .16), id)*(abs(fract(q.y*13.) - .5) > .45 ? .55 : 1.); s.spec = .25; s.gloss = 30.; }
  else if (m == M_CANELEAF) s.col = mix(vec3(.14, .30, .05), vec3(.33, .44, .10), noise(q.xz*50. + q.y*30.));
  else if (m == M_KOI){ int i = int(id); vec3 l = q - KOI(i).xyz; float k = noise(l.xz*38. + id*9.); s.col = i == 3 ? vec3(1., .66, .08) : mix(vec3(.96, .92, .86), i == 4 ? vec3(.05) : vec3(.95, .16, .02), smoothstep(.45, .55, k)); snowy = 0.; }
  else if (m == M_SKIN){ s.col = id > .5 ? vec3(.04, .03, .03) : vec3(.72, .50, .36); snowy = 0.; }
  else if (m == M_CLOTH){ s.col = kimono(id); if (id > .5 && abs(fract(q.y*1. - .0) - .5) < 0.) s.col = vec3(.9); snowy = 0.; }
  else if (m == M_BRELLA){ s.col = id < 1.5 ? vec3(.80, .10, .06) : id < 2.5 ? vec3(.88, .82, .68) : vec3(.16, .22, .50); }
  else if (m == M_CLOUD){ s.col = mix(vec3(.94), vec3(.36, .39, .43), max(gRain, .5*gFall)); snowy = 0.; }
  else if (m == M_CLIFF){
    float edge = length(p.xz), band = noise(vec2(q.y*19. + q.x*2., q.x*4. + q.z*5.));
    s.col = mix(vec3(.085, .085, .095), vec3(.285, .265, .240), band)*(.60 + .60*noise(q.xz*21. + q.y*25.));
    s.col = mix(s.col, vec3(.27, .19, .12), .40*smoothstep(.55, .8, noise(vec2(q.y*5., q.x*1.5 + q.z*1.5))));               // warm bands
    if (edge > SEA_R - .035 && abs(n.y) < .5) { float w = q.y + .10*sin(1.7*q.x + 1.) + .05*sin(4.1*q.x), t = noise(vec2(atan(p.z, p.x)*1.5, w*5.)), u = noise(vec2(atan(p.z, p.x)*5., w*31.)); s.col = mix(mix(vec3(.15, .14, .14), vec3(.31, .28, .25), smoothstep(.3, .7, t)), vec3(.34, .22, .13), .7*smoothstep(.62, .80, noise(vec2(3., w*3.3))))*(.72 + .5*u); }
    else {
      vec3 moss = mix(vec3(.050, .095, .030), vec3(.115, .165, .050), noise(q.xz*37.))*(.7 + .5*noise(q.xz*60.)); moss = mix(moss, vec3(.30, .26, .13), .6*pulse(gS, .62, .74, 1.00, 1.08));
      float top = q.y > T3 - .02 ? T3 : q.y > T2 - .02 ? T2 : T1, flat_ = smoothstep(.90, .97, n.y)*smoothstep(.02, .008, abs(q.y - top));
      float under = min(min(q.y < T1 ? T1 - q.y : 9., q.y < T2 ? T2 - q.y : 9.), q.y < T3 ? T3 - q.y : 9.);
      if (under < .30 && n.y < .5 && q.x < .75 && q.y < T3 && (under > .0 || n.y < .3)){                                  // dressed blocks under the terraces
        vec2 g = vec2((abs(ln.x) > .7 ? q.z : q.x)*10., under*15.); g.x += .5*mod(floor(g.y), 2.) + .2*sin(floor(g.y)*7.); vec2 e = abs(fract(g) - .5);
        s.col = mix(vec3(.36, .345, .32)*(.65 + .55*h21(floor(g)))*(1. - .55*smoothstep(.36, .49, max(e.x, e.y))), s.col, smoothstep(.20, .30, under));
      }
      s.col = mix(s.col, moss, smoothstep(.34, .66, n.y + .55*(noise(q.xz*7. + q.y*5.) - .5))*smoothstep(3.1, 2.5, q.y + .4*band));
      vec3 sand = vec3(.62, .58, .50)*(.90 + .10*sin(length(q.xz - vec2(PATH_X, top > T2 ? PAGODA.y : -.1))*95.))*(.92 + .12*noise(q.xz*37.));   // raked gravel
      if (q.x < .80) s.col = mix(s.col, mix(sand, moss, smoothstep(.52, .66, noise(q.xz*3.7 + top*9.))), flat_);
      else if (q.x > 1.4) s.col = mix(s.col, sand, flat_*smoothstep(.34, .28, length(q.xz - PILLAR)));
      s.col = fallen(s.col, q);
    }
    float wet = smoothstep(.30, .12, abs(q.x - FALL_X))*smoothstep(-2.0, -1.8, q.z)*step(q.y, T3); s.col *= 1. - .45*wet; s.spec = .4*wet; s.gloss = 40.;
  }
  else if (m == M_FALL){
    float k = noise(vec2(q.x*52., q.y*4. + gT*2.9 - q.z*3.))*.6 + noise(vec2(q.x*110., q.y*8. + gT*4.1))*.4, ice = smoothstep(.6, 1., gSnow);
    s.col = mix(vec3(.45, .64, .70), vec3(.95, .98, 1.), smoothstep(.30, .62, k)); s.spec = .5; s.gloss = 30.; snowy = 0.;
  }
  else if (m == M_CRANE){ s.col = id > .5 ? vec3(.85, .06, .03) : vec3(.92); vec3 l = q - vec3(2.10, POND - .12, .10); if (l.y < .15 || (l.y > .205 && id < .5) || dot(l.xz, vec2(-.866, .5)) < -.075) s.col = vec3(.05); snowy = 0.; }
  else if (m == M_WOOD) s.col = vec3(.38, .25, .15)*(.7 + .5*noise(q.xz*vec2(id > .5 ? 60. : 30., 26.)))*(id > 1.5 ? .80 : 1.);
  else if (m == M_PLASTER) s.col = vec3(.80, .76, .67)*(.86 + .16*noise(q.xz*23. + q.y*31.))*(q.y - (q.y > T3 ? T3 : q.y > T2 ? T2 : T1) < .016 ? .55 : 1.);
  else if (m == M_PLINTH){
    float a = atan(p.z, p.x), brass = smoothstep(.022, .018, abs(p.y + .60))*step(3.2, length(p.xz));
    s.col = mix(vec3(.050, .022, .018)*(.65 + .7*noise(vec2(a*5., p.y*60.))), vec3(.62, .40, .14), brass); s.spec = mix(.4, .9, brass); s.gloss = 60.; snowy = 0.;
  }
  if (m == M_CLIFF) s.col = mix(s.col, vec3(.86, .90, .96), smoothstep(2.62, 3.05, q.y + .5*(noise(q.xz*7. + q.y*3.) - .5))*smoothstep(.12, .40, n.y + .3*(noise(q.xz*19.) - .5))*step(length(p.xz), SEA_R - .035));   // snow that stays
  if (m == M_CEDAR) n.y = n.y*.6 + .45;
  float M = snowy*smoothstep(.35, .80, n.y)*smoothstep(0., .35, gSnow*1.35 - noise(q.xz*6. + 3.)*.7 - noise(q.xz*21.)*.3)*smoothstep(.01, .05, p.y - POND);
  s.col = mix(s.col, vec3(.86, .90, .96), M); s.glow *= 1. - M;
  return s;
}

vec3 localLight(vec3 p, vec3 n){                                   // stone lanterns and temple doors. No shadow rays.
  float on = lampsOn(); vec3 lit = vec3(0); if (on < .01) return lit; vec3 q = loc(p), m = loc(n);
  for (int i = 0; i < 10; i++){
    vec3 d = (i < 6 ? lampPos(i) : i == 6 ? vec3(HALL.x, T2 + .14, HALL.y + .42) : i == 7 ? vec3(PAGODA.x + .16, T3 + .16, PAGODA.y + .40) : i == 8 ? vec3(PILLAR.x, T2 + .20, PILLAR.y + .22) : vec3(PATH_X, T1 + .30, .20)) - q; float k = dot(d, d);
    lit += vec3(1., .54, .20)*on*(i < 6 ? .034 : .070)*(.25 + .75*max(dot(m, d)*inversesqrt(k), 0.))/(k + .018);
  }
  return lit;
}

vec3 shadeSolid(vec3 rd, vec4 hit, vec3 p, vec3 n){
  Surf s = surface(hit, p, n); bool cloud = hit.y == M_CLOUD;
  float ndl = dot(n, gL); ndl = cloud ? .5 + .5*ndl : max(ndl, 0.);
  float sh = cloud ? 1. : gSun, ao = cloud ? .75 + .25*n.y : gAO;
  if (hit.y == M_LEAF || hit.y == M_CANELEAF || hit.y == M_BRELLA || hit.y == M_FALL) ndl = max(ndl, .32);          // light comes through
  vec3 lit = gLCol*ndl*sh + skyLight()*(.65 + .35*n.y)*ao*.95 + gLCol*.12*max(.4 - .5*n.y, 0.)*ao + localLight(p, n)*ao;
  return s.col*lit + gLCol*s.spec*pow(max(dot(n, normalize(gL - rd)), 0.), s.gloss)*sh + s.glow;
}

// Paper lanterns set adrift on the pond in August.
vec3 floats(vec3 ro, vec3 rd, float tHit){
  vec3 sum = vec3(0); if (gFloat < .01) return sum;
  for (int i = 0; i < 14; i++){
    float f = float(i), u = fract(gT*.006 + f/14.); vec2 a = vec2(mix(.62, 2.55, u) + .10*sin(f*5.), .62 + .85*sin(f*2.4)*sqrt(max(1. - pow(u*1.8 - .9, 2.), .1)) + .04*sin(gT*.3 + f));
    if (length(a - ISLET) < .36) a.y -= .42;
    vec3 d = wor(vec3(a.x, POND + .040, a.y)) - ro; float t = dot(d, rd); if (t < 0. || t > tHit + .05) continue;
    vec3 e = rd*t - d; float body = smoothstep(.026, .021, max(length(e.xz), abs(e.y)*.85)), on = gFloat*smoothstep(0., .06, u)*smoothstep(1., .94, u);
    sum += on*(vec3(1.6, .70, .20)*body*(1.05 - 13.*e.y) + vec3(1., .45, .12)*.0010/(dot(e, e) + .004));
  }
  return sum;
}

// The march and normal for refracted rays. Sharing map() here cost 20 ms a frame.
vec4 marchSea(vec3 ro, vec3 rd, float far){
  float t = .002; vec3 h = vec3(1., 0., 0.);
  for (int i = 0; i < WATER_STEPS && t < far; i++){
    vec3 p = ro + rd*t; h = seaMap(p, loc(p));
    if (h.x < .003 && h.y > 0.) return vec4(t, h.yz, 0.);
    t += max(h.x, .003);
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

vec3 waterNormal(vec3 rd, vec3 p, out bool top){
  vec3 q0 = loc(p), n; float level = seaH(q0.xz), e = .008; top = p.y > level - .012;
  if (top){
    vec2 w = p.xz*26.; vec3 g = vec3(level - seaH(q0.xz + vec2(e, 0)), e, level - seaH(q0.xz + vec2(0, e)))/e;
    n = normalize(wor(g) + (.010 + .05*gRain)*vec3(sin(w.x + .6*w.y + gT*1.4) + sin(w.y*1.7 - gT*1.1), 0, cos(w.y - .5*w.x + gT*1.2)));
  } else n = normalize(vec3(p.x, 0, p.z));
  if (dot(n, rd) > -.02) n = normalize(n - rd*(dot(n, rd) + .02));
  return n;
}
vec3 mirrored(vec3 rd, vec3 n){ vec3 rl = reflect(rd, n); rl.y = max(rl.y, .02); return rl; }
// Water: bed and koi through it, and what rays() found along the mirrored ray.
vec3 shadeWater(vec3 rd, vec3 p, vec3 n, bool top){
  vec3 q0 = loc(p); float level = seaH(q0.xz), sh = gSun;
  vec3 sun = gLCol*sh*max(gL.y, 0.), amb = skyLight(), lamp = localLight(p, vec3(0, 1, 0)), deep = vec3(.020, .085, .075)*(sun*1.1 + amb*1.5 + .5*lamp);
  vec3 rf = refract(rd, n, 1./1.33), q = p - n*.010, back = (sun*.5 + amb)*vec3(.14, .20, .16);
  float b = dot(q.xz, rf.xz), a = dot(rf.xz, rf.xz), c = dot(q.xz, q.xz) - (SEA_R - .01)*(SEA_R - .01), far = (-b + sqrt(max(b*b - a*c, 0.)))/max(a, 1e-5);
  vec4 h = marchSea(q, rf, far); float run = h.x > 0. ? h.x : far;
  if (h.x > 0.){
    vec3 x = q + rf*h.x, m = seaNormal(x); Surf s = surface(h, x, m);
    vec2 k = x.xz*17. + .8*sin(x.zx*9. + gT); float caustic = pow(1. - abs(sin(k.x + gT*.6)*cos(k.y - gT*.5)), 5.)*exp(-2.*max(level - x.y, 0.));
    back = s.col*(sun*(.70 + .4*caustic)*(.4 + .6*max(dot(m, gL), 0.)) + amb*(.60 + .3*m.y) + .5*lamp);
  }
  vec3 through = exp(-run*vec3(3.4, 1.5, 1.7)); vec3 col = back*through + deep*(1. - through);
  vec3 rl = reflect(rd, n), sky = backdrop(rl); float fr = .05 + .95*pow(1. - max(dot(n, -rd), 0.), 4.);
  if (top){
    rl = mirrored(rd, n); vec4 g = gMirror;
    if (g.x > 0.){ vec3 x = p + rl*g.x, m = gMirrorN; Surf s = surface(g, x, m); sky = s.col*(gLCol*max(dot(m, gL), 0.)*.8 + amb*(.65 + .35*m.y) + localLight(x, m)) + s.glow; }
    sky += .8*floats(p, rl, 1e3); fr = min(fr*1.7 + .05, 1.);
  }
  col = mix(col, sky, fr*(top ? .92 : .5));
  vec3 hv = normalize(gL - rd); col += gLCol*sh*(1.0*pow(max(dot(n, hv), 0.), 260.));
  if (top){
    float nz = noise(q0.xz*21. + vec2(gT*.3, -gT*.5))*.6 + noise(q0.xz*47. - gT*.4)*.4, r = length((q0.xz - vec2(FALL_X, FALL_Z + .10))*vec2(.8, 1.));
    float foam = smoothstep(.34, .05, r + .22*(nz - .5)); foam = max(foam, smoothstep(.55, .75, nz)*smoothstep(.75, .2, r)*.6);
    vec2 g = q0.xz*7.5, k = floor(g); vec2 v = fract(g) - .5 - .25*(h22(k + 4.) - .5); float pad = length(v), on = step(h21(k + 11.), .34)*step(.55, length(q0.xz - vec2(1.2, .3)))*step(.18, -pond(q0.xz))*step(.36, length(q0.xz - ISLET))*step(.9, r);
    float leaf = on*smoothstep(.36, .33, pad)*step(.18, abs(atan(v.y, v.x) - 1.))*pulse(gS, .10, .20, .62, .72); vec3 lc = mix(vec3(.12, .30, .08), vec3(.24, .42, .12), h21(k))*(sun + amb + lamp);
    if (h21(k + 31.) < .4) lc = mix(lc, vec3(.95, .62, .74)*(sun + amb + lamp), smoothstep(.15, .11, pad)*pulse(gS, .24, .30, .44, .50));
    col = mix(col, lc, leaf);
    float drift = step(1. - .30*max(gPetal, .5*gLeaves), noise(q0.xz*52. + vec2(gT*.05, 0))); col = mix(col, (gS < .4 ? vec3(.95, .70, .77) : vec3(.70, .16, .04))*(sun + amb + lamp), drift*.9);
    col = mix(col, vec3(.90, .94, .95)*(sun + amb + lamp), min(foam, 1.)*.88);
  }
  return col;
}

vec3 table(vec3 p, vec3 rd, float t){
  float r = length(p.xz), plank = floor(p.x*.55), g = noise(vec2(p.x*9., p.z*.7 + plank*7.))*.6 + noise(vec2(p.x*34., p.z*1.6))*.4;
  vec3 c = mix(vec3(.105, .068, .045), vec3(.27, .185, .125), g)*(.85 + .3*h11(plank + 40.));   // cedar boards
  c *= .55 + .45*smoothstep(0., .018, .5 - abs(fract(p.x*.55) - .5));
  float sh = gSun;
  float ao = 1. - .7*exp(-3.2*max(r - 3.28, 0.));
  vec3 col = c*(gLCol*max(gL.y, 0.)*sh + skyLight()*ao + localLight(p, vec3(0, 1, 0))*smoothstep(3.2, 3.8, r));
  return mix(backdrop(normalize(vec3(rd.x, -.10, rd.z))), col, exp(-.0009*t*t)*smoothstep(26., 9., r));
}

// ---- Air --------------------------------------------------------------------
float gFlake = 0.;                                      // something falling in front of this pixel
// Snow, rain, petals and leaves: flat slices, each falling at one constant speed.
vec3 weather(vec3 col, vec3 ro, vec3 rd, vec3 right, vec3 up, vec3 fwd, float dist, vec2 lim, float tHit, float px){
  float loose = max(max(gFall, .55*gPetal), .45*gLeaves);
  if (max(loose, gRain) <= 0. || lim.y < lim.x) return col;
  float a = 0.; vec3 tone = gFall > 0. ? vec3(.90, .93, .96) : gPetal > 0. ? vec3(1., .74, .81) : gLeaves > 0. ? vec3(.86, .26, .05) : vec3(.80, .86, .90);
  for (int i = 0; i < 7; i++){
    float f = float(i), t = (dist + (f - 3.5)*.95)/dot(rd, fwd); if (t > tHit) break;
    vec3 p = ro + rd*t; vec2 g = vec2(dot(p, right), dot(p, up)); float drop;
    if (gRain > 0.){
      g = vec2(g.x + .16*g.y, g.y + gT*(2.7 + .1*f))*vec2(15., 2.6) + f*17.3; g.y += 7.*h11(floor(g.x) + f*5.);
      vec2 c = floor(g); float h = h21(c + f*31.), w = max(.055, .55*15.*px*t); vec2 q = fract(g) - vec2(.2 + .6*h21(c + 3.), .5);
      drop = .5*sqrt(.055/w)*smoothstep(h, h + .1, gRain*.75)*smoothstep(1.64*w, .36*w, abs(q.x))*smoothstep(.42, .1, abs(q.y));
    } else {
      float slow = gFall > 0. ? .32 : .20; g = vec2(g.x + .07*sin(gT*.8 + f + p.y*3.) + gT*.10, g.y + gT*(slow + .04*f))*5.6 + f*17.3;
      vec2 c = floor(g); float h = h21(c + f*31.), w = max(.065, .9*5.6*px*t), turn = gT*1.3 + h*40.; vec2 q = fract(g) - .22 - .56*h22(c + f*3.);
      if (gFall <= 0.) q = mat2(cos(turn), -sin(turn), sin(turn), cos(turn))*q*vec2(1., 1.7);
      drop = smoothstep(h, h + .1, loose*.62)*smoothstep(w, w*.45, length(q));
    }
    a += drop*smoothstep(BOUND_R, 2.6, length(p.xz))*smoothstep(BOUND_Y, 2.7, p.y);
  }
  gFlake = a;
  return mix(col, tone*mix(vec3(1.), vec3(.42, .48, .66), gNight), min(a, 1.)*.85);
}

vec3 lampGlow(vec3 col, vec3 ro, vec3 rd, float tHit){
  float on = lampsOn(); if (on > .01) for (int i = 0; i < 6; i++){ vec3 d = wor(lampPos(i)) - ro; float t = dot(d, rd); if (t < tHit + .04) col += vec3(1., .52, .18)*on*.00062/(dot(d, d) - t*t + .0028); }
  if (gFlies > .01) for (int i = 0; i < 18; i++){
    float f = float(i), b = pow(.5 + .5*sin(gT*.9 + f*2.3), 4.); vec3 c = vec3(1.0 + .95*sin(gT*.11 + f*1.9), .16 + .13*sin(gT*.23 + f*3.1), .70 + 1.0*cos(gT*.09 + f*2.7)), d = wor(c) - ro; float t = dot(d, rd);
    if (t < tHit) col += gFlies*b*vec3(.70, 1., .22)*.00010/(dot(d, d) - t*t + .00007);
  }
  return col;
}
// Thin mist: over the pond at dawn, and always a belt of cloud round the mountain, thicker at dawn and in rain.
vec3 mist(vec3 col, vec3 ro, vec3 rd, float tHit, float jitter){
  for (int j = 0; j < 2; j++){
    float base = j == 0 ? .02 : .86, high = j == 0 ? .60 : .62, much = j == 0 ? gMist : .13 + .72*gMist;
    float y0 = (base - ro.y)/rd.y, y1 = (base + high - ro.y)/rd.y, t0 = max(min(y0, y1), 0.), t1 = min(max(y0, y1), tHit); if (t1 <= t0 || much < .01) continue;
    float dt = (t1 - t0)/10., sum = 0.;
    for (int i = 0; i < 10; i++){
      vec3 p = ro + rd*(t0 + dt*(float(i) + jitter)); float h = (p.y - base)/high, r = length(p.xz);
      float puff = smoothstep(.34, .78, noise(p.xz*1.7 + vec2(gT*.05, 3.*float(j))) + .25*noise(p.xz*4.1 - gT*.06) + (j == 1 ? .12*sin(p.y*9. + p.x*2.) : 0.));
      if (j == 0) sum += smoothstep(3.0, 2.2, r)*(1. - h)*(1. - h)*puff;
      else { vec3 q = loc(p); sum += 1.5*smoothstep(3.25, 2.7, r)*smoothstep(1.5, 2.5, length((q.xz - vec2(-.3, .25))*vec2(1., 1.1)))*4.*h*(1. - h)*puff; }
    }
    col = mix(col, gLCol*.38 + skyLight()*.95, 1. - exp(-sum*dt*1.5*much));
  }
  return col;
}
vec3 spray(vec3 col, vec3 ro, vec3 rd, float tHit){
  vec3 tone = gLCol*.5 + skyLight(); float live = 1. - .6*gSnow;
  for (int i = 0; i < 9; i++){ float f = float(i), k = fract(gT*.23 + h11(f + 3.)), s = .06 + .13*k; vec3 d = wor(vec3(FALL_X + .26*(h11(f + 8.) - .5), POND + .02 + .28*k, FALL_Z + .12 + .20*k)) - ro; float t = dot(d, rd); if (t < tHit + s) col = mix(col, tone, live*.34*exp(-(dot(d, d) - t*t)/(s*s)*2.2)*smoothstep(0., .15, k)*(1. - k)*smoothstep(-s, s, tHit - t)); }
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
    vec3 q = vec3(r*cos(g), wet ? mix(-.1, .1, a.z) + gTide : mix(-.4, 3.3, a.z), r*sin(g));
    if (wet && mod(px.y, 2.) > .5) q.y = ground(loc(q).xz) - .05*a.z;     // half of the wet samples test dry land
    if (!wet && h11(px.y + seed) > .5){          // half of these aim at the small, moving things
      int k = int(a.x*9.99);
      vec3 c = k == 0 ? KOI(int(a.y*4.99)).xyz : k == 1 ? WALK(int(a.y*3.99)).xyz + vec3(0, .08, 0) : k == 2 ? vec3(2.1, .1, .1) : k == 3 ? TREE(int(a.y*11.99)).xyz + vec3(0, .25, 0) : k == 4 ? vec3(PATH_X, stair(2.6 - 3.6*a.y) + .2, 2.6 - 3.6*a.y) : k == 5 ? vec3(PAGODA.x, T3 + 1.3*a.y, PAGODA.y) : k == 6 ? vec3(.80, .15, 1.04)
             : k == 7 ? vec3(HALL.x, mix(T1, T2 + .6, a.y), -.35) : k == 8 ? vec3(1.14, T2 + .1, -1.02) : vec3(PILLAR.x, T2 + .2, PILLAR.y);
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
vec3 cameraTarget(float dist){ return mix(gLook, vec3(0, .80, 0), smoothstep(4.6, 7.6, dist)); }   // closer means closer to the story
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

  // First what there is to ask, then one call of rays(), then the colours.
  bool solid = hit.x > 0. && hit.y != M_WATER, water = hit.x > 0. && !solid, top = false, asks = hit.x > 0.;
  vec3 p = vec3(0), n = vec3(0, 1, 0), from = vec3(0);
  if (hit.x > 0.){
    tHit = hit.x; p = ro + rd*tHit;
    if (VIEW == 3) return vec4(.5 + .5*cos(hit.y*2.4 + hit.z*.35 + vec3(0, 2.1, 4.2)), 0.);
    if (water){ n = waterNormal(rd, p, top); from = p + vec3(0, .01, 0) + n*.01; }
  } else if (rd.y < 0.){
    tHit = (TABLE_Y - ro.y)/rd.y; p = ro + rd*tHit; from = p + vec3(0, .002, 0); asks = length(p.xz) < 9.;
  }
  gSea = 0.;                                             // light and refraction pass through water
  gAO = gSun = 1.;
  if (asks && (VIEW == 0 || VIEW == 2)) n = rays(solid ? NORMAL : SUN, rd, p, n, max(.0008, .00035*tHit), from, hit.y == M_CLOUD, top, mirrored(rd, n));
  if (VIEW == 2 && hit.x > 0.) return vec4(n*.5 + .5, 0.);
  if (VIEW == 0){
    if (solid) col = shadeSolid(rd, hit, p, n);
    else if (water) col = shadeWater(rd, p, n, top);
    else if (rd.y < 0.) col = table(p, rd, tHit);
  }
  if (VIEW == 1){
    float x = steps/float(MAX_STEPS);
    return vec4(clamp(vec3(3.*x - 1., 1.6*x*(2.2 - 2.*x), .25 + .9*x - 2.*x*x), 0., 1.), 0.);
  }
  if (VIEW > 1) return vec4(.05, .05, .06, 0.);

  if (lim.y > lim.x){
    col = spray(col, ro, rd, tHit);
    col = mist(col, ro, rd, tHit, h21(frag));
    col += floats(ro, rd, tHit);
    col = lampGlow(col, ro, rd, tHit);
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
