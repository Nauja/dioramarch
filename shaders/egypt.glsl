// Dioramarch, twenty-first scene: the Nile and three pyramids, five thousand years in eight ages.
// One 4D signed distance field, f(x, y, z, t). Like the others it is a complete file:
// paste it into Shadertoy's Image tab.
//
// age counts chapters: 0 river, 1 pyramid, 2 burial, 3 robbers, 4 flood, 5 sand, 6 diggers, 7 visitors.
// The sun moves on its own clock. Rain, blown sand and glows are drawn after the march.

#define PI 3.14159265
#define TAU 6.2831853

// The host splits a frame into passes: 0 clock, 1 cone, 2 trace, 3 shade.
// Shadertoy does everything in one: 4.
#ifdef DIORAMARCH_HOST
  #define VIEW uView
#else
  #define PASS 4
  #define VIEW 0            // 0 beauty, 1 steps, 2 normals, 3 materials, 4 safety
  #define YEAR_SECONDS 360.0
  #define DAY_SECONDS  30.0
#endif

#define MAX_STEPS   150
#define SHADOW_STEPS 27
#define STEP_SCALE  0.95

// ---- Material IDs ----------------------------------------------------------
#define M_LAND     1.
#define M_WATER    2.
#define M_PYRAMID  3.
#define M_GOLD     4.
#define M_SPHINX   5.
#define M_TEMPLE   6.
#define M_HOUSE    7.
#define M_PALM     8.
#define M_LEAF     9.
#define M_REED     10.
#define M_PEOPLE   11.
#define M_CAMEL    12.
#define M_BOAT     13.
#define M_SAIL     14.
#define M_BLOCK    15.
#define M_RAMP     16.
#define M_TENT     17.
#define M_COACH    18.
#define M_BALLOON  19.
#define M_DARK     20.
#define M_LAMP     21.
#define M_PLINTH   22.
#define M_CLOUD    23.
#define M_MOON     24.
#define M_CROC     25.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_PYRAMID    1.
#define O_SPHINX     2.
#define O_TEMPLE     3.
#define O_OBELISK    4.
#define O_HOUSE      5.
#define O_PALM       6.
#define O_REEDS      7.
#define O_PERSON     8.
#define O_CAMEL      9.
#define O_BOAT       10.
#define O_STONE      11.
#define O_TENT       12.
#define O_TOMB       13.
#define O_COACH      14.
#define O_BALLOON    15.
#define O_CROCODILE  16.
#define O_MOON       17.
#define O_CLOUD      18.

// ---- Layout ----------------------------------------------------------------
// Local axes: x to the right, z towards the opening camera.
const vec2  D = vec2(.58104, .81388), R = vec2(.81388, -.58104);
vec3 loc(vec3 p){ return vec3(dot(p.xz, R), p.y, dot(p.xz, D)); }
vec3 wor(vec3 q){ vec2 w = q.x*R + q.z*D; return vec3(w.x, q.y, w.y); }
const float SEA_R   = 3.1;
const float TABLE_Y = -0.78;
const float BOUND_R = 3.35;
const float BOUND_Y = 2.75;
const float FLOOR  = .32;                        // the plateau
const vec4  PYR[3] = vec4[3](vec4(-.62, -1.28, .86, 1.10), vec4(.98, -1.72, .66, .85), vec4(2.02, -1.16, .37, .47));      // place, half base, height
const vec2  SPHINX = vec2(.62, -.02);
const float SFACE  = -.42;                       // its turn
const vec2  TEMPLE = vec2(-1.86, .16);
const vec2  TOMB   = vec2(-.42, .44);
const vec2  COACH  = vec2(1.62, .10);
const vec4  HOUSE[9] = vec4[9](vec4(2.20, .52, .115, .13), vec4(2.42, .28, .10, .11), vec4(1.94, .66, .095, .10), vec4(2.56, .62, .11, .14), vec4(-1.10, 2.58, .10, .11), vec4(-.78, 2.70, .115, .13), vec4(2.28, -.06, .10, .19), vec4(2.62, .02, .11, .25), vec4(2.44, -.38, .10, .21));      // place, half width, height; the last three are new
const float STEEP = .790;                        // ground() is never steeper than .77: 1/sqrt(1 + .78^2)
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
float gNight, gRain, gFall, gTide, gSand, gCase, gStrip, gRamp, gTown, gNew, gDig, gTomb, gShow, gLean, gLion, gRuin, gLamp, gSea;
vec3  gL, gLCol, gLook;
vec4  gHome[9], gMan[8], gCamel[4], gBoat[3], gLoad[2], gBall[2];      // place and heading; boats: place and size; stones: place and tilt; balloons: place and size
vec4  gMoon, gPyr, gBase, gWho;                  // gPyr: how far each pyramid is built. gWho: sizes of the two halves of the people, the camels, the crocodiles

float hill(vec2 q, vec2 c, float k){ q -= c; return exp(-dot(q, q)*k); }
float cone(vec2 q, vec2 c, float k, float w){ q -= c; float r = dot(q, q); return exp(-k*r/(sqrt(r) + w)); }
float span(float x, float a, float b, float c, float d){ return smoothstep(a, b, x)*(1. - smoothstep(c, d, x)); }
float nile(float x){ return 1.62 + .15*sin(1.3*x + .4); }
float ground(vec2 q){
  float c = q.y - 1.62 - .15*sin(1.3*q.x + .4), w = sqrt(c*c + .01), b = smoothstep(.12, 1.0, w), wild = smoothstep(1.9, 2.7, length(vec2(q.x - .4, q.y - .1)))*b*(1. - .75*smoothstep(1.0, 2.0, q.y));
  return .03 + .29*b + wild*(.085*sin(2.6*q.x + 1.7*q.y) + .035*sin(5.*q.x - 3.1*q.y + 1.)) + gSand*(.27*hill(q, SPHINX, 5.) + .10*hill(q, vec2(-.62, -.35), 2.5) + .10*hill(q, TEMPLE, 4.)) + .11*gDig*hill(q, vec2(-.98, .52), 9.);
}

