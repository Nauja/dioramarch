// Dioramarch, sixteenth scene: a valley of dinosaurs, from the nest to the museum, in eight ages.
// One 4D signed distance field, f(x, y, z, t). Like the others it is a complete file:
// paste it into Shadertoy's Image tab.
//
// age counts chapters: 0 nest, 1 giants, 2 hunt, 3 volcano, 4 last summer, 5 impact, 6 long winter, 7 the dig.
// The sun moves on its own clock. Smoke, falling ash, the meteor and glows are drawn after the march.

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
#define M_GIANT    3.
#define M_REX      4.
#define M_HORNED   5.
#define M_FLYER    6.
#define M_TRUNK    7.
#define M_LEAF     8.
#define M_EGG      9.
#define M_NEST     10.
#define M_BONE     11.
#define M_TENT     12.
#define M_WOOD     13.
#define M_PEOPLE   14.
#define M_CAR      15.
#define M_LAMP     16.
#define M_STONE    17.
#define M_PLINTH   18.
#define M_CLOUD    19.
#define M_FUR      20.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_LONG_NECK     1.
#define O_TYRANNOSAURUS 2.
#define O_TRICERATOPS   3.
#define O_PTEROSAUR     4.
#define O_PLANT         5.
#define O_NEST          6.
#define O_SKELETON      7.
#define O_TENT          8.
#define O_PERSON        9.
#define O_CAR           10.
#define O_MAMMAL        11.
#define O_CLOUD         12.

// ---- Layout ----------------------------------------------------------------
// Local axes: x to the right, z towards the opening camera.
const vec2  D = vec2(.58104, .81388), R = vec2(.81388, -.58104);
vec3 loc(vec3 p){ return vec3(dot(p.xz, R), p.y, dot(p.xz, D)); }
vec3 wor(vec3 q){ vec2 w = q.x*R + q.z*D; return vec3(w.x, q.y, w.y); }
const float SEA_R   = 3.1;
const float TABLE_Y = -0.78;
const float BOUND_R = 3.35;
const float BOUND_Y = 2.75;
const float TIDE    = .10;                       // the lake
const vec2  PEAK  = vec2(-1.15, -1.50);          // the volcano
const vec2  LAKE  = vec2(.80, .72);
const vec2  NEST  = vec2(-.55, 1.98);
const vec2  CRASH = vec2(1.72, -1.42);           // where the meteor comes down
const vec2  PIT   = vec2(-1.32, .60);            // where the old hunter lies, and is found
const vec2  SHOW  = vec2(-.38, -.42);            // the museum's pedestal
const float STEEP = .60;                         // ground() is never steeper than 1.32: 1/sqrt(1 + 1.33^2)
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
float gNight, gRain, gFall, gHit, gDust, gFlash, gLava, gGreen, gFern, gModern, gDig, gBone, gStar, gSmoke, gGloom, gHatch, gCold, gSea;
vec3  gL, gLCol, gLook;
vec4  gHerd[9], gFly[5], gMan[5], gSize[3];      // place and heading; sizes of the herd, four to a row
vec4  gRexPose, gShow;                           // bite, stride; pedestal height, skeleton, tents, car

float hill(vec2 q, vec2 c, float k){ q -= c; return exp(-dot(q, q)*k); }
float span(float x, float a, float b, float c, float d){ return smoothstep(a, b, x)*(1. - smoothstep(c, d, x)); }
float ground(vec2 q){
  float h = .25 + 1.50*exp(-1.55*dot(q - PEAK, q - PEAK)/(length(q - PEAK) + .35)) - .40*hill(q, PEAK, 34.) + .34*hill(q, vec2(2.2, -.35), 1.5)*(1. - .5*gHit) + .30*hill(q, vec2(-2.35, .55), 1.7) + .16*hill(q, vec2(.55, -1.5), 2.)
    + .040*sin(2.7*q.x + 1.)*sin(2.4*q.y) + .010*sin(6.3*q.x - 2.*q.y) - .36*hill(q, LAKE, 1.55);
  return h + gHit*(-.40*hill(q, CRASH, 5.) + .17*hill(q, CRASH, 1.9));
}
vec4 ring(vec2 c, vec2 r, float a){ vec2 m = c + r*vec2(cos(a), sin(a)); return vec4(m.x, max(ground(m), TIDE - .10), m.y, atan(-r.x*sin(a), r.y*cos(a))); }

