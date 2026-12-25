// Dioramarch, twentieth scene: a research station in the Arctic, between the ice and the sea.
// One 4D signed distance field, f(x, y, z, t). Like the others it is a complete file:
// paste it into Shadertoy's Image tab.
//
// The year starts on 1 March: s = 0 spring, 0.25 summer, 0.50 autumn, 0.75 winter.
// The sun's height comes from the hour and the season together: from late May to July it never sets, from
// mid November to early February it never rises. Snow, aurora and glows are drawn after the march.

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
#define SHADOW_STEPS 27
#define STEP_SCALE  0.95

// ---- Material IDs ----------------------------------------------------------
#define M_LAND     1.
#define M_WATER    2.
#define M_BERG     3.
#define M_FLOE     4.
#define M_POD      5.
#define M_LEG      6.
#define M_DOME     7.
#define M_VANE     8.
#define M_IGLOO    9.
#define M_SHIP     10.
#define M_BEAR     11.
#define M_DOG      12.
#define M_PEOPLE   13.
#define M_SEAL     14.
#define M_WHALE    15.
#define M_SLED     16.
#define M_BARREL   17.
#define M_BALLOON  18.
#define M_LAMP     19.
#define M_PLINTH   20.
#define M_CLOUD    21.
#define M_MOON     22.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_ICEBERG    1.
#define O_ICE_FLOE   2.
#define O_STATION    3.
#define O_RADAR_DOME 4.
#define O_WIND_TURBINE 5.
#define O_IGLOO      6.
#define O_ICEBREAKER 7.
#define O_POLAR_BEAR 8.
#define O_SLED_DOG   9.
#define O_PERSON     10.
#define O_WALRUS     11.
#define O_NARWHAL    12.
#define O_BARREL     13.
#define O_BALLOON    14.
#define O_MOON       15.
#define O_CLOUD      16.

// ---- Layout ----------------------------------------------------------------
// Local axes: x to the right, z towards the opening camera.
const vec2  D = vec2(.58104, .81388), R = vec2(.81388, -.58104);
vec3 loc(vec3 p){ return vec3(dot(p.xz, R), p.y, dot(p.xz, D)); }
vec3 wor(vec3 q){ vec2 w = q.x*R + q.z*D; return vec3(w.x, q.y, w.y); }
const float SEA_R   = 3.1;
const float TABLE_Y = -0.78;
const float BOUND_R = 3.35;
const float BOUND_Y = 2.75;
const float TIDE  = 0.;
const vec2  BASE  = vec2(-.42, -.42);            // the station's red module; the blue ones stand in line with it
const float LINE  = .20;                         // the line's turn
const vec2  DOME  = vec2(1.12, -1.02);
const vec2  IGLOO = vec2(-1.52, .62);
const vec2  FUEL  = vec2(.62, -.20);
const vec2  TRACK = vec2(.05, 1.72);             // the sled's round on the ice
const vec2  MILL[2] = vec2[2](vec2(-1.72, -.38), vec2(-2.18, .02));
const float STEEP = .473;                        // ground() is never steeper than 1.85: 1/sqrt(1 + 1.86^2)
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
float gNight, gRain, gFall, gSnow, gIce, gFloe, gAurora, gUp, gBuilt, gSled, gHaul, gIgloo, gLow, gSea;      // gUp: the sun's height. gLow: how red it is
vec3  gL, gLCol, gLook;
vec4  gDog[5], gBear[3], gMan[5], gWhale[3], gSeal[5];      // place and heading; the last dog is the sled
vec4  gMoon, gShip, gShipT, gBase, gBerg, gBall;       // gBase: ground under station, dome, igloo, barrels. gBerg: bobbing. gBall: the balloon and its size

float hill(vec2 q, vec2 c, float k){ q -= c; return exp(-dot(q, q)*k); }
float cone(vec2 q, vec2 c, float k, float w){ q -= c; float r = dot(q, q); return exp(-k*r/(sqrt(r) + w)); }
float span(float x, float a, float b, float c, float d){ return smoothstep(a, b, x)*(1. - smoothstep(c, d, x)); }
float coast(vec2 q){ return .42*q.x + .90*q.y - .60 + .17*sin(2.3*q.x + .4) + .07*sin(5.1*q.x - 1.); }      // above 0 is sea
float ground(vec2 q){
  float k = coast(q), l = 1. - smoothstep(-.24, .42, k);
  return -.30 + .56*l + l*(.028*sin(2.7*q.x + 1.)*sin(2.4*q.y) + .011*sin(6.3*q.x - 2.*q.y)) + 1.18*cone(q, vec2(-1.30, -1.85), 1.7, .30) + .86*cone(q, vec2(-.15, -2.30), 2.0, .30) + .34*hill(q, vec2(1.35, -1.45), 1.6);
}

