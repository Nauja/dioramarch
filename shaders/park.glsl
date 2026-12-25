// Dioramarch, twenty-fifth scene: an amusement park, open from spring to autumn.
// One 4D signed distance field, f(x, y, z, t). Like the others it is a complete file:
// paste it into Shadertoy's Image tab.
//
// The year starts on 1 March: s = 0 spring, 0.25 summer, 0.50 autumn, 0.75 winter.
// The coaster runs on one closed curve, track(a). Wheel, carousel and coaster slow down and stop for the winter.
// Rain, snow, neon and glows are drawn after the march.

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
#define SHADOW_STEPS 36
#define STEP_SCALE  0.95

// ---- Material IDs ----------------------------------------------------------
#define M_LAND     1.
#define M_WATER    2.
#define M_STEEL    3.
#define M_CABIN    4.
#define M_NEON     5.
#define M_RAIL     6.
#define M_WOOD     7.
#define M_CAR      8.
#define M_CANOPY   9.
#define M_HORSE    10.
#define M_TENT     11.
#define M_STALL    12.
#define M_PEOPLE   13.
#define M_TREE     14.
#define M_BALLOON  15.
#define M_LAMP     16.
#define M_PLINTH   17.
#define M_CLOUD    18.
#define M_MOON     19.
#define M_GATE     20.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_WHEEL      1.
#define O_CABIN      2.
#define O_COASTER    3.
#define O_TRAIN      4.
#define O_CAROUSEL   5.
#define O_TENT       6.
#define O_STALL      7.
#define O_PERSON     8.
#define O_TREE       9.
#define O_BALLOON    10.
#define O_GATE       11.
#define O_LAMP       12.
#define O_CHAIR_RIDE 13.
#define O_MOON       14.
#define O_CLOUD      15.

// ---- Layout ----------------------------------------------------------------
// Local axes: x to the right, z towards the opening camera.
const vec2  D = vec2(.58104, .81388), R = vec2(.81388, -.58104);
vec3 loc(vec3 p){ return vec3(dot(p.xz, R), p.y, dot(p.xz, D)); }
vec3 wor(vec3 q){ vec2 w = q.x*R + q.z*D; return vec3(w.x, q.y, w.y); }
const float SEA_R   = 3.1;
const float TABLE_Y = -0.78;
const float BOUND_R = 3.35;
const float BOUND_Y = 2.75;
const vec2  WHEEL = vec2(-1.30, -.55);
const float WR    = .82;                         // radius of the wheel
const float WTURN = .42;                         // and which way it faces
const vec2  ROUND = vec2(.10, .62);              // the carousel
const vec2  TOP_  = vec2(-1.72, 1.02);           // the big top
const vec2  CHAIR = vec2(1.55, 1.22);            // the flying chairs
const vec2  LOOP  = vec2(.98, -1.12);            // the middle of the coaster
const vec2  GATE  = vec2(.12, 2.30);
const vec3  STALL[5] = vec3[5](vec3(-.72, 1.30, .5), vec3(-.92, 1.76, .8), vec3(.78, 1.62, -.5), vec3(.96, 2.02, -.7), vec3(-.62, .30, .3));      // place and turn
const float STEEP = .97;                         // ground() is never steeper than .2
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
float gNight, gRain, gFall, gSnow, gLeaf, gBare, gOpen, gLamp, gBuilt, gFolk, gRide, gSea;
vec3  gL, gLCol, gLook;
vec4  gTrack[32], gCar[5], gMan[8];              // points of the track and their height above ground; carriages: how far round; people: place and heading
vec4  gMoon, gTurn, gBall;                       // gTurn: angle of wheel, carousel, chairs, how far the chairs swing. gBall: the balloon that got away

float hill(vec2 q, vec2 c, float k){ q -= c; return exp(-dot(q, q)*k); }
float cone(vec2 q, vec2 c, float k, float w){ q -= c; float r = dot(q, q); return exp(-k*r/(sqrt(r) + w)); }
float span(float x, float a, float b, float c, float d){ return smoothstep(a, b, x)*(1. - smoothstep(c, d, x)); }
float ground(vec2 q){ return .055*sin(1.1*q.x + .6)*sin(.9*q.y + .4) + .10*smoothstep(1.9, 3., length(q)); }
// The coaster: one closed curve, a = 0..TAU. A long climb, a drop, then smaller hills.
vec3 track(float a){
  float r = 1. + .07*sin(3.*a + .6); vec2 m = LOOP + vec2(1.32*cos(a), .92*sin(a))*r*mat2(.94, .34, -.34, .94); float h = .46 + .36*cos(a - 2.2) + .20*cos(2.*a - 1.0) + .19*cos(3.*a + .7); return vec3(m.x, .10 + max(h, .02), m.y);
}