void setClock(float t, float age, float day){
  gT = t; gAge = age; gS = fract(age); gHour = fract(day)*24.;
  float A = age, a = (gHour - 6.)/12.*PI, up = sin(a), e = up; bool isDay = up > 0.; gNight = 1. - smoothstep(-.2, .22, e); up = abs(up); if (!isDay) a -= PI;
  gRain  = span(A, 5.70, 5.80, 5.85, 5.95); gFall = 0.;
  gTide  = .115 + .100*max(span(A, .42, .58, .72, .90), span(A, 4.26, 4.44, 4.66, 4.88)) + .010*gRain;
  gPyr   = vec4(smoothstep(.0, 1., (A - 1.10)/.84), smoothstep(2.52, 2.96, A), smoothstep(3.02, 3.40, A), 0.);
  gRamp  = smoothstep(1.04, 1.12, A)*(1. - smoothstep(1.95, 2.10, A));
  gCase  = smoothstep(1.90, 2.05, A); gStrip = smoothstep(5.28, 5.72, A);
  gLion  = smoothstep(2.60, 2.98, A);
  gSand  = smoothstep(4.95, 5.50, A)*(1. - smoothstep(6.20, 6.60, A));
  gTown  = smoothstep(.10, .40, A); gNew = smoothstep(6.92, 7.10, A);
  gDig   = smoothstep(6.04, 6.20, A)*(1. - smoothstep(6.90, 7.0, A)); gTomb = smoothstep(6.36, 6.60, A);
  gRuin  = smoothstep(5.05, 5.50, A);
  gShow  = gNew*smoothstep(.4, .9, gNight); gLamp = smoothstep(.25, .75, gNight); gLean = .010*sin(t*.7) + .03*gRain;

  gBase = vec4(ground(TEMPLE), ground(TOMB), ground(COACH), FLOOR);
  gMoon = vec4(-1.6*cos(a) + .5, 1.95 + .42*up, -2.15 + .15*up, smoothstep(.35, .95, gNight)*(1. - gRain));
  gL = isDay ? normalize(vec3(-cos(a)*.95, .24 + up*1.0, .46)) : normalize(vec3(gMoon.x*.7, 1.5, -.35)); gL = wor(gL);
  gLCol = isDay ? mix(vec3(1., .46, .18), vec3(1., .93, .76), smoothstep(.05, .6, up))*1.50*smoothstep(0., .22, up) : vec3(.40, .52, .82)*.72*smoothstep(0., .25, up);
  gLCol *= 1. - .55*gRain;

  for (int i = 0; i < 9; i++){ float up = i > 5 ? gNew : gTown, z = HOUSE[i].w*(1. + .8*gNew*step(float(i), 3.5)); gHome[i] = vec4(HOUSE[i].x, ground(HOUSE[i].xy) - (z + .05)*(1. - up), HOUSE[i].y, z*step(.02, up)); }      // the last number is the height

  // Two stones on their way up, four people in front of each. Later the same eight have other business.
  float hb = PYR[0].w*gPyr.x, zf = PYR[0].y + PYR[0].z*(1. - gPyr.x), z0 = PYR[0].y + PYR[0].z + .78, haul = gRamp*smoothstep(1.08, 1.13, A)*(1. - smoothstep(1.88, 1.94, A));
  for (int j = 0; j < 2; j++){ float k = fract(t*.030 + .5*float(j)), z = mix(z0 + .30, zf + .10, k), y = FLOOR + hb*clamp((z0 - z)/max(z0 - zf, .01), 0., 1.); gLoad[j] = vec4(PYR[0].x + .04, max(y, ground(vec2(PYR[0].x, z))), z, haul*smoothstep(0., .06, k)*smoothstep(1., .94, k)); }
  float s1 = 0., s2 = 0.;
  for (int i = 0; i < 8; i++){
    float f = float(i), g = float(i % 4); vec2 m, see = vec2(0, 1); float y = -9.; bool late = i > 3;
    if (A < 1.0){ m = vec2(-1.0 + .42*f, nile(-1.0 + .42*f) - .56 - .08*sin(f*2.4)) + .08*vec2(sin(t*.23 + f), cos(t*.19 + f*2.)); m.y -= 3.3*(gTide - .115); see = vec2(cos(t*.23 + f), -sin(t*.19 + f*2.)); s1 = s2 = smoothstep(.10, .16, A)*(1. - smoothstep(.93, .99, A)); }
    else if (A < 1.97){ vec4 L = gLoad[i/4]; m = vec2(L.x + (i % 2 == 0 ? -.032 : .032), L.z - .13 - .085*floor(g*.5)); y = FLOOR + hb*clamp((z0 - m.y)/max(z0 - zf, .01), 0., 1.); see = vec2(0, -1); if (late) s2 = gLoad[1].w; else s1 = gLoad[0].w; }
    else if (A < 3.0){ float k = smoothstep(2.18, 2.62, A), z = mix(1.06, -.18, k) + .105*floor(f*.5); m = vec2(-.62 + (i % 2 == 0 ? -.045 : .045) + .25*sin(z*1.6 - .3), z); see = vec2(0, -1); s1 = s2 = span(A, 2.12, 2.18, 2.66, 2.74); }
    else if (A < 3.99){ float k = smoothstep(3.04, 3.14, A)*(1. - smoothstep(3.17, 3.25, A)); m = i < 3 ? mix(vec2(-.10 + .1*f, .30), vec2(-.62 + .07*(f - 1.), -.36), k) : vec2(TEMPLE.x + .30 + .12*(f - 4.), TEMPLE.y + .52 + .05*sin(f*3.)) + .05*vec2(sin(t*.2 + f), cos(t*.17 + f)); see = i < 3 ? vec2(0, 1) : vec2(sin(t*.2 + f), .8); s1 = span(A, 3.01, 3.03, 3.24, 3.26); s2 = span(A, 3.32, 3.40, 3.92, 3.98); }
    else if (A < 4.99){ m = vec2(-1.2 + .40*f, .52 + .10*sin(f*2.1)) + .07*vec2(sin(t*.23 + f), cos(t*.19 + f*2.)); see = vec2(cos(t*.23 + f), .6); s1 = s2 = span(A, 4.02, 4.10, 4.90, 4.98); }
    else if (A < 5.99){ m = PYR[0].xy + vec2(-.5 + .33*g, PYR[0].z + .12 + .20*float(i/4)) + .04*vec2(sin(t*.3 + f), cos(t*.27 + f)); see = vec2(.2*sin(f), late ? 1. : -1.); s1 = s2 = span(A, 5.26, 5.34, 5.66, 5.72); }
    else if (A < 6.95){ float an = f*.785 + .2 + .10*sin(t*.3 + f); m = TOMB + vec2(.40, .30)*vec2(cos(an), sin(an)); if (i > 5) m = vec2(-1.02 + .24*(f - 6.), .82); see = TOMB - m; s1 = s2 = span(A, 6.14, 6.22, 6.88, 6.94); }
    else { m = vec2(-.55 + .34*f, .62 + .10*sin(f*2.7)) + .06*vec2(sin(t*.2 + f), cos(t*.16 + f*2.)); see = SPHINX - m; if (i > 5) m = SPHINX + vec2(.18 + .16*(f - 6.), .74); s1 = s2 = smoothstep(7.02, 7.10, A); }
    gMan[i] = vec4(m.x, y > -8. ? max(y, ground(m)) : max(ground(m), gTide - .05), m.y, atan(see.x, see.y));
  }
  gWho = vec4(s1, s2, smoothstep(3.42, 3.55, A), 1. - smoothstep(6.0, 6.3, A));
  for (int i = 0; i < 4; i++){ float k = fract(t*.016 - .042*float(i)), x = mix(-2.5, 2.55, k), z = 1.00 + .10*sin(x*1.4 + .5); z = min(z, nile(x) - .62); gCamel[i] = vec4(x, max(ground(vec2(x, z)), gTide - .04), z, 1.57 - .13*cos(x*1.4 + .5)); }
  for (int i = 0; i < 2; i++){ float f = float(i), k = fract(t*(.017 + .004*f) + .45*f + .2), x = i == 0 ? mix(-2.3, 2.3, k) : mix(2.3, -2.3, k); gBoat[i] = vec4(x, gTide + .004*sin(t*1.1 + f), nile(x) + (i == 0 ? -.09 : .10), smoothstep(0., .07, k)*smoothstep(1., .93, k)*gTown); }
  float cross_ = smoothstep(2.02, 2.20, A); gBoat[2] = vec4(mix(.55, -.40, cross_), gTide, mix(1.86, 1.36, cross_), span(A, 1.99, 2.03, 2.56, 2.64));
  for (int i = 0; i < 2; i++){ float f = float(i), k = clamp((A - 7.38 - .05*f)/.40, 0., 1.); gBall[i] = vec4(-1.55 + .9*f + 2.0*k, .72 + (1.10 + .25*f)*sin(k*2.6), .35 - .75*f + .35*sin(k*3.), smoothstep(0., .08, k)*smoothstep(1., .92, k)); }
  vec3 look = mix(vec3(.05, .40, .35), vec3(-.25, .42, -.25), span(A, 1.1, 1.3, 1.9, 2.1)); look = mix(look, vec3(-.35, .30, .25), max(span(A, 6.2, 6.4, 6.85, 7.0), span(A, 3., 3.02, 3.2, 3.32))); gLook = wor(look);
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
// The host runs setClock in a vertex shader, captures these rows in a buffer, and
// every pass reads them back. Add a clock global here when you add one above.
// Lists are read straight from the buffer: copied into global arrays they would not fit the registers.
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i < 9) return gHome[i];
  if (i < 17) return gMan[i - 9];
  if (i < 21) return gCamel[i - 17];
  if (i < 24) return gBoat[i - 21];
  if (i < 26) return gLoad[i - 24];
  if (i < 28) return gBall[i - 26];
  if (i == 28) return gMoon;
  if (i == 29) return gPyr;
  if (i == 30) return gBase;
  if (i == 31) return gWho;
  if (i == 32) return vec4(gL, gT);
  if (i == 33) return vec4(gLCol, gAge);
  if (i == 34) return vec4(gLook, gS);
  if (i == 35) return vec4(gHour, gNight, gRain, gFall);
  if (i == 36) return vec4(gTide, gSand, gCase, gStrip);
  if (i == 37) return vec4(gRamp, gTown, gNew, gDig);
  if (i == 38) return vec4(gTomb, gShow, gLean, gLion);
  if (i == 39) return vec4(gRuin, gLamp, 0., 0.);
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gMoon = uClockRow[28];
  gPyr = uClockRow[29];
  gBase = uClockRow[30];
  gWho = uClockRow[31];
  gL = uClockRow[32].xyz; gT = uClockRow[32].w;
  gLCol = uClockRow[33].xyz; gAge = uClockRow[33].w;
  gLook = uClockRow[34].xyz; gS = uClockRow[34].w;
  gHour = uClockRow[35].x; gNight = uClockRow[35].y; gRain = uClockRow[35].z; gFall = uClockRow[35].w;
  gTide = uClockRow[36].x; gSand = uClockRow[36].y; gCase = uClockRow[36].z; gStrip = uClockRow[36].w;
  gRamp = uClockRow[37].x; gTown = uClockRow[37].y; gNew = uClockRow[37].z; gDig = uClockRow[37].w;
  gTomb = uClockRow[38].x; gShow = uClockRow[38].y; gLean = uClockRow[38].z; gLion = uClockRow[38].w;
  gRuin = uClockRow[39].x; gLamp = uClockRow[39].y;
}
#endif
#endif
#if defined(DIORAMARCH_HOST) && PASS > 0
  #define HOME(i) uClockRow[(i)]
  #define MAN(i) uClockRow[9 + (i)]
  #define CAMEL(i) uClockRow[17 + (i)]
  #define BOAT(i) uClockRow[21 + (i)]
  #define LOAD(i) uClockRow[24 + (i)]
  #define BALL(i) uClockRow[26 + (i)]
