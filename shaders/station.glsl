// Dioramarch, twenty-third scene: a ring turning above a planet.
// One 4D signed distance field, f(x, y, z, t). Like the others it is a complete file:
// paste it into Shadertoy's Image tab.
//
// The land is the top of a planet, and one day is one orbit: the sun rises, crosses and sets, and the cities light up.
// Everything on the station is written in the station's own frame: its axis is y, the ring turns, the hub does not.
// Glows, the aurora, engines and shooting stars are drawn after the march.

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
#define M_RING     3.
#define M_PANEL    4.
#define M_TRUSS    5.
#define M_DOME     6.
#define M_SHIP     7.
#define M_SUIT     8.
#define M_ARM      9.
#define M_ROCK     10.
#define M_MOON     11.
#define M_PLINTH   12.
#define M_SAT      13.
#define M_FOIL     14.
#define M_HULL     15.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_RING       1.
#define O_HUB        2.
#define O_PANEL      3.
#define O_SHUTTLE    4.
#define O_ASTRONAUT  5.
#define O_ARM        6.
#define O_ASTEROID   7.
#define O_SATELLITE  8.
#define O_MOON       9.
#define O_FREIGHTER  10.

// ---- Layout ----------------------------------------------------------------
// Local axes: x to the right, z towards the opening camera.
const vec2  D = vec2(.58104, .81388), R = vec2(.81388, -.58104);
vec3 loc(vec3 p){ return vec3(dot(p.xz, R), p.y, dot(p.xz, D)); }
vec3 wor(vec3 q){ vec2 w = q.x*R + q.z*D; return vec3(w.x, q.y, w.y); }
const float SEA_R   = 3.1;
const float TABLE_Y = -0.78;
const float BOUND_R = 3.35;
const float BOUND_Y = 2.75;
const vec3  HUB   = vec3(0., 1.10, -.05);         // the middle of the station
const float TILT  = .30;                         // it leans towards the opening camera
const float RING  = 1.18;                        // radius of the ring
const float TUBE  = .105;                        // and of its tube
const float CAP   = 5.9;                         // radius of the planet
const float STEEP = .85;                         // ground() is never steeper than .61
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
float gNight, gRain, gFall, gRing, gHub, gPanel, gGreen, gParty, gSwarm, gAurora, gFlare, gLamp, gSpin, gFace, gSea;
vec3  gL, gLCol, gLook;
vec4  gVisit[4], gRock[6];                       // ships: place and size, in the station's frame. Rocks: place and size
vec4  gMoon, gDock, gSuit, gComet;               // gDock: headings of the four ships. gSuit: astronauts' size, arm, freighter's light, new wing

float hill(vec2 q, vec2 c, float k){ q -= c; return exp(-dot(q, q)*k); }
float cone(vec2 q, vec2 c, float k, float w){ q -= c; float r = dot(q, q); return exp(-k*r/(sqrt(r) + w)); }
float span(float x, float a, float b, float c, float d){ return smoothstep(a, b, x)*(1. - smoothstep(c, d, x)); }
float ground(vec2 q){ return -.42 + sqrt(CAP*CAP - min(dot(q, q), 12.)) - CAP + .80; }
// Into the station's frame and back.
vec3 aboard(vec3 q){ q -= HUB; q.yz = turn(q.yz, TILT); return q; }
vec3 outside(vec3 l){ l.yz = turn(l.yz, -TILT); return l + HUB; }

