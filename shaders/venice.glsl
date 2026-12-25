// Dioramarch, twenty-fourth scene: Venice, a year on the canals.
// One 4D signed distance field, f(x, y, z, t). Like the others it is a complete file:
// paste it into Shadertoy's Image tab.
//
// The year starts on 1 March: s = 0 spring, 0.25 summer, 0.50 autumn, 0.75 winter.
// The city is one flat plate with the canals cut out of it: wet(q) says how far the nearest water is.
// Rain, mist, confetti and glows are drawn after the march.

#define PI 3.14159265
#define TAU 6.2831853

// The host splits a frame into passes: 0 clock, 1 cone, 2 trace, 3 shade.
// Shadertoy does everything in one: 4.
#ifdef DIORAMARCH_HOST
  #define VIEW uView
#else
  #define PASS 4
  #define VIEW 0            // 0 beauty, 1 steps, 2 normals, 3 materials, 4 safety
  #define YEAR_SECONDS 144.0
  #define DAY_SECONDS  30.0
#endif

#define MAX_STEPS   150
#define SHADOW_STEPS 44
#define STEP_SCALE  0.95

// ---- Material IDs ----------------------------------------------------------
#define M_LAND     1.
#define M_WATER    2.
#define M_QUAY     3.
#define M_HOUSE    4.
#define M_ROOF     5.
#define M_CHURCH   6.
#define M_DOME     7.
#define M_TOWER    8.
#define M_PALACE   9.
#define M_BRIDGE   10.
#define M_GONDOLA  11.
#define M_PEOPLE   12.
#define M_POLE     13.
#define M_PARASOL  14.
#define M_LAMP     15.
#define M_PLINTH   16.
#define M_CLOUD    17.
#define M_MOON     18.
#define M_GOLD     19.
#define M_PLANK    20.
#define M_TREE     21.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_CITY       1.
#define O_HOUSE      2.
#define O_CHURCH     3.
#define O_BELL_TOWER 4.
#define O_PALACE     5.
#define O_BASILICA   6.
#define O_BRIDGE     7.
#define O_GONDOLA    8.
#define O_PERSON     9.
#define O_POLE       10.
#define O_PARASOL    11.
#define O_STREET_LAMP 12.
#define O_STEAMER    13.
#define O_MOON       14.
#define O_CLOUD      15.
#define O_WALKWAY    16.
#define O_TREE       17.

// ---- Layout ----------------------------------------------------------------
// Local axes: x to the right, z towards the opening camera.
const vec2  D = vec2(.58104, .81388), R = vec2(.81388, -.58104);
vec3 loc(vec3 p){ return vec3(dot(p.xz, R), p.y, dot(p.xz, D)); }
vec3 wor(vec3 q){ vec2 w = q.x*R + q.z*D; return vec3(w.x, q.y, w.y); }
const float SEA_R   = 3.1;
const float TABLE_Y = -0.78;
const float BOUND_R = 3.35;
const float BOUND_Y = 2.75;
const float QUAY   = .080;                       // height of the pavement
const vec2  CHURCH = vec2(-1.12, .60);
const vec2  TOWER  = vec2(1.16, .36);
const vec2  PALACE = vec2(1.98, .74);
const vec2  DOMES  = vec2(1.96, .20);            // the basilica
const vec4  SIDE[4] = vec4[4](vec4(-.12, .10, 1.6, -1.), vec4(-.44, .09, 1.8, 1.), vec4(-1.42, .12, 1.5, 1.), vec4(-1.62, .10, 1.9, -1.));      // small canals: z, swing, how fast, which bank
const vec3  STEPS[4] = vec3[4](vec3(-.62, 0., 0.), vec3(-1.95, 0., 0.), vec3(1.42, 1., 0.), vec3(1.25, 2., 0.));      // small bridges: x, over which canal
const vec2  ISLE   = vec2(1.28, 2.28);           // the small island in front, and its radius
const float ISLE_R = .40;
const float RIALTO = -.756;                      // here the big canal runs straight
const float STEEP  = .95;                        // ground() is never steeper than .3
float gGround;                                   // ground() under the point map() works on
float gFree = 0.;                                // 1: occlusion() asks, cell walls do not count
float gSteep = STEEP, gCoarse = 0.;              // rays() sets these; 1: shadow or occlusion asks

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
vec2 turn(vec2 v, float a){ float c = cos(a), s = sin(a); return vec2(c*v.x - s*v.y, s*v.x + c*v.y); }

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
float egg(vec3 p, vec3 r){ return (length(p/r) - 1.)*min(r.x, min(r.y, r.z)); }
bool far(inout vec3 res, float b, float margin){ if (b < min(margin, res.x)) return false; if (b < res.x) res = vec3(b, 0., 0.); return true; }
void put(inout vec3 res, float d, float m, float id){ if (d < res.x) res = vec3(d, m, id); }

// ---- Clock: everything below is a pure function of (t, age, day) -----------
float gT, gAge, gS, gHour;
float gNight, gRain, gFall, gTide, gFog, gParty, gRace, gLamp, gBuilt, gHigh, gTown, gSea;
vec3  gL, gLCol, gLook;
vec4  gBoat[10], gMan[6];                        // place and heading. Boats: five gondolas, four racers, the steamer
vec4  gMoon, gSize;                              // gSize: gondolas, racers, steamer, people

float hill(vec2 q, vec2 c, float k){ q -= c; return exp(-dot(q, q)*k); }
float cone(vec2 q, vec2 c, float k, float w){ q -= c; float r = dot(q, q); return exp(-k*r/(sqrt(r) + w)); }
float span(float x, float a, float b, float c, float d){ return smoothstep(a, b, x)*(1. - smoothstep(c, d, x)); }
float grand(float z){ return .10 + .42*sin(1.7*z + 2.856); }                                     // the big canal's middle
float side(int i, float x){ vec4 K = SIDE[i]; return K.x + K.y*sin(K.z*x + float(i)); }
// Distance to the nearest water, below 0 on the water. Never too large.
float wet(vec2 q){
  float d = min((abs(q.x - grand(q.y)) - .270)*.81, 1.12 - q.y); for (int i = 0; i < 4; i++){ vec4 K = SIDE[i]; d = min(d, max((abs(q.y - side(i, q.x)) - .095)*.98, .2 - q.x*K.w)); } return max(d, ISLE_R - length(q - ISLE));
}
float ground(vec2 q){ return -.30 + .020*sin(2.1*q.x + 1.)*sin(1.7*q.y); }