void setClock(float t, float age, float day){
  gT = t; gAge = age; gS = fract(age); gHour = fract(day)*24.; float s = gS, a = (gHour - 6.)/12.*PI;
  gUp = .55*sin(a) + .75*cos(TAU*(s - .307)); gNight = 1. - smoothstep(-.20, .16, gUp); gLow = 1. - smoothstep(.02, .55, gUp);
  gSnow   = 1. - .80*pulse(s, .20, .32, .50, .57); gRain = 0.;
  gFall   = max(pulse(s, .575, .595, .620, .640), max(pulse(s, .742, .756, .780, .794), .8*pulse(s, .045, .055, .070, .080)));
  gIce    = pulse(s, .605, .690, 1.055, 1.115);
  gFloe   = 1. - .62*pulse(s, .17, .30, .50, .63);
  gAurora = smoothstep(.55, 1., gNight)*pulse(s, .60, .66, .97, 1.03)*(1. - .7*gFall);
  gBuilt  = smoothstep(.02, .42, age);
  gSled   = pulse(s, .895, .915, 1.040, 1.060)*step(.6, age);
  gHaul   = pulse(s, .20, .24, .52, .57);
  gIgloo  = pulse(s, .655, .695, 1.03, 1.08)*step(.5, age);

  gBase = vec4(ground(BASE), ground(DOME), ground(IGLOO), ground(FUEL));
  float m = TAU*gHour/24.; gMoon = vec4(1.55*sin(m) + .1, 1.98 + .20*cos(m), -2.10, smoothstep(.05, .30, -gUp));
  bool isDay = gUp > 0.; gL = isDay ? normalize(vec3(-cos(a)*.95, .16 + .85*gUp, .40 - .35*sin(a))) : normalize(vec3(gMoon.x*.6, 1.5, -.60)); gL = wor(gL);
  gLCol = isDay ? mix(vec3(1., .46, .24), vec3(1., .95, .86), smoothstep(.03, .5, gUp))*1.38*smoothstep(0., .16, gUp) : vec3(.42, .56, .86)*.62*smoothstep(0., .22, -gUp); gLCol *= 1. - .40*gFall;

  // The icebreaker: in from the open sea in August, away again before the ice.
  float in_ = smoothstep(.385, .425, s), out_ = smoothstep(.505, .545, s); vec2 at = mix(vec2(2.55, 1.55), vec2(1.42, .62), in_); at = mix(at, vec2(2.35, 1.75), out_); gShip = vec4(at.x, .006*sin(t*.9), at.y, mix(mix(4.45, 5.18, in_), 6.9, out_)); gShipT = vec4(.020*sin(t*.8), .012*sin(t*.63), 0., smoothstep(.375, .390, s)*(1. - smoothstep(.538, .553, s))*step(.36, age));
  gBerg = vec4(.012*sin(t*.31), .012*sin(t*.27 + 2.), .012*sin(t*.41), .012*sin(t*.36 + 1.))*(1. - gIce);

  float w = t*.34;                                                                                  // four dogs and what they pull
  for (int i = 0; i < 5; i++){ float f = float(i), k = w - (i == 4 ? .46 : floor(f*.5)*.17), r = i == 4 ? .74 : .74 + (i % 2 == 0 ? .032 : -.032); vec2 e = TRACK + vec2(r*1.12, r)*vec2(cos(k), sin(k)); gDog[i] = vec4(e.x, TIDE + .012, e.y, atan(-1.12*sin(k), cos(k))); }
  for (int i = 0; i < 3; i++){ float f = float(i), k = t*.105 - f*.20 - (i > 0 ? .13 : 0.); vec2 e = vec2(-1.02, 1.02) + vec2(.62 + .03*f, .13)*vec2(cos(k), sin(k)) + vec2(-.30, -.10); gBear[i] = vec4(e.x, max(ground(e), TIDE - .02), e.y, atan(-.62*sin(k), .13*cos(k))); }
  for (int i = 0; i < 5; i++){ float f = float(i); vec2 c = vec2(-.55 + .38*f, .10 + .10*sin(f*2.6)), e = c + .10*vec2(sin(t*.21 + f*2.), cos(t*.17 + f)); vec2 v = vec2(cos(t*.21 + f*2.), -.8*sin(t*.17 + f)); gMan[i] = vec4(e.x, ground(e), e.y, atan(v.x, v.y)); }
  for (int i = 0; i < 3; i++){ float f = float(i), k = t*.23 + f*2.1; vec2 e = vec2(.62, 1.86) + vec2(1.02 - .12*f, .46)*vec2(cos(k), sin(k)); float d = sin(t*.95 + f*2.3); gWhale[i] = vec4(e.x, TIDE - .050 + .060*d, e.y, atan(-sin(k), .46*cos(k))); }
  for (int i = 0; i < 5; i++){ float f = float(i); vec2 e = vec2(.42 + .20*f, .30 - .085*f + .05*sin(f*4.)); gSeal[i] = vec4(e.x, ground(e), e.y, 1.0*sin(f*2.3) + .4); }
  float b = clamp((gHour - 12.)/3.2, 0., 1.); gBall = vec4(BASE.x + .30 + .50*b, .62 + 1.75*b, BASE.y - .25 - .3*b, (.050 + .045*b)*smoothstep(0., .04, b)*(1. - smoothstep(.985, 1., b))*step(.45, age));
  gLook = wor(vec3(.05, .28, .35));
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
// The host runs setClock in a vertex shader, captures these rows in a buffer, and
// every pass reads them back. Add a clock global here when you add one above.
// Lists are read straight from the buffer: copied into global arrays they would not fit the registers.
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i < 5) return gDog[i];
  if (i < 8) return gBear[i - 5];
  if (i < 13) return gMan[i - 8];
  if (i < 16) return gWhale[i - 13];
  if (i < 21) return gSeal[i - 16];
  if (i == 21) return gMoon;
  if (i == 22) return gShip;
  if (i == 23) return gShipT;
  if (i == 24) return gBase;
  if (i == 25) return gBerg;
  if (i == 26) return gBall;
  if (i == 27) return vec4(gL, gT);
  if (i == 28) return vec4(gLCol, gAge);
  if (i == 29) return vec4(gLook, gS);
  if (i == 30) return vec4(gHour, gNight, gRain, gFall);
  if (i == 31) return vec4(gSnow, gIce, gFloe, gAurora);
  if (i == 32) return vec4(gUp, gBuilt, gSled, gHaul);
  if (i == 33) return vec4(gIgloo, gLow, 0., 0.);
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gMoon = uClockRow[21];
  gShip = uClockRow[22];
  gShipT = uClockRow[23];
  gBase = uClockRow[24];
  gBerg = uClockRow[25];
  gBall = uClockRow[26];
  gL = uClockRow[27].xyz; gT = uClockRow[27].w;
  gLCol = uClockRow[28].xyz; gAge = uClockRow[28].w;
  gLook = uClockRow[29].xyz; gS = uClockRow[29].w;
  gHour = uClockRow[30].x; gNight = uClockRow[30].y; gRain = uClockRow[30].z; gFall = uClockRow[30].w;
  gSnow = uClockRow[31].x; gIce = uClockRow[31].y; gFloe = uClockRow[31].z; gAurora = uClockRow[31].w;
  gUp = uClockRow[32].x; gBuilt = uClockRow[32].y; gSled = uClockRow[32].z; gHaul = uClockRow[32].w;
  gIgloo = uClockRow[33].x; gLow = uClockRow[33].y;
}
#endif
#endif
#if defined(DIORAMARCH_HOST) && PASS > 0
  #define DOG(i) uClockRow[(i)]
  #define BEAR(i) uClockRow[5 + (i)]
  #define MAN(i) uClockRow[8 + (i)]
  #define WHALE(i) uClockRow[13 + (i)]
  #define SEAL(i) uClockRow[16 + (i)]
#else
  #define DOG(i) gDog[i]
  #define BEAR(i) gBear[i]
  #define MAN(i) gMan[i]
  #define WHALE(i) gWhale[i]
  #define SEAL(i) gSeal[i]
#endif

// ---- Ground and ice --------------------------------------------------------
void land(inout vec3 res, vec3 p, vec3 q){ put(res, max(length(p.xz) - SEA_R, (q.y - gGround)*gSteep), M_LAND, 0.); }
void bergs(inout vec3 res, vec3 q){
  own(res, O_ICEBERG, 0.); vec3 l = q - vec3(1.92, TIDE + gBerg.x, 1.72);
  if (!far(res, sdBox(l - vec3(0, .12, 0), vec3(.54, .58, .36)), .08)){ l.xz = turn(l.xz, -.42); l.xy = turn(l.xy, .05 + gBerg.y); float d = sdBox(l - vec3(0, .05, 0), vec3(.40, .40, .16)) - .03; d = max(d, dot(l, vec3(.50, .84, .21)) - .40); d = max(d, dot(l, vec3(-.62, .74, .26)) - .43); d = max(d, dot(l, vec3(.1, .55, .83)) - .32); d = -smin(-d, sdCapsule(l, vec3(.02, -.30, -.6), vec3(.02, .06, .6), .165, .165), .05); put(res, (d + .008*sin(l.x*19. + l.y*7.)*sin(l.z*17. + l.y*9.))*.82, M_BERG, 0.); }
  own(res, O_ICEBERG, 1.); l = q - vec3(-.62, TIDE + gBerg.z, 2.52);
  if (!far(res, sdBox(l - vec3(0, .06, 0), vec3(.34, .46, .30)), .08)){ l.xz = turn(l.xz, .6); l.xy = turn(l.xy, -.12 + gBerg.w); float d = sdBox(l, vec3(.24, .36, .17)) - .03; d = max(d, dot(l, vec3(.66, .72, .20)) - .27); d = max(d, dot(l, vec3(-.42, .88, -.21)) - .30); d = max(d, dot(l, vec3(-.1, .62, .77)) - .24); put(res, (d + .007*sin(l.x*21. + l.y*8.)*sin(l.z*19.))*.84, M_BERG, 1.); }
}
void floes(inout vec3 res, vec3 q){
  if (far(res, max(abs(q.y - TIDE) - .050, length(q.xz) - 3.02), .05)) return;
  const float C = .44; vec2 g = turn(q.xz, .38); float row = floor(g.y/C), off = h11(row + 13.)*C; vec2 c = vec2(floor((g.x + off)/C), row), mid = (c + .5)*C - vec2(off, 0.), e = .5*C - abs(g - mid); own(res, O_ICE_FLOE, c.x + 64.*c.y);
  float wall = min(e.x, e.y) + .012; if (wall < res.x && gFree < .5) res = vec3(wall, 0., 0.);
  float k = h21(c + 19.); vec2 m = turn(mid, -.38); if (k > .66 || coast(m) < .30 || length(m) > 2.82 || length(m - vec2(1.42, .62)) < .56 && gShipT.w > .01 || length(m - vec2(1.92, 1.72)) < .52 || length(m - vec2(-.62, 2.52)) < .42) return;
  float r = .200*(.62 + .38*h21(c + 7.))*mix(gFloe, 1., .35*step(k, .2)), y = q.y - TIDE - .005*sin(gT*.7 + k*40.)*(1. - gIce); vec2 v = turn(g - mid, k*20.); float d = -9.; for (int i = 0; i < 6; i++){ float f = float(i), w = f*1.047 + .8*h11(k*70. + f); d = max(d, dot(v, vec2(cos(w), sin(w))) - r*(.52 + .40*h11(k*50. + f*3.))); } put(res, max(max(d, length(v) - r), abs(y) - .017), M_FLOE, k);
}