void setClock(float t, float age, float day){
  gT = t; gAge = age; gS = fract(age); gHour = fract(day)*24.;
  float A = age, a = (gHour - 6.)/12.*PI, up = sin(a), e = up; bool isDay = up > 0.; gNight = 1. - smoothstep(-.2, .22, e); up = abs(up); if (!isDay) a -= PI;
  float s = gS;
  gRain = 0.; gFall = 0.;
  gHub    = smoothstep(.0, .10, age); gPanel = smoothstep(.14, .30, age); gRing = clamp((age - .24)/.56, 0., 1.)*1.002; gGreen = smoothstep(.80, 1.05, age);
  gSpin   = t*.085; gParty = pulse(s, .825, .840, .885, .900)*gNight*step(.8, age);
  gSwarm  = pulse(s, .40, .43, .53, .56); gAurora = pulse(s, .60, .66, .78, .84)*smoothstep(.3, .9, gNight); gFlare = pulse(s, .60, .66, .74, .80);
  gLamp   = smoothstep(.15, .65, gNight);
  gMoon   = vec4(1.75*cos(a)*.9 + .9, 2.02 + .16*sin(a), -1.75, 1.);
  // Down here the sun is never quite gone: at night the planet's far edge and the moon still give a little blue.
  gL = isDay ? normalize(vec3(-cos(a)*1.05, .30 + up*.80, .62)) : normalize(vec3(.75, .95, .35)); gL = wor(gL);
  gLCol = isDay ? mix(vec3(1., .52, .26), vec3(1., .96, .90), smoothstep(.05, .45, up))*1.75*smoothstep(0., .16, up) : vec3(.36, .48, .86)*.62*smoothstep(0., .25, up);
  gFace = -cos(a)*(isDay ? smoothstep(0., .6, up) : 0.);                                                  // the panels follow the sun

  // Two shuttles come and go, a freighter brings the parts, a satellite passes.
  for (int i = 0; i < 2; i++){ float f = float(i), k = fract(t*.021 + .5*f), in_ = smoothstep(.0, .36, k), out_ = smoothstep(.62, 1., k), w = 1. - in_ + out_, sd = i == 0 ? 1. : -1.; vec3 far_ = vec3(sd*(1.9 - .5*f), -.15 + .85*out_, k < .5 ? 1.7 : -1.4); gVisit[i] = vec4(mix(vec3(0, (i == 0 ? .50 : -.62), 0), far_ + vec3(0, i == 0 ? .5 : -.35, 0), w*w), smoothstep(0., .05, k)*smoothstep(1., .95, k)*smoothstep(.10, .16, age)); }
  float haul = max(span(age, .10, .16, .76, .84), pulse(s, .17, .20, .33, .36)*step(1., age)); gVisit[2] = vec4(-1.62 + .10*sin(t*.11), .34 + .05*sin(t*.17), 1.02 + .08*cos(t*.13), haul);
  float kk = fract(t*.013 + .3); gVisit[3] = vec4(mix(-2.6, 2.6, kk), 1.62 - .25*kk, -1.35 + .5*kk, smoothstep(0., .06, kk)*smoothstep(1., .94, kk));
  gDock = vec4(.4*sin(t*.05), -.6 + .4*sin(t*.043), .55 + .10*sin(t*.09), t*.12);
  gSuit = vec4(max(span(age, .06, .10, .84, .90), max(pulse(s, .05, .08, .33, .37), gSwarm)*step(1., age))*smoothstep(.0, .04, age), .8*sin(t*.23), haul, smoothstep(1.17, 1.34, age));
  for (int i = 0; i < 6; i++){ float f = float(i), k = fract(t*.018 + f*.171); gRock[i] = vec4(mix(-2.7, 2.7, k), .72 + .85*h11(f + 2.) - .25*k, (i % 2 == 0 ? 1.45 + .55*h11(f) : -1.75 - .5*h11(f)), (.055 + .085*h11(f + 5.))*gSwarm*smoothstep(0., .08, k)*smoothstep(1., .92, k)); }
  float ck = fract(t*.05); gComet = vec4(ck, 0., 0., 0.);
  gLook = wor(vec3(0., .52, 0.));
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
// The host runs setClock in a vertex shader, captures these rows in a buffer, and
// every pass reads them back. Add a clock global here when you add one above.
// Lists are read straight from the buffer: copied into global arrays they would not fit the registers.
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i < 4) return gVisit[i];
  if (i < 10) return gRock[i - 4];
  if (i == 10) return gMoon;
  if (i == 11) return gDock;
  if (i == 12) return gSuit;
  if (i == 13) return gComet;
  if (i == 14) return vec4(gL, gT);
  if (i == 15) return vec4(gLCol, gAge);
  if (i == 16) return vec4(gLook, gS);
  if (i == 17) return vec4(gHour, gNight, gRain, gFall);
  if (i == 18) return vec4(gRing, gHub, gPanel, gGreen);
  if (i == 19) return vec4(gParty, gSwarm, gAurora, gFlare);
  if (i == 20) return vec4(gLamp, gSpin, gFace, 0.);
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gMoon = uClockRow[10];
  gDock = uClockRow[11];
  gSuit = uClockRow[12];
  gComet = uClockRow[13];
  gL = uClockRow[14].xyz; gT = uClockRow[14].w;
  gLCol = uClockRow[15].xyz; gAge = uClockRow[15].w;
  gLook = uClockRow[16].xyz; gS = uClockRow[16].w;
  gHour = uClockRow[17].x; gNight = uClockRow[17].y; gRain = uClockRow[17].z; gFall = uClockRow[17].w;
  gRing = uClockRow[18].x; gHub = uClockRow[18].y; gPanel = uClockRow[18].z; gGreen = uClockRow[18].w;
  gParty = uClockRow[19].x; gSwarm = uClockRow[19].y; gAurora = uClockRow[19].z; gFlare = uClockRow[19].w;
  gLamp = uClockRow[20].x; gSpin = uClockRow[20].y; gFace = uClockRow[20].z;
}
#endif
#endif
#if defined(DIORAMARCH_HOST) && PASS > 0
  #define VISIT(i) uClockRow[(i)]
  #define ROCK(i) uClockRow[4 + (i)]
#else
  #define VISIT(i) gVisit[i]
  #define ROCK(i) gRock[i]
#endif

// ---- Planet ----------------------------------------------------------------
void land(inout vec3 res, vec3 p, vec3 q){ put(res, max(length(p.xz) - SEA_R, (q.y - gGround)*gSteep), M_LAND, 0.); }