void setClock(float t, float age, float day){
  gT = t; gAge = age; gS = fract(age); gHour = fract(day)*24.;
  float A = age, a = (gHour - 6.)/12.*PI, up = sin(a), e = up; bool isDay = up > 0.; gNight = 1. - smoothstep(-.2, .22, e); up = abs(up); if (!isDay) a -= PI;
  float s = gS;
  gRain  = pulse(s, .600, .625, .672, .695); gFall = 0.;
  gHigh  = pulse(s, .615, .660, .700, .745); gTide = .004*sin(t*.23) + .104*gHigh;
  gFog   = pulse(s, .725, .755, .790, .822);
  gRace  = pulse(s, .500, .512, .568, .580)*step(.6, age);
  gParty = pulse(s, .895, .910, .985, .998)*step(.6, age);
  gTown  = smoothstep(.04, .46, age); gBuilt = smoothstep(.10, .42, age);
  gLamp  = smoothstep(.20, .70, max(gNight, .55*gRain))*gBuilt;
  gMoon  = vec4(-1.7*cos(a) + .5, 1.72 + .42*up, -2.10 + .10*up, smoothstep(.35, .95, gNight)*(1. - gRain)*(1. - .7*gFog));
  gL = isDay ? normalize(vec3(-cos(a)*.95, .24 + up*.95, .55)) : normalize(vec3(gMoon.x*.7, 1.5, -.30)); gL = wor(gL);
  gLCol = isDay ? mix(vec3(1., .48, .22), vec3(1., .94, .80), smoothstep(.05, .6, up))*1.45*smoothstep(0., .22, up) : vec3(.40, .52, .84)*.72*smoothstep(0., .25, up);
  gLCol *= 1. - .60*gRain - .35*gFog;

  float calm_ = (1. - smoothstep(.3, .8, gRain))*gBuilt;
  gSize = vec4(calm_, gRace, gBuilt, smoothstep(6.6, 7.4, gHour)*(1. - smoothstep(22.4, 23.4, gHour))*gBuilt*(1. - smoothstep(.3, .7, gRain)));
  for (int i = 0; i < 4; i++){ float f = float(i), d = i % 2 == 0 ? 1. : -1., k = fract(t*(.0125 + .0015*f) + f*.27), z = mix(-2.75, 1.9, d > 0. ? k : 1. - k), g = .714*cos(1.7*z + 2.856); gBoat[i] = vec4(grand(z) + .115*d*(i < 2 ? 1. : .92), gTide + .003*sin(t*1.3 + f), z, atan(g*d, d)); }
  gBoat[4] = vec4(-.95 + .05*sin(t*.10), gTide + .003*sin(t*1.1), 1.93 + .03*sin(t*.13), 1.35 + .12*sin(t*.09));
  for (int i = 0; i < 4; i++){ float f = float(i), k = fract(t*.034 + .035*sin(t*.09 + f*2.) - .02*f), x = mix(-2.3, 2.3, k); gBoat[5 + i] = vec4(x, gTide + .003*sin(t*2. + f), 1.37 + .135*f - .010*x*x, 1.57); }
  float w = t*.045; gBoat[9] = vec4(-.55 + 1.05*sin(w), gTide, 2.12 + .20*sin(2.*w), atan(1.05*cos(w), .40*cos(2.*w)));
  for (int i = 0; i < 6; i++){ float f = float(i); vec2 m = vec2(.78 + .15*f - (i == 3 ? .02 : 0.), .70 + .17*sin(f*2.7)) + .07*vec2(sin(t*.21 + f*2.), cos(t*.17 + f)); if (i == 5) m = vec2(-.62, .92) + .05*vec2(sin(t*.2), cos(t*.17)); gMan[i] = vec4(m.x, QUAY + .030*gHigh, m.y, atan(cos(t*.21 + f*2.), -sin(t*.17 + f))); }
  gLook = wor(vec3(.10, .32, .20));
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
// The host runs setClock in a vertex shader, captures these rows in a buffer, and
// every pass reads them back. Add a clock global here when you add one above.
// Lists are read straight from the buffer: copied into global arrays they would not fit the registers.
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i < 10) return gBoat[i];
  if (i < 16) return gMan[i - 10];
  if (i == 16) return gMoon;
  if (i == 17) return gSize;
  if (i == 18) return vec4(gL, gT);
  if (i == 19) return vec4(gLCol, gAge);
  if (i == 20) return vec4(gLook, gS);
  if (i == 21) return vec4(gHour, gNight, gRain, gFall);
  if (i == 22) return vec4(gTide, gFog, gParty, gRace);
  if (i == 23) return vec4(gLamp, gBuilt, gHigh, gTown);
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gMoon = uClockRow[16];
  gSize = uClockRow[17];
  gL = uClockRow[18].xyz; gT = uClockRow[18].w;
  gLCol = uClockRow[19].xyz; gAge = uClockRow[19].w;
  gLook = uClockRow[20].xyz; gS = uClockRow[20].w;
  gHour = uClockRow[21].x; gNight = uClockRow[21].y; gRain = uClockRow[21].z; gFall = uClockRow[21].w;
  gTide = uClockRow[22].x; gFog = uClockRow[22].y; gParty = uClockRow[22].z; gRace = uClockRow[22].w;
  gLamp = uClockRow[23].x; gBuilt = uClockRow[23].y; gHigh = uClockRow[23].z; gTown = uClockRow[23].w;
}
#endif
#endif
#if defined(DIORAMARCH_HOST) && PASS > 0
  #define BOAT(i) uClockRow[(i)]
  #define MAN(i) uClockRow[10 + (i)]
#else
  #define BOAT(i) gBoat[i]
  #define MAN(i) gMan[i]
#endif

// ---- The plate the city stands on ------------------------------------------
void land(inout vec3 res, vec3 p, vec3 q){ put(res, max(length(p.xz) - SEA_R, (q.y - gGround)*gSteep), M_LAND, 0.); }
void city(inout vec3 res, vec3 p, vec3 q, float w){ own(res, O_CITY, 0.); put(res, max(max(length(p.xz) - SEA_R + .001, q.y - QUAY), -w), M_QUAY, 0.); }

// ---- Houses ----------------------------------------------------------------
const float LOT = .285;
vec2 lot(vec2 q, out vec2 c){ vec2 g = turn(q, .18); float row = floor(g.y/LOT), off = h11(row + 4.)*LOT; c = vec2(floor((g.x + off)/LOT), row); return (c + .5)*LOT - vec2(off, 0.); }      // the middle of the lot, in the turned grid
bool plot(vec2 m){
  if (m.y > 1.2 || wet(m) < .150 || length(m) > 2.84 || length(m - CHURCH) < .66 || max(abs(m.x - 1.50) - 1.12, abs(m.y - .50) - .74) < 0. || max(abs(m.x - .51) - .66, abs(m.y - RIALTO) - .22) < 0.) return false;
  for (int i = 0; i < 4; i++){ vec3 B = STEPS[i]; if (max(abs(m.x - B.x) - .20, abs(m.y - side(int(B.y), B.x)) - .32) < 0.) return false; } return true;
}
void houses(inout vec3 res, vec3 q, float w){
  if (gTown < .01 || far(res, max(q.y - .56, -w), .05)) return; vec2 c, mid = lot(q.xz, c), g = turn(q.xz, .18) - mid, e = .5*LOT - abs(g); own(res, O_HOUSE, c.x + 64.*c.y); float wall = min(e.x, e.y) + .008; if (wall < res.x && gFree < .5) res = vec3(wall, 0., 0.);
  float k = h21(c + 11.), k2 = h21(c + 23.); if (far(res, sdBox(vec3(g.x, q.y - .28, g.y), vec3(.132, .28, .132)), .04)) return; if (!plot(turn(mid, -.18))) return; float up = smoothstep(.04 + .20*k2, .32 + .20*k2, gAge); if (up < .02) return;
  float h = .15 + .18*k, b = .118 - .012*k2; vec3 v = vec3(g.x, q.y - QUAY + (h + .14)*(1. - up), g.y); put(res, sdBox(v - vec3(0, h*.5 - .02, 0), vec3(b, h*.5 + .02, b)), M_HOUSE, k);
  float m = max(abs(v.x), abs(v.z)); put(res, max(dot(vec2(m - b - .012, v.y - h), vec2(.45, .893)), h - .004 - v.y), M_ROOF, k); vec3 s = v - vec3(.052*(k > .5 ? 1. : -1.), h + .055, .040*(k2 > .5 ? 1. : -1.)); put(res, min(sdBox(s, vec3(.011, .045, .011)), max(dot(vec2(max(abs(s.x), abs(s.z)) - .012, .040 - s.y), vec2(.93, .37)), s.y - .068)), M_HOUSE, 2.);
}

// ---- The church at the mouth of the canal ----------------------------------
void church(inout vec3 res, vec3 q){
  if (gBuilt < .02) return; vec3 l = q - vec3(CHURCH.x, QUAY - 1.15*(1. - gBuilt), CHURCH.y); if (far(res, max(length(l.xz) - .50, abs(l.y - .44) - .56), .08)) return; own(res, O_CHURCH, 0.); float a = atan(l.z, l.x), S8 = TAU/8., b = a - S8*(floor(a/S8) + .5), r = length(l.xz); vec3 v = vec3(r*cos(b), l.y, r*sin(b));
  float d = max(v.x - .300, l.y - .270); d = min(d, max(v.x - .340, l.y - .035)); d = min(d, max(v.x - .325, abs(l.y - .270) - .012)); d = min(d, max(v.x - .205, abs(l.y - .34) - .090)); d = min(d, max(v.x - .222, abs(l.y - .430) - .010)); put(res, max(d, -l.y - .05), M_CHURCH, 0.);
  put(res, max(length(vec2(v.x - .222, l.y - .322)) - .044, abs(v.z) - .018), M_CHURCH, 1.);      // the scrolls round the drum
  vec3 e = l - vec3(0, .430, 0); put(res, max(length(e*vec3(1., .86, 1.)) - .200, -e.y)*.86, M_DOME, 0.); put(res, sdCyl(l - vec3(0, .690, 0), .034, .050, .004), M_CHURCH, 2.); put(res, max(length(l - vec3(0, .735, 0)) - .038, .735 - l.y), M_DOME, 0.); put(res, sdCapsule(l, vec3(0, .76, 0), vec3(0, .835, 0), .0065, .0045), M_GOLD, 0.);
  own(res, O_CHURCH, 1.); vec3 t = l - vec3(-.10, 0, -.36); put(res, max(length((t - vec3(0, .27, 0))*vec3(1., .9, 1.)) - .115, .27 - t.y)*.9, M_DOME, 0.); put(res, sdCyl(t - vec3(0, .12, 0), .122, .155, .004), M_CHURCH, 2.); vec3 u = vec3(abs(t.x) - .165, t.yz); put(res, sdBox(u - vec3(0, .22, 0), vec3(.030, .26, .030)), M_CHURCH, 3.); put(res, max(length(vec3(u.x, u.y - .485, u.z)) - .036, .480 - u.y), M_DOME, 0.);
  own(res, O_CHURCH, 2.); vec3 f = l - vec3(0, .10, .315); d = max(sdBox(f, vec3(.105, .150, .030)), dot(vec2(abs(f.x), f.y - .150), vec2(.42, .907))); put(res, d, M_CHURCH, 4.); put(res, sdBox(l - vec3(0, .012, .400), vec3(.150, .018, .055)), M_CHURCH, 2.);
}