#else
  #define HOME(i) gHome[i]
  #define MAN(i) gMan[i]
  #define CAMEL(i) gCamel[i]
  #define BOAT(i) gBoat[i]
  #define LOAD(i) gLoad[i]
  #define BALL(i) gBall[i]
#endif

// ---- Ground ----------------------------------------------------------------
void land(inout vec3 res, vec3 p, vec3 q){ put(res, max(length(p.xz) - SEA_R, (q.y - gGround)*gSteep), M_LAND, 0.); }

// ---- Pyramids --------------------------------------------------------------
void pyramids(inout vec3 res, vec3 q){
  for (int i = 0; i < 3; i++){ own(res, O_PYRAMID, float(i)); vec4 P = PYR[i]; float up = i == 0 ? gPyr.x : i == 1 ? gPyr.y : gPyr.z; if (up < .01) continue; vec3 l = q - vec3(P.x, FLOOR - .06, P.y); float m = max(abs(l.x), abs(l.z)), H = P.w + .06, B = P.z*H/P.w; vec2 n = normalize(vec2(H, B));
    if (far(res, max(m - B, l.y - H), .06)) continue; float d = dot(vec2(m, l.y - H), n), cased = (i == 0 ? gCase : 1.)*(1. - gStrip), cut = l.y - .06 - P.w*up*1.001; if (i == 1) cased = max(cased, smoothstep(.62, .66, l.y/H)*smoothstep(0., .2, gStrip));
    float y = fract(l.y/.040); d += .010*(1. - cased)*abs(y - .5); put(res, max(max(d, cut), m - B*min(up*9., 1.1))*.94, M_PYRAMID, float(i)); if (i == 0 && gCase > .02 && gStrip < .98){ float s = .10*gCase*(1. - gStrip); put(res, max(dot(vec2(m, l.y - H - .004), n), H - s - l.y), M_GOLD, 0.); } }
  own(res, O_PYRAMID, 0.); if (gRamp > .02){ float up = max(gPyr.x, .02), hb = PYR[0].w*up, zf = PYR[0].y + PYR[0].z*(1. - up), z0 = PYR[0].y + PYR[0].z + .78; vec3 l = q - vec3(PYR[0].x + .04, FLOOR, 0.); if (!far(res, max(max(abs(l.x) - .16, l.y - hb - .02), max(l.z - z0 - .02, zf - .05 - l.z)), .06)){ vec2 n = normalize(vec2(hb, z0 - zf)); put(res, max(max(abs(l.x) - .115*gRamp, dot(vec2(l.z - z0, l.y), n)), max(zf - .06 - l.z, -l.y - .1))*.97, M_RAMP, 0.); } }
  { vec3 l = q - vec3(PYR[0].x, FLOOR + .115, PYR[0].y + PYR[0].z*.915); float s = smoothstep(2.05, 2.12, gAge); if (s > .02 && !far(res, length(l) - .14, .05)) { put(res, sdBox(l, vec3(.045, .060, .060)*s) - .012*s, M_RAMP, 1.); put(res, sdBox(l - vec3(0, -.010, .020), vec3(.026, .042, .055)*s), M_DARK, 0.); } }
}
void sphinx(inout vec3 res, vec3 q){
  if (gLion < .02) return; own(res, O_SPHINX, 0.); vec3 l = q - vec3(SPHINX.x, FLOOR - .62*(1. - gLion), SPHINX.y); if (far(res, sdBox(l - vec3(0, .22, 0), vec3(.46, .28, .62)), .07)) return; l.xz = turn(l.xz, SFACE); l /= 1.12; vec3 m = vec3(abs(l.x), l.yz);
  float d = sdBox(l - vec3(0, .125, -.12), vec3(.070, .062, .28)) - .045; d = smin(d, (length((m - vec3(.095, .095, -.335))*vec3(1.3, 1., .85)) - .098)*.80, .03); d = smin(d, sdBox(l - vec3(0, .17, .140), vec3(.062, .10, .040)) - .035, .04); d = smin(d, sdBox(m - vec3(.088, .030, .300), vec3(.024, .020, .200)) - .014, .015); d = min(d, sdBox(l - vec3(0, .0, 0), vec3(.19, .018, .54))); 
  vec3 h = l - vec3(0, .375, .165); float e = length(h*vec3(1.12, .90, 1.)) - .068; e = min(e, length(h - vec3(0, -.012, .066)) - .0125*(1. - smoothstep(5.36, 5.46, gAge))); d = smin(d, sdCapsule(l, vec3(0, .27, .145), vec3(0, .35, .150), .052, .045), .02); d = min(d, e); e = max(max(dot(vec2(m.x, h.y), vec2(.905, .425)) - .067, abs(h.z + .022) - .044), max(h.y - .078, -.125 - h.y)); d = min(d, e - .006); put(res, d*.95*1.12, M_SPHINX, 0.);
}
void temple(inout vec3 res, vec3 q){
  float up = smoothstep(3.02, 3.40, gAge); if (up < .02) return; own(res, O_TEMPLE, 0.); vec3 l = q - vec3(TEMPLE.x, FLOOR - .75*(1. - up), TEMPLE.y); if (far(res, sdBox(l - vec3(.12, .26, .06), vec3(.62, .42, .56)), .07)) return; l.xz = turn(l.xz, .22); float ax = abs(l.x), h = .355 - .13*gRuin*step(0., l.x);
  float d = max(dot(vec2(abs(ax - .215) - .125, l.y), vec2(.985, .17)) , max(abs(l.z - .16) + .10*l.y - .062, l.y - h)); d = max(d, -l.y - .1); d = min(d, sdBox(l - vec3(0, .215, .16), vec3(.10, .030, .040))); put(res, d*.96, M_TEMPLE, 0.); float x = ax - .075 - .11*clamp(floor((ax - .02)/.11), 0., 1.), z = l.z + .13 - .12*clamp(floor((l.z + .13)/.12 + .5), -1., 1.); float top = .205;
  d = min(sdCyl(vec3(x, l.y - top*.5, z), .024, top*.5, .003), sdCyl(vec3(x, l.y - top - .008, z), .033, .014, .002)); if (gRuin > .01) d = max(d, dot(l, vec3(.56, .80, -.21)) - .30 + .16*gRuin); put(res, d, M_TEMPLE, 1.);      // broken along a slanted line put(res, sdBox(l - vec3(0, .235 - .40*gRuin, -.13), vec3(.26, .014, .19)), M_TEMPLE, 2.);
  for (int j = 0; j < 2; j++){ if (j == 1 && gRuin < .01) continue; own(res, O_OBELISK, float(j)); vec3 o = vec3((gRuin < .01 ? ax : j == 0 ? -l.x : l.x) - .13, l.y, l.z - .33); if (j == 1){ o.xy = turn(o.xy, 1.50*smoothstep(.1, 1., gRuin)); o.x -= .02; }      // one of the two falls
    float w = max(abs(o.x), abs(o.z)); put(res, max(max(w + .035*o.y - .030, -o.y - .04), dot(vec2(w, o.y - .47), vec2(.86, .51)))*.95, M_TEMPLE, 3.); }
}
void village(inout vec3 res, vec3 q){
  bool right = q.x > .7; float other = right ? q.x + .60 : 1.79 - q.x; if (other < res.x) res = vec3(other, 0., 0.);      // two groups; this is how far the other one is at least
  if (!far(res, right ? sdBox(q - vec3(2.31, .30, .13), vec3(.51, .36, .70)) : sdBox(q - vec3(-.94, .30, 2.64), vec3(.34, .24, .25)), .06)) for (int i = 0; i < 9; i++){ if (right == (i == 4 || i == 5)) continue; own(res, O_HOUSE, float(i)); vec4 H = HOUSE[i], O = HOME(i); float z = O.w; if (z < .01) continue; vec3 l = q - O.xyz; if (far(res, sdBox(l - vec3(0, z*.5, 0), vec3(H.z*1.25, z*.5 + .06, H.z*1.25)), .05)) continue; l.xz = turn(l.xz, .3*sin(float(i)*2.4)); float d = sdBox(l - vec3(0, z*.5 - .02, 0), vec3(H.z, z*.5 + .02, H.z*.82)) - .006; d = max(d, -sdBox(l - vec3(0, z + .012, 0), vec3(H.z - .014, .022, H.z*.82 - .014))); put(res, d, M_HOUSE, float(i)); }
  if (gNew > .02){ for (int i = 0; i < 2; i++){ own(res, O_COACH, float(i)); vec3 l = q - vec3(COACH.x - .02 + .17*float(i), gBase.z + .062 - .3*(1. - gNew), COACH.y + .10*float(i)); if (far(res, length(l) - .20, .05)) continue; l.xz = turn(l.xz, .35); put(res, sdBox(l, vec3(.036, .040, .125)) - .010, M_COACH, float(i)); put(res, sdCyl(vec3(l.y + .044, abs(l.x) - .040, abs(l.z) - .080), .020, .007, .001), M_DARK, 1.); } }
}
void tomb(inout vec3 res, vec3 q){
  if (gDig < .02 && gNew < .02) return; float up = max(gDig, gNew); own(res, O_TOMB, 0.); vec3 l = q - vec3(TOMB.x, gBase.y - .22*(1. - max(gTomb*gDig, gNew)), TOMB.y); if (!far(res, sdBox(l, vec3(.17, .20, .22)), .05)){ float d = sdBox(l - vec3(0, .050, -.03), vec3(.105, .075, .080)); d = max(d, -sdBox(l - vec3(0, .035, .03), vec3(.045, .062, .060))); put(res, d, M_TEMPLE, 4.); put(res, sdBox(l - vec3(0, .035, -.045), vec3(.044, .060, .010)), M_GOLD, 1.); float z = l.z - .085; z -= .034*clamp(floor(z/.034 + .5), 0., 2.); put(res, sdBox(vec3(l.x, l.y + .010, z), vec3(.060, .018, .010)), M_TEMPLE, 4.); }
  if (gDig > .02) for (int i = 0; i < 3; i++){ own(res, O_TENT, float(i)); vec2 at = vec2(-1.36 + .30*float(i), .60 + .10*sin(float(i)*2.)); l = q - vec3(at.x, ground(at) - .24*(1. - gDig), at.y); if (far(res, length(l - vec3(0, .07, 0)) - .20, .05)) continue; l.xz = turn(l.xz, .3*sin(float(i)*3.)); float ax = abs(l.x), d = max(max(dot(vec2(ax, l.y - .185), vec2(.62, .785)), ax - .100), max(abs(l.z) - .105, -l.y - .03)); d = max(d, -max(dot(vec2(ax, l.y - .125), vec2(.90, .436)), .085 - l.z)); put(res, d, M_TENT, float(i)); }
}