void setClock(float t, float age, float day){
  gT = t; gAge = age; gS = fract(age); gHour = fract(day)*24.;
  float A = age, a = (gHour - 6.)/12.*PI, up = sin(a), e = up; bool isDay = up > 0.; gNight = 1. - smoothstep(-.2, .22, e); up = abs(up); if (!isDay) a -= PI;
  gHit   = smoothstep(5.250, 5.262, A);
  gFlash = smoothstep(5.246, 5.252, A)*exp(-55.*max(A - 5.252, 0.));
  gDust  = smoothstep(5.252, 5.32, A)*(1. - smoothstep(5.62, 5.98, A));
  gGloom = smoothstep(5.27, 5.45, A)*(1. - .75*smoothstep(6.45, 6.95, A))*(1. - smoothstep(6.95, 7.04, A));
  gCold  = smoothstep(5.75, 6.1, A)*(1. - smoothstep(6.42, 6.85, A));
  gFall  = smoothstep(5.55, 5.72, A)*(1. - smoothstep(6.38, 6.56, A)); gRain = 0.;
  gLava  = .16 + .84*span(A, 3.22, 3.34, 3.74, 3.98) - .16*smoothstep(6.0, 6.8, A);
  gSmoke = max(.35*(1. - smoothstep(6., 6.8, A)), span(A, 3.14, 3.28, 3.76, 4.05));
  gGreen = 1. - smoothstep(5.27, 5.42, A);
  gFern  = max(gGreen, smoothstep(6.48, 6.95, A));
  gModern = smoothstep(6.90, 7.08, A);
  gDig   = smoothstep(7.08, 7.22, A);
  gBone  = smoothstep(5.55, 5.80, A)*(1. - smoothstep(7.50, 7.58, A));
  gStar  = smoothstep(4.25, 4.9, A)*(1. - smoothstep(5.245, 5.25, A));
  gHatch = smoothstep(.30, .52, A);

  gL = isDay ? normalize(vec3(-cos(a)*.9, .28 + up*.95, .48)) : normalize(vec3(-cos(a)*.7, .5 + up*.6, .35)); gL = wor(gL);
  gLCol = isDay ? mix(vec3(1., .48, .20), vec3(1., .94, .80), smoothstep(.05, .6, up))*1.45*smoothstep(0., .22, up) : vec3(.36, .48, .80)*.62*smoothstep(0., .25, up);
  gLCol = mix(gLCol, vec3(.60, .42, .32)*dot(gLCol, vec3(.33)), .85*gGloom)*(1. - .45*gGloom);

  // Who is alive, and how large.
  float gone = 1. - smoothstep(5.29, 5.36, A), big = smoothstep(.55, .85, A)*gone, rex = smoothstep(1.92, 2.08, A)*gone, tri = gone;
  float grow = smoothstep(.30, 1.6, A), h = t*.155;
  gHerd[0] = ring(LAKE, vec2(1.16, 1.10), h); gHerd[1] = ring(LAKE, vec2(1.30, 1.22), h - 1.20); gHerd[2] = ring(LAKE, vec2(1.10, 1.06), h - 2.05);
  gSize[0] = vec4(1.04, .86, .48, 0.)*big;
  float k = t*.42; vec2 rc = vec2(-1.40, .52); gHerd[3] = ring(rc, vec2(.56, .62), k); gSize[0].w = .78*rex;            // the hunter
  float flee = .30*span(A, 2.30, 2.40, 2.56, 2.70);
  gHerd[4] = ring(rc, vec2(.60, .66), k + 1.65 - flee); gHerd[5] = ring(rc, vec2(.52, .58), k + 2.55 - flee*.5); gSize[1] = vec4(.72, .60, 0., 0.)*tri;
  for (int i = 0; i < 3; i++){ float f = float(i); gHerd[6 + i] = ring(NEST, vec2(.33, .26) + .04*f, t*(.40 + .05*f) + f*2.2); }
  gSize[1].zw = vec2(.19)*gHatch*(1. - smoothstep(1.55, 1.9, A)); gSize[2] = vec4(gSize[1].z, 0., 0., 0.);
  gRexPose = vec4(.5 + .5*sin(t*1.7)*span(A, 2.2, 2.3, 2.7, 2.8), t*5.2, 0., 0.);
  float air = smoothstep(.62, .85, A)*gone;
  for (int i = 0; i < 5; i++){ float f = float(i), w = t*(.30 + .02*f) + f*1.35; vec2 r = vec2(1.55 + .16*f, 1.15 + .12*f); gFly[i] = vec4(-.15 + r.x*cos(w), 1.72 + .13*f + .10*sin(t*.5 + f), -.35 + r.y*sin(w), atan(-r.x*sin(w), r.y*cos(w))); }
  gSize[2].y = air;
  // The dig. Five people: three at the trench, one at the tents, one at the pedestal later on.
  gShow = vec4(smoothstep(7.50, 7.62, A), smoothstep(7.60, 7.70, A), smoothstep(7.05, 7.16, A)*(1. - smoothstep(7.62, 7.74, A)), smoothstep(7.02, 7.10, A));
  float walk = smoothstep(7.52, 7.66, A);
  for (int i = 0; i < 5; i++){
    float f = float(i), an = f*1.35 + .5 + .10*sin(t*.35 + f*2.); vec2 at = PIT + vec2(.52*cos(an), .42*sin(an)), to = SHOW + (.60 + .04*sin(t*.3 + f))*vec2(cos(an*.93 + 1.), sin(an*.93 + 1.)), m = mix(at, to, walk);
    vec2 see = mix(PIT, SHOW, step(.5, walk)) - m; gMan[i] = vec4(m.x, ground(m), m.y, atan(see.x, see.y));
  }
  gSize[2].z = gShow.w;
  gLook = wor(vec3(-.25, .48, .55));
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
// The host runs setClock in a vertex shader, captures these rows in a buffer, and
// every pass reads them back. Add a clock global here when you add one above.
// Lists are read straight from the buffer: copied into global arrays they would not fit the registers.
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i < 9) return gHerd[i];
  if (i < 14) return gFly[i - 9];
  if (i < 19) return gMan[i - 14];
  if (i < 22) return gSize[i - 19];
  if (i == 22) return gRexPose;
  if (i == 23) return gShow;
  if (i == 24) return vec4(gL, gT);
  if (i == 25) return vec4(gLCol, gAge);
  if (i == 26) return vec4(gLook, gS);
  if (i == 27) return vec4(gHour, gNight, gRain, gFall);
  if (i == 28) return vec4(gHit, gDust, gFlash, gLava);
  if (i == 29) return vec4(gGreen, gFern, gModern, gDig);
  if (i == 30) return vec4(gBone, gStar, gSmoke, gGloom);
  if (i == 31) return vec4(gHatch, gCold, 0., 0.);
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gRexPose = uClockRow[22];
  gShow = uClockRow[23];
  gL = uClockRow[24].xyz; gT = uClockRow[24].w;
  gLCol = uClockRow[25].xyz; gAge = uClockRow[25].w;
  gLook = uClockRow[26].xyz; gS = uClockRow[26].w;
  gHour = uClockRow[27].x; gNight = uClockRow[27].y; gRain = uClockRow[27].z; gFall = uClockRow[27].w;
  gHit = uClockRow[28].x; gDust = uClockRow[28].y; gFlash = uClockRow[28].z; gLava = uClockRow[28].w;
  gGreen = uClockRow[29].x; gFern = uClockRow[29].y; gModern = uClockRow[29].z; gDig = uClockRow[29].w;
  gBone = uClockRow[30].x; gStar = uClockRow[30].y; gSmoke = uClockRow[30].z; gGloom = uClockRow[30].w;
  gHatch = uClockRow[31].x; gCold = uClockRow[31].y;
}
#endif
#endif
#if defined(DIORAMARCH_HOST) && PASS > 0
  #define HERD(i) uClockRow[(i)]
  #define FLY(i) uClockRow[9 + (i)]
  #define MAN(i) uClockRow[14 + (i)]
  #define SIZE(i) uClockRow[19 + (i)]
#else
  #define HERD(i) gHerd[i]
  #define FLY(i) gFly[i]
  #define MAN(i) gMan[i]
  #define SIZE(i) gSize[i]
#endif

// ---- Ground ----------------------------------------------------------------
vec3 inPit(vec3 q){ vec3 l = q - vec3(PIT.x, ground(PIT), PIT.y); l.xz = turn(l.xz, .45); return l; }
void land(inout vec3 res, vec3 p, vec3 q){
  float d = max(length(p.xz) - SEA_R, (q.y - gGround)*gSteep);
  if (gDig > .01 && length(q.xz - PIT) < .60) d = max(d, -sdBox(inPit(q) - vec3(0, .1, 0), vec3(.40, .1 + .115*gDig, .26)));
  put(res, d, M_LAND, 0.);
}