// ---- The square --------------------------------------------------------------
void square_(inout vec3 res, vec3 q){
  if (gBuilt < .02 || far(res, sdBox(q - vec3(1.62, .70, .50), vec3(1.0, .82, .66)), .08)) return; own(res, O_BELL_TOWER, 0.); float dy = QUAY - 1.45*(1. - gBuilt); vec3 l = q - vec3(TOWER.x, dy, TOWER.y); if (!far(res, sdBox(l - vec3(0, .68, 0), vec3(.10, .74, .10)), .06)){ float m = max(abs(l.x), abs(l.z)); put(res, max(m - .070, abs(l.y - .42) - .46), M_TOWER, 0.); put(res, max(m - .080, abs(l.y - .885) - .014), M_CHURCH, 2.); put(res, max(m - .066, abs(l.y - .96) - .070), M_TOWER, 1.); put(res, max(m - .078, abs(l.y - 1.035) - .012), M_CHURCH, 2.); put(res, max(dot(vec2(m - .068, l.y - 1.045), vec2(.968, .25)), 1.04 - l.y), M_DOME, 0.); put(res, sdCapsule(l, vec3(0, 1.29, 0), vec3(0, 1.35, 0), .0100, .0060), M_GOLD, 0.); }
  own(res, O_PALACE, 0.); l = q - vec3(PALACE.x, dy, PALACE.y); if (!far(res, sdBox(l - vec3(0, .18, 0), vec3(.45, .24, .20)), .06)){ put(res, sdBox(l - vec3(0, .235, 0), vec3(.42, .115, .165)), M_PALACE, 0.); put(res, sdBox(l - vec3(0, .040, 0), vec3(.372, .100, .117)), M_PALACE, 1.); vec2 g = vec2(abs(l.x) - .42, abs(l.z) - .165); float px = l.x - .060*clamp(floor(l.x/.060 + .5), -7., 7.), pz = l.z - .055*clamp(floor(l.z/.055 + .5), -3., 3.); float d = min(length(vec2(px, g.y + .012)), length(vec2(g.x + .012, pz))) - .0095; put(res, max(d, abs(l.y - .055) - .070), M_PALACE, 2.); put(res, sdBox(l - vec3(0, .355, 0), vec3(.428, .008, .173)), M_PALACE, 2.); if (gCoarse < .5) put(res, max(max(max(g.x, g.y) - .003, -max(g.x, g.y) - .012), abs(l.y - .372) - .016 + .012*abs(sin(l.x*52. + l.z*52.)))*.70, M_PALACE, 2.); }
  own(res, O_BASILICA, 0.); l = q - vec3(DOMES.x, dy, DOMES.y); if (!far(res, sdBox(l - vec3(0, .22, 0), vec3(.29, .30, .24)), .06)){ put(res, sdBox(l - vec3(0, .10, 0), vec3(.25, .13, .20)), M_CHURCH, 5.); float x = l.x + .25, z = l.z - .080*clamp(floor(l.z/.080 + .5), -2., 2.); put(res, max(length(vec2(z, l.y - .215)) - .038, abs(x) - .016), M_CHURCH, 6.); vec3 e = l - vec3(0, .235, 0); float d = max(length(e*vec3(1., .85, 1.)) - .095, -e.y); vec3 f = vec3(abs(l.x) - .160, e.y, l.z); d = min(d, max(length(f*vec3(1., .85, 1.)) - .070, -e.y)); f = vec3(l.x, e.y, abs(l.z) - .135); d = min(d, max(length(f*vec3(1., .85, 1.)) - .066, -e.y)); put(res, d*.85, M_DOME, 1.); float s = min(length(l.xz), min(length(vec2(abs(l.x) - .160, l.z)), length(vec2(l.x, abs(l.z) - .135)))); put(res, max(s - .0055, abs(l.y - .335) - .045), M_GOLD, 0.); }
  for (int i = 0; i < 5; i++){ own(res, O_PARASOL, float(i)); float f = float(i), up = gBuilt*(1. - gHigh); if (up < .03) continue; vec3 v = q - vec3(.72 + .135*f, QUAY, .16 + .045*sin(f*2.4)); if (far(res, length(v - vec3(0, .06, 0)) - .085, .04)) continue; v /= up; float r = length(v.xz); put(res, max(abs(dot(vec2(r, v.y - .118), vec2(.45, .893))) - .003, r - .055)*up, M_PARASOL, f); put(res, sdCapsule(v, vec3(0), vec3(0, .115, 0), .0035, .0035)*up, M_LAMP, 1.); put(res, sdCyl(v - vec3(0, .040, 0), .024, .003, .001)*up, M_PARASOL, 5.); }
  own(res, O_POLE, 9.); vec3 c = q - vec3(1.27, dy, .985); c.x = abs(c.x) - .13; put(res, sdCyl(c - vec3(0, .17, 0), .017, .17, .002), M_CHURCH, 2.); put(res, sdBox(c - vec3(0, .345, 0), vec3(.026, .010, .026)), M_CHURCH, 2.); put(res, sdBox(c - vec3(0, .372, 0), vec3(.005, .009, .016)) - .003, M_GOLD, 0.);
}
void isle(inout vec3 res, vec3 q){
  vec3 l = q - vec3(ISLE.x, QUAY - .60*(1. - gBuilt), ISLE.y); if (gBuilt < .02 || far(res, max(length(l.xz) - .36, abs(l.y - .27) - .30), .07)) return; own(res, O_CHURCH, 3.); l.xz = turn(l.xz, .35); vec3 v = l - vec3(.03, 0, -.02); float ax = abs(v.x);
  float d = max(sdBox(v - vec3(0, .09, 0), vec3(.070, .115, .140)), dot(vec2(ax, v.y - .185), vec2(.45, .893))); put(res, d, M_HOUSE, 3.); put(res, max(sdBox(v - vec3(0, .10, .145), vec3(.076, .115, .010)), dot(vec2(ax, v.y - .205), vec2(.45, .893))), M_CHURCH, 2.); put(res, sdBox(v - vec3(0, .035, .154), vec3(.017, .038, .003)), M_LAMP, 1.); put(res, sdCyl(v - vec3(0, .195, -.055), .050, .035, .003), M_CHURCH, 2.); put(res, max(length(v - vec3(0, .228, -.055)) - .055, .228 - v.y), M_DOME, 0.);
  own(res, O_BELL_TOWER, 1.); vec3 t = l - vec3(-.12, 0, -.10); float m = max(abs(t.x), abs(t.z)); put(res, max(m - .029, abs(t.y - .18) - .20), M_HOUSE, 3.); put(res, max(m - .034, abs(t.y - .385) - .008), M_CHURCH, 2.); put(res, max(dot(vec2(m - .028, t.y - .392), vec2(.955, .296)), .388 - t.y), M_DOME, 0.);
  for (int i = 0; i < 4; i++){ own(res, O_TREE, float(i)); float f = float(i); vec3 c = l - vec3(i < 2 ? -.17 + .06*f : .16 + .055*(f - 2.), 0, i < 2 ? .08 + .10*f : .10 - .16*(f - 2.)); float h = .15 + .04*sin(f*2.6); put(res, (length((c - vec3(0, h*.62, 0))*vec3(1., .235/(h*1.35), 1.)) - .031)*.92, M_TREE, f); put(res, sdCapsule(c, vec3(0), vec3(0, .04, 0), .006, .006), M_PLANK, 0.); }
}
void walkway(inout vec3 res, vec3 q){ if (gHigh < .05) return; own(res, O_WALKWAY, 0.); vec3 l = q - vec3(1.12, QUAY + .028*gHigh, .62); l.z -= .14*clamp(sin(l.x*3.2), -1., 1.); float x = l.x - .13*clamp(floor(l.x/.13 + .5), -4., 4.); put(res, sdBox(vec3(x, l.yz), vec3(.061, .006, .040))*.88, M_PLANK, 0.); put(res, sdBox(vec3(x, l.y + .025, abs(l.z) - .030), vec3(.006, .025, .006))*.88, M_PLANK, 0.); }

// ---- Bridges ---------------------------------------------------------------
void bridges(inout vec3 res, vec3 q){
  if (gBuilt < .02) return; vec3 l = q - vec3(grand(RIALTO), -.40*(1. - gBuilt), RIALTO); if (!far(res, sdBox(l - vec3(0, .20, 0), vec3(.47, .27, .15)), .07)){ own(res, O_BRIDGE, 0.); float ax = abs(l.x), top = QUAY + .200*(1. - ax*ax/.2025); float d = max(max(l.y - top, abs(l.z) - .125), max(ax - .45, -l.y - .05))*.74; d = max(d, -(length(vec2(l.x, l.y + .045)) - .262)); put(res, d, M_BRIDGE, 0.); put(res, max(max(abs(l.y - top - .012) - .020, abs(abs(l.z) - .122) - .008), ax - .45)*.74, M_BRIDGE, 1.);
    put(res, max(max(abs(l.y - top - .040) - .042, abs(abs(l.z) - .062) - .030), max(ax - .34, .045 - ax))*.74, M_BRIDGE, 2.); vec3 c = l - vec3(0, QUAY + .245, 0); d = max(sdBox(c, vec3(.046, .070, .094)), dot(vec2(ax, c.y - .072), vec2(.55, .835))); d = max(d, -max(length(vec2(l.x, max(c.y - .015, 0.))) - .030, c.y - .05)); put(res, d, M_BRIDGE, 1.); }
  for (int i = 0; i < 4; i++){ own(res, O_BRIDGE, 1. + float(i)); vec3 B = STEPS[i]; l = q - vec3(B.x, -.30*(1. - gBuilt), side(int(B.y), B.x)); if (far(res, sdBox(l - vec3(0, .10, 0), vec3(.07, .11, .20)), .05)) continue; float top = QUAY + .072*(1. - l.z*l.z/.0361), ax = abs(l.x), d = max(max(l.y - top, ax - .052), max(abs(l.z) - .19, -l.y - .05))*.79; d = max(d, -(length(l.yz + vec2(.005, 0)) - .108)); put(res, d, M_BRIDGE, 3.); put(res, max(max(abs(l.y - top - .012) - .020, abs(ax - .050) - .006), abs(l.z) - .19)*.79, M_BRIDGE, 1.); }
}