void setClock(float t, float age, float day){
  gT = t; gAge = age; gS = fract(age); gHour = fract(day)*24.;
  float A = age, a = (gHour - 6.)/12.*PI, up = sin(a), e = up; bool isDay = up > 0.; gNight = 1. - smoothstep(-.2, .22, e); up = abs(up); if (!isDay) a -= PI;
  float s = gS;
  gRain  = pulse(s, .590, .612, .650, .672); gFall = pulse(s, .800, .820, .900, .925);
  gSnow  = pulse(s, .800, .860, .960, 1.035);
  gLeaf  = pulse(s, .50, .58, .68, .73); gBare = pulse(s, .69, .75, 1.00, 1.08);
  gBuilt = smoothstep(.0, .46, age);
  gOpen  = pulse(s, .06, .12, .66, .72)*smoothstep(.42, .56, age);                                  // the season
  gLamp  = smoothstep(.20, .70, max(gNight, .7*gRain))*gOpen;
  gFolk  = gOpen*smoothstep(8.2, 9.2, gHour)*(1. - smoothstep(23., 23.8, gHour))*(1. - smoothstep(.3, .7, gRain));
  gRide  = gOpen;
  gMoon  = vec4(-1.7*cos(a) + .5, 1.98 + .32*up, -2.10 + .10*up, smoothstep(.35, .95, gNight)*(1. - gRain)*(1. - gFall));
  gL = isDay ? normalize(vec3(-cos(a)*.95, .24 + up*.95, .52)) : normalize(vec3(gMoon.x*.7, 1.5, -.30)); gL = wor(gL);
  gLCol = isDay ? mix(vec3(1., .47, .24), vec3(1., .94, .82), smoothstep(.05, .6, up))*1.45*smoothstep(0., .22, up) : vec3(.40, .52, .84)*.70*smoothstep(0., .25, up);
  gLCol *= 1. - .58*gRain - .30*gFall;

  // Closed rides creep: a wheel left alone in the wind. A standstill would jump when the season starts.
  gTurn = vec4(t*.075, t*.42, t*.55, .25 + .75*gRide);
  for (int i = 0; i < 32; i++){ vec3 P = track(float(i)*TAU/32.); gTrack[i] = vec4(P.x, P.y + ground(P.xz) - 1.5*(1. - smoothstep(.02 + .009*float(i), .14 + .009*float(i), age)), P.z, 0.); }
  float run = t*.30 + .22*sin(t*.30 - .4); for (int i = 0; i < 5; i++){ float b = run - .098*float(i); vec3 P = track(b); gCar[i] = vec4(P.x, P.y + ground(P.xz), P.z, b); }
  for (int i = 0; i < 8; i++){ float f = float(i), k = t*.07 + f*1.9; vec2 m = i < 4 ? vec2(.12 + .26*sin(k*.7 + f), 1.52 + .16*f + .05*sin(k)) : i < 6 ? ROUND + .56*vec2(cos(2.0 + 1.1*(f - 4.) + .1*sin(k)), sin(2.0 + 1.1*(f - 4.) + .1*sin(k))) : vec2(-.78 + .30*(f - 6.), -.02 + .06*sin(k)); gMan[i] = vec4(m.x, ground(m), m.y, i < 4 ? 1.57*sin(k*.7 + f + 1.57) + (f < 2. ? 0. : 3.14) : f*2.1 + .3*sin(k)); }
  float up_ = fract(t*.021); gBall = vec4(.30 + .30*up_ + .06*sin(t*.5), .35 + 1.75*up_, 1.75 - .5*up_, gFolk*smoothstep(0., .04, up_)*smoothstep(1., .9, up_));
  gLook = wor(vec3(-.05, .45, .05));
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
// The host runs setClock in a vertex shader, captures these rows in a buffer, and
// every pass reads them back. Add a clock global here when you add one above.
// Lists are read straight from the buffer: copied into global arrays they would not fit the registers.
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i < 32) return gTrack[i];
  if (i < 37) return gCar[i - 32];
  if (i < 45) return gMan[i - 37];
  if (i == 45) return gMoon;
  if (i == 46) return gTurn;
  if (i == 47) return gBall;
  if (i == 48) return vec4(gL, gT);
  if (i == 49) return vec4(gLCol, gAge);
  if (i == 50) return vec4(gLook, gS);
  if (i == 51) return vec4(gHour, gNight, gRain, gFall);
  if (i == 52) return vec4(gSnow, gLeaf, gBare, gOpen);
  if (i == 53) return vec4(gLamp, gBuilt, gFolk, gRide);
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gMoon = uClockRow[45];
  gTurn = uClockRow[46];
  gBall = uClockRow[47];
  gL = uClockRow[48].xyz; gT = uClockRow[48].w;
  gLCol = uClockRow[49].xyz; gAge = uClockRow[49].w;
  gLook = uClockRow[50].xyz; gS = uClockRow[50].w;
  gHour = uClockRow[51].x; gNight = uClockRow[51].y; gRain = uClockRow[51].z; gFall = uClockRow[51].w;
  gSnow = uClockRow[52].x; gLeaf = uClockRow[52].y; gBare = uClockRow[52].z; gOpen = uClockRow[52].w;
  gLamp = uClockRow[53].x; gBuilt = uClockRow[53].y; gFolk = uClockRow[53].z; gRide = uClockRow[53].w;
}
#endif
#endif
#if defined(DIORAMARCH_HOST) && PASS > 0
  #define TRACK(i) uClockRow[(i)]
  #define CAR(i) uClockRow[32 + (i)]
  #define MAN(i) uClockRow[37 + (i)]
#else
  #define TRACK(i) gTrack[i]
  #define CAR(i) gCar[i]
  #define MAN(i) gMan[i]
#endif

// ---- Ground ----------------------------------------------------------------
void land(inout vec3 res, vec3 p, vec3 q){ put(res, max(length(p.xz) - SEA_R, (q.y - gGround)*gSteep), M_LAND, 0.); }

// ---- The big wheel ---------------------------------------------------------
void wheel(inout vec3 res, vec3 q){
  float up = smoothstep(.02, .44, gAge); if (up < .02) return; vec3 l = q - vec3(WHEEL.x, ground(WHEEL) + 1.02 - 2.1*(1. - up), WHEEL.y); l.xz = turn(l.xz, WTURN); if (far(res, sdBox(l - vec3(0, -.06, 0), vec3(1.0, 1.02, .27)), .08)) return;
  own(res, O_WHEEL, 0.); float r = length(l.xy), az = abs(l.z); put(res, length(vec2(abs(r - WR + .055) - .040, az - .075)) - .0095, M_STEEL, 0.); put(res, length(vec2(r - .30, az - .075)) - .0065, M_STEEL, 0.); put(res, max(r - .055, az - .115), M_STEEL, 1.);
  const float N = 12.; float S1 = TAU/N, a = atan(l.y, l.x) - gTurn.x, ci = floor(a/S1 + .5), b = a - S1*ci; vec2 u = r*vec2(cos(b), sin(b)); put(res, max(length(vec2(u.y, az - .075)) - .0055, max(u.x - WR + .02, .03 - u.x)), M_STEEL, 0.); put(res, max(length(vec2(u.x - WR + .010, u.y)) - .0065, az - .080), M_STEEL, 0.);
  own(res, O_CABIN, mod(ci, N)); float A = ci*S1 + gTurn.x; vec2 h = l.xy - (WR - .010)*vec2(cos(A), sin(A)); vec3 c = vec3(h.x, h.y + .080, l.z); if (length(c) - .115 < res.x){ put(res, sdBox(c - vec3(0, -.012, 0), vec3(.036, .022, .034)) - .009, M_CABIN, mod(ci, 6.)); put(res, sdBox(vec3(abs(c.x) - .038, c.y - .026, abs(c.z) - .036), vec3(.003, .034, .003)), M_STEEL, 1.); float R = length(c.xz); put(res, max(dot(vec2(R, c.y - .092), vec2(.42, .907)), .056 - c.y), M_CABIN, mod(ci, 6.)); }
  own(res, O_WHEEL, 1.); vec3 m = vec3(abs(l.x), l.y, az); put(res, sdCapsule(m, vec3(0, 0, .130), vec3(.40, -1.06, .225), .0200, .0260), M_STEEL, 2.); put(res, sdCapsule(m, vec3(0, -.53, .178), vec3(.20, -.53, .178), .0100, .0100), M_STEEL, 2.); put(res, sdCyl(vec3(l.x, l.z, l.y), .030, .150, .004), M_STEEL, 1.);
}