// ---- Animals ---------------------------------------------------------------
// All look along +z and stand on y = 0 before they are scaled.
float giant(vec3 l, float step_, float f){
  float w = .020*sin(gT*.9 + f), dip = .06*sin(gT*.35 + f*2.); vec3 m = vec3(abs(l.x), l.yz); float d = egg(l - vec3(0, .27, 0), vec3(.086, .098, .180));
  d = smin(d, sdCapsule(l, vec3(0, .30, .11), vec3(w, .47, .27), .058, .034), .05); d = smin(d, sdCapsule(l, vec3(w, .47, .27), vec3(2.*w, .68 - dip, .36 + .5*dip), .034, .021), .02);
  vec3 H = vec3(2.*w, .688 - dip, .385 + .5*dip); d = smin(d, sdCapsule(l, H, H + vec3(0, -.016, .050), .025, .016), .012);
  d = smin(d, sdCapsule(l, vec3(0, .28, -.12), vec3(-w, .20, -.36), .058, .026), .05); d = smin(d, sdCapsule(l, vec3(-w, .20, -.36), vec3(-4.*w, .15, -.68), .026, .005), .012);
  float s = l.x > 0. ? 1. : -1.; for (int i = 0; i < 2; i++){ float z = i == 0 ? .105 : -.105, a = .045*sin(step_ + (i == 0 ? 0. : 1.6)*1. + (s > 0. ? 0. : PI)), up = max(0., .018*cos(step_ + (i == 0 ? 0. : 1.6) + (s > 0. ? 0. : PI))); d = smin(d, sdCapsule(m, vec3(.050, .23, z), vec3(.055, .022 + up, z + a), .042, .027), .02); }
  return d*.86;
}
float hunter(vec3 l, float step_, float bite){
  vec3 m = vec3(abs(l.x), l.yz); float w = .02*sin(step_), d = egg(l - vec3(0, .345, .02), vec3(.066, .080, .150)); d = smin(d, sdCapsule(l, vec3(0, .37, .10), vec3(0, .47, .185), .058, .046), .04);
  d = smin(d, sdCapsule(l, vec3(0, .345, -.08), vec3(w, .34, -.31), .058, .028), .05); d = smin(d, sdCapsule(l, vec3(w, .34, -.31), vec3(2.6*w, .35, -.55), .028, .005), .015);
  vec3 h = l - vec3(0, .490, .205); d = smin(d, egg(h - vec3(0, .012, .058), vec3(.036, .040, .098)), .020); vec3 j = h; j.yz = turn(j.yz, .10 + .32*bite); d = min(d, egg(j - vec3(0, -.030, .052), vec3(.027, .017, .080)));
  float s = l.x > 0. ? 0. : PI, a = sin(step_ + s), up = max(0., cos(step_ + s)); vec3 K = vec3(.056, .195 + .02*up, .070 + .055*a), F = vec3(.058, .030 + .05*up, -.005 + .095*a);
  d = smin(d, sdCapsule(m, vec3(.040, .33, -.01), K, .054, .032), .02); d = min(d, sdCapsule(m, K, F, .028, .018)); d = min(d, sdCapsule(m, F + vec3(0, -.012, 0), F + vec3(.004, -.018, .055), .018, .010));
  d = min(d, sdCapsule(m, vec3(.045, .355, .125), vec3(.040, .310, .160), .011, .007)); return d*.80;
}
float horned(vec3 l, float step_, out float horn){
  vec3 m = vec3(abs(l.x), l.yz); float d = egg(l - vec3(0, .165, -.01), vec3(.082, .080, .145)); d = smin(d, sdCapsule(l, vec3(0, .15, -.10), vec3(.02*sin(step_*.5), .085, -.275), .045, .009), .04);
  vec3 h = l - vec3(0, .165, .165); d = smin(d, sdCapsule(h, vec3(0, .010, -.03), vec3(0, -.030, .085), .046, .021), .02);
  vec3 f = h - vec3(0, .050, -.020); f.yz = turn(f.yz, -.55); d = smin(d, max(length(vec2(f.x, f.y*1.12)) - .094, abs(f.z) - .008)*.85, .010);
  horn = min(sdCapsule(vec3(abs(h.x), h.yz), vec3(.026, .040, .020), vec3(.040, .085, .115), .011, .002), sdCapsule(h, vec3(0, .005, .070), vec3(0, .040, .092), .009, .002));
  float s = l.x > 0. ? 0. : PI; for (int i = 0; i < 2; i++){ float a = .035*sin(step_ + s + float(i)*1.9), z = i == 0 ? .085 : -.090; d = smin(d, sdCapsule(m, vec3(.052, .13, z), vec3(.056, .018, z + a), .032, .021), .015); }
  return d*.82;
}
void herd(inout vec3 res, vec3 q){
  if (gAge > 5.37) return;
  for (int i = 0; i < 9; i++){
    vec4 H = HERD(i); float s = SIZE(i/4)[i%4]; if (s < .01) continue; float tall = i < 3 ? .42 : i == 3 ? .34 : .17, wide = i < 3 ? .56 : i == 3 ? .50 : .34;
    own(res, (i < 3 ? O_LONG_NECK : i == 3 ? O_TYRANNOSAURUS : O_TRICERATOPS), float(i));
    vec3 l = q - H.xyz; if (far(res, length(l - vec3(0, tall*s, 0)) - wide*s, .06)) continue; l.xz = turn(l.xz, H.w); l /= s; float f = float(i);
    if (i < 3) put(res, giant(l, gT*2.1 + f, f)*s, M_GIANT, f); else if (i == 3) put(res, hunter(l, gRexPose.y, gRexPose.x)*s, M_REX, 0.);
    else { float horn, d = horned(l, gT*(i < 6 ? 5. : 9.) + f, horn); put(res, d*s, M_HORNED, f); put(res, horn*s, M_BONE, 0.); }
  }
}
void flyers(inout vec3 res, vec3 q){
  float s = SIZE(2).y; if (s < .03) return; s *= 1.25;
  for (int i = 0; i < 5; i++){ own(res, O_PTEROSAUR, float(i));
    vec4 F = FLY(i); vec3 l = q - F.xyz; if (far(res, length(l) - .235*s, .05)) continue; l.xz = turn(l.xz, F.w); l /= s; l.xy = turn(l.xy, -.22); vec3 m = vec3(abs(l.x), l.yz); float b = .05*sin(gT*2.6 + float(i)*2.)*smoothstep(-.3, .5, sin(gT*.4 + float(i)));
    float d = sdCapsule(l, vec3(0, 0, -.045), vec3(0, .004, .035), .010, .015); d = min(d, sdCapsule(l, vec3(0, .008, .045), vec3(0, .012, .125), .013, .003)); d = min(d, sdCapsule(l, vec3(0, .014, .055), vec3(0, .040, .005), .009, .003));
    float x = clamp((m.x - .005)/.205, 0., 1.), mid = .030 - .055*x*x, half_ = .046*(1. - x*x) + .003, y = m.y - .008 - b*x - .018*sin(x*PI); d = min(d, max(max(abs(m.z - mid) - half_, abs(y) - .0042), m.x - .210)*.72); put(res, d*s, M_FLYER, 0.);
  }
}
void nest(inout vec3 res, vec3 q){
  float s = 1. - smoothstep(1.75, 2., gAge); if (s < .03) return; own(res, O_NEST, 0.); vec3 l = q - vec3(NEST.x, ground(NEST), NEST.y); if (far(res, length(l) - .26, .05)) return; l.y += .08*(1. - s); l /= 1.4;
  float a = atan(l.x, l.z), d = length(vec2(length(l.xz) - .122, (l.y - .008)*1.25)) - .030 - .005*sin(a*17.)*sin(l.y*110. + a*5.); put(res, d*.62*1.4, M_NEST, 0.);
  for (int i = 0; i < 6; i++){ float f = float(i), g = f*1.257, r = i == 5 ? 0. : .062; vec3 e = l - vec3(r*cos(g), .024, r*sin(g)); float o = i < 3 ? gHatch : 0.; d = egg(e, vec3(.026, .037, .026)); if (o > .01){ d = max(abs(d + .002) - .0022, e.y - .040 + .036*o + .006*sin(atan(e.x, e.z)*5.)); d *= .7; } put(res, d*1.4, M_EGG, f); }
}