// ---- Boats and people ------------------------------------------------------
void person(inout vec3 res, vec3 v, float s, float f, float swing, float hat){
  v /= s; vec3 m = vec3(abs(v.x), v.yz); float g = v.x > 0. ? 1. : -1., d = sdCapsule(m, vec3(.010, .058, 0), vec3(.011, .008, g*swing), .0105, .0095); d = min(d, sdCapsule(v, vec3(0, .066, 0), vec3(0, .096, .003), .0205, .0170)); d = min(d, sdCapsule(m, vec3(.020, .098, 0), vec3(.030, .070, .018 - g*swing), .0085, .0070)); put(res, d*s, M_PEOPLE, f);
  vec3 h = v - vec3(0, .130, .003); put(res, (length(h) - .0160)*s, M_PEOPLE, 20.); if (hat > .5) put(res, min(sdCyl(h - vec3(0, .009, 0), .0290, .0025, .001), length((h - vec3(0, .012, 0))*vec3(1., .9, 1.)) - .0150)*s, M_PEOPLE, 21.); else put(res, max(length(h - vec3(0, .003, -.002)) - .0180, -h.y + .004)*s, M_PEOPLE, 22. + f);
}
void gondola(inout vec3 res, vec3 l, float s, float id, bool race){
  l /= s; float bend = l.y - 1.15*l.z*l.z, ax = abs(l.x), h = length(vec2(ax + .60, l.z)); float d = max(max(h - .640, abs(bend - .006) - .024), -max(h - .628, .012 - bend))*.70; put(res, d*s, M_GONDOLA, race ? 1. + id : 0.); put(res, sdBox(l - vec3(0, .068, .232), vec3(.0035, .024, .006))*s, M_GOLD, 1.);
  if (race){ for (int i = 0; i < 2; i++){ vec3 v = l - vec3(0, .008, i == 0 ? -.085 : .070); person(res, v*s, .72*s, id, .02*sin(gT*4. + id), 0.); vec3 o = vec3(v.x*(i == 0 ? 1. : -1.), v.yz); put(res, sdCapsule(o, vec3(.02, .085, .02), vec3(.150, -.02, -.055 + .035*sin(gT*4. + id)), .0040, .0055)*s, M_PLANK, 0.); } }
  else { vec3 v = l - vec3(0, .030, -.135); person(res, v*s, .74*s, 2., .012*sin(gT*1.6 + id), 1.); put(res, sdCapsule(v, vec3(.018, .085, .02), vec3(.085, -.045, -.04 + .030*sin(gT*1.6 + id)), .0040, .0055)*s, M_PLANK, 0.); put(res, (sdBox(l - vec3(0, .022, .010), vec3(.020, .012, .026)) - .004)*s, M_PARASOL, 6.); }
}
void boats(inout vec3 res, vec3 q, float w){
  if (w > res.x) return; if (gSize.x > .05) for (int i = 0; i < 5; i++){ own(res, O_GONDOLA, float(i)); vec4 B = BOAT(i); float s = .92*gSize.x*smoothstep(2.75, 2.45, abs(B.z + .1)); if (s < .05) continue; vec3 l = q - B.xyz; if (far(res, length(l - vec3(0, .05, 0)) - .27*s, .05)) continue; l.xz = turn(l.xz, B.w); gondola(res, l, s, float(i), false); }
  if (gSize.y > .05) for (int i = 5; i < 9; i++){ own(res, O_GONDOLA, float(i)); vec4 B = BOAT(i); float s = .95*gSize.y*smoothstep(2.3, 2.0, abs(B.x)); if (s < .05) continue; vec3 l = q - B.xyz; if (far(res, length(l - vec3(0, .05, 0)) - .27*s, .05)) continue; l.xz = turn(l.xz, B.w); gondola(res, l, s, float(i - 5), true); }
  float s = gSize.z*(1. - gSize.y); if (s > .05){ own(res, O_STEAMER, 0.); vec4 B = BOAT(9); vec3 l = q - B.xyz; if (!far(res, length(l - vec3(0, .06, 0)) - .33*s, .06)){ l.xz = turn(l.xz, B.w); l /= s; vec3 m = vec3(abs(l.x), l.yz); float d = max(length(vec2(m.x + .42, m.z)) - .505, abs(l.y - .015) - .035); put(res, d*s, M_GONDOLA, 6.); put(res, (sdBox(l - vec3(0, .085, -.02), vec3(.055, .034, .165)) - .006)*s, M_GONDOLA, 7.); put(res, (sdBox(l - vec3(0, .128, -.02), vec3(.066, .003, .180)) - .003)*s, M_GONDOLA, 8.); put(res, (sdBox(l - vec3(0, .150, .080), vec3(.030, .020, .028)) - .004)*s, M_GONDOLA, 7.); } }
}
void poles(inout vec3 res, vec3 q){
  if (gBuilt < .3) return; if (!far(res, sdBox(q - vec3(.15, .12, 1.20), vec3(1.30, .20, .06)), .05)){ own(res, O_POLE, 0.); float f = floor((q.x + 1.05)/.20 + .5); f = q.x < .05 ? clamp(f, 0., 3.) : clamp(f, 8., 12.);      // none in the mouth of the canal
    vec3 l = q - vec3(-1.05 + .20*f, 0., 1.19 + .02*sin(f*2.)); { put(res, sdCapsule(l, vec3(0, -.2, 0), vec3(.012*sin(f*3.), .185 + .03*sin(f*5.), 0), .0095, .0085)*.95, M_POLE, f); } }
  for (int i = 0; i < 6; i++){ own(res, O_STREET_LAMP, float(i)); float f = float(i); vec3 l = q - vec3(i < 4 ? .62 + .52*f : -1.62 + 1.02*(f - 4.), QUAY, 1.055); if (far(res, sdCapsule(l, vec3(0), vec3(0, .22, 0), .035, .035), .04)) continue; put(res, sdCapsule(l, vec3(0), vec3(0, .185, 0), .0065, .0045), M_LAMP, 1.); vec3 m = vec3(abs(l.x) - .024, l.y - .200, l.z); put(res, min(length(m) - .0135, length(l - vec3(0, .222, 0)) - .0135), M_LAMP, 0.); }
}
void folk(inout vec3 res, vec3 q){
  if (gSize.w < .05 || far(res, q.y - .30, .05)) return; for (int i = 0; i < 6; i++){ own(res, O_PERSON, float(i)); vec4 F = MAN(i); vec3 v = q - F.xyz; if (far(res, length(v - vec3(0, .07, 0)) - .10, .04)) continue; v.xz = turn(v.xz, F.w); person(res, v, .88*gSize.w, float(i) + (gParty > .5 ? 7. : 0.), .012*sin(gT*3. + float(i)*2.), gParty > .5 ? 1. : 0.); }
}
void clouds(inout vec3 res, vec3 p){
  for (int i = 0; i < 3; i++){ own(res, O_CLOUD, float(i));
    float f = float(i), a = gT*.035 + f*2.1 + 2.2, z = (.88 - .10*f)*(1. + .25*gRain); vec3 c = vec3(1.9*cos(a), 2.40 - .10*f, 1.9*sin(a)), v = p - c; if (far(res, length(v) - .56, .10)) continue;
    v.xz = vec2(v.x*cos(a) + v.z*sin(a), -v.x*sin(a) + v.z*cos(a)); v /= z; v.y *= 1.4; float d = length(v - vec3(0, .02, 0)) - .15; d = smin(d, length(v - vec3(.02, -.03, .19)) - .115, .08); d = smin(d, length(v - vec3(-.03, -.03, -.20)) - .125, .08); d = smin(d, length(v - vec3(.10, -.03, -.05)) - .10, .08);
    put(res, (d + .014*sin(15.*v.x + gT*.3)*sin(15.*v.y)*sin(15.*v.z))/1.80*z, M_CLOUD, f); }
}