// ---- Plants ----------------------------------------------------------------
bool clear_(vec2 m, float r){
  if (length(m) > 2.92 - r || abs(m.y - nile(m.x)) < .36 + r || abs(m.y - nile(m.x)) > .92 || abs(m.y - min(1. + .1*sin(m.x*1.4 + .5), nile(m.x) - .62)) < .09 + r) return false;
  for (int i = 0; i < 9; i++) if (length(m - HOUSE[i].xy) < HOUSE[i].z*1.3 + .05 + r) return false; return length(m - TEMPLE) > .55 + r && length(m - TOMB - vec2(-.45, .1)) > .75 + r && length(m - TOMB) > .4 + r;
}
void palms(inout vec3 res, vec3 q){
  if (far(res, max((q.y - gGround - .74)*gSteep, length(q.xz) - 3.02), .08)) return;
  const float C = .60; vec2 g = turn(q.xz, .47); float row = floor(g.y/C), off = h11(row + 31.)*C; vec2 c = vec2(floor((g.x + off)/C), row), mid = (c + .5)*C - vec2(off, 0.), e = .5*C - abs(g - mid); own(res, O_PALM, c.x + 64.*c.y);
  float wall = min(e.x, e.y) + .030; if (wall < res.x && gFree < .5) res = vec3(wall, 0., 0.);
  vec2 j = h22(c + 9.), m = turn(mid + (j - .5)*.06, -.47); if (length(q.xz - m) - .245 > res.x) return; float k = h21(c + 3.), h = ground(m); if (k > .80 || h < .045 || h > .62 || !clear_(m, .02)) return;
  float z = .80 + .25*h21(c + 17.), H = .40 + .12*k; vec3 l = (q - vec3(m.x, h, m.y))/z; l.xz = turn(l.xz, k*40.); float y = clamp(l.y/H, 0., 1.); l.x -= (.075 + gLean*.7)*y*y; put(res, (length(vec2(length(l.xz), l.y - H*y - (l.y < 0. ? max(l.y, -.08) : 0.))) - mix(.0170, .0105, y))*.90*z, M_PALM, 0.);
  vec3 v = l - vec3(0, H, 0); if (length(v) - .17 > res.x) return; float a = atan(v.z, v.x), S7 = TAU/7., r = length(v.xz), da = a - S7*floor(a/S7 + .5); vec2 w = r*vec2(cos(da), sin(da)); float t = clamp(w.x/.16, 0., 1.);
  put(res, sdBox(vec3(w.x - .080, v.y - .050*t + .115*t*t + .35*abs(w.y), w.y), vec3(.080, .0035, .006 + .026*t*(1. - .75*t)*2.))*.66*z, M_LEAF, k); put(res, (length(vec3(abs(v.x) - .012, v.y + .012, v.z)) - .0130)*z, M_PALM, 1.);
}
void reeds(inout vec3 res, vec3 q){
  float c0 = abs(q.z - nile(q.x)); if (far(res, max(max(q.y - .36, (c0 - .56)*.95), length(q.xz) - 3.0), .05)) return;
  const float C = .150; vec2 g = turn(q.xz, .8); float row = floor(g.y/C), off = h11(row + 5.)*C; vec2 c = vec2(floor((g.x + off)/C), row), mid = (c + .5)*C - vec2(off, 0.), e = .5*C - abs(g - mid); own(res, O_REEDS, c.x + 64.*c.y);
  float wall = min(e.x, e.y) + .009; if (wall < res.x && gFree < .5) res = vec3(wall, 0., 0.);
  vec2 m = turn(mid + (h22(c + 31.) - .5)*.016, -.8); if (length(q.xz - m) - .058 > res.x) return; float k = h21(c + 17.), b = abs(m.y - nile(m.x)); if (b < .26 || b > .43 || length(m) > 2.92 || k > .25 + .8*smoothstep(.42, .62, noise(m*2.3 + 5.))) return;
  vec3 l = q - vec3(m.x, ground(m), m.y); float h = .085 + .085*fract(k*37.); l.x -= (gLean*2. + .10*(k - .3))*l.y*2.; float a = atan(l.z, l.x), S5 = TAU/5.; a -= S5*floor(a/S5 + .5); float r = length(l.xz); vec3 v = vec3(r*cos(a), l.y, r*sin(a)); put(res, min(sdCapsule(v, vec3(.006, 0, 0), vec3(.034, h, 0), .0085, .0075), length((v - vec3(.035, h + .006, 0))*vec3(1., .75, 1.)) - .0115)*.80, M_REED, k);
}