// ---- The coaster -----------------------------------------------------------
// Thirty-two straight pieces between the points of the clock: rails, sleepers and a trestle under every point.
void coaster(inout vec3 res, vec3 q){
  if (gAge < .04) return; vec2 e = q.xz - LOOP; if (far(res, max(length(e) - 1.72, q.y - 1.46), .10)) return; own(res, O_COASTER, 0.); float hole = .68 - length(e); if (hole > .05){ if (hole < res.x && gFree < .5) res = vec3(hole, 0., 0.); return; }      // nothing in the middle
  float best = 1e9; int at = 0; vec3 B = TRACK(31).xyz;
  for (int i = 0; i < 32; i++){ vec3 A = B; B = TRACK(i).xyz; vec3 d = B - A, w = q - A; float k = clamp(dot(w, d)/dot(d, d), 0., 1.); w -= d*k; float D = dot(w, w); if (D < best){ best = D; at = i; }
    vec3 f = q - B; float hi = f.y + .030, near_ = res.x + .16; if (hi < res.x && dot(f.xz, f.xz) < near_*near_){ vec2 n = normalize(B.xz - LOOP), s = vec2(dot(f.xz, n), dot(f.xz, vec2(-n.y, n.x))); float leg = max(length(vec2(abs(s.x) - .030 - .10*max(-hi, 0.), s.y)) - .0095, hi)*.985; put(res, leg, M_WOOD, 0.); float yy = f.y + .16 - .17*clamp(floor((f.y + .16)/.17 + .5), -7., 0.); put(res, max(length(vec2(yy, s.y)) - .0070, abs(s.x) - .030 - .10*max(-hi, 0.))*.985, M_WOOD, 0.); } }
  best = sqrt(best); if (best - .07 > res.x) return; for (int j = -1; j < 2; j++){ int i = (at + j + 32) % 32; vec3 A = TRACK((i + 31) % 32).xyz, d = TRACK(i).xyz - A; float L = length(d); vec3 z = d/L, x = normalize(vec3(z.z, 0, -z.x)), y = cross(z, x), w = q - A; vec3 l = vec3(dot(w, x), dot(w, y), dot(w, z)); float en = max(-l.z, l.z - L) - .006; put(res, max(length(vec2(abs(l.x) - .034, l.y)) - .0080, en), M_RAIL, 0.); put(res, max(length(vec2(l.x, l.y + .026)) - .0110, en), M_RAIL, 1.); float s = l.z - (floor(clamp(l.z, .001, L - .001)/(L/6.)) + .5)*(L/6.); put(res, sdBox(vec3(l.x, l.y + .012, s), vec3(.036, .0045, .0055)), M_RAIL, 1.); }
}
void train(inout vec3 res, vec3 q){
  if (gAge < .44) return; for (int i = 0; i < 5; i++){ own(res, O_TRAIN, float(i)); vec4 C = CAR(i); vec3 w = q - C.xyz; if (far(res, length(w) - .13, .05)) continue; vec3 z = normalize(track(C.w + .02) - track(C.w - .02)), x = normalize(vec3(z.z, 0, -z.x)), y = cross(z, x), l = vec3(dot(w, x), dot(w, y) - .040, dot(w, z)); float d = sdBox(l, vec3(.030, .016, .044)) - .008; d = max(d, -sdBox(l - vec3(0, .022, 0), vec3(.024, .022, .034))); if (i == 0) d = min(d, length((l - vec3(0, -.002, .046))*vec3(.8, 1.2, 1.)) - .026); put(res, d*.86, M_CAR, float(i)); if (gFolk > .3){ vec3 m = vec3(abs(l.x) - .013, l.y, l.z); put(res, sdCapsule(m, vec3(0, .0, 0), vec3(0, .026, 0), .0105, .0095), M_PEOPLE, float(i)); put(res, length(m - vec3(0, .048, 0)) - .0115, M_PEOPLE, 20.); } }
}

// ---- The carousel ----------------------------------------------------------
void horse(inout vec3 res, vec3 l, float id){
  vec3 m = vec3(abs(l.x), l.yz); float d = sdCapsule(l, vec3(0, .062, -.026), vec3(0, .064, .026), .0165, .0155); d = smin(d, sdCapsule(l, vec3(0, .070, .032), vec3(0, .108, .052), .0115, .0090), .008); d = min(d, sdCapsule(l, vec3(0, .110, .050), vec3(0, .098, .074), .0090, .0060)); d = min(d, sdCapsule(m, vec3(.009, .055, .028), vec3(.010, .026, .046), .0060, .0045)); d = min(d, sdCapsule(m, vec3(.009, .055, -.028), vec3(.010, .020, -.042), .0065, .0045)); d = min(d, sdCapsule(l, vec3(0, .070, -.040), vec3(0, .034, -.056), .0055, .0040)); put(res, d, M_HORSE, id); put(res, sdBox(l - vec3(0, .076, 0), vec3(.0165, .008, .012)) - .002, M_HORSE, 6.);
}
void carousel(inout vec3 res, vec3 q){
  float up = smoothstep(.10, .44, gAge); if (up < .02) return; vec3 l = q - vec3(ROUND.x, ground(ROUND) - .8*(1. - up), ROUND.y); if (far(res, max(length(l.xz) - .43, abs(l.y - .30) - .36), .07)) return; own(res, O_CAROUSEL, 0.); float r = length(l.xz), a = atan(l.z, l.x);
  put(res, sdCyl(l - vec3(0, .012, 0), .37, .026, .004), M_CANOPY, 1.); put(res, sdCyl(l - vec3(0, .20, 0), .085, .18, .004), M_CANOPY, 2.); put(res, max(dot(vec2(r, l.y - .555), vec2(.40, .9165)), .385 - l.y), M_CANOPY, 0.); put(res, max(abs(r - .385) - .010, abs(l.y - .383 + .010*abs(sin(a*12.))) - .022)*.90, M_CANOPY, 3.); put(res, sdCapsule(l, vec3(0, .54, 0), vec3(0, .62, 0), .0070, .0050), M_STEEL, 1.); put(res, length(l - vec3(0, .635, 0)) - .0155, M_LAMP, 1.);
  float ring = clamp(floor((r - .14)/.115), 0., 1.), N = ring < .5 ? 6. : 10., S1 = TAU/N, b = a - gTurn.y, ci = floor(b/S1 + .5); b -= S1*ci; for (int j = 0; j < 2; j++){ if (j == 1){ ring = 1. - ring; N = ring < .5 ? 6. : 10.; S1 = TAU/N; b = a - gTurn.y; ci = floor(b/S1 + .5); b -= S1*ci; } own(res, O_CAROUSEL, 1. + mod(ci, N) + 10.*ring); float seam = r*sin(.5*S1 - abs(b)) + .006; if (seam < res.x && gFree < .5) res = vec3(seam, 0., 0.); float R = .180 + .118*ring; vec3 v = vec3(r*cos(b) - R, l.y, r*sin(b)); put(res, max(length(v.xz) - .0042, abs(l.y - .20) - .19), M_STEEL, 3.); v.y -= .075 + .030*sin(gTurn.y*3. + ci*2.1 + ring*1.7); if (length(v - vec3(0, .065, .01)) - .085 < res.x) horse(res, v, mod(ci, 5.)); }
}
void chairs(inout vec3 res, vec3 q){
  float up = smoothstep(.14, .50, gAge); if (up < .02) return; vec3 l = q - vec3(CHAIR.x, ground(CHAIR) - .95*(1. - up), CHAIR.y); if (far(res, max(length(l.xz) - .46, abs(l.y - .42) - .46), .07)) return; own(res, O_CHAIR_RIDE, 0.); float r = length(l.xz);
  put(res, sdCyl(l - vec3(0, .015, 0), .16, .025, .004), M_CANOPY, 1.); put(res, sdCyl(l - vec3(0, .32, 0), .034, .32, .004), M_CANOPY, 4.); put(res, max(dot(vec2(r, l.y - .80), vec2(.42, .907)), .655 - l.y), M_CANOPY, 0.); put(res, sdCyl(l - vec3(0, .648, 0), .300, .014, .003), M_CANOPY, 3.);
  const float N = 10.; float S1 = TAU/N, a = atan(l.z, l.x) - gTurn.z, ci = floor(a/S1 + .5); a -= S1*ci; own(res, O_CHAIR_RIDE, 1. + mod(ci, N)); vec3 v = vec3(r*cos(a), l.y, r*sin(a)), A = vec3(.270, .640, 0), B = A + vec3(.16*gTurn.w, -.335 + .05*gTurn.w, 0); put(res, sdCapsule(v, A, B, .0030, .0030), M_STEEL, 1.); vec3 c = v - B; put(res, sdBox(c, vec3(.018, .0045, .016)) - .002, M_CAR, mod(ci, 5.)); put(res, sdBox(c - vec3(0, .018, -.017), vec3(.018, .018, .0025)) - .001, M_CAR, mod(ci, 5.)); if (gFolk > .3){ put(res, sdCapsule(c, vec3(0, .012, 0), vec3(0, .036, 0), .0115, .0100), M_PEOPLE, mod(ci, 7.)); put(res, length(c - vec3(0, .058, 0)) - .0120, M_PEOPLE, 20.); }
}