// ---- The station -----------------------------------------------------------
void station(inout vec3 res, vec3 q){
  own(res, O_STATION, 0.); vec3 l = q - vec3(BASE.x, gBase.x, BASE.y); if (!far(res, sdBox(l - vec3(.22, .26, 0), vec3(.98, .46, .42)), .08)){
    l.xz = turn(l.xz, LINE); l.y += .62*(1. - gBuilt); float i = clamp(floor(l.x/.46 + .5), -1., 2.), red = step(abs(i), .5); vec3 v = l - vec3(i*.46, .185, 0); vec3 b = red > .5 ? vec3(.165, .105, .150) : vec3(.150, .062, .100); vec3 w = v - vec3(0, red*.042, 0);
    float d = sdBox(w, b - .030) - .030; d = max(d, dot(vec2(abs(w.z), w.y), vec2(.80, .60)) - (red > .5 ? .170 : .108)); put(res, d, M_POD, i); put(res, sdBox(l - vec3(.23, .185, 0), vec3(.69, .034, .040)) - .006, M_POD, 5.);
    vec3 a = abs(v); put(res, min(sdCapsule(vec3(a.x, v.y, a.z), vec3(.100, -.04, .070), vec3(.112, -.185, .088), .0105, .0105), sdBox(vec3(a.x - .112, v.y + .180, a.z - .088), vec3(.040, .009, .017))), M_LEG, 0.); put(res, max(sdBox(l - vec3(.0, .070, .235), vec3(.030, .110, .060)), dot(l - vec3(0, .185, .150), vec3(0, .66, .75)) - .008), M_LEG, 1.);
    vec3 m = l - vec3(.23, .22, -.09); put(res, sdCapsule(m, vec3(0), vec3(0, .43, 0), .0085, .0060), M_LEG, 0.); put(res, min(sdBox(m - vec3(0, .30, 0), vec3(.040, .0045, .0045)), sdBox(m - vec3(0, .36, 0), vec3(.0045, .0045, .030))), M_LEG, 0.); put(res, length(m - vec3(0, .442, 0)) - .0125, M_LAMP, 0.); vec3 s = l - vec3(.92, .275, 0); s.yz = turn(s.yz, -.7); put(res, max(abs(length(s - vec3(0, .10, 0)) - .10) - .005, s.y - .045)*.9, M_LEG, 2.);
  }
  own(res, O_RADAR_DOME, 0.); l = q - vec3(DOME.x, gBase.y - .6*(1. - gBuilt), DOME.y); if (!far(res, length(l - vec3(0, .22, 0)) - .30, .08)){ put(res, length(l - vec3(0, .275, 0)) - .190, M_DOME, 0.); put(res, sdCyl(l - vec3(0, .06, 0), .125, .12, .008), M_POD, 6.); }
  own(res, O_BARREL, 0.); l = q - vec3(FUEL.x, gBase.w - .2*(1. - gBuilt), FUEL.y); if (!far(res, length(l - vec3(.03, .02, 0)) - .20, .05)){ l.xz = turn(l.xz, .3); vec2 c = clamp(floor(l.xz/.066 + .5), vec2(-1., -1.), vec2(1., 0.)); put(res, sdCyl(l - vec3(c.x*.066, .040, c.y*.066), .0275, .046, .003), M_BARREL, c.x + 3.*c.y + 4.); }
  for (int i = 0; i < 2; i++){ own(res, O_WIND_TURBINE, float(i)); vec2 at = MILL[i]; l = q - vec3(at.x, ground(at) - .9*(1. - gBuilt), at.y); if (far(res, sdBox(l - vec3(0, .40, .02), vec3(.23, .50, .23)), .06)) continue; put(res, sdCapsule(l, vec3(0, -.05, 0), vec3(0, .60, 0), .0165, .0100), M_VANE, 0.); vec3 v = l - vec3(0, .61, 0); v.xz = turn(v.xz, -.35); put(res, sdCapsule(v, vec3(0, 0, -.05), vec3(0, 0, .035), .0170, .0140), M_VANE, 1.); vec3 b = v - vec3(0, 0, .048); b.xy = turn(b.xy, gT*1.5 + float(i)*2.); float an = atan(b.x, b.y), S3 = TAU/3.; an -= S3*floor(an/S3 + .5); vec2 e = length(b.xy)*vec2(sin(an), cos(an)); put(res, sdBox(vec3(e.x, e.y - .110, b.z + .25*e.x), vec3(.0125 - .035*clamp(e.y - .02, 0., .2), .105, .0032))*.90, M_VANE, 0.); }
  if (gIgloo > .02){ own(res, O_IGLOO, 0.); l = q - vec3(IGLOO.x, gBase.z - .24*(1. - gIgloo), IGLOO.y); if (!far(res, length(l - vec3(0, .05, .05)) - .27, .06)){ l.xz = turn(l.xz, -.5); float d = length(l) - .175; d = smin(d, max(length(l.xy - vec2(0, .012)) - .072, abs(l.z - .16) - .085), .012); d = max(d, -max(length(l.xy - vec2(0, .008)) - .048, .10 - l.z)); put(res, d, M_IGLOO, 0.); } }
}
void ship(inout vec3 res, vec3 q){
  float s = 1.12*gShipT.w; if (s < .05) return; vec3 l = q - gShip.xyz; if (far(res, sdCapsule(l, vec3(0, -.05, 0), vec3(0, .32, 0), .60*s, .42*s), .08)) return; own(res, O_ICEBREAKER, 0.);
  l.xz = turn(l.xz, gShip.w); l.yz = turn(l.yz, gShipT.y); l.xy = turn(l.xy, gShipT.x); l /= s; float ax = abs(l.x), d = (length(vec2(ax + 1.02 + .30*max(.05 - l.y, 0.), l.z + .02)) - 1.155)*.94; d = max(max(d, -l.y - .10), max(-l.z - .44, l.y - .085 - .055*smoothstep(.20, .42, l.z))); put(res, d*.92*s, M_SHIP, 0.);
  d = sdBox(l - vec3(0, .145, -.06), vec3(.088, .070, .130)) - .006; d = min(d, sdBox(l - vec3(0, .235, -.02), vec3(.098, .030, .062)) - .006); put(res, d*s, M_SHIP, 1.); d = sdBox(l - vec3(0, .225, -.155), vec3(.036, .065, .038)) - .008; put(res, d*s, M_SHIP, 2.); put(res, sdBox(l - vec3(0, .092, -.345), vec3(.088, .008, .080))*s, M_SHIP, 3.);
  put(res, min(sdCapsule(l, vec3(0, .26, .0), vec3(0, .42, -.01), .0085, .0060), sdBox(l - vec3(0, .37, .0), vec3(.045, .0055, .0055)))*s, M_LEG, 0.); vec3 c = l - vec3(0, .09, .20); put(res, min(sdCapsule(c, vec3(0), vec3(0, .09, 0), .0105, .0100), sdCapsule(c, vec3(0, .09, 0), vec3(0, .17, .13), .0085, .0065))*s, M_SHIP, 4.); put(res, (sdBox(l - vec3(0, .105, .265), vec3(.040, .022, .030)))*s, M_BARREL, 1.); put(res, (length(l - vec3(0, .425, -.01)) - .0120)*s, M_LAMP, 1.);
}