// ---- The ring --------------------------------------------------------------
// Twenty-four segments. They are added one after the other, which is why the ring is cut at an angle.
void ring(inout vec3 res, vec3 l, vec3 v){
  if (gRing < .01) return; float r = length(v.xz), a = atan(v.z, v.x), R = length(vec2(r - RING, v.y)); if (far(res, R - TUBE - .075, .06)) return; own(res, O_RING, 0.);
  float cut = 9.; if (gRing < 1.){ float w = a/TAU + .5, e = w > gRing ? min(w - gRing, 1. - w) : -min(gRing - w, w); cut = r*sin(clamp(e*TAU, -.5*PI, .5*PI));      // the nearer of the two ends
  }
  const float N = 24.; float S1 = TAU/N, ci = floor(a/S1 + .5), b = a - S1*ci; vec3 u = vec3(r*cos(b) - RING, v.y, r*sin(b)); float seam = abs(abs(u.z) - .5*S1*RING);
  float d = length(max(abs(u.xy) - vec2(.052, .040), 0.)) - .055; d = max(d, -(length(vec2(seam, abs(R - TUBE))) - .008)); d = min(d, length(vec2(u.x, abs(v.y) - .098)) - .013);      // the tube, its seams, two pipes
  d = min(d, sdBox(u - vec3(.105, 0, 0), vec3(.012, .030, .075)) - .006); if (gRing < 1.) d = max(d, cut); put(res, d*.94, M_RING, ci);
  if (gCoarse < .5 && abs(mod(ci, 6.) - 3.) < .5){ d = sdCyl(u - vec3(-.02, .115, 0), .050, .018, .006); if (gRing < 1.) d = max(d, cut); put(res, d, M_HULL, 5.); }
}
void domes(inout vec3 res, vec3 v){
  if (gGreen < .02) return; for (int i = 0; i < 3; i++){ own(res, O_RING, 1. + float(i)); float a = float(i)*TAU/3. + .52; vec3 c = v - vec3(RING*cos(a), .085, RING*sin(a)); if (far(res, length(c) - .20, .05)) continue; float d = max(length(c) - .150*gGreen, -c.y); put(res, d, M_DOME, float(i)); put(res, sdCyl(c, .158*gGreen, .014, .004), M_HULL, 5.); }
}
void spokes(inout vec3 res, vec3 v){
  if (gRing < .02) return; float a = atan(v.z, v.x), S1 = TAU/4., ci = floor(a/S1 + .5); a -= S1*ci; float r = length(v.xz); vec3 u = vec3(r*cos(a), v.y, r*sin(a)); float L = mix(.14, RING - .08, clamp(gRing*4. - mod(ci + 2., 4.), 0., 1.)); if (far(res, sdBox(u - vec3(.6, 0, 0), vec3(.56, .06, .06)), .05)) return; own(res, O_HUB, 1.);
  float x = u.x; if (gRing < 1. && x - .08 < res.x) res = vec3(x - .08, 0., 0.);      // the next spoke may be longer
  float d = max(length(u.yz) - .030, max(x - L, .10 - x)); d = min(d, max(sdBox(vec3(x - (floor(x/.15) + .5)*.15, u.yz), vec3(.012, .040, .040)) - .003, max(x - L, .13 - x))); put(res, d*.98, M_HULL, 1.); 
  float tr = max(max(abs(abs(u.y) - .055) - .0045, abs(abs(u.z) - .055) - .0045), max(x - L, .14 - x)); put(res, tr, M_TRUSS, 0.);
}

// ---- The hub ---------------------------------------------------------------
void hub(inout vec3 res, vec3 l){
  if (gHub < .02) return; if (far(res, max(length(l.xz) - .22, abs(l.y) - .56), .07)) return; own(res, O_HUB, 0.); vec3 v = l/gHub; float r = length(v.xz), a = atan(v.z, v.x);
  float d = sdCyl(v, .125, .20, .020); d = min(d, sdCyl(v - vec3(0, .10, 0), .140, .016, .005)); d = min(d, sdCyl(v + vec3(0, .10, 0), .140, .016, .005)); put(res, d*gHub, M_HULL, 0.); float grow = smoothstep(.08, .16, gAge);
  d = sdCyl(v - vec3(0, .27, 0), .070, .09*grow, .010); d = min(d, sdCyl(v - vec3(0, .37*grow, 0), .046, .030, .004)); d = min(d, sdCyl(v + vec3(0, .29, 0), .080, .11*grow, .010)); d = min(d, sdCyl(v + vec3(0, .43*grow, 0), .050, .030, .004)); put(res, d*gHub, M_HULL, 2.);
  put(res, (length(v - vec3(0, .185, 0)) - .108)*gHub, M_DOME, 4.); float S1 = TAU/4., b = a - S1*(floor(a/S1) + .5); vec3 u = vec3(r*cos(b), v.y, r*sin(b)); put(res, sdCapsule(u, vec3(.10, -.17, 0), vec3(.185, -.36, 0), .0065, .0050)*gHub, M_TRUSS, 1.); vec3 e = u - vec3(.185, -.36, 0); put(res, (abs(length(e - vec3(0, .035, 0)) - .040) - .003 + max(e.y - .012, 0.))*.68*gHub, M_FOIL, 0.);
}
void panels(inout vec3 res, vec3 l){
  if (gPanel < .02) return; if (far(res, max(max(abs(l.x) - 1.05, abs(l.y - .56) - .36), abs(l.z) - .36), .07)) return; own(res, O_PANEL, 0.); vec3 v = l - vec3(0, .56, 0); put(res, max(length(v.yz) - .012, abs(v.x) - .98*gPanel), M_TRUSS, 0.); put(res, sdCapsule(l, vec3(0, .30, 0), vec3(0, .56, 0), .020, .014), M_TRUSS, 0.);
  v.yz = turn(v.yz, .55 + .35*gFace); float side = sign(v.x), x = abs(v.x), ci = clamp(floor((x - .22)/.27), 0., 2.); vec3 u = vec3(x - .22 - .27*(ci + .5), v.yz); float open_ = clamp(gPanel*3. - ci, 0., 1.); if (gPanel < 1. && ci > .5){ float w = x - .20 - .27*ci; w = max(w, .005); if (w < res.x) res = vec3(w, 0., 0.); } if (open_ < .02) return; own(res, O_PANEL, ci + (side > 0. ? 3. : 0.)); u.z = abs(u.z) - .165; put(res, sdBox(u, vec3(.118*open_, .0045, .135*open_)) - .002, M_PANEL, ci);
}