// ---- Tents, stalls, gate, lamps --------------------------------------------
void tents(inout vec3 res, vec3 q){
  float up = smoothstep(.16, .50, gAge); if (up < .02) return; vec3 l = q - vec3(TOP_.x, ground(TOP_) - .8*(1. - up), TOP_.y); if (!far(res, max(length(l.xz) - .56, abs(l.y - .36) - .42), .07)){ own(res, O_TENT, 0.); float r = length(l.xz), a = atan(l.z, l.x), S1 = TAU/12., b = a - S1*(floor(a/S1) + .5), x = r*cos(b); put(res, max(max(x - .43, l.y - .20), -l.y - .05), M_TENT, 0.); float y = l.y - .195, roof = max(dot(vec2(x - .455, y), vec2(.50, .866)), -y); roof = max(roof, dot(vec2(x, l.y - .62), vec2(.80, .60))*.98); roof = min(roof, max(dot(vec2(x - .05, l.y - .60), vec2(.94, .34)), .40 - l.y)); put(res, roof, M_TENT, 1.); put(res, sdCapsule(l, vec3(0, .50, 0), vec3(0, .70, 0), .0070, .0055), M_STEEL, 1.); vec3 f = l - vec3(.042, .685, 0); f.z += .010*sin(f.x*50. - gT*5.); put(res, sdBox(f, vec3(.038, .016, .0025))*.8, M_CAR, 1.); }
  for (int i = 0; i < 5; i++){ own(res, O_STALL, float(i)); vec3 H = STALL[i], v = q - vec3(H.x, ground(H.xy) - .35*(1. - up), H.y); if (far(res, length(v - vec3(0, .10, 0)) - .185, .05)) continue; v.xz = turn(v.xz, H.z); put(res, sdBox(v - vec3(0, .035, 0), vec3(.095, .050, .065)), M_STALL, float(i)); vec3 m = vec3(abs(v.x) - .088, v.y - .12, abs(v.z) - .058); put(res, sdBox(m, vec3(.005, .070, .005)), M_STEEL, 1.); put(res, max(dot(vec2(max(abs(v.x)*.78, abs(v.z)), v.y - .245), vec2(.55, .835))*.95, .180 - v.y), M_STALL, 5. + float(i)); put(res, sdBox(v - vec3(0, .13, -.058), vec3(.090, .052, .004)), M_STALL, 10.); }
  own(res, O_GATE, 0.); l = q - vec3(GATE.x, ground(GATE) - .75*(1. - up), GATE.y); if (!far(res, sdBox(l - vec3(0, .27, 0), vec3(.47, .33, .07)), .06)){ vec3 m = vec3(abs(l.x) - .37, l.yz); put(res, sdBox(m - vec3(0, .20, 0), vec3(.040, .23, .040)), M_GATE, 0.); put(res, max(dot(vec2(max(abs(m.x), abs(m.z)), l.y - .535), vec2(.86, .51)), .425 - l.y), M_GATE, 1.); float arc = length(vec2(l.x, l.y + .18)); put(res, max(max(abs(arc - .600) - .045, abs(l.z) - .018), .32 - l.y), M_GATE, 2.); }
  if (far(res, sdBox(q - vec3(.13, .14, 1.58), vec3(.41, .22, .40)), .05)) return; own(res, O_LAMP, 0.); for (int i = 0; i < 6; i++){ float f = float(i); vec2 at = vec2(i % 2 == 0 ? -.24 : .50, 1.22 + .36*floor(f*.5)); vec3 v = q - vec3(at.x, ground(at) - .3*(1. - up), at.y); if (far(res, sdCapsule(v, vec3(0), vec3(0, .2, 0), .025, .025), .04)) continue; put(res, sdCapsule(v, vec3(0), vec3(0, .185, 0), .0060, .0045), M_STEEL, 1.); put(res, length(v - vec3(0, .200, 0)) - .0170, M_LAMP, 0.); }
}