// ---- Animals and people ----------------------------------------------------
void bears(inout vec3 res, vec3 q){
  float all = smoothstep(.55, .62, gAge); if (all < .05 || far(res, sdBox(q - vec3(-1.32, .20, .92), vec3(.96, .34, .42)), .04)) return;
  for (int i = 0; i < 3; i++){ own(res, O_POLAR_BEAR, float(i)); float s = (i == 0 ? 1.35 : .72)*all; vec4 B = BEAR(i); vec3 l = q - B.xyz; if (far(res, length(l - vec3(0, .07*s, 0)) - .155*s, .04)) continue; l.xz = turn(l.xz, B.w); l /= s; vec3 m = vec3(abs(l.x), l.yz); float pace = gT*3.6 + float(i)*2.;
    float d = sdCapsule(l, vec3(0, .088, -.045), vec3(0, .084, .040), .0400, .0340); d = smin(d, sdCapsule(l, vec3(0, .092, .045), vec3(0, .094 + .008*sin(gT*.5 + float(i)), .100), .0250, .0180), .015); vec3 H = vec3(0, .094 + .008*sin(gT*.5 + float(i)), .108); d = smin(d, sdCapsule(l, H, H + vec3(0, -.010, .030), .0190, .0110), .006); d = min(d, length(m - H - vec3(.013, .017, -.004)) - .0065);
    for (int k = 0; k < 2; k++){ float z = k == 0 ? .042 : -.052, a = .016*sin(pace + float(k)*1.6 + (l.x > 0. ? 0. : 3.1)); d = smin(d, sdCapsule(m, vec3(.021, .070, z), vec3(.022, .012, z + a), .0170, .0130), .008); } put(res, d*.96*s, M_BEAR, 0.); put(res, (length(l - H - vec3(0, -.008, .041)) - .0052)*s, M_BARREL, 9.); }
}
void person(inout vec3 res, vec3 v, float s, float f, float swing, float hat){
  v /= s; vec3 m = vec3(abs(v.x), v.yz); float g = v.x > 0. ? 1. : -1., d = sdCapsule(m, vec3(.010, .058, 0), vec3(.011, .008, g*swing), .0105, .0095); d = min(d, sdCapsule(v, vec3(0, .066, 0), vec3(0, .096, .003), .0205, .0170)); d = min(d, sdCapsule(m, vec3(.020, .098, 0), vec3(.030, .070, .018 - g*swing), .0085, .0070)); put(res, d*s, M_PEOPLE, f);
  vec3 h = v - vec3(0, .130, .003); put(res, (length(h) - .0160)*s, M_PEOPLE, 20.); if (hat > .5) put(res, min(sdCyl(h - vec3(0, .009, 0), .0290, .0025, .001), length((h - vec3(0, .012, 0))*vec3(1., .9, 1.)) - .0150)*s, M_PEOPLE, 21.); else put(res, max(length(h - vec3(0, .003, -.002)) - .0180, -h.y + .004)*s, M_PEOPLE, 22. + f);
}
void sled(inout vec3 res, vec3 q){
  if (gSled < .05 || far(res, sdBox(q - vec3(TRACK.x, .06, TRACK.y), vec3(.92, .12, .84)), .04)) return;
  for (int i = 0; i < 4; i++){ own(res, O_SLED_DOG, float(i)); vec4 F = DOG(i); vec3 l = q - F.xyz; float s = .80*gSled; if (far(res, length(l - vec3(0, .05, 0)) - .085, .03)) continue; l.xz = turn(l.xz, F.w); l /= s; vec3 m = vec3(abs(l.x), l.yz); float d = sdCapsule(l, vec3(0, .064, -.030), vec3(0, .066, .028), .0170, .0180), run = gT*8. + float(i)*2.; d = min(d, sdCapsule(l, vec3(0, .070, .034), vec3(0, .090, .054), .0120, .0120)); d = min(d, sdCapsule(l, vec3(0, .092, .056), vec3(0, .086, .078), .0110, .0065)); d = min(d, sdCapsule(m, vec3(.007, .100, .054), vec3(.009, .114, .052), .0050, .0025)); d = min(d, sdCapsule(l, vec3(0, .074, -.044), vec3(0, .104, -.052), .0075, .0065));
    for (int k = 0; k < 2; k++){ float z = k == 0 ? .026 : -.030; d = min(d, sdCapsule(m, vec3(.010, .058, z), vec3(.010, .006, z + .020*sin(run + float(k)*2.4 + (l.x > 0. ? 0. : .8))), .0070, .0055)); } put(res, d*s, M_DOG, float(i)); }
  own(res, O_PERSON, 5.); vec4 F = DOG(4); vec3 l = q - F.xyz; if (far(res, length(l - vec3(0, .08, 0)) - .17, .04)) return; l.xz = turn(l.xz, F.w); l /= gSled; put(res, min(sdBox(vec3(abs(l.x) - .030, l.y - .006, l.z - .01), vec3(.0055, .0055, .115)), sdBox(l - vec3(0, .030, .015), vec3(.034, .006, .080)))*gSled, M_SLED, 0.); put(res, (sdBox(l - vec3(0, .052, .035), vec3(.026, .016, .050)) - .004)*gSled, M_SLED, 1.); person(res, l - vec3(0, .008, -.085), gSled, 5., 0., 0.); 
}
void folk(inout vec3 res, vec3 q){
  float s = 1.05*smoothstep(6.6, 7.4, gHour)*(1. - smoothstep(20.6, 21.4, gHour))*smoothstep(.02, .06, gAge)*(1. - smoothstep(.2, .6, gFall)); if (s > .05 && !far(res, sdBox(q - vec3(.21, .34, .10), vec3(1.0, .20, .26)), .04)) for (int i = 0; i < 5; i++){ own(res, O_PERSON, float(i)); vec4 F = MAN(i); vec3 v = q - F.xyz; if (far(res, length(v - vec3(0, .08, 0)) - .11, .04)) continue; v.xz = turn(v.xz, F.w); person(res, v, s, float(i), .012*sin(gT*3. + float(i)*2.), 0.); }
  if (gHaul > .02 && gAge > .3) for (int i = 0; i < 5; i++){ own(res, O_WALRUS, float(i)); vec4 F = SEAL(i); float z = 1.05*gHaul*(1. - .12*float(i % 2)); vec3 l = q - F.xyz; if (far(res, length(l - vec3(0, .04, 0)) - .15*z, .04)) continue; l.xz = turn(l.xz, F.w); l /= z; float up = .012*sin(gT*.6 + float(i)*2.), d = sdCapsule(l, vec3(0, .034, .010), vec3(0, .016, -.090), .0400, .0150); d = smin(d, sdCapsule(l, vec3(0, .042, .020), vec3(0, .082 + up, .062), .0330, .0230), .02); vec3 m = vec3(abs(l.x), l.yz); d = min(d, sdCapsule(m, vec3(.030, .020, .030), vec3(.058, .006, .046), .0095, .0060)); put(res, d*z, M_SEAL, 0.); put(res, sdCapsule(m, vec3(.009, .072 + up, .082), vec3(.011, .034 + up, .090), .0050, .0030)*z, M_SEAL, 1.); }
  float n = 1.45*gHaul*smoothstep(.2, .3, gAge); if (n > .05 && gCoarse < .5) for (int i = 0; i < 3; i++){ own(res, O_NARWHAL, float(i)); vec4 F = WHALE(i); vec3 l = q - F.xyz; if (far(res, length(l) - .36, .04)) continue; l.xz = turn(l.xz, F.w); float d = cos(gT*.95 + float(i)*2.3); l.yz = turn(l.yz, .32*d); l /= n; put(res, (length(l*vec3(1.55, 1.65, .55)) - .064)*.60*n, M_WHALE, 0.); put(res, sdCapsule(l, vec3(0, .008, .100), vec3(0, .020, .235), .0055, .0025)*n, M_WHALE, 1.); }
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
  floes(res, q); bergs(res, q);
  float b = (q.y - max(gGround, TIDE) - .24)*gSteep;        // everything small and low
  if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); } else { bears(res, q); sled(res, q); folk(res, q); }
  station(res, q); ship(res, q);
  if (gBall.w > .004 && gCoarse < .5){ own(res, O_BALLOON, 0.); vec3 l = q - gBall.xyz; if (!far(res, length(l + vec3(0, .06, 0)) - .20, .05)){ put(res, length(l) - gBall.w, M_BALLOON, 0.); put(res, min(sdCapsule(l, vec3(0), vec3(0, -.17, 0), .0040, .0040), sdBox(l - vec3(0, -.18, 0), vec3(.013))), M_BARREL, 2.); } }
  b = 1.55 - q.y; if (b > min(.15, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); } else { if (gMoon.w > .03){ own(res, O_MOON, 0.); put(res, length(q - gMoon.xyz) - .20*gMoon.w, M_MOON, 0.); } clouds(res, p); }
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
  vec3 day = mix(vec3(.76, .84, .88), vec3(.24, .50, .76), smoothstep(-.25, .45, rd.y)), dusk = mix(vec3(1., .56, .40), vec3(.36, .36, .62), smoothstep(-.2, .30, rd.y)), night = mix(vec3(.040, .080, .130), vec3(.010, .020, .062), smoothstep(-.2, .4, rd.y));
  vec3 c = mix(mix(day, dusk, .85*gLow*smoothstep(-.3, 0., gUp)), night, smoothstep(.25, 1., gNight)); return mix(c, mix(vec3(.70, .74, .78), vec3(.085, .105, .145), gNight), .75*gFall) + vec3(.01, .10, .06)*gAurora*smoothstep(-.3, .3, rd.y)*.35;
}
vec3 skyLight(){ return mix(mix(vec3(.36, .46, .60), vec3(.40, .36, .46), .6*gLow), vec3(.060, .092, .180), gNight) + vec3(.015, .110, .070)*gAurora*.55; }
float lampsOn(){ return smoothstep(.25, .75, gNight)*smoothstep(.8, 1., gBuilt); }