// ---- Visitors --------------------------------------------------------------
void shuttle(inout vec3 res, vec3 l, float s, float id){
  l /= s; float d = smin(sdCapsule(l, vec3(0, 0, -.075), vec3(0, 0, .055), .036, .030), sdCapsule(l, vec3(0, -.006, .055), vec3(0, -.012, .098), .030, .012), .012); put(res, d*s, M_SHIP, id); vec3 m = vec3(abs(l.x), l.yz); d = max(sdBox(m - vec3(.060, -.020, -.040), vec3(.062, .0035, .058)) - .002, dot(m - vec3(.030, 0, .025), vec3(.70, 0, .714))); put(res, d*s, M_SHIP, id + 2.); put(res, max(sdBox(l - vec3(0, .062, -.078), vec3(.0035, .038, .028)) - .002, dot(l - vec3(0, .062, -.050), vec3(0, .62, .785)))*s, M_SHIP, id + 2.); put(res, sdCyl(vec3(m.x - .016, l.z + .116, l.y), .013, .012, .002)*s, M_TRUSS, 2.);
}
void ships(inout vec3 res, vec3 l){
  for (int i = 0; i < 2; i++){ own(res, O_SHUTTLE, float(i)); vec4 V = VISIT(i); if (V.w < .05) continue; vec3 v = l - V.xyz; float s = V.w*1.15; if (far(res, length(v) - .17*s, .05)) continue; v.xz = turn(v.xz, i == 0 ? gDock.x : gDock.y); shuttle(res, v, s, float(i)); }
  { own(res, O_FREIGHTER, 0.); vec4 V = VISIT(2); if (V.w > .05){ vec3 v = l - V.xyz; float s = V.w; if (!far(res, length(v) - .40*s, .06)){ v.xz = turn(v.xz, gDock.z); v /= s; put(res, (sdBox(v - vec3(0, 0, .225), vec3(.048, .040, .055)) - .012)*s, M_SHIP, 4.); put(res, (sdBox(v - vec3(0, 0, -.02), vec3(.012, .012, .20)))*s, M_TRUSS, 0.); float z = v.z + .03, c = clamp(floor(z/.105 + .5), -1., 1.); put(res, (sdBox(vec3(abs(v.x) - .058, v.y, z - .105*c), vec3(.040, .036, .044)) - .004)*s, M_SHIP, 5. + c); put(res, sdCyl(vec3(abs(v.x) - .034, v.z + .245, v.y), .028, .032, .004)*s, M_TRUSS, 2.); } } }
}
vec3 floater(int i){ return i == 0 ? vec3(.34 + .05*sin(gT*.13), .24 + .04*sin(gT*.19), .30) : i == 1 ? vec3(-1.06 + .06*sin(gT*.11), .30 + .03*sin(gT*.23), .62) : vec3(.72, .92 + .05*sin(gT*.17), .22 + .04*cos(gT*.12)); }
void crew(inout vec3 res, vec3 l){
  if (gSuit.x > .05) for (int i = 0; i < 3; i++){ own(res, O_ASTRONAUT, float(i)); float f = float(i), a = gT*.05 + f*2.1; vec3 v = l - floater(i); float s = 1.15*gSuit.x; if (far(res, length(v) - .095*s, .04)) continue; v /= s; v.xz = turn(v.xz, a); v.xy = turn(v.xy, .5*sin(gT*.21 + f)); vec3 m = vec3(abs(v.x), v.yz);
    float d = sdBox(v, vec3(.012, .017, .007)) - .010; d = smin(d, sdCapsule(m, vec3(.018, .016, 0), vec3(.040, .004, .022), .0085, .0075), .006); d = smin(d, sdCapsule(m, vec3(.009, -.020, 0), vec3(.013, -.056, .006), .0100, .0085), .006); d = min(d, length(v - vec3(0, .042, .002)) - .0195); d = min(d, sdBox(v - vec3(0, .004, -.022), vec3(.015, .021, .008)) - .003); put(res, d*s, M_SUIT, f); }
  if (gHub > .5){ own(res, O_ARM, 0.); float g = smoothstep(.10, .16, gAge); vec3 a = vec3(.13, .02, .10), b = a + vec3(.16 + .04*sin(gT*.31), .17, .13)*g, c = b + vec3(.14*cos(gSuit.y), -.06 + .05*sin(gT*.27), .16*sin(gSuit.y) + .08)*g; if (!far(res, sdCapsule(l, a, c, .16, .06), .05)){ put(res, sdCapsule(l, a, b, .0110, .0100), M_ARM, 0.); put(res, sdCapsule(l, b, c, .0100, .0080), M_ARM, 0.); put(res, min(length(l - b) - .0165, length(l - c) - .0145), M_ARM, 1.); } }
}
void drifting(inout vec3 res, vec3 q){
  { own(res, O_SATELLITE, 0.); vec4 V = VISIT(3); if (V.w > .05){ vec3 v = q - V.xyz; if (!far(res, length(v) - .20*V.w, .06)){ v.xz = turn(v.xz, gDock.w); v /= V.w; put(res, (sdBox(v, vec3(.026, .032, .026)) - .003)*V.w, M_FOIL, 1.); put(res, sdBox(vec3(abs(v.x) - .110, v.yz), vec3(.070, .028, .0030))*V.w, M_PANEL, 9.); put(res, sdBox(v, vec3(.05, .004, .004))*V.w, M_TRUSS, 0.); vec3 e = v - vec3(0, -.052, 0); put(res, (abs(length(e) - .030) - .0025 + max(e.y + .008, 0.))*.68*V.w, M_FOIL, 0.); } } }
  if (gSwarm > .02) for (int i = 0; i < 6; i++){ own(res, O_ASTEROID, float(i)); vec4 V = ROCK(i); if (V.w < .012) continue; vec3 v = q - V.xyz; if (far(res, length(v) - V.w*1.25, .05)) continue; v.xz = turn(v.xz, gT*.23 + float(i)); v.xy = turn(v.xy, gT*.17 + float(i)*2.); v /= V.w; float d = length(v*vec3(1., 1.25, 1.1)) - .92 + .10*sin(v.x*4.3 + float(i))*sin(v.y*5.1)*sin(v.z*4.7 + 1.); d = max(d, -(length(v - vec3(.55, .55, .45)) - .30)); put(res, d*.70*V.w, M_ROCK, float(i)); }
}