// ---- People, animals, boats ------------------------------------------------
void person(inout vec3 res, vec3 v, float s, float f, float swing, float hat){
  v /= s; vec3 m = vec3(abs(v.x), v.yz); float g = v.x > 0. ? 1. : -1., d = sdCapsule(m, vec3(.010, .058, 0), vec3(.011, .008, g*swing), .0105, .0095); d = min(d, sdCapsule(v, vec3(0, .066, 0), vec3(0, .096, .003), .0205, .0170)); d = min(d, sdCapsule(m, vec3(.020, .098, 0), vec3(.030, .070, .018 - g*swing), .0085, .0070)); put(res, d*s, M_PEOPLE, f);
  vec3 h = v - vec3(0, .130, .003); put(res, (length(h) - .0160)*s, M_PEOPLE, 20.); if (hat > .5) put(res, min(sdCyl(h - vec3(0, .009, 0), .0290, .0025, .001), length((h - vec3(0, .012, 0))*vec3(1., .9, 1.)) - .0150)*s, M_PEOPLE, 21.); else put(res, max(length(h - vec3(0, .003, -.002)) - .0180, -h.y + .004)*s, M_PEOPLE, 22. + f);
}
void camel(inout vec3 res, vec3 l, float s, float f){
  l /= s; vec3 m = vec3(abs(l.x), l.yz); float w = gT*2.2 + f*1.7, d = sdCapsule(l, vec3(0, .125, -.045), vec3(0, .125, .040), .0310, .0300); d = smin(d, length((l - vec3(0, .160, -.005))*vec3(1.2, .85, 1.)) - .0270, .02); d = smin(d, sdCapsule(l, vec3(0, .118, .055), vec3(0, .108, .098), .0165, .0130), .012); d = min(d, sdCapsule(l, vec3(0, .108, .098), vec3(0, .190, .122), .0130, .0105)); d = min(d, sdCapsule(l, vec3(0, .194, .120), vec3(0, .184, .158), .0135, .0095));
  for (int i = 0; i < 2; i++){ float z = i == 0 ? .040 : -.050, a = .022*sin(w + float(i)*2.4 + (l.x > 0. ? 0. : 3.1)); d = min(d, sdCapsule(m, vec3(.015, .105, z), vec3(.016, .008, z + a), .0105, .0080)); } put(res, d*s, M_CAMEL, 0.); put(res, (sdBox(m - vec3(.036, .130, -.005), vec3(.010, .022, .024)) - .006)*s, M_CAMEL, 1. + mod(f, 3.)); put(res, sdCapsule(l, vec3(0, .130, -.074), vec3(0, .075, -.085), .0055, .0045)*s, M_CAMEL, 0.);
}
void folk(inout vec3 res, vec3 q){
  float era = gAge > 6.95 ? 14. : gAge > 5.99 ? 7. : 0.; if (max(gWho.x, gWho.y) > .05) for (int i = 0; i < 8; i++){ float s = 1.02*(i < 4 ? gWho.x : gWho.y); if (s < .05) continue; own(res, O_PERSON, float(i)); vec4 F = MAN(i); vec3 v = q - F.xyz; if (far(res, length(v - vec3(0, .08, 0)) - .11, .04)) continue; v.xz = turn(v.xz, F.w); person(res, v, s, mod(float(i), 7.) + era, .014*sin(gT*3. + float(i)*2.), era == 7. ? 1. : 0.); }
  if (gWho.z > .05) for (int i = 0; i < 4; i++){ own(res, O_CAMEL, float(i)); vec4 F = CAMEL(i); float k = (F.x + 2.5)/5.05, s = 1.05*gWho.z*smoothstep(.0, .05, k)*smoothstep(1., .95, k); if (s < .05) continue; vec3 v = q - F.xyz; if (far(res, length(v - vec3(0, .11, 0)) - .20, .05)) continue; v.xz = turn(v.xz, F.w); camel(res, v, s, float(i)); }
  if (gRamp > .02) for (int j = 0; j < 2; j++){ own(res, O_STONE, float(j)); vec4 L = LOAD(j); if (L.w < .05) continue; vec3 l = q - L.xyz; if (far(res, length(l - vec3(0, .04, 0)) - .10, .04)) continue; put(res, sdBox(l - vec3(0, .052, 0), vec3(.040, .034, .050)*L.w) - .003, M_BLOCK, 0.); put(res, sdBox(vec3(abs(l.x) - .028, l.y - .010, l.z), vec3(.007, .010, .068)*L.w), M_BOAT, 0.); }
  if (gWho.w > .02 && gTown > .02) for (int i = 0; i < 2; i++){ own(res, O_CROCODILE, float(i)); float f = float(i), x = -1.35 + 2.55*f + .12*sin(gT*.07 + f), s = gWho.w; vec3 l = q - vec3(x, max(gTide - .012, .02), nile(x) + .24 - .46*f); if (far(res, length(l) - .20, .04)) continue; l.xz = turn(l.xz, 1.35 + .5*f + .1*sin(gT*.12)); l /= s; l.x += .012*sin(l.z*22. + gT*1.4); float d = sdCapsule(l, vec3(0, .004, -.02), vec3(0, .002, .060), .0230, .0170); d = min(d, sdCapsule(l, vec3(0, .002, -.02), vec3(0, .0, -.150), .0200, .0040)); d = min(d, sdCapsule(l, vec3(0, .002, .060), vec3(0, .0, .135), .0155, .0080)); d = min(d, length(vec3(abs(l.x) - .009, l.y - .017, l.z - .074)) - .0065); put(res, d*.92*s, M_CROC, 0.); }
}
void boats(inout vec3 res, vec3 q){
  for (int i = 0; i < 3; i++){ own(res, O_BOAT, float(i)); vec4 B = BOAT(i); float s = B.w*(i == 2 ? 1.25 : 1.05); if (s < .05) continue; vec3 l = q - B.xyz; if (far(res, sdCapsule(l, vec3(0, 0, 0), vec3(0, .28*s, 0), .26*s, .12*s), .05)) continue; float x = B.x, sl = .195*cos(1.3*x + .4); l.xz = turn(l.xz, i == 0 ? 1.57 - sl : i == 1 ? -1.57 - sl : -.75); l /= s;
    float bend = l.y - (i == 2 ? 1.9 : 1.1)*l.z*l.z, ax = abs(l.x), d = (length(vec2(ax + .42, l.z)) - .468); d = max(max(d, abs(bend - .004) - .026), -(max(length(vec2(ax + .42, l.z)) - .458, .014 - bend)))*(i == 2 ? .60 : .74); put(res, d*s, M_BOAT, i == 2 ? 1. : 0.);
    if (i < 2){ put(res, sdCapsule(l, vec3(0, 0, .02), vec3(0, .235, .02), .0070, .0055)*s, M_BOAT, 0.); vec3 a = vec3(0, .055, .165), b = vec3(0, .375, -.075); put(res, sdCapsule(l, a, b, .0055, .0045)*s, M_BOAT, 0.); vec3 v = l; v.x += .030 - 1.3*(v.y - .2)*(v.y - .2); d = max(max(dot(vec2(v.y - .055, v.z - .165), vec2(.6, .8)), .058 - v.y), max(abs(v.x) - .0035, dot(vec2(v.y - .375, v.z + .075), vec2(-.10, -.995)))); put(res, d*.72*s, M_SAIL, float(i)); }
    else { put(res, (sdBox(l - vec3(0, .070, -.010), vec3(.028, .032, .060)) - .004)*s, M_GOLD, 2.); put(res, sdBox(l - vec3(0, .112, -.010), vec3(.038, .006, .074))*s, M_GOLD, 0.); } }
}
void balloons(inout vec3 res, vec3 q){
  if (gNew < .5) return; for (int i = 0; i < 2; i++){ own(res, O_BALLOON, float(i)); vec4 B = BALL(i); if (B.w < .05) continue; vec3 l = (q - B.xyz); if (far(res, length(l + vec3(0, .06*B.w, 0)) - .34*B.w, .08)) continue; l /= B.w; float r = length(l.xz), d = length(l) - .190; d = smin(d, max(dot(vec2(r, l.y + .255), vec2(.80, -.60)) - .015, max(l.y, -l.y - .245)), .03); put(res, d*.95*B.w, M_BALLOON, float(i)); put(res, (sdBox(l + vec3(0, .325, 0), vec3(.024, .018, .024)) - .003)*B.w, M_BOAT, 0.); put(res, sdBox(vec3(abs(l.x) - .022, l.y + .278, abs(l.z) - .022), vec3(.003, .034, .003))*B.w, M_BOAT, 0.); }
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
  if (q.z > .55) palms(res, q); else if (.62 - q.z < res.x) res = vec3(.62 - q.z, 0., 0.);
  reeds(res, q); folk(res, q); boats(res, q); pyramids(res, q); sphinx(res, q); temple(res, q); village(res, q); tomb(res, q); balloons(res, q);
  float b = 1.60 - q.y; if (b > min(.15, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); } else { if (gMoon.w > .03){ own(res, O_MOON, 0.); put(res, length(q - gMoon.xyz) - .20*gMoon.w, M_MOON, 0.); } clouds(res, p); }
  own(res, 0., 0.);
  if (gSea > .5) put(res, max(max(length(p.xz) - SEA_R + .002, q.y - gTide), abs(q.z - 1.62) - 1.05), M_WATER, 0.);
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
  vec3 day = mix(vec3(.86, .80, .66), vec3(.26, .54, .70), smoothstep(-.25, .45, rd.y)), dusk = mix(vec3(1., .45, .16), vec3(.44, .24, .38), smoothstep(-.2, .35, rd.y)), night = mix(vec3(.056, .068, .125), vec3(.012, .019, .058), smoothstep(-.2, .4, rd.y));
  vec3 c = mix(mix(day, dusk, smoothstep(0., .45, gNight)), night, smoothstep(.45, 1., gNight)); return mix(c, mix(vec3(.34, .34, .35), vec3(.045, .05, .066), gNight), .8*gRain);
}
vec3 skyLight(){ return mix(mix(vec3(.38, .42, .47), vec3(.066, .088, .165), gNight), mix(vec3(.28, .30, .32), vec3(.065, .08, .12), gNight), gRain); }