// ---- People, trees ---------------------------------------------------------
void person(inout vec3 res, vec3 v, float s, float f, float swing, float hat){
  v /= s; vec3 m = vec3(abs(v.x), v.yz); float g = v.x > 0. ? 1. : -1., d = sdCapsule(m, vec3(.010, .058, 0), vec3(.011, .008, g*swing), .0105, .0095); d = min(d, sdCapsule(v, vec3(0, .066, 0), vec3(0, .096, .003), .0205, .0170)); d = min(d, sdCapsule(m, vec3(.020, .098, 0), vec3(.030, .070, .018 - g*swing), .0085, .0070)); put(res, d*s, M_PEOPLE, f);
  vec3 h = v - vec3(0, .130, .003); put(res, (length(h) - .0160)*s, M_PEOPLE, 20.); if (hat > .5) put(res, min(sdCyl(h - vec3(0, .009, 0), .0290, .0025, .001), length((h - vec3(0, .012, 0))*vec3(1., .9, 1.)) - .0150)*s, M_PEOPLE, 21.); else put(res, max(length(h - vec3(0, .003, -.002)) - .0180, -h.y + .004)*s, M_PEOPLE, 22. + f);
}
void folk(inout vec3 res, vec3 q){
  if (gFolk > .05 && !far(res, sdBox(q - vec3(0., .16, .98), vec3(1.0, .24, 1.24)), .05)) for (int i = 0; i < 8; i++){ own(res, O_PERSON, float(i)); vec4 F = MAN(i); vec3 v = q - F.xyz; if (far(res, length(v - vec3(0, .08, 0)) - .125, .04)) continue; v.xz = turn(v.xz, F.w); person(res, v, .92*gFolk, float(i), .014*sin(gT*3. + float(i)*2.), 0.); if (i % 3 == 0){ put(res, sdCapsule(v, vec3(.026, .070, .014)*gFolk, vec3(.030, .150, .016)*gFolk, .0016, .0016), M_STEEL, 1.); put(res, length((v - vec3(.030, .170, .016)*gFolk)*vec3(1., .86, 1.)) - .0220*gFolk, M_BALLOON, float(i)); } }
  if (gBall.w > .05){ own(res, O_BALLOON, 0.); vec3 v = q - gBall.xyz; put(res, length(v*vec3(1., .86, 1.)) - .030*gBall.w, M_BALLOON, 1.); }
}
bool plot(vec2 m){
  float r = length(m); if (r > 2.86 || length(m - WHEEL) < .80 || length(m - ROUND) < .60 || length(m - TOP_) < .68 || length(m - CHAIR) < .58 || abs(m.x - .13) < .52 && m.y > .3 || length(m - vec2(-.55, .15)) < .45) return false;
  vec2 e = m - LOOP; if (length(e) < 1.85) return false; for (int i = 0; i < 5; i++) if (length(m - STALL[i].xy) < .25) return false; return noise(m*1.5 + 3.) + .25*smoothstep(2.1, 2.6, r) > .46;
}
void trees(inout vec3 res, vec3 q){
  if (far(res, q.y - gGround - .42, .06)) return; float o = max(max(max(1.85 - length(q.xz - LOOP), .80 - length(q.xz - WHEEL)), max(.60 - length(q.xz - ROUND), .68 - length(q.xz - TOP_))), max(.58 - length(q.xz - CHAIR), min(.52 - abs(q.x - .13), q.z - .3))) - .09; if (o > .03){ if (o < res.x && gFree < .5) res = vec3(o, 0., 0.); return; }      // no tree in the clearings
  const float C = .215; vec2 g = turn(q.xz, .65); float row = floor(g.y/C), off = h11(row + 6.)*C; vec2 c = vec2(floor((g.x + off)/C), row), mid = (c + .5)*C - vec2(off, 0.), e = .5*C - abs(g - mid); own(res, O_TREE, c.x + 64.*c.y); float wall = min(e.x, e.y) + .008; if (wall < res.x && gFree < .5) res = vec3(wall, 0., 0.);
  vec2 m = turn(mid + (h22(c + 3.) - .5)*.020, -.65); if (length(q.xz - m) - .090 > res.x || !plot(m)) return; float k = h21(c + 7.), z = .75 + .5*fract(k*13.); vec3 l = (q - vec3(m.x, ground(m), m.y))/z; put(res, sdCapsule(l, vec3(0, -.02, 0), vec3(0, .11, 0), .0120, .0090)*z, M_WOOD, 1.);
  if (k < .35){ float r = length(l.xz); put(res, min(max(dot(vec2(r, l.y - .29), vec2(.96, .28)), .055 - l.y), max(dot(vec2(r, l.y - .20), vec2(.912, .41)), .045 - l.y))*z, M_TREE, k); } else { float leaf = 1. - .95*gBare; if (gBare > .1) put(res, min(sdCapsule(vec3(abs(l.x), l.yz), vec3(0, .09, 0), vec3(.034, .17, .012), .0065, .0035), sdCapsule(vec3(l.x, l.y, abs(l.z)), vec3(0, .08, 0), vec3(-.010, .18, .034), .0065, .0035))*z, M_WOOD, 1.); if (leaf > .08) put(res, (length((l - vec3(0, .160, 0))*vec3(1., .85, 1.)) - .062*leaf + .0065*sin(l.x*62. + k*9.)*sin(l.y*55.)*sin(l.z*62.))*.78*z, M_TREE, 1. + k); }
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
  gGround = ground(q.xz);
  land(res, p, q);
  own(res, 0., 0.);                             // the ground ends here
  trees(res, q); wheel(res, q); carousel(res, q); chairs(res, q); tents(res, q); folk(res, q); train(res, q); coaster(res, q);
  float b = 1.70 - q.y; if (b > min(.15, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); } else { if (gMoon.w > .03){ own(res, O_MOON, 0.); put(res, length(q - gMoon.xyz) - .20*gMoon.w, M_MOON, 0.); } clouds(res, p); }
  own(res, 0., 0.);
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
  vec3 day = mix(vec3(.82, .85, .86), vec3(.24, .50, .78), smoothstep(-.25, .45, rd.y)), dusk = mix(vec3(1., .46, .26), vec3(.46, .26, .48), smoothstep(-.2, .35, rd.y)), night = mix(vec3(.060, .058, .135), vec3(.014, .016, .062), smoothstep(-.2, .4, rd.y));
  vec3 c = mix(mix(day, dusk, smoothstep(0., .45, gNight)), night, smoothstep(.45, 1., gNight)); c = mix(c, mix(vec3(.32, .34, .37), vec3(.045, .052, .075), gNight), .85*gRain); return mix(c, vec3(.66, .69, .73)*mix(1., .13, gNight), .6*gFall);
}
vec3 skyLight(){ return mix(mix(vec3(.37, .44, .54), vec3(.066, .086, .175), gNight), mix(vec3(.30, .32, .36), vec3(.07, .085, .13), gNight), gRain); }