// ---- Plants ----------------------------------------------------------------
// One in a cell. Three kinds of the old world; after the winter, ferns first and then round modern trees.
bool plot(vec2 m, float k){
  if (length(m) > 2.72 || length(m - LAKE) < 1.62 || length(m - vec2(-1.40, .52)) < .95 || length(m - NEST) < .52 || length(m - PEAK) < .62 || length(m - SHOW) < .72 || length(m - vec2(-1.37, 1.70)) < .52 || gHit > .5 && length(m - CRASH) < .62) return false;
  return k < .50 + .50*smoothstep(.35, .62, noise(m*1.5 + 4.));
}
void plants(inout vec3 res, vec3 q){
  if (far(res, max((q.y - gGround - .74)*gSteep, length(q.xz) - 2.95), .08)) return;
  const float C = .46; vec2 g = turn(q.xz, .62); float row = floor(g.y/C), off = h11(row + 71.)*C; vec2 c = vec2(floor((g.x + off)/C), row), mid = (c + .5)*C - vec2(off, 0.), e = .5*C - abs(g - mid); own(res, O_PLANT, c.x + 64.*c.y);
  float wall = min(e.x, e.y) + .034; if (wall < res.x && gFree < .5) res = vec3(wall, 0., 0.);
  vec2 j = h22(c + 5.), m = turn(mid + (j - .5)*.08, -.62); float r = length(q.xz - m); if (r - .155 > res.x) return;
  float k = h21(c + 11.), k2 = h21(c + 37.); if (!plot(m, k)) return;
  vec3 l = q - vec3(m.x, ground(m), m.y); float z = .72 + .30*k2, d; l.xz = turn(l.xz, 6.*j.x);
  if (gModern > .5){                                                                                    // round trees
    z *= 2.*gModern - 1.; if (k2 > .62 || z < .03) return; l /= z; put(res, sdCapsule(l, vec3(0, -.04, 0), vec3(0, .22, 0), .017, .011)*z, M_TRUNK, 1.); d = smin(length(l - vec3(0, .33, 0)) - .088, length(l - vec3(.035, .26, .025)) - .068, .04) + .008*sin(l.x*44.)*sin(l.y*41.)*sin(l.z*43.); put(res, d*.62*z, M_LEAF, 4. + k); return;
  }
  bool fern = k2 < .34; if (fern){ float s = gFern*z*(1. - smoothstep(0., .45, gModern)); if (s < .03) return; l /= gFern*z; z *= gFern; l.y -= .01; }
  else { l.y += .80*smoothstep(0., .45, gModern); l /= z; }
  if (!fern && k2 < .70){                                                                               // tree fern: a bare stem with a crown of arches
    float tall = .30 + .30*j.y; l.x += .045*sin(l.y*4. + k*9.); d = sdCapsule(l, vec3(0, -.05, 0), vec3(0, tall, 0), .022, .014); put(res, d*.95*z, M_TRUNK, 0.); l.y -= tall; l.x -= 0.; }
  if (fern || k2 < .70){
    float s = fern ? 1. - smoothstep(0., .45, gModern) : .10 + .90*gGreen; if (gGreen < .02 && !fern) return; l /= s; float a = atan(l.z, l.x), n = PI/4., i = floor(a/n + .5)*n, x = length(l.xz)*cos(a - i), w = length(l.xz)*sin(a - i), y = fern ? .115*sin(min(x, .15)*15.) : .035 + .30*x - 2.9*x*x;
    float leaf = .026*sin(clamp((x + .01)/.155, 0., 1.)*PI) + .002; d = max(max(abs(l.y - y) - .0055, abs(w) - leaf), x - .145); d *= .58; put(res, d*s*z, M_LEAF, (fern ? 0. : 1.) + .9*k); if (fern) res.x = res.x; return;
  }
  d = sdCapsule(l, vec3(0, -.05, 0), vec3(0, .60, 0), .024, .006); put(res, d*z, M_TRUNK, 0.); if (gGreen < .02) return;                                              // conifer: five skirts
  float y = l.y - .16, i = clamp(floor(y/.095 + .5), 0., 4.), w = (.118 - .021*i)*gGreen; vec2 v = vec2(length(l.xz), y - i*.095); d = max(dot(v - vec2(w, -.026), vec2(.60, .80)), -v.y - .030); put(res, d*.88*z, M_LEAF, 2. + .9*k);
}

// ---- Bones, and those who find them -----------------------------------------
float bones(vec3 l){                                                                             // the hunter again, without the rest
  vec3 m = vec3(abs(l.x), l.yz); float d = sdCapsule(l, vec3(0, .375, .13), vec3(0, .375, -.10), .0135, .0135); d = min(d, sdCapsule(l, vec3(0, .375, .13), vec3(0, .490, .200), .0135, .0110)); d = min(d, sdCapsule(l, vec3(0, .375, -.10), vec3(0, .350, -.31), .0130, .0085)); d = min(d, sdCapsule(l, vec3(0, .350, -.31), vec3(0, .350, -.54), .0085, .004));
  float i = clamp(floor(l.z/.036 + .5), -2., 3.); vec3 r = vec3(m.x*1.15, l.y - .320, l.z - i*.036); d = min(d, max(length(vec2(length(r.xy) - .056 + .005*abs(i - .5), r.z)) - .0072, -.040 - r.y));
  vec3 h = l - vec3(0, .490, .205); float s = egg(h - vec3(0, .012, .058), vec3(.034, .038, .095)); s = max(s, -(length(vec3(abs(h.x) - .032, h.y - .022, h.z - .040)) - .017)); s = max(s, -(length(vec3(abs(h.x) - .030, h.y - .008, h.z - .088)) - .014)); d = min(d, s); vec3 j = h; j.yz = turn(j.yz, .30); d = min(d, egg(j - vec3(0, -.030, .052), vec3(.022, .011, .076)));
  float a = l.x > 0. ? .035 : -.045; vec3 K = vec3(.050, .195, .055 + a), F = vec3(.055, .020, .010 + 1.6*a); d = min(d, min(sdCapsule(m, vec3(.030, .355, -.02), K, .0125, .0110), min(sdCapsule(m, K, F, .0105, .0085), sdCapsule(m, F, F + vec3(.004, -.006, .055), .0095, .006)))); d = min(d, sdCapsule(m, vec3(.040, .345, .115), vec3(.036, .300, .150), .007, .005));
  d = min(d, egg(m - vec3(.022, .355, -.03), vec3(.012, .030, .034))); return d*.80;
}
void skeleton(inout vec3 res, vec3 q){
  if (gBone > .02){ own(res, O_SKELETON, 0.);                                                         // lying on its side, first in ash and then in the trench
    vec3 l = inPit(q); if (!far(res, length(l*vec3(1., 1.4, 1.)) - .50, .06)){ l.y += .085*gDig + .030 + .08*(1. - gBone); vec3 v = vec3(l.y - .012, l.z + .200, l.x - .06); put(res, bones(v/.74)*.74, M_BONE, 1.); }
  }
  if (gShow.x > .02){ own(res, O_SKELETON, 1.);                                                       // and on its feet again
    vec3 l = q - vec3(SHOW.x, ground(SHOW), SHOW.y); if (!far(res, sdBox(l - vec3(0, .15, 0), vec3(.48, .46, .48)), .06)){ float y = l.y - .075 + .50*(1. - gShow.x); put(res, sdCyl(vec3(l.x, y + .070, l.z), .460, .150, .006), M_STONE, 0.);
      float a = atan(l.x, l.z), i = floor(a/.5236 + .5)*.5236; vec3 v = vec3(turn(l.xz, i), y).xzy; v.z -= .425; put(res, min(sdCapsule(v, vec3(0, .05, 0), vec3(0, .115, 0), .0070, .0070), length(v - vec3(0, .120, 0)) - .010), M_LAMP, 0.);
      if (gShow.y > .02){ v = l; v.y = y - .078; v.xz = turn(v.xz, .95); float s = .78*gShow.y; v.z -= .060; put(res, bones(v/s)*s, M_BONE, 0.); } }
  }
}
void camp(inout vec3 res, vec3 q){
  if (gShow.w < .02) return;
  if (gShow.z > .02) for (int i = 0; i < 2; i++){ own(res, O_TENT, float(i));
    vec2 at = i == 0 ? vec2(-1.62, 1.55) : vec2(-1.12, 1.86); vec3 l = q - vec3(at.x, ground(at), at.y); if (far(res, length(l) - .27, .06)) continue; l.xz = turn(l.xz, i == 0 ? .5 : .15); l /= gShow.z*1.05;
    float roof = dot(vec2(abs(l.x), l.y), vec2(.80, .60)) - .108, d = max(max(roof, abs(l.z) - .150), -l.y - .06); d = max(d, -max(dot(vec2(abs(l.x)*1.5, l.y), vec2(.86, .50)) - .070, .09 - l.z)); put(res, d*.80*gShow.z, M_TENT, float(i)); }
  own(res, O_CAR, 0.); vec2 at = vec2(-.52, 1.92); vec3 l = q - vec3(at.x, ground(at), at.y); if (!far(res, length(l - vec3(0, .06, 0)) - .20, .06)){
    l.xz = turn(l.xz, 1.05); float s = gShow.w; l /= s; float d = sdBox(l - vec3(0, .065, 0), vec3(.052, .024, .122)) - .008; d = min(d, sdBox(l - vec3(0, .112, -.022), vec3(.044, .026, .070)) - .006); put(res, d*s, M_CAR, 0.); vec3 w = vec3(abs(l.x) - .056, l.y - .032, abs(l.z) - .078); put(res, max(length(w.yz) - .032, abs(w.x) - .013)*s, M_CAR, 1.); }
  for (int i = 0; i < 5; i++){ own(res, O_PERSON, float(i));
    vec4 M = MAN(i); vec3 v = q - M.xyz; if (far(res, length(v - vec3(0, .08, 0)) - .125, .04)) continue; v.xz = turn(v.xz, M.w); float s = 1.25*gShow.w; v /= s; float f = float(i), dig = (1. - gShow.x)*step(f, 2.5)*(.5 + .5*sin(gT*3. + f*2.)); vec3 m = vec3(abs(v.x), v.yz);
    float d = sdCapsule(m, vec3(.012, .004, 0), vec3(.010, .052, 0), .009, .010); d = min(d, sdCapsule(v, vec3(0, .060, 0), vec3(0, .092, .004), .019, .017)); d = min(d, sdCapsule(m, vec3(.020, .092, 0), vec3(.022, .060 + .02*dig, .034), .0075, .006)); put(res, d*s, M_PEOPLE, f);
    vec3 h = v - vec3(0, .126, .004); put(res, (length(h) - .0150)*s, M_PEOPLE, 10.); put(res, min(max(length(h.xz) - .028, abs(h.y - .006) - .0035), length(h - vec3(0, .008, 0)) - .0165)*.9*s, M_PEOPLE, 11.); }
}
void mammals(inout vec3 res, vec3 q){                                                             // the ones who inherit it
  float s = span(gAge, 6.10, 6.22, 6.90, 7.0); if (s < .03) return;
  for (int i = 0; i < 3; i++){ own(res, O_MAMMAL, float(i)); float f = float(i), k = gT*(.5 + .07*f) + f*2.1; vec2 m = PIT + vec2(.60 + .05*f, .52)*vec2(cos(k), sin(k)); vec3 l = q - vec3(m.x, ground(m) + .012*abs(sin(gT*7. + f)), m.y); if (far(res, length(l) - .095, .03)) continue;
    l.xz = turn(l.xz, atan(-(.60 + .05*f)*sin(k), .52*cos(k))); l /= s; float d = egg(l - vec3(0, .022, 0), vec3(.018, .019, .032)); d = smin(d, sdCapsule(l, vec3(0, .028, .028), vec3(0, .022, .050), .013, .005), .008); d = min(d, length(vec3(abs(l.x) - .010, l.y - .042, l.z - .028)) - .007); d = min(d, sdCapsule(l, vec3(0, .018, -.028), vec3(.012*sin(gT*4.), .026, -.078), .004, .002)); put(res, d*.9*s, M_FUR, 0.); }
}
void clouds(inout vec3 res, vec3 p){
  for (int i = 0; i < 2; i++){ own(res, O_CLOUD, float(i));
    float f = float(i), a = gT*.035 + f*2.7 + .6, z = (.95 - .15*f); vec3 c = vec3(2.05*cos(a), 2.42 - .10*f, 2.05*sin(a)), v = p - c; if (far(res, length(v) - .50, .10)) continue;
    v.xz = vec2(v.x*cos(a) + v.z*sin(a), -v.x*sin(a) + v.z*cos(a)); v /= z; v.y *= 1.4; float d = length(v - vec3(0, .02, 0)) - .15; d = smin(d, length(v - vec3(.02, -.03, .19)) - .115, .08); d = smin(d, length(v - vec3(-.03, -.03, -.20)) - .125, .08); d = smin(d, length(v - vec3(.10, -.03, -.05)) - .10, .08);
    put(res, (d + .014*sin(15.*v.x + gT*.3)*sin(15.*v.y)*sin(15.*v.z))/1.80*z, M_CLOUD, f); }
}