struct Surf { vec3 col, glow; float spec, gloss; };
void landColor(vec3 p, vec3 n, vec3 q, inout Surf s){
  float nz = noise(q.xz*9.)*.6 + noise(q.xz*37.)*.4, r = length(q.xz), h = ground(q.xz), a = atan(q.z, q.x), c = abs(q.z - nile(q.x));
  if (r > SEA_R - .02 && n.y < .6){ float y = h - p.y, k = p.y*17. + 1.5*sin(a*3.) + .8*noise(vec2(a*6., p.y*5.)); vec3 b = mix(vec3(.42, .29, .17), vec3(.66, .50, .31), h11(floor(k) + 2.))*(.8 + .35*noise(vec2(a*24., p.y*40.))); s.col = mix(mix(vec3(.17, .11, .07), vec3(.55, .37, .19), smoothstep(.55, .95, c)), b, smoothstep(.04, .11, y)); return; }
  float rip = sin(q.x*46. + q.z*30. + 5.*noise(q.xz*3.)); vec3 sand = mix(vec3(.47, .285, .130), vec3(.63, .420, .215), nz)*(.93 + .05*rip*smoothstep(.7, 1.3, c));
  vec2 g = turn(q.xz, .12)*vec2(3.1, 5.2); float fk = h21(floor(g)); vec2 f = abs(fract(g) - .5); vec3 crop = mix(mix(vec3(.10, .20, .045), vec3(.22, .30, .07), nz), mix(vec3(.38, .36, .10), vec3(.17, .25, .06), step(.45, fk)), step(.3, fk))*(.75 + .35*sin(q.x*92.)); crop = mix(crop, vec3(.20, .13, .08), smoothstep(.42, .47, max(f.x, f.y))); crop = mix(crop, vec3(.125, .080, .050)*(.8 + .4*nz), .85*smoothstep(.02, .10, gTide - .115)*smoothstep(.13, .05, h - .16));
  float green = smoothstep(.92, .74, c + .10*(noise(q.xz*4.) - .5)); vec3 col = mix(sand, crop, green*mix(.55, 1., gTown)); col = mix(col, vec3(.16, .105, .065), smoothstep(gTide + .040, gTide + .008, h)*step(c, 1.)); 
  float road = smoothstep(.085, .05, abs(q.z - min(1. + .1*sin(q.x*1.4 + .5), nile(q.x) - .62) + .02*(nz - .5))); col = mix(col, vec3(.52, .37, .215)*(.85 + .2*nz), .8*road); col = mix(col, vec3(.30, .30, .31)*(.9 + .2*nz), gNew*smoothstep(.02, -.02, max(abs(q.x - COACH.x - .06) - .30, abs(q.z - COACH.y - .06) - .24)));
  s.col = col*(1. - .28*gRain); s.spec = .2*gRain; s.gloss = 20.;
}
vec3 blocks(vec3 l, float size, float nz){ float y = l.y/size, u = (abs(l.x) > abs(l.z) ? l.z : l.x)/(size*1.6) + .5*mod(floor(y), 2.); vec2 f = abs(vec2(fract(u), fract(y)) - .5); return vec3(.80 + .30*h21(vec2(floor(u), floor(y))), 1. - .38*smoothstep(.40, .48, max(f.x, f.y)), nz); }
// Paint belongs to the thing it is on: patterns are drawn in the coordinates of what moves, not of the ground under it.
vec3 body(float id, float k, vec3 q){
  if (k == M_CAMEL){ vec4 F = CAMEL(0); for (int i = 1; i < 4; i++){ vec4 G = CAMEL(i); if (length(q - G.xyz) < length(q - F.xyz)) F = G; } q -= F.xyz; q.xz = turn(q.xz, F.w); }
  if (k == M_CROC){ float f = step(0., q.x), x = -1.35 + 2.55*f + .12*sin(gT*.07 + f); q -= vec3(x, gTide, nile(x) + .24 - .46*f); q.xz = turn(q.xz, 1.35 + .5*f + .1*sin(gT*.12)); }
  if (k == M_BOAT || k == M_SAIL || k == M_BLOCK){ vec4 F = BOAT(0), G; for (int i = 1; i < 7; i++){ G = i < 3 ? BOAT(i) : i < 5 ? LOAD(i - 3) : BALL(i - 5); if (G.w > .05 && (F.w < .05 || length(q - G.xyz) < length(q - F.xyz))) F = G; } q -= F.xyz; }
  return q;
}
Surf surface(vec4 hit, vec3 p, vec3 n){
  Surf s = Surf(vec3(.4), vec3(0), .08, 20.); vec3 q = loc(p), m = loc(n); float id = hit.z, k = hit.y; vec3 bq = body(id, k, q); float nz = noise(bq.xz*23. + bq.y*19.)*.6 + noise(bq.xy*61. + bq.z*47.)*.4;
  if (k == M_LAND) landColor(p, n, q, s);
  else if (k == M_WATER) s.col = vec3(.05, .16, .16);
  else if (k == M_PYRAMID){ int i = int(id); vec4 P = PYR[i]; vec3 l = q - vec3(P.x, FLOOR, P.y); vec3 b = blocks(l, .040, nz); float cased = (i == 0 ? gCase : 1.)*(1. - gStrip); if (i == 1) cased = max(cased, step(.66, l.y/P.w + .04*(nz - .5))*smoothstep(0., .2, gStrip)); vec3 raw = mix(vec3(.40, .250, .125), vec3(.60, .415, .225), nz)*b.x*b.y, white = vec3(.62, .555, .435)*(.94 + .08*nz)*mix(1., blocks(l, .056, nz).y, .25); s.col = mix(raw, white, smoothstep(.3, .7, cased + .3*(noise(l.xy*7. + l.z*5.) - .5)*step(.02, cased)*step(cased, .98)));
    float w = .5 + .5*sin(gT*.35 + id*1.9); s.glow = s.col*mix(vec3(1., .45, .10), vec3(.20, .35, 1.), w)*gShow*1.15*exp(-1.6*l.y/P.w)*max(.35, m.z*.7 + .5); }
  else if (k == M_GOLD){ s.col = vec3(.92, .62, .16)*(id > 1.5 && id < 2.5 ? (step(.5, fract(q.y*60.))*.5 + .5) : 1.); s.spec = 1.; s.gloss = 26.; s.glow = vec3(1., .66, .20)*(id > .5 && id < 1.5 ? 1.1*gTomb*gDig : .06); }
  else if (k == M_SPHINX){ vec3 l = q - vec3(SPHINX.x, FLOOR, SPHINX.y); l.xz = turn(l.xz, SFACE); l /= 1.12; float ax = abs(l.x), y = fract(l.y*24. + .5*noise(l.xz*6.)); s.col = mix(vec3(.47, .315, .165), vec3(.64, .455, .265), nz)*(1. - .22*smoothstep(.35, .5, abs(y - .5))*step(l.y, .28)*(.4 + .6*gRuin)); vec3 h = l - vec3(0, .375, .165); float paint = (1. - smoothstep(4.0, 5.2, gAge))*gLion; if (h.y > -.13){ bool cloth = ax > .058 || h.z < .015 || h.y > .062; if (cloth) s.col = mix(s.col, mix(vec3(.80, .56, .14), vec3(.08, .17, .42), step(.5, fract(h.y*46.))), paint*.85)*(paint > .1 ? 1. : .86 + .16*step(.5, fract(h.y*46.))); else { s.col = mix(s.col, vec3(.62, .30, .17), paint*.7); float e = length((vec2(ax - .026, h.y - .012))*vec2(1., 1.9)) - .0125; s.col = mix(s.col, vec3(.10, .07, .05), step(abs(e + .002), .0016)*.8 + step(length(vec2(ax - .026, h.y - .012)) - .0042, 0.)*.8); s.col = mix(s.col, vec3(.30, .16, .10), step(max(abs(h.y + .035) - .0028, ax - .020), 0.)*.8); } } s.glow = s.col*vec3(1., .70, .36)*gShow*.75*max(.2, m.z*.6 + .5); }
  else if (k == M_TEMPLE){ vec3 l = q - vec3(TEMPLE.x, FLOOR, TEMPLE.y); l.xz = turn(l.xz, .22); s.col = mix(vec3(.50, .335, .180), vec3(.68, .50, .30), nz); float paint = 1. - gRuin; if (id < .5 && m.z > .5){ vec2 g = vec2(abs(l.x)*26., l.y*17.); float ink = step(.42, h21(floor(g) + 3.))*step(max(abs(fract(g.x) - .5), abs(fract(g.y) - .5)), .30)*step(.05, l.y)*step(l.y, .31); s.col = mix(s.col, mix(vec3(.55, .16, .09), vec3(.08, .28, .42), step(.5, h21(floor(g) + 9.))), ink*(.25 + .55*paint)); } if (id > .5 && id < 1.5) s.col = mix(s.col, mix(vec3(.66, .20, .10), vec3(.10, .34, .36), step(.5, fract(l.y*18.))), .6*paint*step(.35, abs(fract(l.y*9.) - .5))); if (id > 2.5 && id < 3.5) s.col = mix(vec3(.50, .27, .19), vec3(.64, .38, .28), nz)*(1. - .3*step(.4, h21(floor(vec2(l.x*90. + l.z*90., l.y*40.))))*step(abs(m.y), .5)); s.glow = s.col*vec3(1., .66, .32)*gShow*.5; }
  else if (k == M_HOUSE){ int i = int(id); vec4 H = HOUSE[i]; bool fresh = i > 5; vec3 l = q - HOME(i).xyz, t = m; l.xz = turn(l.xz, .3*sin(id*2.4)); t.xz = turn(m.xz, .3*sin(id*2.4)); s.col = mix(mix(vec3(.46, .31, .19), vec3(.62, .46, .30), h11(id + 3.)), fresh ? vec3(.62, .50, .42) : vec3(.70, .62, .50), gNew*.7)*(.82 + .3*nz); if (abs(t.y) < .5){ float u = abs(t.x) > .5 ? l.z : l.x, c = H.z*.95, x = u - c*clamp(floor(u/c + .5), -.5, .5), yy = l.y - .078, y = yy - .075*clamp(floor(yy/.075 + .5), 0., 3.), w = max(abs(abs(u) - H.z*.48) - .016, abs(y) - .017); if (t.z > .5) w = min(w, max(abs(u) - .020, l.y - .068)); w = max(w, l.y - H.w*(1. + .8*gNew*step(id, 3.5)) + .012); s.col = mix(s.col, vec3(.07, .05, .04), step(w, 0.)); s.glow = vec3(1., .56, .20)*step(w, 0.)*gLamp*step(.25, h21(vec2(floor(l.y*13.), id + 5.*floor(u*12.))))*1.1; } }
  else if (k == M_PALM) s.col = id > .5 ? vec3(.34, .16, .05) : mix(vec3(.24, .16, .10), vec3(.40, .29, .18), step(.35, fract(q.y*46.)))*(.8 + .3*nz);
  else if (k == M_LEAF) s.col = mix(vec3(.080, .180, .045), vec3(.200, .300, .080), .6*nz + .4*id);
  else if (k == M_REED) s.col = mix(vec3(.14, .24, .05), vec3(.34, .40, .13), nz);
  else if (k == M_PEOPLE){ float f = mod(id, 7.); s.col = id > 21.5 ? vec3(.030, .024, .020) : id > 20.5 ? vec3(.70, .60, .42) : id > 19.5 ? vec3(.44, .25, .15) : id > 13.5 ? (f < 1. ? vec3(.80, .10, .10) : f < 2. ? vec3(.10, .40, .70) : f < 3. ? vec3(.90, .75, .10) : f < 4. ? vec3(.12, .50, .30) : f < 5. ? vec3(.85) : vec3(.80, .35, .55)) : id > 6.5 ? (f < 3. ? vec3(.62, .54, .38) : vec3(.72, .68, .58)) : (q.y < MAN(int(f)).y + .085 ? vec3(.80, .76, .66) : f < 5. ? vec3(.44, .25, .15) : vec3(.80, .76, .66)); }
  else if (k == M_CAMEL) s.col = id < .5 ? mix(vec3(.50, .34, .18), vec3(.68, .50, .30), nz) : id < 1.5 ? vec3(.60, .09, .06) : id < 2.5 ? vec3(.08, .26, .42) : vec3(.70, .44, .08);
  else if (k == M_BOAT) s.col = id > .5 ? mix(vec3(.72, .46, .12), vec3(.10, .24, .36), step(.6, fract(bq.y*70.))) : mix(vec3(.28, .17, .09), vec3(.44, .29, .16), nz);
  else if (k == M_SAIL) s.col = vec3(.84, .80, .70)*(.9 + .12*step(.12, fract(bq.y*22.)));
  else if (k == M_BLOCK) s.col = mix(vec3(.62, .46, .28), vec3(.80, .64, .42), nz);
  else if (k == M_RAMP) s.col = mix(vec3(.42, .28, .16), vec3(.60, .43, .26), nz)*(id > .5 ? 1.25 : .9 + .2*step(.5, fract(q.z*11.)));
  else if (k == M_TENT){ s.col = mix(vec3(.66, .58, .42), vec3(.80, .73, .57), nz); s.glow = vec3(1., .56, .20)*.38*gLamp; }
  else if (k == M_COACH){ vec3 l = q - vec3(COACH.x - .02 + .17*id, gBase.z + .062, COACH.y + .10*id); s.col = l.y > .004 && l.y < .034 ? vec3(.04, .06, .08) : id < .5 ? vec3(.80, .80, .78) : vec3(.10, .42, .52); s.spec = .6; }
  else if (k == M_BALLOON){ vec4 B = BALL(int(id)); vec3 l = (q - B.xyz)/max(B.w, .1); float a = (atan(l.z, l.x)/TAU + .5)*12., e = step(.5, fract(a*.5)); s.col = id < .5 ? mix(vec3(.80, .12, .07), vec3(.92, .70, .16), e) : mix(vec3(.08, .28, .52), vec3(.86, .84, .78), e); s.glow = s.col*vec3(1., .55, .20)*(.10 + .55*smoothstep(.2, .7, gNight))*smoothstep(.1, -.22, l.y)*(.6 + .4*sin(gT*2.3 + id*2.)); }
  else if (k == M_DARK) s.col = vec3(.020, .016, .014);
  else if (k == M_CROC) s.col = mix(vec3(.11, .14, .06), vec3(.27, .29, .14), step(.5, noise(bq.xz*90.)));
  else if (k == M_MOON){ vec3 l = (q - gMoon.xyz)/.22; float sea = noise(l.xy*2.6 + 4.)*.65 + noise(l.xy*6.)*.35; s.col = vec3(.8); s.glow = vec3(.95, .93, .82)*mix(1.25, .70, smoothstep(.42, .66, sea))*gMoon.w; }
  else if (k == M_CLOUD) s.col = mix(vec3(.80, .77, .72), vec3(.30, .31, .34), gRain);
  else if (k == M_PLINTH){ float a = atan(p.z, p.x), brass = smoothstep(.022, .018, abs(p.y + .60))*step(3.2, length(p.xz)); s.col = mix(vec3(.105, .058, .032)*(.65 + .7*noise(vec2(a*5., p.y*60.))), vec3(.62, .42, .15), brass); s.spec = mix(.25, .9, brass); s.gloss = 40.; }
  return s;
}