struct Surf { vec3 col, glow; float spec, gloss; };
vec3 neon(float k){ return .55 + .45*cos(k + vec3(0, 2.1, 4.2)); }
void landColor(vec3 p, vec3 n, vec3 q, inout Surf s){
  float nz = noise(q.xz*9.)*.6 + noise(q.xz*37.)*.4, r = length(q.xz), h = ground(q.xz), a = atan(q.z, q.x);
  if (r > SEA_R - .02 && n.y < .6){ float y = h - p.y, k = p.y*17. + 1.5*sin(a*3.) + .8*noise(vec2(a*6., p.y*5.)); vec3 b = mix(vec3(.30, .215, .15), vec3(.50, .38, .27), h11(floor(k) + 2.))*(.8 + .35*noise(vec2(a*24., p.y*40.))); s.col = mix(vec3(.17, .11, .07), b, smoothstep(.04, .11, y)); return; }
  vec3 grass = mix(vec3(.075, .165, .045), vec3(.165, .260, .075), nz)*(.8 + .35*noise(q.xz*70.)); grass = mix(grass, vec3(.27, .22, .10)*(.8 + .4*nz), max(.5*gLeaf, .75*gBare)); float leaves = step(.80, h21(floor(q.xz*30.) + 3.))*smoothstep(.5, .3, length(fract(q.xz*30.) - .5)); grass = mix(grass, vec3(.62, .26, .05), leaves*gLeaf);
  float way = min(max(abs(q.x - .13) - .24, abs(q.z - 1.9) - 1.1), abs(length(q.xz - ROUND) - .52) - .13); way = min(way, length((q.xz - vec2(-.62, .06))*vec2(.55, 1.)) - .22); way = min(way, max(abs(q.z - 1.18 + .12*q.x) - .11, abs(q.x) - 1.35)); way = min(way, length(q.xz - CHAIR) - .50); way = min(way, length(q.xz - TOP_) - .56); way += .05*(noise(q.xz*5.) - .5);
  vec2 g = turn(q.xz, .4)*19.; vec2 f = abs(fract(g) - .5); vec3 pave = mix(vec3(.50, .44, .36), vec3(.60, .54, .45), h21(floor(g)))*(1. - .16*smoothstep(.41, .48, max(f.x, f.y)))*(.88 + .2*nz); s.col = mix(grass, pave, smoothstep(.02, -.01, way)*smoothstep(.02, .20, gAge));
  s.col *= 1. - .25*gRain; s.spec = .6*gRain; s.gloss = 40.;
}
// Paint belongs to the thing it is on: patterns are drawn in the coordinates of what moves, not of the ground under it.
vec3 body(float id, float k, vec3 q){
  bool swing = length(q.xz - CHAIR) < .6, wheel = !swing && (k == M_CABIN || k == M_STEEL && id < 1.5);
  if (wheel){ vec3 l = q - vec3(WHEEL.x, ground(WHEEL) + 1.02, WHEEL.y); l.xz = turn(l.xz, WTURN); if (k == M_STEEL && id < .5){ l.xy = turn(l.xy, -gTurn.x); return l; } float S1 = TAU/12., A = S1*floor((atan(l.y, l.x) - gTurn.x)/S1 + .5) + gTurn.x; l.xy -= WR*vec2(cos(A), sin(A)); return l; }
  if (k == M_CAR && !swing){ vec4 C = CAR(0); for (int i = 1; i < 5; i++){ vec4 G = CAR(i); if (length(q - G.xyz) < length(q - C.xyz)) C = G; } vec3 w = q - C.xyz, z = normalize(track(C.w + .02) - track(C.w - .02)), x = normalize(vec3(z.z, 0, -z.x)); return vec3(dot(w, x), dot(w, cross(z, x)), dot(w, z)); }
  if (k == M_CAR || k == M_CANOPY || k == M_HORSE || k == M_STEEL && (swing && id == 1. || id > 2.5)) q.xz = turn(q.xz - (swing ? CHAIR : ROUND), swing ? -gTurn.z : -gTurn.y);
  return q;
}
Surf surface(vec4 hit, vec3 p, vec3 n){
  Surf s = Surf(vec3(.4), vec3(0), .10, 20.); vec3 q = loc(p), m = loc(n); float id = hit.z, k = hit.y; vec3 bq = body(id, k, q); float nz = noise(bq.xz*23. + bq.y*19.)*.6 + noise(bq.xy*61. + bq.z*47.)*.4, old = gBare*.6;
  if (k == M_LAND) landColor(p, n, q, s);
  else if (k == M_STEEL){ s.spec = .5; s.col = id < .5 ? vec3(.80, .80, .78) : id < 1.5 ? vec3(.44, .45, .47) : id < 2.5 ? vec3(.16, .34, .54) : vec3(.78, .56, .18); if (id < .5){ vec3 l = q - vec3(WHEEL.x, ground(WHEEL) + 1.02, WHEEL.y); l.xz = turn(l.xz, WTURN); float r = length(l.xy), a = atan(l.y, l.x) - gTurn.x; float run = .5 + .5*sin(a*6. + 9.*r - gT*2.4); s.glow = neon(gT*.35 + r*4. + 1.5*sin(a*2.))*(.35 + 1.5*run*run)*gLamp; } }
  else if (k == M_CABIN){ s.col = neon(id*1.05 + .3)*vec3(.80, .66, .66) + .04; s.spec = .5; s.glow = s.col*.45*gLamp; }
  else if (k == M_RAIL){ s.col = id < .5 ? vec3(.74, .09, .06) : vec3(.50, .08, .06); s.spec = .6; float a = atan(q.z - LOOP.y, q.x - LOOP.x); s.glow = mix(vec3(1., .16, .30), vec3(1., .55, .12), .5 + .5*sin(a*3.))*gLamp*(.25 + 1.3*pow(.5 + .5*sin(a*7. - gT*3.), 3.))*step(id, .5); }
  else if (k == M_WOOD) s.col = id < .5 ? mix(vec3(.60, .57, .52), vec3(.76, .73, .68), nz) : mix(vec3(.17, .115, .075), vec3(.30, .215, .15), nz);
  else if (k == M_CAR){ s.col = id < .5 ? vec3(.82, .10, .06) : id < 1.5 ? vec3(.86, .62, .08) : id < 2.5 ? vec3(.06, .40, .60) : id < 3.5 ? vec3(.10, .52, .24) : vec3(.52, .14, .56); s.spec = .8; s.gloss = 50.; }
  else if (k == M_CANOPY){ bool chair = length(q.xz - CHAIR) < .6; vec2 c = q.xz - (chair ? CHAIR : ROUND); float a = atan(c.y, c.x) - (chair ? gTurn.z : gTurn.y), st = step(.5, fract(a/TAU*12.)), r = length(c); vec3 A = chair ? vec3(.10, .36, .60) : vec3(.74, .09, .10), B = vec3(.84, .79, .68);
    s.col = id < .5 ? mix(A, B, st) : id < 1.5 ? mix(vec3(.50, .36, .22), vec3(.62, .46, .28), nz) : id < 2.5 ? mix(vec3(.80, .74, .62), vec3(.76, .54, .16), step(.42, abs(fract(a/TAU*8.) - .5)) + step(abs(q.y - ground(ROUND) - .2), .012)) : id < 3.5 ? vec3(.80, .58, .18) : mix(A, B, step(.5, fract(q.y*7. + a/TAU))); float bulb = smoothstep(.34, .16, abs(fract(a/TAU*24.) - .5)); if (id > 2.5 && id < 3.5) s.glow = vec3(1., .72, .32)*bulb*gLamp*(1.2 + .8*sin(floor(a/TAU*24.)*2.1 + gT*4.)); else s.glow = s.col*vec3(1., .74, .46)*gLamp*(id < .5 ? .35 : id < 1.5 ? .25 : .75); }
  else if (k == M_HORSE){ s.col = id > 5.5 ? vec3(.70, .08, .08) : id < 1. ? vec3(.82, .80, .74) : id < 2. ? vec3(.36, .20, .11) : id < 3. ? vec3(.78, .62, .38) : id < 4. ? vec3(.10, .09, .09) : vec3(.62, .60, .58); s.spec = .6; s.gloss = 40.; s.glow = s.col*vec3(1., .74, .46)*.35*gLamp; }
  else if (k == M_TENT){ vec2 c = q.xz - TOP_; float a = atan(c.y, c.x)/TAU*12.; s.col = mix(vec3(.72, .08, .07), vec3(.84, .80, .72), step(.5, fract(a)))*(.9 + .15*nz); if (id < .5 && abs(fract(a/12. - .13) - .5) < .030 && q.y - ground(TOP_) < .15) s.col = vec3(.10, .05, .05); s.glow = s.col*vec3(1., .66, .36)*.42*gLamp; }
  else if (k == M_STALL){ int i = int(mod(id, 5.)); vec3 H = STALL[i], v = q - vec3(H.x, ground(H.xy), H.y); v.xz = turn(v.xz, H.z); if (id > 9.5){ s.col = mix(vec3(.60, .46, .30), neon(h21(floor(v.xy*46.))*TAU)*.8, step(.35, h21(floor(v.xy*46.) + 3.))); s.glow = s.col*vec3(1., .74, .46)*.9*gLamp; } else if (id > 4.5) s.col = mix(neon(float(i)*1.25)*vec3(.74, .62, .62), vec3(.84, .80, .72), step(.5, fract((abs(m.x) > abs(m.z) ? v.z : v.x)*21.))); else s.col = mix(vec3(.80, .76, .68), neon(float(i)*1.25)*vec3(.70, .60, .60), step(.5, fract(v.x*21.)))*(.88 + .15*nz); }
  else if (k == M_GATE){ vec3 l = q - vec3(GATE.x, ground(GATE), GATE.y); if (id < .5) s.col = mix(vec3(.80, .75, .64), vec3(.70, .10, .10), step(.5, fract(l.y*7.5))); else if (id < 1.5) s.col = vec3(.12, .36, .56); else { float a = atan(l.x, l.y + .18), r = length(vec2(l.x, l.y + .18)) - .600; s.col = vec3(.58, .07, .10); float edge = step(.033, abs(r)), bulb = smoothstep(.36, .18, abs(fract(a*26.) - .5)); s.col = mix(s.col, vec3(.86, .66, .22), edge); s.glow = vec3(1., .70, .30)*edge*bulb*gLamp*(1.1 + .9*sin(floor(a*26.)*3.14 + gT*5.)); vec2 g = vec2(a*7.5, r); float c = abs(fract(g.x) - .5), star = length(vec2(c*.075, r)) - .015*(1. + .4*cos(5.*atan(r, (fract(g.x) - .5)*.08))); if (abs(g.x) < 3.4){ s.col = mix(s.col, vec3(.88, .84, .74), step(star, 0.)); s.glow += vec3(1., .85, .6)*step(star, 0.)*1.2*gLamp; } } }
  else if (k == M_PEOPLE){ float f = mod(id, 7.); s.col = id > 21.5 ? (mod(id, 3.) < 1. ? vec3(.10, .06, .04) : mod(id, 3.) < 2. ? vec3(.36, .20, .09) : vec3(.62, .46, .22)) : id > 19.5 ? vec3(.72, .50, .37) : f < 1. ? vec3(.80, .16, .10) : f < 2. ? vec3(.10, .34, .62) : f < 3. ? vec3(.84, .64, .12) : f < 4. ? vec3(.16, .50, .30) : f < 5. ? vec3(.78, .76, .72) : vec3(.62, .22, .48); }
  else if (k == M_TREE){ vec3 c = id < 1. ? mix(vec3(.026, .095, .050), vec3(.055, .155, .070), nz) : mix(mix(vec3(.060, .165, .045), vec3(.150, .265, .070), fract(id*7.)), mix(vec3(.66, .24, .04), vec3(.72, .46, .07), fract(id*17.)), gLeaf); s.col = c*(.65 + .6*nz); }
  else if (k == M_BALLOON){ s.col = neon(id*1.7 + .4)*vec3(.92, .70, .72); s.spec = 1.; s.gloss = 60.; s.glow = s.col*.10; }
  else if (k == M_LAMP){ s.col = vec3(.80, .74, .62); s.glow = vec3(1., .72, .36)*2.6*gLamp; }
  else if (k == M_MOON){ vec3 l = (q - gMoon.xyz)/.22; float sea = noise(l.xy*2.6 + 4.)*.65 + noise(l.xy*6.)*.35; s.col = vec3(.8); s.glow = vec3(.95, .93, .82)*mix(1.25, .70, smoothstep(.42, .66, sea))*gMoon.w; }
  else if (k == M_CLOUD) s.col = mix(vec3(.80, .81, .83), vec3(.30, .32, .36), max(gRain, .4*gFall));
  else if (k == M_PLINTH){ float a = atan(p.z, p.x), brass = smoothstep(.022, .018, abs(p.y + .60))*step(3.2, length(p.xz)); s.col = mix(vec3(.105, .058, .032)*(.65 + .7*noise(vec2(a*5., p.y*60.))), vec3(.62, .42, .15), brass); s.spec = mix(.25, .9, brass); s.gloss = 40.; }
  if (k != M_PLINTH && k != M_LAND && k != M_CLOUD && k != M_MOON && k != M_TREE && k != M_PEOPLE){ float dull = dot(s.col, vec3(.3, .5, .2)); s.col = mix(s.col, mix(vec3(dull), vec3(.34, .20, .12), smoothstep(.55, .75, nz)), old); }      // paint fades and rusts when nobody is here
  if (k != M_PLINTH && k != M_MOON && k != M_CLOUD){ float w = gSnow*smoothstep(.40, .74, n.y + .40*(nz - .5)); s.col = mix(s.col, vec3(.68, .74, .82), w); }
  return s;
}