// ---- f(x, y, z, t) -> distance, material, instance -------------------------
vec3 map(vec3 p){
  vec3 q = loc(p), res = vec3(sdCyl(p - vec3(0, -.64, 0), 3.28, .14, .035), M_PLINTH, 0.);
  gGround = ground(q.xz);
  land(res, p, q);
  own(res, 0., 0.);                             // the ground ends here
  vec3 l = aboard(q); if (!far(res, length(l) - 2.45, .10)){
    vec3 v = l; v.xz = turn(v.xz, gSpin); if (!far(res, max(length(l.xz) - 1.42, abs(l.y - .06) - .20), .06)){ ring(res, l, v); domes(res, v); spokes(res, v); }
    hub(res, l); panels(res, l); ships(res, l); crew(res, l);
  }
  drifting(res, q);
  own(res, O_MOON, 0.); put(res, length(q - gMoon.xyz) - .20, M_MOON, 0.);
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
  vec3 c = mix(vec3(.013, .020, .044), vec3(.003, .005, .014), smoothstep(-.2, .5, rd.y)); float band = exp(-9.*pow(rd.y - .28 - .35*rd.x, 2.)); c += band*mix(vec3(.008, .012, .030), vec3(.028, .018, .024), noise(rd.xy*6. + rd.z*3.))*(.4 + .9*noise(rd.xz*9. + rd.y*7.)); return c*mix(1.25, 1., gNight);
}
vec3 skyLight(){ return mix(vec3(.17, .22, .32), vec3(.085, .115, .210), gNight); }