void lamp(inout vec3 lit, vec3 q, vec3 m, vec3 at, vec3 tone, float reach){ vec3 d = at - q; float r = dot(d, d); lit += tone*(.35 + .65*max(dot(m, d)*inversesqrt(r), 0.))/(r + .015)*smoothstep(reach, reach*.2, sqrt(r)); }
vec3 localLight(vec3 p, vec3 n){                                                             // windows, tents, torches of the robbers, the open tomb
  vec3 lit = vec3(0), q = loc(p), m = loc(n);
  if (gLamp > .01){ if (gTown > .1) for (int i = 0; i < 6; i++) lamp(lit, q, m, vec3(HOUSE[i].x, HOME(i).y + .09, HOUSE[i].y + HOUSE[i].z + .06), vec3(1., .54, .18)*.010*gLamp*gTown, .7); if (gAge > 3. && gAge < 3.3) lamp(lit, q, m, MAN(1).xyz + vec3(.03, .13, .05), vec3(1., .50, .14)*.040*gWho.x*gLamp, 1.1); if (gDig > .1) lamp(lit, q, m, vec3(-1.06, FLOOR + .12, .80), vec3(1., .56, .20)*.040*gDig*gLamp, 1.2); }
  if (gTomb*gDig > .01) lamp(lit, q, m, vec3(TOMB.x, gBase.y + .06, TOMB.y + .10), vec3(1., .66, .20)*.020*gTomb*gDig, .9);
  return lit;
}
vec3 shadeSolid(vec3 rd, vec4 hit, vec3 p, vec3 n){
  Surf s = surface(hit, p, n); float ndl = max(dot(n, gL), 0.), sh = gSun, ao = gAO; if (hit.y == M_CLOUD || hit.y == M_SAIL || hit.y == M_TENT) ndl = .35 + .55*ndl;
  vec3 local = localLight(p, n), lit = gLCol*ndl*sh + skyLight()*(.65 + .35*n.y)*ao*.95 + gLCol*vec3(.90, .68, .42)*.17*max(.4 - .5*n.y, 0.)*ao + local*ao;
  return s.col*lit + (gLCol*sh + .5*local)*s.spec*pow(max(dot(n, normalize(gL - rd)), 0.), s.gloss) + s.glow;
}
// The river. It asks map() nothing: its bed is ground().
vec3 shadeWater(vec3 rd, vec3 p, out vec3 n){
  vec3 q = loc(p); vec2 w = vec2(q.x*13. - gT*.9, (q.z - nile(q.x))*26.); n = normalize(wor(vec3(.030*cos(w.x + .9*sin(w.y)), 1., .034*sin(w.y + 1.4*sin(w.x)))));
  if (length(p.xz) > SEA_R - .01 && p.y < gTide - .004) n = normalize(vec3(p.x, 0, p.z));
  vec3 sun = gLCol*gSun*max(gL.y, 0.), amb = skyLight(); float dep = max(gTide - ground(q.xz), 0.), silt = smoothstep(.02, .10, gTide - .115); vec3 bed = mix(vec3(.26, .19, .11), vec3(.40, .30, .18), noise(q.xz*18.));
  vec3 deep = mix(vec3(.020, .155, .165), vec3(.150, .125, .070), .65*silt)*(sun + amb*1.3), col = mix(bed*(sun + amb), deep, 1. - exp(-dep*26.)); col = mix(col, backdrop(reflect(rd, n)), .05 + .85*pow(1. - max(dot(n, -rd), 0.), 4.)); col += gLCol*gSun*pow(max(dot(n, normalize(gL - rd)), 0.), 170.)*1.4 + localLight(p, vec3(0, 1, 0))*.10;
  for (int i = 0; i < 2; i++){ vec4 B = BOAT(i); float d = (q.x - B.x)*(i == 0 ? -1. : 1.), e = abs(q.z - B.z) - .03 - .16*d; col += (sun + amb)*.35*B.w*step(.12, d)*smoothstep(.9, .15, d)*smoothstep(.014, .0, abs(e)); }
  return mix(col, vec3(.80, .78, .70)*(sun + amb), .35*smoothstep(.012, .0, dep));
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
  vec3 dust = (gLCol*.55 + skyLight()*.9)*vec3(.95, .74, .50); float blow = gSand*(1. - gDig)*(1. - gRain);
  if (blow > .01) for (int i = 0; i < 12; i++){ float f = float(i), k = fract(gT*.045 + f*.083); puff(col, ro, rd, tHit, vec3(mix(-2.6, 2.6, k), FLOOR + .08 + .10*h11(f), -1.0 + 1.9*h11(f + 7.)), .20 + .12*h11(f + 2.), dust, .30*blow*smoothstep(0., .2, k)*smoothstep(1., .8, k)); }
  if (gRamp > .01) for (int i = 0; i < 6; i++){ float f = float(i), k = fract(gT*.13 + f/6.); puff(col, ro, rd, tHit, vec3(PYR[0].x + .5*(h11(f) - .5), FLOOR + PYR[0].w*gPyr.x + .04 + .14*k, PYR[0].y + .3*(h11(f + 3.) - .5)), .05 + .09*k, dust, .22*gRamp*(1. - k)); }
  if (gLamp > .01){ if (gAge > 3. && gAge < 3.3) halo(col, ro, rd, tHit, MAN(1).xyz + vec3(.03, .13, .03), vec3(1., .50, .14)*.0014*gWho.x*gLamp, .0016); if (gDig > .1) halo(col, ro, rd, tHit, vec3(-1.06, FLOOR + .12, .78), vec3(1., .56, .20)*.0010*gDig*gLamp, .003); }
  if (gTomb*gDig > .01) halo(col, ro, rd, tHit, vec3(TOMB.x, gBase.y + .05, TOMB.y + .06), vec3(1., .66, .20)*.0016*gTomb*gDig, .006);
  if (gShow > .01) for (int i = 0; i < 4; i++){ float an = .5*sin(gT*.21 + float(i)*1.6) + .3*(float(i) - 1.5); vec3 a = wor(vec3(-.9 + .75*float(i), FLOOR, -.45)), b = normalize(wor(vec3(sin(an), 1.6, -.35))), w = ro - a; float k = dot(rd, b), den = max(1. - k*k, .02), e = dot(rd, w), g = dot(b, w), t = (k*g - e)/den, u = g + t*k; if (t > 0. && t < tHit && u > 0.){ float wd = .016 + .040*u, d = length(w + rd*t - b*u); col += mix(vec3(1., .62, .30), vec3(.40, .55, 1.), .5 + .5*sin(gT*.35 + float(i)))*exp(-d*d/(wd*wd))*exp(-.7*u)*.10*gShow; } }
  halo(col, ro, rd, tHit, gMoon.xyz, vec3(.46, .52, .70)*.008*gMoon.w, .08);
  return col;
}