struct Surf { vec3 col, glow; float spec, gloss; };
void landColor(vec3 p, vec3 n, vec3 q, inout Surf s){
  float nz = noise(q.xz*9.)*.6 + noise(q.xz*37.)*.4, r = length(q.xz), h = ground(q.xz), a = atan(q.z, q.x);
  if (r > SEA_R - .02 && n.y < .6){ float y = h - p.y, k = p.y*26. + .8*sin(a*3.) + .6*noise(vec2(a*6., p.y*5.)); vec3 ice = mix(vec3(.20, .46, .60), vec3(.52, .72, .82), h11(floor(k) + 2.))*(.85 + .3*noise(vec2(a*24., p.y*30.))); s.col = mix(vec3(.66, .73, .80), mix(ice, vec3(.17, .16, .17)*(.7 + .6*nz), smoothstep(-.30, -.42, p.y + .05*sin(a*5.))), smoothstep(.03, .10, y)); s.spec = .3; return; }
  vec3 rock = mix(vec3(.13, .125, .135), vec3(.32, .30, .295), noise(vec2(p.y*24. + 2.*nz, q.x*4. + q.z*3.)))*(.7 + .6*nz), moss = mix(vec3(.17, .16, .075), vec3(.34, .25, .09), noise(q.xz*13.)); vec3 bare = mix(moss*(.7 + .6*nz), rock, max(max(smoothstep(.82, .70, n.y + .2*(nz - .5)), smoothstep(.10, .03, h)), smoothstep(.38, .55, h + .1*(nz - .5))));
  float high = smoothstep(.42, .75, h), crag = noise(vec2(q.x*5. + 2.*nz, q.z*5. - p.y*3.)), snow = smoothstep(.50, .70, n.y + .34*(nz - .5) + .10*high - .42*smoothstep(.30, .55, h)*smoothstep(.46, .66, crag))*mix(smoothstep(.52, .40, noise(q.xz*1.9 + 3.)*.7 + nz*.3), 1., max(smoothstep(.3, .95, gSnow), high));
  vec3 white = mix(vec3(.66, .73, .83), vec3(.74, .79, .86), nz)*(.94 + .10*sin(q.x*17. + 6.*noise(q.xz*3.) + q.z*31.)*.5); vec2 e = turn(q.xz - BASE, LINE); float d = max(abs(e.x - .3) - 1.05, abs(e.y - .42) - .17); white *= 1. - .20*smoothstep(.10, -.08, d + .10*(noise(q.xz*22.) - .5))*smoothstep(.3, .8, gBuilt); 
  s.col = mix(bare, white, snow); s.spec = .16*snow; s.gloss = 14.; float spark = step(.985, h21(floor(q.xz*190.)))*snow; s.glow = gLCol*gSun*spark*.35*max(gL.y, 0.);
}
// Paint belongs to the thing it is on: patterns are drawn in the coordinates of what moves, not of the ground under it.
vec3 body(float id, float k, vec3 q){
  if (k == M_BEAR){ vec4 F = BEAR(0); for (int i = 1; i < 3; i++){ vec4 G = BEAR(i); if (length(q - G.xyz) < length(q - F.xyz)) F = G; } q -= F.xyz; q.xz = turn(q.xz, F.w); }
  if (k == M_WHALE){ int j = 0; for (int i = 1; i < 3; i++) if (length(q - WHALE(i).xyz) < length(q - WHALE(j).xyz)) j = i; q -= WHALE(j).xyz; q.xz = turn(q.xz, WHALE(j).w); q.yz = turn(q.yz, .32*cos(gT*.95 + float(j)*2.3)); }
  if (k == M_SHIP){ q -= gShip.xyz; q.xz = turn(q.xz, gShip.w); }
  if (k == M_BERG) q.y -= id < .5 ? gBerg.x : gBerg.z;
  return q;
}
Surf surface(vec4 hit, vec3 p, vec3 n){
  Surf s = Surf(vec3(.4), vec3(0), .1, 20.); vec3 q = loc(p), m = loc(n); float id = hit.z, k = hit.y; vec3 bq = body(id, k, q); float nz = noise(bq.xz*23. + bq.y*19.)*.6 + noise(bq.xy*61. + bq.z*47.)*.4, on = lampsOn();
  if (k == M_LAND) landColor(p, n, q, s);
  else if (k == M_WATER) s.col = mix(vec3(.02, .13, .19), vec3(.62, .72, .80), gIce);
  else if (k == M_BERG){ float y = bq.y - TIDE; vec3 blue = mix(vec3(.16, .52, .70), vec3(.46, .74, .86), smoothstep(-.02, .22, y + .05*nz)); s.col = mix(blue, vec3(.74, .82, .89), smoothstep(.10, .55, n.y + .3*(nz - .5) + .25*smoothstep(.15, .4, y))); s.col *= .90 + .14*sin(y*60. + 5.*noise(q.xz*4.)); s.spec = .5; s.gloss = 30.; s.glow = blue*skyLight()*.22; }
  else if (k == M_FLOE) s.col = n.y > .5 ? mix(vec3(.62, .72, .80), vec3(.76, .82, .88), nz) : vec3(.26, .58, .70);
  else if (k == M_POD){
    vec3 l = q - vec3(BASE.x, gBase.x, BASE.y); l.xz = turn(l.xz, LINE); vec3 t = m; t.xz = turn(m.xz, LINE); vec3 v = l - vec3(id*.46, .185, 0); bool red = abs(id) < .5; s.col = red ? vec3(.68, .060, .035) : id > 4.5 ? vec3(.52, .54, .56) : vec3(.050, .165, .400); s.spec = .5; s.gloss = 30.;
    if (id < 4.5){ s.col = mix(s.col, vec3(.78, .80, .82), step(abs(v.y + (red ? .035 : .040)), .0055)); if (abs(t.z) > .45 || abs(t.x) > .7){ float u = abs(t.z) > .45 ? v.x : v.z, y = v.y - (red ? .055 : .004), c = red ? .078 : .066, x = u - c*clamp(floor(u/c + .5), -1., 1.), w = max(abs(x) - (red ? .027 : .020), abs(y) - (red ? .036 : .015)); s.col = mix(s.col, vec3(.05, .08, .11), step(w, 0.)); s.glow = vec3(1., .66, .30)*step(w, 0.)*on*1.35*step(.18, h21(vec2(floor(u/c + .5), id + 3.*sign(t.z)))); if (red && t.z > .5 && abs(v.x) < .026 && v.y < .012 && v.y > -.055){ s.col = vec3(.72, .74, .76); s.glow = vec3(0); } } }
  }
  else if (k == M_LEG) s = Surf(id > 1.5 ? vec3(.74, .76, .78) : id > .5 ? vec3(.40, .41, .42)*(.6 + .6*step(.4, fract(q.y*38.))) : vec3(.20, .21, .23), vec3(0), .5, 30.);
  else if (k == M_DOME){ vec3 l = normalize(q - vec3(DOME.x, gBase.y + .275, DOME.y)); vec2 g = vec2(atan(l.z, l.x)*2.86, asin(clamp(l.y, -1., 1.))*4.); g.x += .5*mod(floor(g.y), 2.); vec2 f = fract(g); float e = min(min(f.y, 1. - f.y), abs(abs(f.x - .5) - .5*(1. - f.y))); s.col = mix(vec3(.46, .50, .54), vec3(.82, .84, .86), smoothstep(.02, .06, e)); s.spec = .3; s.glow = vec3(1., .75, .45)*.10*on; }
  else if (k == M_VANE){ s.col = vec3(.80, .82, .84); s.spec = .3; if (id < .5){ float r = 1e3; for (int i = 0; i < 2; i++){ vec2 at = MILL[i]; r = min(r, abs(length(q - vec3(at.x, ground(at) + .61, at.y)) - .19)); } s.col = mix(s.col, vec3(.72, .10, .05), step(r, .016)); } }
  else if (k == M_IGLOO){ vec3 l = q - vec3(IGLOO.x, gBase.z, IGLOO.y); l.xz = turn(l.xz, -.5); float y = l.y*22., a = atan(l.z, l.x)*4. + .5*mod(floor(y), 2.); vec2 f = abs(vec2(fract(a), fract(y)) - .5); float line = smoothstep(.40, .47, max(f.x, f.y)); bool in_ = l.z > .1 && length(l.xy - vec2(0, .008)) < .052; s.col = vec3(.70, .77, .85)*(1. - .28*line)*(.92 + .12*nz); s.glow = vec3(1., .58, .24)*on*(in_ ? .9 : .10 + .22*line); }
  else if (k == M_SHIP){ vec3 l = q - gShip.xyz; l.xz = turn(l.xz, gShip.w); l /= 1.12; vec3 t = m; t.xz = turn(m.xz, gShip.w); s.spec = .4; s.gloss = 30.; if (id < .5) s.col = abs(t.y) > .7 ? vec3(.24, .32, .26) : l.y > .070 ? vec3(.80) : l.y < -.012 ? vec3(.10, .035, .03) : vec3(.64, .055, .030); else if (id < 1.5){ s.col = vec3(.82, .83, .82); float u = abs(t.x) > .5 ? l.z : l.x; bool top = l.y > .20; float w = top ? max(abs(l.y - .240) - .013, abs(fract(u*30.) - .5) - .40) : max(abs(fract(l.y*16. - .05) - .5)*.0625 - .011, abs(fract(u*19.) - .5) - .24); if (abs(t.y) < .5){ s.col = mix(s.col, vec3(.05, .07, .09), step(w, 0.)); s.glow = vec3(1., .70, .36)*step(w, 0.)*smoothstep(.3, .7, gNight); } } else if (id < 2.5) s.col = abs(l.y - .245) < .016 ? vec3(.82) : vec3(.10, .20, .42); else if (id < 3.5){ float r = length(l.xz - vec2(0, -.345)); s.col = mix(vec3(.12, .20, .16), vec3(.85, .80, .20), step(abs(r - .058), .006) + step(max(abs(abs(l.x) - .018) - .005, abs(l.z + .345) - .026), 0.) + step(max(abs(l.x) - .018, abs(l.z + .345) - .005), 0.)); } else s.col = vec3(.82, .55, .08); }
  else if (k == M_BEAR) s.col = mix(vec3(.66, .60, .47), vec3(.82, .77, .66), nz);
  else if (k == M_DOG) s.col = mix(id < 1. ? vec3(.12, .12, .14) : id < 2. ? vec3(.34, .20, .11) : id < 3. ? vec3(.30, .31, .34) : vec3(.08), vec3(.80), step(n.y, -.15));
  else if (k == M_PEOPLE){ float f = mod(id, 7.); s.col = id > 21.5 ? (f < 3. ? vec3(.80, .26, .03) : vec3(.10, .20, .42)) : id > 19.5 ? vec3(.70, .47, .35) : f < 2. ? vec3(.80, .22, .03) : f < 3. ? vec3(.08, .22, .50) : f < 4. ? vec3(.82, .56, .06) : f < 5. ? vec3(.72, .07, .06) : vec3(.10, .36, .26); }
  else if (k == M_SEAL) s.col = id > .5 ? vec3(.82, .78, .66) : mix(vec3(.24, .125, .080), vec3(.40, .235, .160), nz);
  else if (k == M_WHALE) s.col = id > .5 ? vec3(.78, .74, .64) : mix(vec3(.16, .18, .20), vec3(.50, .54, .56), smoothstep(.40, .62, noise(bq.xz*52.)));
  else if (k == M_SLED) s.col = id > .5 ? vec3(.12, .30, .22) : vec3(.42, .26, .13);
  else if (k == M_BARREL) s = Surf(id > 8.5 ? vec3(.02) : mod(id, 3.) < 1. ? vec3(.62, .08, .05) : mod(id, 3.) < 2. ? vec3(.08, .22, .46) : vec3(.72, .48, .06), vec3(0), .3, 30.);
  else if (k == M_BALLOON){ s.col = vec3(.84, .80, .74); s.spec = .4; }
  else if (k == M_LAMP){ s.col = vec3(.4, .05, .03); s.glow = vec3(1., .10, .05)*(.3 + 3.*step(.62, fract(gT*.45 + .5*id)))*smoothstep(.1, .6, gNight); }
  else if (k == M_MOON){ vec3 l = (q - gMoon.xyz)/.20; float sea = noise(l.xy*2.6 + 4.)*.65 + noise(l.xy*6.)*.35; s.col = vec3(.8); s.glow = vec3(.95, .93, .82)*mix(1.25, .70, smoothstep(.42, .66, sea))*gMoon.w; }
  else if (k == M_CLOUD) s.col = vec3(.74, .77, .81);
  else if (k == M_PLINTH){ float a = atan(p.z, p.x), brass = smoothstep(.022, .018, abs(p.y + .60))*step(3.2, length(p.xz)); s.col = mix(vec3(.105, .058, .032)*(.65 + .7*noise(vec2(a*5., p.y*60.))), vec3(.62, .42, .15), brass); s.spec = mix(.25, .9, brass); s.gloss = 40.; }
  if (k == M_POD || k == M_BARREL || k == M_SHIP && gFall > .5){ float w = smoothstep(.35, .75, n.y + .35*(nz - .5))*smoothstep(.5, 1., gSnow)*(k == M_POD ? .85 : .7); if (id < 8.5) s.col = mix(s.col, vec3(.68, .74, .82), w); }
  return s;
}