// ---- f(x, y, z, t) -> distance, material, instance -------------------------
vec3 map(vec3 p){
  vec3 q = loc(p), res = vec3(sdCyl(p - vec3(0, -.64, 0), 3.28, .14, .035), M_PLINTH, 0.);
  gGround = ground(q.xz);
  land(res, p, q);
  own(res, 0., 0.);                             // the ground ends here
  plants(res, q);
  float b = (q.y - max(gGround, TIDE - .10) - .86)*gSteep;        // everything that walks or lies
  if (b > min(.10, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
  else { herd(res, q); nest(res, q); skeleton(res, q); camp(res, q); mammals(res, q); }
  if (gCoarse < .5 || gAge < 5.4) flyers(res, q);
  b = 1.95 - q.y; if (b > min(.15, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); } else clouds(res, p);
  own(res, 0., 0.);
  if (gSea > .5) put(res, max(length(p.xz) - SEA_R + .002, q.y - TIDE), M_WATER, 0.);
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
  vec3 day = mix(vec3(.72, .74, .66), vec3(.24, .50, .62), smoothstep(-.25, .45, rd.y)), dusk = mix(vec3(1., .46, .20), vec3(.36, .24, .40), smoothstep(-.2, .35, rd.y)), night = mix(vec3(.040, .056, .100), vec3(.012, .018, .050), smoothstep(-.2, .4, rd.y));
  vec3 c = mix(mix(day, dusk, smoothstep(0., .45, gNight)), night, smoothstep(.45, 1., gNight)); float lum = dot(c, vec3(.33));
  c = mix(c, mix(vec3(.62, .26, .12), vec3(.42, .40, .40), gCold)*(.10 + .62*lum), .9*gGloom); c = mix(c, vec3(.60, .28, .16)*(.15 + .7*lum), .45*smoothstep(.4, 1., gSmoke)); return c + vec3(1., .78, .50)*2.2*gFlash;
}
vec3 skyLight(){ vec3 c = mix(vec3(.36, .44, .50), vec3(.070, .100, .190), gNight); c = mix(c, vec3(.26, .19, .16)*(1. - .6*gNight), .8*gGloom); return c + vec3(1., .72, .44)*1.6*gFlash + vec3(.40, .12, .04)*.25*gDust; }
float lampsOn(){ return smoothstep(.25, .75, gNight); }

struct Surf { vec3 col, glow; float spec, gloss; };
void landColor(vec3 p, vec3 n, vec3 q, inout Surf s){
  float nz = noise(q.xz*9.)*.6 + noise(q.xz*37.)*.4, r = length(q.xz), h = ground(q.xz), a = atan(q.z, q.x);
  if (r > SEA_R - .02 && n.y < .6){                                                          // cut edge: layers, with shells and bones in them
    float y = h - p.y, k = p.y*13. + 1.4*sin(a*2. + 1.) + .7*noise(vec2(a*6., p.y*5.)), l = h11(floor(k) + 2.); vec3 c = mix(vec3(.27, .17, .115), vec3(.52, .40, .27), l)*(.8 + .35*noise(vec2(a*24., p.y*40.)));
    vec2 g = vec2(a*9., p.y*9.), id = floor(g); g = fract(g) - .5; float b = h21(id + 3.), w = abs(length(g*vec2(1., 1.3)) - .17 + .05*sin(atan(g.y, g.x)*2.)); if (b > .955) c = mix(c, vec3(.60, .53, .40), smoothstep(.055, .03, w));      // an ammonite here and there
    float line = smoothstep(.008, .004, abs(p.y + .02 - .02*sin(a*3.))); c = mix(c, vec3(.05, .045, .045), line*gModern);      // the thin dark line of the impact
    s.col = mix(vec3(.13, .085, .055), c, smoothstep(.03, .07, y)); return;
  }
  if (gDig > .05 && length(q.xz - PIT) < .56 && h - p.y > .006){ s.col = mix(vec3(.46, .33, .21), vec3(.34, .23, .15), step(.5, fract(p.y*36.)))*(.75 + .4*nz); return; }
  float wild = smoothstep(.35, .70, noise(q.xz*1.6 + 9.)*.7 + .3*nz); vec3 grass = mix(mix(vec3(.060, .115, .036), vec3(.115, .165, .050), nz), mix(vec3(.170, .165, .060), vec3(.270, .215, .100), nz), wild)*(.75 + .5*noise(q.xz*55.)), sand = vec3(.50, .40, .26)*(.8 + .35*nz), rock = mix(vec3(.13, .105, .10), vec3(.30, .235, .20), noise(vec2(p.y*25. + nz, q.x*3. + q.z*2.)))*(.7 + .5*nz);
  vec3 col = mix(grass, mix(vec3(.105, .175, .045), vec3(.200, .270, .085), nz), gModern); float cone = length(q.xz - PEAK); col = mix(rock, col, smoothstep(.66, .80, n.y + .2*(nz - .5))*smoothstep(.55, .80, cone + .3*(nz - .5)));
  col = mix(col, sand, smoothstep(.055, .015, p.y - TIDE + .02*nz)); vec3 ash = mix(vec3(.105, .098, .095), vec3(.36, .355, .36), gCold)*(.75 + .4*nz);
  float burnt = gHit*(1. - smoothstep(6.45, 6.95, gAge)); col = mix(col, ash, burnt*smoothstep(.0, .3, 1.35*gDust + gCold + burnt - .15*nz)*.94);
  col = mix(col, vec3(.42, .32, .20)*(.8 + .4*nz), gDig*smoothstep(.74, .48, length(q.xz - PIT) + .12*nz)); s.col = col*mix(.6, 1., smoothstep(-.03, .02, p.y - TIDE));
  float hot = smoothstep(.17, .10, cone + .02*nz)*smoothstep(1.12, 1.02, p.y), an = atan(q.z - PEAK.y, q.x - PEAK.x), way = an + .30*sin(cone*6.) + .12*sin(cone*17.), run = 0.;      // streams of lava
  for (int i = 0; i < 4; i++){ float f = float(i), w = abs(way - (1.05 + .62*f - .9*step(2.5, f)*3.)); run = max(run, smoothstep(.075 + .05*f*.3, .025, w*cone + .02*nz)*smoothstep(1.15 + .1*f, .95, cone/max(smoothstep(.25, .9, gLava)*1.25, .02))); }
  run *= smoothstep(.3, .5, gLava)*smoothstep(1.35, 1.1, cone); hot = max(hot*max(gLava, .15)*1.1, run*(.65 + .5*noise(vec2(cone*22. - gT*.7, an*9.)))); s.col *= 1. - .8*min(hot, 1.); s.glow = vec3(1., .27, .035)*hot*1.9;
  float crash = length(q.xz - CRASH), ember = gHit*(1. - smoothstep(5.35, 5.95, gAge)); s.glow += vec3(1., .28, .05)*ember*(1.7*smoothstep(.55, .15, crash + .15*nz) + .5*smoothstep(.62, .75, noise(q.xz*13. + gT*.05))*smoothstep(3.0, .5, crash));
}
// Paint belongs to the thing it is on: patterns are drawn in the coordinates of what moves, not of the ground under it.
vec3 body(float id, float k, vec3 q){
  if (k == M_FLYER){ vec4 F = FLY(0); for (int i = 1; i < 5; i++){ vec4 G = FLY(i); if (length(q - G.xyz) < length(q - F.xyz)) F = G; } q -= F.xyz; q.xz = turn(q.xz, F.w); }
  if (k == M_BONE && gAge < 5.4){ vec4 F = HERD(4); for (int i = 5; i < 9; i++){ vec4 G = HERD(i); if (length(q - G.xyz) < length(q - F.xyz)) F = G; } q -= F.xyz; q.xz = turn(q.xz, F.w); }
  if (k == M_FUR){ vec3 b = q; float r = 9.; for (int i = 0; i < 3; i++){ float f = float(i), a = gT*(.5 + .07*f) + f*2.1; vec2 m = PIT + vec2(.60 + .05*f, .52)*vec2(cos(a), sin(a)), v = q.xz - m; if (length(v) < r){ r = length(v); b = vec3(turn(v, atan(-(.60 + .05*f)*sin(a), .52*cos(a))), q.y - ground(m)).xzy; } } q = b; }
  return q;
}
Surf surface(vec4 hit, vec3 p, vec3 n){
  Surf s = Surf(vec3(.4), vec3(0), .1, 20.); vec3 q = loc(p), m = loc(n); float id = hit.z, k = hit.y; vec3 bq = body(id, k, q); float nz = noise(bq.xz*23. + bq.y*19.)*.6 + noise(bq.xy*61. + bq.z*47.)*.4;
  if (k == M_LAND) landColor(p, n, q, s);
  else if (k == M_WATER) s.col = vec3(.05, .20, .20);
  else if (k == M_GIANT || k == M_REX || k == M_HORNED){
    int i = k == M_REX ? 3 : int(id); vec4 H = HERD(i); float z = max(SIZE(i/4)[i%4], .01); vec3 l = q - H.xyz; l.xz = turn(l.xz, H.w); l /= z; float sk = noise(l.zy*vec2(26., 26.) + l.x*9.), sc = noise(l.zy*90. + l.x*70.);
    if (k == M_GIANT){ s.col = mix(vec3(.62, .55, .40), mix(vec3(.23, .31, .25), vec3(.33, .37, .27), sk), smoothstep(.16, .27, l.y + .05*m.y)); s.col = mix(s.col, vec3(.13, .19, .17), .6*smoothstep(.55, .65, noise(vec2(l.z*13., l.y*7.)))*smoothstep(.2, .3, l.y)); if (length(vec3(abs(l.x) - .028, l.y - .70, l.z - .39)) < .016) s.col = vec3(.02); }
    else if (k == M_REX){ s.col = mix(vec3(.62, .48, .33), mix(vec3(.30, .125, .065), vec3(.42, .20, .09), sk), smoothstep(.25, .36, l.y + .03*m.y)); s.col *= 1. - .55*smoothstep(.50, .62, noise(vec2(l.z*20., l.x*6.)))*smoothstep(.30, .40, l.y); vec3 h = l - vec3(0, .490, .205); if (length(vec3(abs(h.x) - .028, h.y - .030, h.z - .045)) < .012) s.col = vec3(.90, .62, .05);
      if (h.z > .03 && abs(h.y + .012) < .012 && fract(h.z*75.) < .55) s.col = vec3(.85, .80, .66); }
    else { s.col = mix(vec3(.55, .46, .32), mix(vec3(.30, .235, .15), vec3(.40, .33, .20), sk), smoothstep(.10, .19, l.y + .03*m.y)); vec3 h = l - vec3(0, .215, .145); float fr = length(h.xy); if (l.z < .19 && l.z > .10 && fr > .045 && l.y > .20) s.col = mix(vec3(.62, .26, .12), vec3(.80, .60, .25), smoothstep(.5, .6, fract(fr*22.))); if (length(vec3(abs(l.x) - .036, l.y - .190, l.z - .185)) < .011) s.col = vec3(.02); }
    s.col *= .80 + .35*sc; s.spec = .15;
  }
  else if (k == M_FLYER) s.col = mix(vec3(.50, .34, .24), vec3(.24, .15, .12), nz);
  else if (k == M_TRUNK) s.col = (id > .5 ? vec3(.24, .17, .11) : mix(mix(vec3(.19, .13, .085), vec3(.36, .26, .17), step(.45, fract(q.y*42.))), vec3(.040, .036, .035), gHit))*(.7 + .5*nz);
  else if (k == M_LEAF){ float f = fract(id); vec3 c = id < 1. ? mix(vec3(.12, .30, .06), vec3(.26, .44, .10), f) : id < 2. ? mix(vec3(.13, .31, .10), vec3(.30, .42, .10), f) : id < 3. ? mix(vec3(.040, .150, .085), vec3(.075, .210, .095), f) : mix(vec3(.12, .27, .06), vec3(.27, .38, .08), f); s.col = mix(c, vec3(.05, .04, .035), gHit*(1. - gGreen)*step(id, 3.)*step(.95, id))*(.65 + .6*nz)*(n.y < -.2 ? .7 : 1.); }
  else if (k == M_EGG) s.col = mix(vec3(.86, .82, .70), vec3(.48, .42, .30), .7*smoothstep(.58, .66, noise(q.xz*95. + q.y*80.)));
  else if (k == M_NEST) s.col = mix(vec3(.24, .16, .085), vec3(.50, .38, .20), noise(vec2(atan(m.x, m.z)*9. + q.x*50., q.y*90.)));
  else if (k == M_BONE) s.col = mix(vec3(.82, .76, .62), vec3(.52, .42, .29), id > .5 ? .3 + .5*nz : .35*nz);
  else if (k == M_TENT) s.col = (id < .5 ? vec3(.62, .55, .38) : vec3(.44, .47, .32))*(.8 + .3*nz);
  else if (k == M_WOOD) s.col = vec3(.36, .24, .14);
  else if (k == M_PEOPLE){ s.col = id > 10.5 ? vec3(.70, .58, .36) : id > 9.5 ? vec3(.72, .48, .34) : id < .5 ? vec3(.62, .22, .12) : id < 1.5 ? vec3(.16, .34, .48) : id < 2.5 ? vec3(.70, .58, .20) : id < 3.5 ? vec3(.26, .42, .22) : vec3(.62, .60, .56); if (id < 9. && q.y - MAN(int(id)).y < .056) s.col = vec3(.20, .17, .13); }
  else if (k == M_CAR){ s.col = id > .5 ? vec3(.030) : vec3(.34, .40, .25); if (id < .5){ vec2 at = vec2(-.52, 1.92); float y = q.y - ground(at); if (y > .100 && y < .134 && abs(m.y) < .5) s.col = vec3(.05, .07, .08); s.spec = .6; s.gloss = 40.; } }
  else if (k == M_LAMP){ s.col = vec3(.60, .45, .20); s.spec = .8; if (n.y > -.5 && q.y - ground(SHOW) > .180) s.glow = vec3(1., .74, .40)*1.8*lampsOn(); }
  else if (k == M_STONE) s.col = mix(vec3(.42, .40, .38), vec3(.58, .56, .52), nz);
  else if (k == M_FUR) s.col = mix(vec3(.30, .19, .11), vec3(.46, .33, .21), nz);
  else if (k == M_CLOUD) s.col = mix(vec3(.78, .78, .76), vec3(.30, .28, .28), gGloom);
  else if (k == M_PLINTH){
    float a = atan(p.z, p.x), brass = smoothstep(.022, .018, abs(p.y + .60))*step(3.2, length(p.xz));
    s.col = mix(vec3(.095, .058, .036)*(.65 + .7*noise(vec2(a*5., p.y*60.))), vec3(.55, .38, .15), brass); s.spec = mix(.25, .9, brass); s.gloss = 40.;
  }
  if (gCold > .01 && (k == M_TRUNK || k == M_BONE || k == M_LEAF)) s.col = mix(s.col, vec3(.38), .8*gCold*smoothstep(.3, .8, n.y));
  return s;
}

vec3 localLight(vec3 p, vec3 n){                                                             // lava, the burning crater, the lamps of the museum
  vec3 lit = vec3(0), q = loc(p), m = loc(n);
  { vec3 d = vec3(PEAK.x, 1.42, PEAK.y) - q; float r = dot(d, d); lit += vec3(1., .30, .06)*gLava*.10*(.4 + .6*max(dot(m, d)*inversesqrt(r), 0.))/(r + .06); d = vec3(PEAK.x + .35, .75, PEAK.y + .75) - q; r = dot(d, d); lit += vec3(1., .30, .06)*max(gLava - .2, 0.)*.10*(.4 + .6*max(dot(m, d)*inversesqrt(r), 0.))/(r + .10); }
  float ember = gHit*(1. - smoothstep(5.35, 5.95, gAge)); if (ember > .01){ vec3 d = vec3(CRASH.x, .55, CRASH.y) - q; float r = dot(d, d); lit += vec3(1., .34, .08)*ember*.55*(.4 + .6*max(dot(m, d)*inversesqrt(r), 0.))/(r + .12); }
  if (gShow.x*gNight > .01){ vec3 d = vec3(SHOW.x, ground(SHOW) + .16, SHOW.y) - q; float r = dot(d, d); lit += vec3(1., .74, .42)*gShow.x*lampsOn()*.07*(.6 + .4*max(dot(m, d)*inversesqrt(r), 0.))/(r + .05); }
  if (gShow.z*gNight > .01){ vec3 d = vec3(-1.42, ground(vec2(-1.42, 1.80)) + .15, 1.80) - q; float r = dot(d, d); lit += vec3(1., .66, .32)*gShow.z*lampsOn()*.035*(.6 + .4*max(dot(m, d)*inversesqrt(r), 0.))/(r + .03); }
  return lit;
}
vec3 shadeSolid(vec3 rd, vec4 hit, vec3 p, vec3 n){
  Surf s = surface(hit, p, n); float ndl = max(dot(n, gL), 0.), sh = gSun, ao = gAO; if (hit.y == M_CLOUD) ndl = .4 + .5*ndl; if (hit.y == M_LEAF || hit.y == M_FLYER) ndl = .25 + .75*ndl;
  vec3 lit = gLCol*ndl*sh + skyLight()*(.65 + .35*n.y)*ao*.95 + gLCol*vec3(.7, .7, .5)*.14*max(.4 - .5*n.y, 0.)*ao + localLight(p, n)*ao;
  return s.col*lit + gLCol*s.spec*pow(max(dot(n, normalize(gL - rd)), 0.), s.gloss)*sh + s.glow;
}
// The lake asks map() nothing: its bed is ground(), and it mirrors only the sky.
vec3 shadeWater(vec3 rd, vec3 p, out vec3 n){
  vec2 w = p.xz*22.; n = normalize(vec3(0, 1, 0) + .016*vec3(sin(w.x + .6*w.y + gT*1.3) + sin(w.y*1.7 - gT), 0, cos(w.y - .5*w.x + gT*1.1) + sin(w.x*1.9 + gT*.8))); vec3 q = loc(p); 
  if (length(p.xz) > SEA_R - .01 && p.y < TIDE - .004) n = normalize(vec3(p.x, 0, p.z));
  vec3 sun = gLCol*gSun*max(gL.y, 0.), amb = skyLight(), rf = refract(rd, n, .75); float dep = max(TIDE - ground(q.xz), 0.), run = min(dep/max(-rf.y, .3), 1.); vec2 at = q.xz + loc(rf*run).xz; float nz = noise(at*9.);
  vec3 bed = vec3(.42, .34, .21)*(.7 + .5*nz)*(sun*.9 + amb), deep = vec3(.020, .125, .115)*(sun*1.1 + amb*1.4), through = exp(-run*vec3(6.5, 2.2, 2.4)); vec3 col = bed*through + deep*(1. - through);
  col = mix(col, vec3(.10, .09, .085)*(sun + amb), .6*gGloom); col = mix(col, backdrop(reflect(rd, n)), .04 + .90*pow(1. - max(dot(n, -rd), 0.), 4.)); col += gLCol*gSun*pow(max(dot(n, normalize(gL - rd)), 0.), 220.)*.9 + localLight(p, n)*.12;
  return mix(col, vec3(.78, .76, .68)*(sun + amb), .22*smoothstep(.012, .002, dep));
}
vec3 table(vec3 p, vec3 rd, float t){
  float r = length(p.xz), plank = floor(p.x*.55), g = noise(vec2(p.x*9., p.z*.7 + plank*7.))*.6 + noise(vec2(p.x*34., p.z*1.6))*.4;
  vec3 c = mix(vec3(.115, .080, .052), vec3(.30, .215, .14), g)*(.85 + .3*h11(plank + 40.)); c *= .55 + .45*smoothstep(0., .018, .5 - abs(fract(p.x*.55) - .5));
  float ao = 1. - .7*exp(-3.2*max(r - 3.28, 0.)); vec3 col = c*(gLCol*max(gL.y, 0.)*gSun + skyLight()*ao);
  return mix(backdrop(normalize(vec3(rd.x, -.10, rd.z))), col, exp(-.0009*t*t)*smoothstep(26., 9., r));
}

// ---- Air --------------------------------------------------------------------
float gFlake = 0.;                                      // something falling in front of this pixel
// Snow and rain: flat slices, each falling at one constant speed.
vec3 weather(vec3 col, vec3 ro, vec3 rd, vec3 right, vec3 up, vec3 fwd, float dist, vec2 lim, float tHit, float px){
  float loose = gFall;
  if (max(loose, gRain) <= 0. || lim.y < lim.x) return col;
  float a = 0.; vec3 tone = gFall > 0. ? vec3(.34, .33, .33) : vec3(.80, .86, .90);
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


// Smoke: soft balls that rise from the crater of the volcano, and once from the other one.
vec3 smoke(vec3 col, vec3 ro, vec3 rd, float tHit, vec3 from, float amount, float wide, float tall, vec3 tone, vec3 fire){
  if (amount < .02) return col;
  for (int i = 0; i < 14; i++){
    float f = float(i), k = fract(gT*.055 + f/14.), s = wide*(.35 + 1.5*k); vec3 c = from + vec3(.30*k*k + .07*sin(f*5.)*k, tall*k, .07*cos(f*7.)*k), d = wor(c) - ro; float t = dot(d, rd); if (t < 0. || t > tHit + s) continue;
    float e = dot(d, d) - t*t; vec3 up = d - rd*t; float lump = .75 + .5*noise(up.xy*9./wide*.12 + f*7. + gT*.1); col = mix(col, tone*(.72 + .30*clamp(-up.y/s, -1., 1.)) + fire*exp(-5.*k), amount*lump*smoothstep(0., .06, k)*(1. - k)*exp(-e/(s*s)*2.2)*smoothstep(-s, s, tHit - t));
  }
  return col;
}
vec3 air(vec3 col, vec3 ro, vec3 rd, vec3 right, vec2 lim, float tHit, float jitter){
  vec3 tone = gLCol*.40 + skyLight()*.75;
  col = smoke(col, ro, rd, tHit, vec3(PEAK.x, 1.10, PEAK.y), gSmoke, .13 + .10*smoothstep(.4, 1., gSmoke), .55 + .75*gSmoke, tone*mix(vec3(.95), vec3(.42, .38, .36), smoothstep(.4, 1., gSmoke)), vec3(1., .30, .05)*gLava*.9);
  col = smoke(col, ro, rd, tHit, vec3(CRASH.x, .15, CRASH.y), gDust, .30, 1.9, tone*vec3(.55, .42, .36), vec3(1., .36, .07)*1.3*gDust*(1. - smoothstep(5.4, 5.8, gAge)));
  if (gStar > .01){                                                                          // a new star, and then the last seconds
    float k = clamp((gAge - 5.205)/.045, 0., 1.); vec3 c = mix(vec3(-.6, 3.1, -2.7), vec3(CRASH.x, .35, CRASH.y), k*k), way = normalize(vec3(-.6, 3.1, -2.7) - vec3(CRASH.x, .35, CRASH.y)); vec3 a = wor(c) - ro, w = wor(way); float len = .10 + 1.1*k, size = gStar*(.00035 + .0030*smoothstep(4.8, 5.2, gAge) + .012*k);
    for (int i = 0; i < 9; i++){ float f = float(i)/8.; vec3 d = a + w*len*f; float t = dot(d, rd); if (t > tHit + .05) continue; col += mix(vec3(1., .92, .75), vec3(1., .38, .08), f)*size*(1. - f*.85)/(dot(d, d) - t*t + .0012 + .004*k); }
  }
  if (gHit > .5 && gAge < 5.42){                                                            // the shock runs over the land
    float k = (gAge - 5.25)/.09, r = 5.6*k, tg = (.32 - ro.y)/rd.y; vec3 q = loc(ro + rd*min(tg, tHit)); float w = length(q.xz - CRASH) - r; col = mix(col, vec3(.80, .50, .28)*(.4 + skyLight()), .85*smoothstep(1., .5, k)*exp(-w*w*30.)*smoothstep(3.2, 2.9, length(q.xz)));
  }
  col = mix(col, tone*vec3(.60, .46, .40), .42*gDust*smoothstep(lim.x, lim.x + 4., min(tHit, lim.y))*step(lim.x, lim.y));
  return col;
}

// ---- Safety view -----------------------------------------------------------
// f(p) claims a ball of radius f(p) around p is empty. So for any solid point q, f(p) <= |p - q| must hold. A quarter of
// the samples test the land, a quarter what stands on it, a quarter the animals and people, a quarter the water.
// Returns the violation, 0 if safe, -1 if no sample.
float safetyTest(vec2 px, float seed){
  int kind = int(mod(px.x, 4.)); gSea = kind == 3 ? 1. : 0.;
  for (int i = 0; i < 8; i++){
    vec3 a = h33(vec3(px, seed + float(i)*13.)); float r = 3.05*sqrt(a.x), g = a.y*TAU; vec3 q = vec3(r*cos(g), 0., r*sin(g)); q.y = kind == 3 ? TIDE - .08*a.z : ground(q.xz) + (kind == 0 ? -.05*a.z : a.z*a.z*1.1);
    if (kind == 2){
      int k = int(a.x*28.99); vec3 c = k < 9 ? HERD(k).xyz + vec3(0, .15, 0) : k < 14 ? FLY(k - 9).xyz : k < 19 ? MAN(k - 14).xyz + vec3(0, .07, 0) : k < 21 ? vec3(PIT.x, ground(PIT), PIT.y) : k < 24 ? vec3(SHOW.x, ground(SHOW) + .15, SHOW.y) : k < 26 ? vec3(NEST.x, ground(NEST), NEST.y) : k == 26 ? vec3(-1.62, ground(vec2(-1.62, 1.55)), 1.55) : k == 27 ? vec3(-.52, ground(vec2(-.52, 1.92)) + .06, 1.92) : vec3(-1.12, ground(vec2(-1.12, 1.86)), 1.86);
      q = c + (h33(vec3(px + 7., seed + float(i)*5.)) - .5)*vec3(.6, .5, .6);
    }
    vec3 p = wor(q); if (kind == 1 && q.y < ground(q.xz) + .012 || kind == 2 && q.y < ground(q.xz) + .012 || map(p).x > 0.) continue;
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
  col *= mix(1.0, 1.30, gNight);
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