// ---- f(x, y, z, t) -> distance, material, instance -------------------------
vec3 map(vec3 p){
  vec3 q = loc(p), res = vec3(sdCyl(p - vec3(0, -.64, 0), 3.28, .14, .035), M_PLINTH, 0.);
  gGround = ground(q.xz); float w = wet(q.xz);
  land(res, p, q);
  city(res, p, q, w);
  own(res, 0., 0.);                             // the ground ends here
  houses(res, q, w); church(res, q); square_(res, q); isle(res, q); walkway(res, q); bridges(res, q); boats(res, q, w); poles(res, q); folk(res, q);
  float b = 1.48 - q.y; if (b > min(.15, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); } else { if (gMoon.w > .03){ own(res, O_MOON, 0.); put(res, length(q - gMoon.xyz) - .20*gMoon.w, M_MOON, 0.); } clouds(res, p); }
  own(res, 0., 0.);
  if (gSea > .5) put(res, max(length(p.xz) - SEA_R + .002, q.y - gTide), M_WATER, 0.);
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
    if (h.x < .0005*t) return vec4(t, h.yz, h.x);      // tolerance: below a pixel at full HD
    safe = h.x; gone = h.x*STEP_SCALE*far; far = 1.32; t += gone;
    last = h;
    if (t > lim.y && h.x*STEP_SCALE + t - gone > lim.y) return vec4(-1.);
  }
  // Out of steps while skimming a silhouette: take the surface if it is within a few
  // pixels. Reporting a miss here leaves dark specks along edges.
  return last.x < .004*t ? vec4(t, last.yz, last.x) : vec4(-1.);
}

// Everything the shading asks of map() goes through this one loop, as in the reef: the normal, occlusion
// and the sun's shadow. The compiler copies map() into every place that calls it, and pixels that wait in
// different copies cannot share the work. Do not add a second call.
// Returns the normal; the rest is left in gAO and gSun.
#define NORMAL 0
#define OCCLUSION 1
#define SUN 2
float gAO, gSun;
vec3 rays(int ask, vec3 rd, vec3 p, vec3 n, float e){
  bool solid = ask == NORMAL; float o = 0., w = 1., k = 1., t = 0.; vec2 lim = vec2(0); int i = 0; vec3 from = p + vec3(0, .002, 0);
  if (solid) n = vec3(0); gAO = gSun = 1.;
  for (int c = 0; c < SHADOW_STEPS + 9; c++){
    if (ask == SUN && i == 0){                              // does the sun reach this side at all?
      bool sees = dot(gLCol, vec3(1)) > .01 && (!solid || dot(n, gL) > 0.); if (solid) from = p + n*.006; lim = clipBound(from, gL, 0.); t = max(lim.x, .012);
      if (!sees || lim.y < lim.x){ gSun = sees ? 1. : 0.; break; }
    }
    vec3 s = .5773*(2.*vec3(((i + 3) >> 1) & 1, (i >> 1) & 1, i & 1) - 1.), x = ask == NORMAL ? p + s*e : ask == OCCLUSION ? p + n*.04*float(i + 1) : from + gL*t;
    gFree = ask == OCCLUSION ? 1. : 0.; gCoarse = ask == NORMAL ? 0. : 1.; gSteep = STEEP;
    vec3 m = map(x); float h = m.x; i++;
    if (ask == NORMAL){ n += s*h; if (i > 3){ n = normalize(n); n = normalize(n - rd*max(dot(n, rd), 0.)); i = 0; ask = OCCLUSION; } }
    else if (ask == OCCLUSION){ o += w*(.04*float(i) - h); w *= .7; if (i > 3){ gAO = clamp(1. - 2.6*o, 0., 1.); i = 0; ask = SUN; } }
    else {
      if (m.y > 0.) k = min(k, .5 + .5*h/(.045*t + .002));  // the edge of an empty cell casts no shadow
      // small steps near an edge: a longer one can jump over a thin roof, and that draws stripes
      float soft = .045*t + .002; t += max(h, abs(h) < soft ? max(.4*soft, .0035) : .014 + .022*t);
      if (k < 0. || t > lim.y || i >= SHADOW_STEPS){ k = max(k, 0.); gSun = k*k*(3. - 2.*k); break; }
    }
  }
  gFree = gCoarse = 0.; gSteep = STEEP; return n;
}

// ---- Shading ---------------------------------------------------------------
vec3 backdrop(vec3 rd){
  vec3 day = mix(vec3(.84, .82, .76), vec3(.28, .52, .74), smoothstep(-.25, .45, rd.y)), dusk = mix(vec3(1., .50, .26), vec3(.44, .28, .46), smoothstep(-.2, .35, rd.y)), night = mix(vec3(.054, .070, .140), vec3(.012, .019, .062), smoothstep(-.2, .4, rd.y));
  vec3 c = mix(mix(day, dusk, smoothstep(0., .45, gNight)), night, smoothstep(.45, 1., gNight)); c = mix(c, mix(vec3(.32, .34, .37), vec3(.045, .052, .075), gNight), .85*gRain); return mix(c, mix(vec3(.62, .64, .66), vec3(.075, .085, .115), gNight), .75*gFog);
}
vec3 skyLight(){ return mix(mix(vec3(.37, .43, .52), vec3(.068, .090, .175), gNight), mix(vec3(.30, .32, .36), vec3(.07, .085, .13), gNight), max(gRain, .7*gFog)); }