// ---- Safety view -----------------------------------------------------------
// f(p) claims a ball of radius f(p) around p is empty. So for any solid point q, f(p) <= |p - q| must hold. A quarter of
// the samples test the land, a quarter what grows on it, a quarter the built and moving things, a quarter the river.
// Returns the violation, 0 if safe, -1 if no sample.
float safetyTest(vec2 px, float seed){
  int kind = int(mod(px.x, 4.)); gSea = kind == 3 ? 1. : 0.;
  for (int i = 0; i < 8; i++){
    vec3 a = h33(vec3(px, seed + float(i)*13.)); float r = 3.05*sqrt(a.x), g = a.y*TAU; vec3 q = vec3(r*cos(g), 0., r*sin(g)); if (kind == 1 || kind == 3) q.z = nile(q.x) + (kind == 3 ? .5 : 1.9)*(a.y - .5); if (length(q.xz) > 3.04) continue; q.y = kind == 3 ? gTide - .06*a.z : ground(q.xz) + (kind == 0 ? -.05*a.z : a.z*a.z*.6);
    if (kind == 2){
      int k = int(a.x*41.99); vec3 c = k < 8 ? MAN(k).xyz + vec3(0, .07, 0) : k < 12 ? CAMEL(k - 8).xyz + vec3(0, .12, 0) : k < 15 ? BOAT(k - 12).xyz + vec3(0, .1, 0) : k < 17 ? LOAD(k - 15).xyz : k < 19 ? BALL(k - 17).xyz : k < 25 ? vec3(PYR[(k - 19)/2].x, FLOOR + .3, PYR[(k - 19)/2].y) : k < 28 ? vec3(SPHINX.x, FLOOR + .25, SPHINX.y) : k < 31 ? vec3(TEMPLE.x, FLOOR + .2, TEMPLE.y + .1) : k < 40 ? vec3(HOUSE[k - 31].x, FLOOR + .1, HOUSE[k - 31].y) : k == 40 ? vec3(TOMB.x, gBase.y + .05, TOMB.y) : gMoon.xyz;
      q = c + (h33(vec3(px + 7., seed + float(i)*5.)) - .5)*(k > 18 && k < 25 ? vec3(1.8, 1.7, 1.8) : k > 24 && k < 31 ? vec3(1., .7, 1.) : vec3(.6, .5, .6));
    }
    vec3 p = wor(q); if ((kind == 1 || kind == 2) && q.y < ground(q.xz) + .012 || map(p).x > 0.) continue;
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
vec3 cameraTarget(float dist){ return mix(gLook, vec3(0, .55, 0), smoothstep(4.6, 7.6, dist)); }   // closer means closer to the story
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
  setClock(iTime, iTime/45., .2175 + iTime/DAY_SECONDS);
  o = vec4(render(frag, iResolution.xy, vec3((m.x - .5)*TAU + .5, mix(.12, 1.2, m.y), 8.2)).rgb, 1.);
  o.rgb += (h21(frag) - .5)/255.;
}
#endif