struct Surf { vec3 col, glow; float spec, gloss; };
float continents(vec2 u){ return noise(u*.95 + 3.)*.55 + noise(u*2.1 + 9.)*.27 + noise(u*5.3)*.12 + noise(u*13.)*.06; }
void planet(vec3 p, vec3 n, vec3 q, inout Surf s){
  float r = length(q.xz); if (r > SEA_R - .02 && n.y < .55){ float y = ground(q.xz) - p.y, k = y*9. + .5*noise(vec2(atan(q.z, q.x)*5., p.y*7.)); s.col = y < .05 ? vec3(.12, .17, .12) : y < .16 ? vec3(.25, .16, .10) : mix(vec3(.34, .13, .06), vec3(.62, .24, .07), .5 + .5*sin(k*5.)); s.glow = y > .30 ? vec3(1., .28, .05)*smoothstep(.30, .62, y)*.55 : vec3(0); return; }
  vec2 u = q.xz*(1. + .02*r*r) + vec2(gT*.012, gT*.022); float h = continents(u), dry = noise(u*.8 + 20.), nz = noise(u*17.), sea = smoothstep(.515, .505, h), coast = smoothstep(.46, .515, h);
  vec3 water = mix(vec3(.012, .055, .150), vec3(.030, .230, .290), coast*coast), soil = mix(mix(vec3(.060, .150, .045), vec3(.120, .200, .060), nz), vec3(.46, .34, .18), smoothstep(.48, .68, dry)); soil = mix(soil, vec3(.24, .19, .15)*(.7 + .6*nz), smoothstep(.61, .67, h)); soil = mix(soil, vec3(.72, .76, .82), smoothstep(.68, .71, h)); s.col = mix(soil, water, sea); s.spec = .9*sea; s.gloss = 40.;
  vec2 w = q.xz + vec2(gT*.020, gT*.014); float cl = noise(w*1.3 + 1.5*noise(w*1.1 + 5.))*.55 + noise(w*3.7 + 2.*noise(w*2.3))*.30 + noise(w*9.)*.15; cl = smoothstep(.55, .74, cl); vec2 eye = q.xz - vec2(-1.35, 1.15); float er = length(eye), sw = sin(atan(eye.y, eye.x)*2. + 9.*log(er + .06) - gT*.10); cl = max(cl*smoothstep(.45, .75, er), smoothstep(.62, .20, er)*smoothstep(-1.1, .9, sw + 1.5*smoothstep(.42, .06, er) + 1.6*(noise(eye*7. + 3.) - .5))*smoothstep(.022, .050, er)*(.70 + .3*noise(eye*19.)));
  s.col = mix(s.col, vec3(.62, .66, .72), .92*cl); s.spec *= 1. - cl;
  vec2 g = u*13., gi = floor(g); float town = step(.60, h21(gi))*smoothstep(.36, .04, length(fract(g) - .5 - .3*(h22(gi) - .5))), web = smoothstep(.52, .62, noise(u*2.7 + 40.)); s.glow = vec3(1., .62, .24)*(1. - sea)*(1. - .85*cl)*smoothstep(.72, .60, h)*web*(town*1.7 + .20*smoothstep(.55, .75, noise(u*31.)))*gLamp;
  float rim = pow(clamp(r/SEA_R, 0., 1.), 9.); s.glow += vec3(.10, .34, .85)*rim*mix(.55, .22, gNight);
}
// Paint belongs to the thing it is on: patterns are drawn in the coordinates of what moves, not of the ground under it.
vec3 body(float id, float k, vec3 q){
  vec3 l = aboard(q);
  if (k == M_RING){ l.xz = turn(l.xz, gSpin); return l; }
  if (k == M_SHIP){ int j = 0; for (int i = 1; i < 3; i++) if (VISIT(i).w > .05 && (VISIT(j).w < .05 || length(l - VISIT(i).xyz) < length(l - VISIT(j).xyz))) j = i; l -= VISIT(j).xyz; l.xz = turn(l.xz, gDock[j]); return l; }
  if (k == M_FOIL && id > .5 || k == M_PANEL && id > 8.5){ q -= VISIT(3).xyz; q.xz = turn(q.xz, gDock.w); }
  if (k == M_SUIT) return l - floater(int(id));
  if (k == M_ROCK){ q -= ROCK(int(id)).xyz; q.xz = turn(q.xz, gT*.23 + id); q.xy = turn(q.xy, gT*.17 + id*2.); }
  return q;
}
Surf surface(vec4 hit, vec3 p, vec3 n){
  Surf s = Surf(vec3(.4), vec3(0), .25, 30.); vec3 q = loc(p), m = loc(n); float id = hit.z, k = hit.y; vec3 bq = body(id, k, q); float nz = noise(bq.xz*31. + bq.y*23.)*.6 + noise(bq.xy*77. + bq.z*53.)*.4; vec3 l = aboard(q);
  if (k == M_LAND) planet(p, n, q, s);
  else if (k == M_HULL){ s.col = vec3(.62, .64, .66)*(.88 + .14*nz); float an = atan(l.z, l.x)/TAU*12., y = l.y; if (id < .5){ s.col *= .86 + .14*step(.06, abs(fract(an) - .5)); float w = step(max(abs(fract(an + .5) - .5) - .16, abs(abs(y) - .045)/.016*.16 - .16), 0.); s.col = mix(s.col, vec3(.05, .07, .10), w); s.glow = vec3(1., .82, .52)*w*(.25 + 1.1*gLamp); } else if (id > 1.5 && id < 2.5){ float b = step(abs(fract(y*13.) - .5), .10); s.col = mix(s.col, vec3(.74, .30, .06), b*.9); } else if (id > 4.5) s.col = vec3(.34, .37, .41); }
  else if (k == M_RING){ vec3 v = l; v.xz = turn(v.xz, gSpin); float a = atan(v.z, v.x), S1 = TAU/24., b = (a/S1 - floor(a/S1 + .5)), r = length(v.xz) - RING, seg = mod(id, 6.); s.col = mix(vec3(.60, .62, .65), vec3(.72, .73, .73), h11(id + 30.))*(.88 + .14*nz); if (abs(seg) < .5) s.col = vec3(.70, .24, .06)*(.85 + .2*nz); if (abs(seg - 2.) < .5) s.col = mix(s.col, vec3(.10, .24, .46), .75); vec2 pl = abs(fract(vec2(b*4., atan(v.y, r)*2.2)) - .5); s.col *= 1. - .16*step(.46, max(pl.x, pl.y));
    float wn = step(max(abs(fract(b*5. + .5) - .5) - .28, (abs(v.y) - .020)*14.), 0.)*step(.060, abs(r))*step(abs(b), .42), on = step(.28, h21(vec2(id, floor(b*5. + .5) + (r > 0. ? 9. : 0.)))); s.col = mix(s.col, vec3(.04, .06, .09), wn); vec3 party = .5 + .5*cos(gT*2. + id*1.3 + vec3(0, 2.1, 4.2)); s.glow = mix(vec3(1., .80, .50), party, .85*gParty)*wn*on*(.30 + 1.25*gLamp); }
  else if (k == M_PANEL){ vec3 v = l - vec3(0, .56, 0); v.yz = turn(v.yz, .55 + .35*gFace); vec2 c = id > 8.5 ? bq.xy*60. : vec2(v.x*37., v.z*30.), f = abs(fract(c) - .5); s.col = mix(vec3(.018, .045, .165), vec3(.030, .085, .250), h21(floor(c)))*(1. - .55*step(.44, max(f.x, f.y))); s.col += vec3(.30, .32, .34)*step(.485, max(f.x, f.y)); s.spec = 1.2; s.gloss = 24.; }
  else if (k == M_TRUSS) s.col = id > 1.5 ? vec3(.10, .10, .11) : vec3(.46, .47, .48);
  else if (k == M_FOIL){ s.col = id > .5 ? vec3(.78, .52, .14)*(.6 + .7*nz) : vec3(.70, .71, .72); s.spec = .8; }
  else if (k == M_DOME){ if (id > 3.5){ s.col = vec3(.05, .09, .14); float f = step(.46, abs(fract(atan(l.z, l.x)/TAU*10.) - .5)); s.col = mix(s.col, vec3(.6), f); s.glow = vec3(.50, .80, 1.)*(1. - f)*(.12 + .5*gLamp); s.spec = 1.; } else { vec3 v = l; v.xz = turn(v.xz, gSpin); float a = id*TAU/3. + .52; vec3 c = v - vec3(RING*cos(a), .085, RING*sin(a)); float leaf = noise(c.xz*34. + c.y*21.); s.col = mix(vec3(.035, .130, .045), vec3(.170, .330, .080), leaf); s.col = mix(s.col, vec3(.80, .34, .48), step(.74, noise(c.xz*61. + 7.))); float an = atan(c.z, c.x)/TAU*8., f = max(step(.465, abs(fract(an) - .5)), step(abs(c.y - .080), .0045)); s.col = mix(s.col, vec3(.66), f); s.glow = s.col*(1. - f)*vec3(1., .80, 1.)*(.25 + .65*gLamp); s.spec = 1.3; s.gloss = 60.; } }
  else if (k == M_SHIP){ s.col = id < .5 ? vec3(.80, .80, .78) : id < 1.5 ? vec3(.78, .60, .12) : id < 2.5 ? vec3(.10, .11, .13) : id < 3.5 ? vec3(.70, .16, .06) : id < 4.5 ? vec3(.66, .66, .62) : id < 5.5 ? vec3(.10, .38, .46) : vec3(.70, .30, .06); if (id > 3.5 && id < 4.5) s.col = vec3(.68, .66, .60); if (id > 3.9 && id < 4.1 || id > 4.9) s.col *= .85 + .25*nz; }
  else if (k == M_SUIT){ s.col = vec3(.82, .82, .80); s.col = mix(s.col, id < .5 ? vec3(.80, .20, .06) : id < 1.5 ? vec3(.10, .32, .60) : vec3(.82, .62, .10), step(.62, noise(bq.xy*70. + bq.z*40.))*.5); s.spec = .7; s.glow = vec3(.10); }
  else if (k == M_ARM) s.col = id < .5 ? vec3(.80, .56, .08) : vec3(.12);
  else if (k == M_ROCK) s.col = mix(vec3(.20, .165, .145), vec3(.40, .34, .29), nz);
  else if (k == M_MOON){ vec3 e = (q - gMoon.xyz)/.20; float sea = noise(e.xy*2.6 + 4.)*.65 + noise(e.xy*6.)*.35; s.col = mix(vec3(.66, .64, .60), vec3(.34, .33, .33), smoothstep(.42, .62, sea)); s.glow = s.col*.16; s.spec = 0.; }
  else if (k == M_PLINTH){ float a = atan(p.z, p.x), brass = smoothstep(.022, .018, abs(p.y + .60))*step(3.2, length(p.xz)); s.col = mix(vec3(.105, .058, .032)*(.65 + .7*noise(vec2(a*5., p.y*60.))), vec3(.62, .42, .15), brass); s.spec = mix(.25, .9, brass); s.gloss = 40.; }
  return s;
}