struct Surf { vec3 col, glow; float spec, gloss; };
// A pointed window: below 0 inside.
float ogive(vec2 u, vec2 b){ return max(abs(u.x) + .55*max(u.y - b.y*.2, 0.) - b.x, abs(u.y) - b.y); }
// Paint belongs to the thing it is on: patterns are drawn in the coordinates of what moves, not of the ground under it.
vec3 body(float id, float k, vec3 q){
  if (k == M_PEOPLE){ float r = .4, y = 0.; for (int i = 0; i < 10; i++){ vec4 B = BOAT(i); if (length(q.xz - B.xz) < r){ r = length(q.xz - B.xz); y = B.y; } } q.y -= y; }
  return q;
}
Surf surface(vec4 hit, vec3 p, vec3 n){
  Surf s = Surf(vec3(.4), vec3(0), .08, 20.); vec3 q = loc(p), m = loc(n); float id = hit.z, k = hit.y; vec3 bq = body(id, k, q); float nz = noise(bq.xz*23. + bq.y*19.)*.6 + noise(bq.xy*61. + bq.z*47.)*.4;
  if (k == M_LAND){ float y = ground(q.xz) - p.y; s.col = n.y < .5 ? mix(vec3(.15, .12, .09), vec3(.30, .23, .16), .5 + .5*sin(y*60. + 3.*noise(vec2(atan(q.z, q.x)*6., p.y*5.)))) : vec3(.14, .13, .09); }
  else if (k == M_QUAY){ if (n.y > .5){ vec2 g = turn(q.xz, .18)*17.; g.x += .5*mod(floor(g.y), 2.); vec2 f = abs(fract(g) - .5); s.col = mix(vec3(.40, .37, .33), vec3(.52, .48, .42), h21(floor(g)))*(1. - .22*smoothstep(.42, .48, max(f.x, f.y)))*(.88 + .2*nz); float sq = max(abs(q.x - 1.12) - .52, abs(q.z - .58) - .40); if (sq < 0.){ vec2 u = abs(fract(q.xz*vec2(5.2, 5.2)) - .5); s.col = mix(s.col*.92, vec3(.66, .63, .57), smoothstep(.030, .018, min(abs(max(u.x, u.y) - .40), abs(u.x + u.y - .40)))); } s.col = mix(s.col, vec3(.62, .60, .55), smoothstep(.030, .022, wet(q.xz))); s.spec = .25*gRain + .7*gHigh; s.gloss = 60.; } else { s.col = mix(vec3(.42, .30, .23), vec3(.56, .50, .42), step(.055, q.y))*(.75 + .4*nz)*(1. - .25*step(.42, abs(fract(q.y*38.) - .5))); s.col = mix(s.col, vec3(.09, .12, .055), smoothstep(.040, .008, q.y)); } }
  else if (k == M_HOUSE){
    if (id > 1.5) s.col = (id > 2.5 ? vec3(.62, .30, .19) : vec3(.46, .24, .16))*(.8 + .3*nz); else { vec2 c, mid = lot(q.xz, c); vec3 v = vec3(turn(q.xz, .18) - mid, 0.).xzy, t = vec3(turn(m.xz, .18), m.y).xzy; float k2 = h21(c + 23.), h = .15 + .18*id, up = smoothstep(.04 + .20*k2, .32 + .20*k2, gAge), pick = fract(id*7.3); v.y = q.y - QUAY + (h + .14)*(1. - up); vec3 wall = pick < .22 ? vec3(.62, .25, .15) : pick < .44 ? vec3(.74, .48, .20) : pick < .62 ? vec3(.74, .42, .34) : pick < .80 ? vec3(.76, .66, .48) : vec3(.58, .34, .26); s.col = wall*(.80 + .32*nz); s.col = mix(s.col, vec3(.40, .22, .16)*(.8 + .4*nz), smoothstep(.62, .72, noise(vec2(v.x + v.z, v.y)*15. + c*3.) + .25*smoothstep(.09, .0, v.y)));
      float u = abs(t.x) > .5 ? v.z : v.x, x = u - .070*clamp(floor(u/.070 + .5), -1., 1.), row = floor((v.y - .052)/.078), y = v.y - .052 - .078*(row + .5); bool ok = v.y > .052 && v.y < h - .012; float w = ogive(vec2(x, y), vec2(.0150, .0235)); vec2 cell = vec2(floor(u/.070 + .5) + 7.*sign(t.x + 2.*t.z), row + 3.*floor(abs(t.x) + .5)); if (ok){ s.col = mix(s.col, vec3(.70, .67, .60), smoothstep(.0065, .0045, w)); s.col = mix(s.col, vec3(.045, .055, .065), step(w, 0.)); float sh = max(abs(abs(x) - .0235) - .0068, abs(y + .003) - .0195); s.col = mix(s.col, pick < .5 ? vec3(.06, .20, .13) : vec3(.10, .22, .28), step(sh, 0.)*step(.4, h21(cell + c))); s.glow = vec3(1., .60, .25)*step(w, 0.)*step(.42, h21(cell + c*3.))*gLamp*1.25; }
      if (v.y < .052){ float dr = max(abs(u - .03) - .015, v.y - .044); s.col = mix(s.col, vec3(.16, .09, .055), step(dr, 0.)); } } }
  else if (k == M_ROOF){ vec2 g = turn(q.xz, .18), mg = turn(m.xz, .18); float u = abs(mg.x) > abs(mg.y) ? g.y : g.x; s.col = mix(vec3(.48, .19, .10), vec3(.66, .32, .17), fract(id*13.))*(.72 + .28*step(.35, fract(u*62.)))*(.78 + .4*nz)*(1. - .15*step(.8, fract(q.y*58.))); }
  else if (k == M_CHURCH){
    s.col = mix(vec3(.62, .60, .55), vec3(.76, .74, .68), nz); if (id < .5){ vec3 l = q - vec3(CHURCH.x, QUAY, CHURCH.y); float a = atan(l.z, l.x), S8 = TAU/8., b = a - S8*(floor(a/S8) + .5), x = length(l.xz)*sin(b); if (abs(m.y) < .3){ bool lo = l.y < .26; float w = lo ? ogive(vec2(x, l.y - .135), vec2(.040, .070)) : max(abs(abs(x) - .034) - .013, abs(l.y - .350) - .040); s.col = mix(s.col, vec3(.07, .085, .10), step(w, 0.)); s.col *= 1. - .25*step(abs(w - .007), .003); s.glow = vec3(1., .66, .32)*step(w, 0.)*gLamp*.9; if (lo) s.col *= 1. - .16*step(.40, abs(fract((abs(x) - .07)*26.) - .5))*step(.062, abs(x)); } }
    else if (id > 3.5 && id < 4.5){ vec3 l = q - vec3(CHURCH.x, QUAY, CHURCH.y); float w = max(length(vec2(l.x, max(l.y - .11, 0.))) - .034, l.y - .15); if (m.z > .5) s.col = mix(s.col, vec3(.12, .09, .07), step(w, 0.)); s.col *= 1. - .22*step(abs(abs(l.x) - .072), .006)*step(l.y, .20); }
    else if (id > 4.5 && id < 5.5){ vec3 l = q - vec3(DOMES.x, QUAY, DOMES.y); if (abs(m.y) < .5){ float u = abs(m.x) > .5 ? l.z : l.x, x = u - .080*clamp(floor(u/.080 + .5), -2., 2.), w = max(length(vec2(x, max(l.y - .080, 0.))) - .027, l.y - .12); s.col = mix(s.col, vec3(.80, .56, .18), step(abs(w - .004), .004)); s.col = mix(s.col, vec3(.10, .07, .05), step(w, 0.)); s.glow = vec3(1., .66, .28)*step(w, 0.)*gLamp*.8; } }
    else if (id > 5.5) s.col = mix(vec3(.78, .54, .16), vec3(.12, .26, .46), step(.5, noise(q.yz*90.))); }
  else if (k == M_DOME) s.col = mix(id > .5 ? vec3(.42, .46, .47) : vec3(.34, .43, .43), vec3(.52, .60, .58), nz)*(.92 + .08*step(.2, fract(atan(m.z, m.x)*3.8)));
  else if (k == M_TOWER){ vec3 l = q - vec3(TOWER.x, QUAY, TOWER.y); float u = abs(m.x) > .5 ? l.z : l.x; s.col = mix(vec3(.50, .20, .12), vec3(.62, .30, .19), nz)*(1. - .22*step(.34, abs(fract(u*28. + .5) - .5))*step(id, .5)); if (id > .5){ float x = u - .032*clamp(floor(u/.032 + .5), -1., 1.), w = max(length(vec2(x, max(l.y - .985, 0.))) - .0115, abs(l.y - .960) - .040); s.col = mix(vec3(.70, .67, .60), vec3(.06, .05, .05), step(w, 0.)); s.glow = vec3(1., .62, .26)*step(w, 0.)*gLamp; } else s.glow = s.col*vec3(1., .6, .3)*.35*gLamp*smoothstep(.0, .8, l.y); }
  else if (k == M_PALACE){ vec3 l = q - vec3(PALACE.x, QUAY, PALACE.y); if (id < .5){ float u = abs(m.x) > .5 ? l.z : l.x; vec2 g = fract(vec2(u + l.y, u - l.y)*24.); s.col = mix(vec3(.74, .55, .46), vec3(.80, .74, .66), step(.5, abs(g.x - .5) + abs(g.y - .5)))*(.92 + .12*nz); float x = u - .120*clamp(floor(u/.120 + .5), -3., 3.), w = ogive(vec2(x, l.y - .255), vec2(.026, .050)); s.col = mix(s.col, vec3(.80, .77, .70), smoothstep(.010, .007, w)); s.col = mix(s.col, vec3(.06, .06, .07), step(w, 0.)); s.glow = vec3(1., .64, .30)*step(w, 0.)*gLamp*1.1; if (l.y < .150) s.col = vec3(.74, .70, .62)*(1. - .4*step(length(vec2(fract(u/.060) - .5, (l.y - .138)*17.)) - .22, 0.)); } else if (id < 1.5){ s.col = vec3(.34, .27, .21); s.glow = vec3(1., .60, .26)*.35*gLamp; } else s.col = vec3(.74, .71, .64)*(.88 + .16*nz); }
  else if (k == M_BRIDGE){ s.col = mix(vec3(.60, .57, .51), vec3(.74, .71, .64), nz); if (id > 1.5 && id < 2.5){ float x = q.x - grand(RIALTO), top = QUAY + .200*(1. - x*x/.2025), w = max(abs(fract(x*17.) - .5)/17. - .017, q.y - top - .056); if (abs(m.z) > .5){ s.col = mix(s.col, vec3(.13, .10, .08), step(w, 0.)); s.glow = vec3(1., .62, .28)*step(w, 0.)*gLamp; } if (m.y > .5) s.col = vec3(.52, .27, .17); } if (id > 2.5) s.col = mix(vec3(.46, .23, .15), vec3(.60, .33, .22), nz); }
  else if (k == M_GONDOLA){ s.spec = .8; s.gloss = 50.; s.col = id < .5 ? vec3(.018, .018, .022) : id < 1.5 ? vec3(.70, .10, .07) : id < 2.5 ? vec3(.80, .62, .10) : id < 3.5 ? vec3(.08, .36, .58) : id < 4.5 ? vec3(.10, .44, .22) : id < 6.5 ? vec3(.10, .12, .14) : id < 7.5 ? vec3(.74, .73, .68) : vec3(.76, .72, .62); if (id > 6.5 && id < 7.5){ vec4 B = BOAT(9); vec3 l = q - B.xyz; l.xz = turn(l.xz, B.w); float w = step(max(abs(fract(l.z*17.) - .5) - .36, abs(l.y - .094)*26. - .36), 0.); s.col = mix(s.col, vec3(.05, .07, .09), w); s.glow = vec3(1., .74, .42)*w*gLamp; } }
  else if (k == M_PEOPLE){ float f = mod(id, 7.); bool mask = id > 6.5; s.col = id > 21.5 ? (gParty > .5 ? vec3(.08, .03, .10) : vec3(.62, .52, .30)) : id > 20.5 ? vec3(.62, .52, .30) : id > 19.5 ? (gParty > .5 ? vec3(.86, .84, .78) : vec3(.70, .48, .35)) : mask ? (f < 1. ? vec3(.60, .04, .10) : f < 2. ? vec3(.10, .10, .52) : f < 3. ? vec3(.80, .56, .08) : f < 4. ? vec3(.36, .06, .42) : f < 5. ? vec3(.04, .36, .30) : vec3(.05)) : f < 1. ? vec3(.66, .14, .10) : f < 2. ? vec3(.12, .28, .52) : f < 3. ? mix(vec3(.82, .80, .74), vec3(.10, .12, .26), step(.5, fract(bq.y*75.))) : f < 4. ? vec3(.62, .50, .32) : vec3(.20, .36, .26); }
  else if (k == M_POLE) s.col = q.y > .165 ? vec3(.80, .56, .14) : mix(vec3(.80, .78, .72), mod(id, 2.) < 1. ? vec3(.08, .20, .46) : vec3(.62, .08, .06), step(.5, fract(q.y*13. + atan(q.z - 1.19, q.x + 1.05 - .20*id)/TAU)));
  else if (k == M_PARASOL) s.col = id > 5.5 ? vec3(.52, .04, .05) : id > 4.5 ? vec3(.66, .62, .54) : mod(id, 2.) < 1. ? vec3(.80, .74, .58) : vec3(.66, .18, .10);
  else if (k == M_LAMP){ s.col = id < .5 ? vec3(.80, .66, .62) : vec3(.05, .055, .06); s.glow = vec3(1., .60, .42)*(id < .5 ? 2.6*gLamp : 0.); }
  else if (k == M_GOLD){ s.col = id < .5 ? vec3(.90, .62, .18) : vec3(.62, .64, .66); s.spec = 1.; s.gloss = 28.; s.glow = s.col*.06; }
  else if (k == M_TREE) s.col = mix(vec3(.025, .070, .030), vec3(.070, .140, .055), nz);
  else if (k == M_PLANK) s.col = mix(vec3(.34, .23, .14), vec3(.52, .38, .24), nz);
  else if (k == M_MOON){ vec3 l = (q - gMoon.xyz)/.22; float sea = noise(l.xy*2.6 + 4.)*.65 + noise(l.xy*6.)*.35; s.col = vec3(.8); s.glow = vec3(.95, .93, .82)*mix(1.25, .70, smoothstep(.42, .66, sea))*gMoon.w; }
  else if (k == M_CLOUD) s.col = mix(vec3(.80, .79, .78), vec3(.30, .32, .36), max(gRain, .5*gFog));
  else if (k == M_PLINTH){ float a = atan(p.z, p.x), brass = smoothstep(.022, .018, abs(p.y + .60))*step(3.2, length(p.xz)); s.col = mix(vec3(.105, .058, .032)*(.65 + .7*noise(vec2(a*5., p.y*60.))), vec3(.62, .42, .15), brass); s.spec = mix(.25, .9, brass); s.gloss = 40.; }
  return s;
}