void lamp(inout vec3 lit, vec3 q, vec3 m, vec3 at, vec3 tone, float reach){ vec3 d = at - q; float r = dot(d, d); lit += tone*(.35 + .65*max(dot(m, d)*inversesqrt(r), 0.))/(r + .015)*smoothstep(reach, reach*.2, sqrt(r)); }
vec3 localLight(vec3 p, vec3 n){                                                             // carousel, wheel, chairs, big top, path
  if (gLamp < .01) return vec3(0); vec3 lit = vec3(0), q = loc(p), m = loc(n); lamp(lit, q, m, vec3(ROUND.x, .30, ROUND.y), vec3(1., .70, .36)*.060*gLamp, 1.3); lamp(lit, q, m, vec3(ROUND.x, .34, ROUND.y + .50), vec3(1., .66, .32)*.030*gLamp, 1.0);
  lamp(lit, q, m, vec3(WHEEL.x + .20, .75, WHEEL.y + .42), neon(gT*.35)*.085*gLamp, 1.5); lamp(lit, q, m, vec3(CHAIR.x, .45, CHAIR.y + .30), vec3(.45, .70, 1.)*.045*gLamp, 1.2); lamp(lit, q, m, vec3(TOP_.x + .2, .30, TOP_.y + .55), vec3(1., .50, .34)*.035*gLamp, 1.1); lamp(lit, q, m, vec3(LOOP.x - .1, .55, LOOP.y + 1.05), vec3(1., .34, .30)*.055*gLamp, 1.4); lamp(lit, q, m, vec3(GATE.x, .30, GATE.y + .16), vec3(1., .72, .36)*.030*gLamp, 1.);
  for (int i = 0; i < 3; i++) lamp(lit, q, m, vec3(.13, .24, 1.22 + .36*float(i)), vec3(1., .74, .40)*.014*gLamp, .8); return lit;
}
vec3 shadeSolid(vec3 rd, vec4 hit, vec3 p, vec3 n){
  Surf s = surface(hit, p, n); float ndl = max(dot(n, gL), 0.), sh = gSun, ao = gAO; if (hit.y == M_CLOUD || hit.y == M_BALLOON) ndl = .35 + .55*ndl;
  vec3 local = localLight(p, n), lit = gLCol*ndl*sh + skyLight()*(.65 + .35*n.y)*ao*.95 + gLCol*vec3(.62, .72, .44)*.15*max(.4 - .5*n.y, 0.)*ao + local*ao;
  return s.col*lit + (gLCol*sh + .5*local)*s.spec*pow(max(dot(n, normalize(gL - rd)), 0.), s.gloss) + s.glow;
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
  if (gLamp > .01){ for (int i = 0; i < 12; i++){ float a = float(i)*TAU/12. + gTurn.x; vec2 e = WR*vec2(cos(a), sin(a)); vec2 x = turn(vec2(e.x, 0.), -WTURN); halo(col, ro, rd, tHit, vec3(WHEEL.x + x.x, ground(WHEEL) + 1.02 + e.y, WHEEL.y + x.y), neon(gT*.35 + float(i)*.52)*.0010*gLamp, .0022); }
    for (int i = 0; i < 6; i++){ float f = float(i); vec2 at = vec2(i % 2 == 0 ? -.24 : .50, 1.22 + .36*floor(f*.5)); halo(col, ro, rd, tHit, vec3(at.x, ground(at) + .200, at.y), vec3(1., .72, .36)*.0009*gLamp, .0020); }
    halo(col, ro, rd, tHit, vec3(ROUND.x, .34, ROUND.y), vec3(1., .66, .30)*.010*gLamp, .09); halo(col, ro, rd, tHit, CAR(0).xyz + vec3(0, .05, 0), vec3(1., .80, .50)*.0008*gLamp, .0016); }
  halo(col, ro, rd, tHit, gMoon.xyz, vec3(.46, .52, .70)*.008*gMoon.w, .08);
  return col;
}