void lamp(inout vec3 lit, vec3 q, vec3 m, vec3 at, vec3 tone, float reach){ vec3 d = at - q; float r = dot(d, d); lit += tone*(.35 + .65*max(dot(m, d)*inversesqrt(r), 0.))/(r + .015)*smoothstep(reach, reach*.2, sqrt(r)); }
vec3 localLight(vec3 p, vec3 n){ vec3 lit = vec3(0), q = loc(p), m = loc(n); lamp(lit, q, m, HUB + vec3(0, .10, .30), vec3(.80, .88, 1.)*.030*(.3 + gLamp)*gHub, 1.2); return lit; }
vec3 shadeSolid(vec3 rd, vec4 hit, vec3 p, vec3 n){
  Surf s = surface(hit, p, n); float ndl = max(dot(n, gL), 0.), sh = gSun, ao = gAO; if (hit.y == M_MOON) sh = 1.;
  vec3 local = localLight(p, n), shine = vec3(.16, .30, .55)*mix(.55, .16, gNight)*max(.35 - .65*n.y, 0.);      // the planet's light from below
  vec3 lit = gLCol*ndl*sh + skyLight()*(.70 + .30*n.y)*ao + shine*ao + local*ao;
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
  if (tHit > 14.){ vec3 a = abs(rd); vec2 u = a.y > .75 ? rd.xz/a.y : a.x > a.z ? rd.yz/a.x : rd.xy/a.z; for (int i = 0; i < 2; i++){ vec2 g = u*(i == 0 ? 34. : 61.) + float(i)*7.3, c = floor(g); float k = h21(c); col += mix(vec3(.65, .78, 1.), vec3(1., .82, .62), fract(k*37.))*step(.86, k)*smoothstep(.10, .0, length(fract(g) - .5 - .6*(h22(c) - .5)))*(.4 + .7*fract(k*91.))*(.75 + .25*sin(gT*1.7 + k*60.))*smoothstep(-.30, -.05, rd.y); } }
  for (int i = 0; i < 2; i++){ vec4 V = VISIT(i); float burn = V.w*smoothstep(.10, .5, length(V.xz)); vec2 f = turn(vec2(0, 1), -(i == 0 ? gDock.x : gDock.y)); halo(col, ro, rd, tHit, outside(V.xyz - vec3(f.x, 0, f.y)*.16), vec3(.35, .65, 1.)*.0010*burn, .0011); }
  if (gSuit.z > .01){ vec4 V = VISIT(2); vec2 f = turn(vec2(0, 1), -gDock.z); halo(col, ro, rd, tHit, outside(V.xyz - vec3(f.x, 0, f.y)*.32), vec3(1., .60, .25)*.0009*gSuit.z, .002); }
  float blink = smoothstep(.75, 1., sin(gT*2.6)); if (gHub > .1){ halo(col, ro, rd, tHit, outside(vec3(0, .42, 0)*gHub), vec3(1., .10, .06)*.0007*blink, .0010); halo(col, ro, rd, tHit, outside(vec3(0, -.47, 0)*gHub), vec3(.10, 1., .30)*.0007*blink, .0010); }
  if (gRing > .02 && gRing < 1.) for (int i = 0; i < 2; i++){ float a = (gRing - .5)*TAU - gSpin; vec3 c = vec3(RING*cos(a), float(i)*.08 - .04, RING*sin(a)); halo(col, ro, rd, tHit, outside(c), vec3(.60, .80, 1.)*.0011*(.6 + .4*sin(gT*31. + float(i)*2.)), .0010); }      // welding at the open end
  if (gAurora > .01) for (int i = 0; i < 26; i++){ float f = float(i)/25., a = 3.35 + 2.6*f; vec3 c = (2.30 + .16*sin(gT*.21 + f*15.))*vec3(cos(a), 0., sin(a)); c.y = ground(c.xz) + .06; for (int j = 0; j < 3; j++) puff(col, ro, rd, tHit, c + vec3(0, .13*float(j), 0), .15, col + mix(vec3(.10, .95, .45), vec3(.65, .15, .75), float(j)*.5)*.38, .40*gAurora*(1. - .25*float(j))*(.65 + .35*sin(gT*.6 + f*31.))); }
  halo(col, ro, rd, tHit, gMoon.xyz, vec3(.46, .52, .70)*.0035, .06);
  return col;
}