void lamp(inout vec3 lit, vec3 q, vec3 m, vec3 at, vec3 tone, float reach){ vec3 d = at - q; float r = dot(d, d); lit += tone*(.35 + .65*max(dot(m, d)*inversesqrt(r), 0.))/(r + .015)*smoothstep(reach, reach*.2, sqrt(r)); }
vec3 localLight(vec3 p, vec3 n){                                                             // the street lamps and the lit front of the church
  if (gLamp < .01) return vec3(0); vec3 lit = vec3(0), q = loc(p), m = loc(n); for (int i = 0; i < 6; i++){ float f = float(i); lamp(lit, q, m, vec3(i < 4 ? .62 + .52*f : -1.62 + 1.02*(f - 4.), QUAY + .21, 1.085), vec3(1., .60, .38)*.024*gLamp, 1.1); }
  lamp(lit, q, m, vec3(CHURCH.x, QUAY + .10, CHURCH.y + .52), vec3(1., .66, .34)*.040*gLamp, 1.1); lamp(lit, q, m, vec3(grand(RIALTO), .30, RIALTO + .26), vec3(1., .62, .30)*.030*gLamp, 1.0); lamp(lit, q, m, vec3(1.05, .26, .30), vec3(1., .64, .34)*.036*gLamp, 1.2); return lit;
}
vec3 shadeSolid(vec3 rd, vec4 hit, vec3 p, vec3 n){
  Surf s = surface(hit, p, n); float ndl = max(dot(n, gL), 0.), sh = gSun, ao = gAO; if (hit.y == M_CLOUD || hit.y == M_PARASOL) ndl = .35 + .55*ndl;
  vec3 local = localLight(p, n), lit = gLCol*ndl*sh + skyLight()*(.65 + .35*n.y)*ao*.95 + gLCol*vec3(.80, .76, .60)*.17*max(.4 - .5*n.y, 0.)*ao + local*ao;
  return s.col*lit + (gLCol*sh + .5*local)*s.spec*pow(max(dot(n, normalize(gL - rd)), 0.), s.gloss) + s.glow;
}
// The canals. They ask map() nothing: how far the walls are is wet(), and the walls colour the water beside them.
vec3 shadeWater(vec3 rd, vec3 p, out vec3 n){
  vec3 q = loc(p); vec2 w = q.xz*vec2(15., 19.) + vec2(gT*.5, -gT*.7); n = normalize(wor(vec3(.026*cos(w.x + 1.3*sin(w.y*.7)) + .014*cos(q.x*41. + gT*1.6), 1., .030*sin(w.y + 1.4*sin(w.x*.6)) + .014*sin(q.z*47. - gT*1.4))));
  if (length(p.xz) > SEA_R - .01 && p.y < gTide - .004) n = normalize(vec3(p.x, 0, p.z));
  float d = wet(q.xz), over = smoothstep(-.004, .004, d); vec3 sun = gLCol*gSun*max(gL.y, 0.), amb = skyLight(), deep = mix(vec3(.018, .115, .125), vec3(.036, .185, .175), noise(q.xz*3. + gT*.03))*(sun + amb*1.3); deep = mix(deep, deep*.55 + vec3(.20, .13, .085)*(sun*.6 + amb), .55*smoothstep(-.22, -.01, d)*smoothstep(1.2, 1.0, q.z)); vec3 col = mix(deep, vec3(.34, .31, .27)*(sun + amb), over*.40);
  col = mix(col, backdrop(reflect(rd, n)), .06 + .80*pow(1. - max(dot(n, -rd), 0.), 4.)); col += gLCol*gSun*pow(max(dot(n, normalize(gL - rd)), 0.), 190.)*1.6;
  float streak = .5 + .5*sin(q.x*31. + 7.*noise(vec2(q.x*6., q.z*2.)) + n.x*20.); col += vec3(1., .56, .24)*gLamp*(1. - over)*(.30*exp(5.*min(d, 0.))*streak*streak*smoothstep(1.15, 1., q.z) + .34*exp(-3.2*max(q.z - 1.12, 0.))*pow(.5 + .5*cos((q.x - .62)*12.08 + n.x*26.), 12.)*smoothstep(1.08, 1.13, q.z)) + localLight(p, vec3(0, 1, 0))*.10;
  for (int i = 5; i < 10; i++){ vec4 B = BOAT(i); float z = i < 9 ? gSize.y : gSize.z*(1. - gSize.y); vec2 e = turn(q.xz - B.xz, B.w); float back = -e.y, v = abs(e.x) - .02 - .17*back; col += (sun + amb)*.32*z*step(.12, back)*smoothstep(1.0, .15, back)*smoothstep(.016, .0, abs(v)); }
  col = mix(col, vec3(.74, .76, .72)*(sun + amb), .25*smoothstep(-.012, -.002, d)*(1. - over));
  if (over > .01){ vec3 up = vec3(0, 1, 0); Surf s = surface(vec4(0., M_QUAY, 0., 0.), p, up); col = mix(col, s.col*(sun + amb*.95 + localLight(p, up)), over*mix(1., .45, smoothstep(.0, .024, gTide - QUAY))); }      // a thin sheet of water shows the paving
  return col;
}
vec3 table(vec3 p, vec3 rd, float t){
  float r = length(p.xz), plank = floor(p.x*.55), g = noise(vec2(p.x*9., p.z*.7 + plank*7.))*.6 + noise(vec2(p.x*34., p.z*1.6))*.4;
  vec3 c = mix(vec3(.095, .060, .042), vec3(.25, .165, .108), g)*(.85 + .3*h11(plank + 40.)); c *= .55 + .45*smoothstep(0., .018, .5 - abs(fract(p.x*.55) - .5));
  float ao = 1. - .7*exp(-3.2*max(r - 3.28, 0.)); vec3 col = c*(gLCol*max(gL.y, 0.)*gSun + skyLight()*ao);
  return mix(backdrop(normalize(vec3(rd.x, -.10, rd.z))), col, exp(-.0009*t*t)*smoothstep(26., 9., r));
}