void lamp(inout vec3 lit, vec3 q, vec3 m, vec3 at, vec3 tone, float reach){ vec3 d = at - q; float r = dot(d, d); lit += tone*(.35 + .65*max(dot(m, d)*inversesqrt(r), 0.))/(r + .015)*smoothstep(reach, reach*.2, sqrt(r)); }
vec3 localLight(vec3 p, vec3 n){                                                             // the station's floodlights, the igloo, the aurora on the snow
  float on = lampsOn(); vec3 q = loc(p), m = loc(n), lit = vec3(0);
  if (on > .01) for (int i = 0; i < 4; i++){ vec2 v = vec2(-.46 + .46*float(i), .19), c = BASE + turn(v, -LINE); lamp(lit, q, m, vec3(c.x, gBase.x + .20, c.y), vec3(1., .64, .30)*.034*on, 1.3); }
  if (on*gIgloo > .01) lamp(lit, q, m, vec3(IGLOO.x + .16, gBase.z + .06, IGLOO.y + .30), vec3(1., .56, .22)*.022*gIgloo*on, .9);
  if (gAurora > .01){ float w = -.35 + .38*sin(q.x*1.5 + gT*.22) + .13*sin(q.x*3.7 - gT*.31), d = (q.z - w)/.8; lit += vec3(.03, .22, .13)*gAurora*exp(-d*d)*max(m.y, 0.)*.8; }
  return lit;
}
vec3 shadeSolid(vec3 rd, vec4 hit, vec3 p, vec3 n){
  Surf s = surface(hit, p, n); float ndl = max(dot(n, gL), 0.), sh = gSun, ao = gAO; if (hit.y == M_CLOUD) ndl = .4 + .5*ndl;
  vec3 local = localLight(p, n), lit = gLCol*ndl*sh + skyLight()*(.65 + .35*n.y)*ao*.95 + gLCol*vec3(.72, .80, .92)*.20*max(.4 - .5*n.y, 0.)*ao + local*ao;
  return s.col*lit + (gLCol*sh + .5*local)*s.spec*pow(max(dot(n, normalize(gL - rd)), 0.), s.gloss) + s.glow;
}
// How far a point is from the nearest crack in the sea ice.
float crack(vec2 q){
  vec2 g = q*2.1 + .25*vec2(noise(q*3.), noise(q*3. + 9.)), c = floor(g), f = g - c; float a = 9., b = 9.; for (int i = 0; i < 9; i++){ vec2 o = vec2(i % 3 - 1, i/3 - 1); float d = length(o + .15 + .7*h22(c + o + 3.) - f); if (d < a){ b = a; a = d; } else b = min(b, d); } return b - a;
}
// The sea. It asks map() nothing: the bed is ground(). In winter it is a sheet of ice, in spring a sheet in pieces.
vec3 shadeWater(vec3 rd, vec3 p, out vec3 n){
  vec3 q = loc(p); vec2 w = p.xz*19.; float dep = max(TIDE - ground(q.xz), 0.), k = crack(q.xz), ice = smoothstep(0., .05, k - mix(.80, .012, sqrt(gIce)))*smoothstep(0., .05, gIce);
  n = normalize(vec3(0, 1, 0) + (1. - ice)*.026*vec3(sin(w.x + .6*w.y + gT*1.3) + sin(w.y*1.7 - gT), 0, cos(w.y - .5*w.x + gT*1.1) + sin(w.x*1.9 + gT*.8)));
  if (length(p.xz) > SEA_R - .01 && p.y < TIDE - .004){ n = normalize(vec3(p.x, 0, p.z)); ice *= step(-.035, p.y); }
  vec3 sun = gLCol*gSun*max(dot(n, gL), 0.), amb = skyLight(), local = localLight(p, vec3(0, 1, 0)); float nz = noise(q.xz*9.)*.6 + noise(q.xz*31.)*.4;
  vec3 col = mix(vec3(.36, .36, .33)*(sun + amb), vec3(.012, .115, .165)*(sun + amb*1.5), 1. - exp(-dep*13.)); float fr = .04 + .90*pow(1. - max(dot(n, -rd), 0.), 5.); col = mix(col, backdrop(reflect(rd, n)), fr); if (gAurora > .01) col += vec3(.03, .30, .17)*gAurora*exp(-pow((q.z - .9 - .3*sin(q.x*1.5 + gT*.22))/.7, 2.))*(.25 + .4*noise(vec2(q.x*13., q.z*3. + gT*.2)));
  col += gLCol*gSun*pow(max(dot(n, normalize(gL - rd)), 0.), 160.)*1.4 + local*.12; col = mix(col, vec3(.62, .80, .86)*(sun + amb), .7*smoothstep(.022, .0, dep));
  vec3 sheet = mix(vec3(.50, .64, .74), vec3(.74, .80, .87), smoothstep(.35, .65, nz + .25*noise(q.xz*2.))); sheet *= 1. - .45*smoothstep(.030, .008, k)*smoothstep(.5, 1., gIce); vec2 e = (q.xz - TRACK)/vec2(1.12, 1.); if (gSled > .1) sheet *= 1. - .22*gSled*smoothstep(.022, .010, abs(abs(length(e) - .74) - .028)); return mix(col, sheet*(sun*.95 + amb + local) + gLCol*gSun*.10*pow(max(dot(n, normalize(gL - rd)), 0.), 20.), ice);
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
vec3 aurora(vec3 ro, vec3 rd, vec2 lim, float tHit, float jitter){
  vec3 sum = vec3(0), o = loc(ro), v = loc(rd); float y0 = (1.10 - o.y)/v.y, y1 = (2.45 - o.y)/v.y, t0 = max(lim.x, min(y0, y1)), t1 = min(min(lim.y, max(y0, y1)), tHit); if (t1 <= t0) return sum;
  const int N = 22; float dt = (t1 - t0)/float(N);
  for (int i = 0; i < N; i++){
    vec3 q = o + v*(t0 + dt*(float(i) + jitter)); float h = (q.y - 1.10)/1.35, path = -.95 + .42*sin(q.x*1.35 + gT*.20) + .15*sin(q.x*3.5 - gT*.29), a = (q.z - path)/.13, b = (q.z - path - .85 - .25*sin(q.x*1.1 - gT*.13))/.10;
    float ray = .40 + .60*pow(.5 + .5*sin(q.x*19. + 2.*sin(q.x*5. + gT*.5)), 2.), dens = (exp(-a*a) + .55*exp(-b*b))*ray*smoothstep(0., .10, h)*pow(1. - clamp(h, 0., 1.), 1.3)*smoothstep(3.1, 2.0, length(q.xz));
    sum += dens*mix(vec3(.08, 1., .50), vec3(.55, .18, .95), smoothstep(.15, .75, h));
  }
  return sum*dt*2.3;
}
vec3 air(vec3 col, vec3 ro, vec3 rd, vec3 right, vec2 lim, float tHit, float jitter){
  if (gAurora > .01 && lim.y > lim.x) col += aurora(ro, rd, lim, tHit, jitter)*gAurora;
  vec3 tone = gLCol*.5 + skyLight()*.9; if (gShipT.w > .5) for (int i = 0; i < 7; i++){ float k = fract(gT*.12 + float(i)/7.); vec2 f = turn(vec2(0, -.17), -gShip.w); puff(col, ro, rd, tHit, vec3(gShip.x + f.x + .22*k, gShip.y + .34 + .35*k, gShip.z + f.y), .02 + .08*k, tone*.75, .35*gShipT.w*(1. - k)*smoothstep(0., .1, k)); }
  if (gHaul > .1) for (int i = 0; i < 3; i++){ vec4 W = WHALE(i); float d = sin(gT*.95 + float(i)*2.3), k = clamp((d - .55)/.45, 0., 1.); if (cos(gT*.95 + float(i)*2.3) > 0.) puff(col, ro, rd, tHit, W.xyz + vec3(0, .06 + .08*k, 0), .02 + .04*k, vec3(.9, .95, 1.)*(gLCol*.6 + skyLight()), .6*gHaul*k*(1. - k)*4.); }
  if (gFall > .3) for (int i = 0; i < 9; i++){ float f = float(i), k = fract(gT*.10 + f*.113); puff(col, ro, rd, tHit, vec3(mix(-2.6, 2.6, k), .42 + .30*h11(f), -1.4 + 3.2*h11(f + 4.)), .40, tone, .20*(gFall - .3)*smoothstep(0., .2, k)*smoothstep(1., .8, k)); }
  float on = lampsOn(); if (on > .01){ for (int i = 0; i < 4; i++){ vec2 c = BASE + turn(vec2(-.46 + .46*float(i), .17), -LINE); halo(col, ro, rd, tHit, vec3(c.x, gBase.x + .20, c.y), vec3(1., .64, .30)*.0007*on, .006); } if (gIgloo > .1) halo(col, ro, rd, tHit, vec3(IGLOO.x + .10, gBase.z + .05, IGLOO.y + .18), vec3(1., .56, .22)*.0007*gIgloo*on, .005); }
  halo(col, ro, rd, tHit, gMoon.xyz, vec3(.46, .52, .70)*.008*gMoon.w, .08); return col;
}

// ---- Safety view -----------------------------------------------------------
// f(p) claims a ball of radius f(p) around p is empty. So for any solid point q, f(p) <= |p - q| must hold. A quarter of
// the samples test the land, a quarter the floes and what is low, a quarter the built and moving things, a quarter the sea.
// Returns the violation, 0 if safe, -1 if no sample.
float safetyTest(vec2 px, float seed){
  int kind = int(mod(px.x, 4.)); gSea = kind == 3 ? 1. : 0.;
  for (int i = 0; i < 8; i++){
    vec3 a = h33(vec3(px, seed + float(i)*13.)); float r = 3.05*sqrt(a.x), g = a.y*TAU; vec3 q = vec3(r*cos(g), 0., r*sin(g)); q.y = kind == 3 ? TIDE - .08*a.z : kind == 1 ? max(ground(q.xz), -.02) + .30*a.z*a.z : ground(q.xz) - .05*a.z;
    if (kind == 2){
      int k = int(a.x*39.99); vec3 c = k < 5 ? DOG(k).xyz + vec3(0, .06, 0) : k < 8 ? BEAR(k - 5).xyz + vec3(0, .08, 0) : k < 13 ? MAN(k - 8).xyz + vec3(0, .07, 0) : k < 16 ? WHALE(k - 13).xyz : k < 21 ? SEAL(k - 16).xyz + vec3(0, .04, 0) : k < 25 ? vec3(BASE.x + .46*float(k - 22), gBase.x + .2, BASE.y) : k < 27 ? vec3(DOME.x, gBase.y + .2, DOME.y) : k < 29 ? vec3(MILL[k - 27].x, ground(MILL[k - 27]) + .5, MILL[k - 27].y) : k < 31 ? vec3(IGLOO.x, gBase.z + .08, IGLOO.y) : k < 34 ? gShip.xyz + vec3(0, .15, 0) : k < 36 ? vec3(1.92, .1, 1.72) : k < 38 ? vec3(-.62, .1, 2.52) : k == 38 ? gBall.xyz : gMoon.xyz;
      q = c + (h33(vec3(px + 7., seed + float(i)*5.)) - .5)*(k > 30 && k < 38 ? vec3(1., .8, 1.) : vec3(.6, .5, .6));
    }
    vec3 p = wor(q); if (kind == 2 && q.y < ground(q.xz) + .012 || map(p).x > 0.) continue;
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
vec3 cameraTarget(float dist){ return mix(gLook, vec3(0, .45, 0), smoothstep(4.6, 7.6, dist)); }   // closer means closer to the story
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