// ---- Safety view -----------------------------------------------------------
// f(p) claims a ball of radius f(p) around p is empty. So for any solid point q, f(p) <= |p - q| must hold. A quarter of
// the samples test the planet, half the station, a quarter what flies round it.
// Returns the violation, 0 if safe, -1 if no sample.
float safetyTest(vec2 px, float seed){
  int kind = int(mod(px.x, 4.)); gSea = 0.;
  for (int i = 0; i < 8; i++){
    vec3 a = h33(vec3(px, seed + float(i)*13.)); float r = 3.05*sqrt(a.x), g = a.y*TAU; vec3 q = vec3(r*cos(g), 0., r*sin(g)); q.y = ground(q.xz) - .05*a.z;
    if (kind == 1) q = outside(vec3((RING + .34*(a.x - .5))*cos(g), .06 + .36*(a.z - .5), (RING + .34*(a.x - .5))*sin(g)));
    if (kind == 2) q = outside(a.x < .5 ? vec3(.5, 1.1, .5)*(a.yzx - vec3(.5, .5, .25)) : vec3(2.1, .6, .7)*(a.yzx - vec3(.5, .5, .75)) + vec3(0, .56, 0));
    if (kind == 3){ int k = int(a.x*13.99); vec3 c = k < 6 ? outside(VISIT(k % 3).xyz) : k == 6 ? VISIT(3).xyz : k < 13 ? ROCK(k - 7).xyz : gMoon.xyz; q = c + (h33(vec3(px + 7., seed + float(i)*5.)) - .5)*vec3(.6, .4, .6); }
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