// ---- Safety view -----------------------------------------------------------
// f(p) claims a ball of radius f(p) around p is empty. So for any solid point q, f(p) <= |p - q| must hold. A quarter of
// the samples test the land, a quarter what stands on it, half the rides.
// Returns the violation, 0 if safe, -1 if no sample.
float safetyTest(vec2 px, float seed){
  int kind = int(mod(px.x, 4.)); gSea = 0.;
  for (int i = 0; i < 8; i++){
    vec3 a = h33(vec3(px, seed + float(i)*13.)); float r = 3.05*sqrt(a.x), g = a.y*TAU; vec3 q = vec3(r*cos(g), 0., r*sin(g)); q.y = ground(q.xz) + (kind == 0 ? -.05*a.z : a.z*a.z*.6);
    if (kind == 2){ int k = int(a.x*31.99); q = TRACK(k).xyz + (h33(vec3(px + 7., seed + float(i)*5.)) - .5)*vec3(.4, .3, .4); if (a.y < .3) q = CAR(k % 5).xyz + (h33(vec3(px + 7., seed + float(i)*5.)) - .5)*.2; if (a.y > .8) q.y *= a.z; }
    if (kind == 3){ int k = int(a.x*15.99); vec3 c = k < 4 ? vec3(WHEEL.x, 1.0, WHEEL.y) : k < 7 ? vec3(ROUND.x, .3, ROUND.y) : k < 9 ? vec3(CHAIR.x, .4, CHAIR.y) : k < 11 ? vec3(TOP_.x, .35, TOP_.y) : k == 11 ? vec3(GATE.x, .3, GATE.y) : k < 15 ? MAN((k - 12)*3 % 8).xyz + vec3(0, .1, 0) : gMoon.xyz; q = c + (h33(vec3(px + 7., seed + float(i)*5.)) - .5)*(k < 4 ? vec3(1.9, 2.1, 1.2) : k < 11 ? vec3(1.1, .8, 1.1) : k == 11 ? vec3(1., .7, .2) : vec3(.4)); }
    vec3 p = wor(q); if (kind != 0 && q.y < ground(q.xz) + .012 || map(p).x > 0.) continue;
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
vec3 cameraTarget(float dist){ return mix(gLook, vec3(0, .52, 0), smoothstep(4.6, 7.6, dist)); }   // closer means closer to the story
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
  if (asks && (VIEW == 0 || VIEW == 2)) n = rays(solid ? NORMAL : SUN, rd, p, n, max(.0008, .00035*tHit));
  if (VIEW == 2 && solid) return vec4(n*.5 + .5, 0.);
  if (VIEW == 0){
    if (solid) col = shadeSolid(rd, hit, p, n);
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