// ---- Air --------------------------------------------------------------------
float gFlake = 0.;                                      // something falling in front of this pixel
// Snow and rain: flat slices, each falling at one constant speed.
vec3 weather(vec3 col, vec3 ro, vec3 rd, vec3 right, vec3 up, vec3 fwd, float dist, vec2 lim, float tHit, float px){
  float loose = gFall;
  if (max(loose, gRain) <= 0. || lim.y < lim.x) return col;
  float a = 0.; vec3 tone = gFall > 0. ? vec3(.90, .93, .96) : vec3(.80, .86, .90);
  for (int i = 0; i < 7; i++){
    float f = float(i), t = (dist + (f - 3.5)*.95)/dot(rd, fwd); if (t > tHit) break;
    vec3 p = ro + rd*t; vec2 g = vec2(dot(p, right), dot(p, up)); float drop;
    if (gRain > 0.){
      g = vec2(g.x + .16*g.y, g.y + gT*(2.7 + .1*f))*vec2(15., 2.6) + f*17.3; g.y += 7.*h11(floor(g.x) + f*5.);
      vec2 c = floor(g); float h = h21(c + f*31.), w = max(.055, .55*15.*px*t); vec2 q = fract(g) - vec2(.2 + .6*h21(c + 3.), .5);
      drop = .5*sqrt(.055/w)*smoothstep(h, h + .1, gRain*.75)*smoothstep(1.64*w, .36*w, abs(q.x))*smoothstep(.42, .1, abs(q.y));
    } else {
      g = vec2(g.x + .07*sin(gT*.8 + f + p.y*3.) + gT*.10, g.y + gT*(.32 + .04*f))*5.6 + f*17.3;
      vec2 c = floor(g); float h = h21(c + f*31.), w = max(.065, .9*5.6*px*t); vec2 q = fract(g) - .22 - .56*h22(c + f*3.);
      drop = smoothstep(h, h + .1, loose*.62)*smoothstep(w, w*.45, length(q));
    }
    a += drop*smoothstep(BOUND_R, 2.6, length(p.xz))*smoothstep(BOUND_Y, 1.7, p.y);
  }
  gFlake = a;
  return mix(col, tone*mix(vec3(1.), vec3(.42, .48, .66), gNight), min(a, 1.)*.85);
}


void halo(inout vec3 col, vec3 ro, vec3 rd, float tHit, vec3 at, vec3 tone, float soft){ vec3 d = wor(at) - ro; float t = dot(d, rd); if (t < tHit + .06) col += tone/(dot(d, d) - t*t + soft); }
void puff(inout vec3 col, vec3 ro, vec3 rd, float tHit, vec3 at, float s, vec3 tone, float a){ vec3 d = wor(at) - ro; float t = dot(d, rd); if (t > tHit + s) return; float e = dot(d, d) - t*t; col = mix(col, tone, a*exp(-e/(s*s)*2.)*smoothstep(-s, s, tHit - t)); }
vec3 air(vec3 col, vec3 ro, vec3 rd, vec3 right, vec2 lim, float tHit, float jitter){
  vec3 tone = gLCol*.40 + skyLight()*1.05;
  if (gFog > .01) for (int i = 0; i < 30; i++){ float f = float(i), a = f*2.4 + gT*.012; vec2 at = (.45 + .083*f)*vec2(cos(a), sin(a)); puff(col, ro, rd, tHit, vec3(at.x, .12 + .10*h11(f), at.y), .52, tone, .27*gFog); }
  if (gLamp > .01) for (int i = 0; i < 6; i++){ float f = float(i); halo(col, ro, rd, tHit, vec3(i < 4 ? .62 + .52*f : -1.62 + 1.02*(f - 4.), QUAY + .21, 1.055), vec3(1., .58, .38)*(.0009 + .0014*gFog)*gLamp, .0025 + .008*gFog); }
  if (gParty > .01){ for (int i = 0; i < 40; i++){ float f = float(i), k = fract(gT*.075 + h11(f + 3.)); vec3 c = vec3(1.12 + 1.0*(h11(f) - .5) + .05*sin(gT + f), QUAY + .75*(1. - k), .60 + .70*(h11(f + 9.) - .5) + .04*cos(gT*1.3 + f)); puff(col, ro, rd, tHit, c, .0125, (.5 + .5*cos(f*2.1 + vec3(0, 2.1, 4.2)))*(gLCol*.6 + skyLight() + vec3(1., .7, .5)*.7*gLamp)*1.3, .95*gParty*smoothstep(0., .08, k)*smoothstep(1., .9, k)*(.6 + .4*sin(gT*7. + f))); }
    for (int i = 0; i < 12; i++){ float f = float(i), x = (f + .5)/12.; vec3 c = vec3(mix(TOWER.x, PALACE.x - .40, x), QUAY + .52 - .30*x*(1. - x)*2. - .12*x, mix(TOWER.y, PALACE.y, x)); halo(col, ro, rd, tHit, c, (.55 + .45*cos(f*1.7 + vec3(0, 2.1, 4.2)))*.00040*gParty*(.35 + .65*gLamp), .0006); } }
  halo(col, ro, rd, tHit, gMoon.xyz, vec3(.46, .52, .70)*.008*gMoon.w, .08);
  return col;
}

// ---- Safety view -----------------------------------------------------------
// f(p) claims a ball of radius f(p) around p is empty. So for any solid point q, f(p) <= |p - q| must hold. A quarter of
// the samples test the plate and the bed, a quarter the houses, a quarter the buildings, a quarter boats and people.
// Returns the violation, 0 if safe, -1 if no sample.
float safetyTest(vec2 px, float seed){
  int kind = int(mod(px.x, 4.)); gSea = 0.;
  for (int i = 0; i < 8; i++){
    vec3 a = h33(vec3(px, seed + float(i)*13.)); float r = 3.05*sqrt(a.x), g = a.y*TAU; vec3 q = vec3(r*cos(g), 0., r*sin(g)); q.y = kind == 0 ? mix(ground(q.xz) - .03, QUAY + .01, a.z) : QUAY + .46*a.z;
    if (kind == 2){ int k = int(a.x*11.99); vec3 c = k < 3 ? vec3(CHURCH.x, .5, CHURCH.y - .1) : k == 3 ? vec3(TOWER.x, .75, TOWER.y) : k < 6 ? vec3(PALACE.x, .28, PALACE.y) : k < 8 ? vec3(DOMES.x, .30, DOMES.y) : k < 10 ? vec3(grand(RIALTO), .2, RIALTO) : vec3(STEPS[k - 9].x, .12, side(int(STEPS[k - 9].y), STEPS[k - 9].x)); q = c + (h33(vec3(px + 7., seed + float(i)*5.)) - .5)*(k == 3 ? vec3(.24, 1.5, .24) : k > 9 ? vec3(.2, .3, .5) : vec3(1., .9, 1.)); }
    if (kind == 3){ int k = int(a.x*21.99); vec3 c = k < 10 ? BOAT(k).xyz : k < 16 ? MAN(k - 10).xyz : k < 20 ? vec3(-1.05 + .20*float((k - 16)*4), .08, 1.19) : k == 20 ? vec3(1.1, .14, .3) : gMoon.xyz; q = c + vec3(0, .08, 0) + (h33(vec3(px + 7., seed + float(i)*5.)) - .5)*vec3(.6, .32, .6); }
    vec3 p = wor(q); if (kind != 0 && q.y < QUAY + .004 && wet(q.xz) > 0. || map(p).x > 0.) continue;
    vec3 b = h33(vec3(px.yx, seed + 57.)); float z = 2.*b.x - 1., w = b.y*TAU, len = .02 + .9*b.z; vec3 v = vec3(sqrt(1. - z*z)*vec2(cos(w), sin(w)), z).xzy;
    return max(map(p + v*len).x - len, 0.);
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
vec3 cameraTarget(float dist){ return mix(gLook, vec3(0, .40, 0), smoothstep(4.6, 7.6, dist)); }   // closer means closer to the story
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
  bool solid = hit.x > 0., asks = solid; vec3 p = vec3(0), n = vec3(0, 1, 0);
  if (solid){
    tHit = hit.x; p = ro + rd*tHit;
    if (VIEW == 3) return vec4(.5 + .5*cos(hit.y*2.4 + hit.z*.35 + vec3(0, 2.1, 4.2)), 0.);
  } else if (rd.y < 0.){ tHit = (TABLE_Y - ro.y)/rd.y; p = ro + rd*tHit; asks = length(p.xz) < 9.; }
  gSea = 0.; gAO = gSun = 1.;
  if (asks && (VIEW == 0 || VIEW == 2)) n = rays(solid && hit.y != M_WATER ? NORMAL : SUN, rd, p, n, max(.0008, .00035*tHit));
  if (VIEW == 2 && solid) return vec4(n*.5 + .5, 0.);
  if (VIEW == 0){
    if (solid) col = hit.y == M_WATER ? shadeWater(rd, p, n) : shadeSolid(rd, hit, p, n);
    else if (rd.y < 0.) col = table(p, rd, tHit);
  }
  if (VIEW == 1){
    float x = steps/float(MAX_STEPS);
    return vec4(clamp(vec3(3.*x - 1., 1.6*x*(2.2 - 2.*x), .25 + .9*x - 2.*x*x), 0., 1.), 0.);
  }
  if (VIEW > 1) return vec4(.05, .05, .06, 0.);

  if (lim.y > lim.x){
    col = air(col, ro, rd, right, lim, tHit, h21(frag));
  }
  col = weather(col, ro, rd, right, up, f, REACH(ro, cam.z), lim, tHit, 2./(.9*LENS*min(res.x, res.y)));
  col *= mix(1.0, 1.35, gNight);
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
  setClock(iTime, 1.60 + iTime/YEAR_SECONDS, .655 + iTime/DAY_SECONDS);
  o = vec4(render(frag, iResolution.xy, vec3((m.x - .5)*TAU + .5, mix(.12, 1.2, m.y), 8.2)).rgb, 1.);
  o.rgb += (h21(frag) - .5)/255.;
}
#endif
