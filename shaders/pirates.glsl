// Dioramarch, eighteenth scene: a pirate cove, from the first landing to a child with a plastic spade, in eight ages.
// One 4D signed distance field, f(x, y, z, t). Like the others it is a complete file:
// paste it into Shadertoy's Image tab.
//
// age counts chapters: 0 landing, 1 gold, 2 hideout, 3 navy, 4 storm, 5 jungle, 6 divers, 7 beach.
// The sun moves on its own clock. Rain, gun smoke, splashes and glows are drawn after the march.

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
#define M_SKULL    3.
#define M_HULL     4.
#define M_SAIL     5.
#define M_WOOD     6.
#define M_THATCH   7.
#define M_PALM     8.
#define M_LEAF     9.
#define M_BUSH     10.
#define M_ROCK     11.
#define M_PEOPLE   12.
#define M_CHEST    13.
#define M_GOLD     14.
#define M_FIRE     15.
#define M_FLAG     16.
#define M_GULL     17.
#define M_BOAT     18.
#define M_SHADE    19.
#define M_LAMP     20.
#define M_PLINTH   21.
#define M_CLOUD    22.
#define M_MOON     23.
#define M_ROPE     24.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_SKULL_ROCK  1.
#define O_GALLEON     2.
#define O_NAVY_SHIP   3.
#define O_TAVERN      4.
#define O_LOOKOUT     5.
#define O_ROPE_BRIDGE 6.
#define O_PALM        7.
#define O_BUSH        8.
#define O_ROCK        9.
#define O_PERSON      10.
#define O_TREASURE    11.
#define O_CAMP_FIRE   12.
#define O_BOAT        13.
#define O_GULL        14.
#define O_PARASOL     15.
#define O_MOON        16.
#define O_CLOUD       17.

// ---- Layout ----------------------------------------------------------------
// Local axes: x to the right, z towards the opening camera.
const vec2  D = vec2(.58104, .81388), R = vec2(.81388, -.58104);
vec3 loc(vec3 p){ return vec3(dot(p.xz, R), p.y, dot(p.xz, D)); }
vec3 wor(vec3 q){ vec2 w = q.x*R + q.z*D; return vec3(w.x, q.y, w.y); }
const float SEA_R   = 3.1;
const float TABLE_Y = -0.78;
const float BOUND_R = 3.35;
const float BOUND_Y = 2.75;
const float TIDE   = 0.;
const vec2  SKULL  = vec2(.55, -.80);
const vec2  TOWER  = vec2(-.86, -.70);           // the near end of the bridge
const vec3  ROPE_A = vec3(-.72, 1.02, -.70);
const vec3  ROPE_B = vec3(.30, 1.02, -.90);
const vec2  TAVERN = vec2(-1.14, .26);
const vec2  CAMP   = vec2(-1.72, .92);
const vec2  MARK   = vec2(-1.78, 1.66);          // X
const float KEEL   = .012;                       // from the waterline of the small boat to the sand: its bottom is .022 lower, a little way in
const vec2  WRECK  = vec2(1.16, .74);
const vec4  ROCKS[5] = vec4[5](vec4(1.62, .36, .23, 1.), vec4(1.92, .72, .13, 2.), vec4(1.40, .02, .14, 3.), vec4(-.60, 2.62, .15, 4.), vec4(-.86, 2.38, .10, 5.));      // place, size
const float STEEP = .515;                        // ground() is never steeper than 1.65: 1/sqrt(1 + 1.66^2)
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
float gNight, gRain, gFall, gHome, gRuin, gWild, gBreak, gWar, gFlash, gFire, gHole, gChest, gGold, gNew, gWave, gLean, gDive, gSea;
vec3  gL, gLCol, gLook;
vec4  gShip[4];                                  // galleon: place and heading, then roll, pitch, sail, size; the same for the navy
vec4  gMan[7], gGull[5], gBoat[2];               // place and heading; the boat's second row: size, kind
vec4  gMoon, gHalf, gBase;                       // gHalf: sizes of the people. gBase: ground under tower, mark, camp

float hill(vec2 q, vec2 c, float k){ q -= c; return exp(-dot(q, q)*k); }
float cone(vec2 q, vec2 c, float k, float w){ q -= c; float r = dot(q, q); return exp(-k*r/(sqrt(r) + w)); }
float span(float x, float a, float b, float c, float d){ return smoothstep(a, b, x)*(1. - smoothstep(c, d, x)); }
float ground(vec2 q){
  float x = q.x - .55, z = min(q.y - 1.1, 0.), d = sqrt(x*x + z*z) + .11*sin(2.3*q.y + .8*q.x) + .05*sin(5.1*q.y - 2.*q.x + 1.), k = smoothstep(1.25, 2.15, d);
  return -.42 + .62*k + k*(.022*sin(3.1*q.x + 1.)*sin(2.7*q.y) + .010*sin(6.7*q.x - 2.*q.y)) + 1.05*cone(q, vec2(-1.45, -1.55), 1.65, .32) + .60*hill(q, vec2(.60, -1.95), 1.5) + .40*hill(q, vec2(2.15, -.95), 1.7) - .15*hill(q, vec2(.55, -.36), 3.2);
}
float wave(vec2 q){ return gWave*(.5*sin(3.1*q.x + 1.7*q.y + gT*1.5) + .3*sin(-2.3*q.x + 4.3*q.y + gT*1.9) + .2*sin(6.1*q.x + 2.2*q.y - gT*2.3)); }

void setClock(float t, float age, float day){
  gT = t; gAge = age; gS = fract(age); gHour = fract(day)*24.;
  float A = age, a = (gHour - 6.)/12.*PI, up = sin(a), e = up; bool isDay = up > 0.; gNight = 1. - smoothstep(-.2, .22, e); up = abs(up); if (!isDay) a -= PI;
  gRain  = span(A, 4.02, 4.09, 4.36, 4.48); gFall = 0.;
  gHome  = span(A, 2.12, 2.42, 4.90, 5.25);
  gRuin  = smoothstep(4.20, 4.32, A);
  gWild  = .72 + .28*smoothstep(4.8, 5.5, A) - .25*smoothstep(5.9, 6.5, A);
  gBreak = smoothstep(4.24, 4.34, A);
  gWar   = span(A, 3.40, 3.43, 3.70, 3.73);
  gFire  = max(max(span(A, .56, .60, 1.10, 1.14), span(A, 1.62, 1.66, 1.97, 2.)), span(A, 2.60, 2.64, 3.02, 3.06));
  gHole  = max(span(A, 1.62, 1.72, 1.92, 1.97), smoothstep(7.60, 7.74, A));
  gChest = max(span(A, 1.55, 1.60, 1.96, 1.97), smoothstep(7.70, 7.72, A));
  gGold  = max(1. - smoothstep(1.80, 1.84, A), smoothstep(7.77, 7.82, A));
  gNew   = smoothstep(6.96, 7.10, A);
  gDive  = span(A, 6.42, 6.50, 6.86, 6.92);
  gWave  = .012 + .040*gRain;
  float f1 = fract(t*.21), f2 = fract(t*.137 + .4); gFlash = gRain*(exp(-26.*f1)*(.6 + .4*sin(t*70.)) + exp(-20.*f2));

  gBase = vec4(ground(TOWER), ground(MARK), ground(CAMP), 0.);
  gMoon = vec4(-1.5*cos(a) + .2, 1.75 + .55*up, -2.15 + .20*up, smoothstep(.35, .95, gNight)*(1. - gRain));
  gL = isDay ? normalize(vec3(-cos(a)*.9, .28 + up*.9, .52)) : normalize(vec3(gMoon.x*.7, 1.5, -.55)); gL = wor(gL);
  gLCol = isDay ? mix(vec3(1., .46, .20), vec3(1., .94, .80), smoothstep(.05, .6, up))*1.45*smoothstep(0., .22, up) : vec3(.40, .52, .82)*.70*smoothstep(0., .25, up);
  gLCol *= 1. - .62*gRain;

  // The galleon: she comes in, lies at anchor, fights, breaks loose, and stays.
  float in_ = smoothstep(.03, .30, A), loose = smoothstep(4.12, 4.25, A), sink_ = smoothstep(4.27, 4.46, A), bob = 1. - sink_;
  vec2 at = mix(vec2(1.05, 2.45), vec2(.50, 1.02), in_); at = mix(at, WRECK, loose);
  float head = mix(3.9, 5.25, smoothstep(.18, .40, A)); head = mix(head, 4.05, loose);
  gShip[0] = vec4(at.x, wave(at)*.8*bob - .115*sink_, at.y, head);
  gShip[1] = vec4((.030 + .16*gRain)*sin(t*1.1)*bob + .38*sink_, (.020 + .10*gRain)*sin(t*.83 + 1.)*bob - .27*sink_, 1. - .97*smoothstep(.26, .40, A) + .97*span(A, 3.26, 3.36, 3.74, 3.84), 1.15*smoothstep(.0, .06, A));
  float nav = smoothstep(3.14, 3.36, A), away = smoothstep(3.76, 3.94, A); at = mix(vec2(1.95, 1.70), vec2(1.14, 2.02), nav); at = mix(at, vec2(1.75, 2.10), away);
  gShip[2] = vec4(at.x, wave(at)*.8, at.y, mix(5.15, 2.2, away)); gShip[3] = vec4(.035*sin(t*1.0 + 2.) + .09*gWar*sin(t*2.3), .02*sin(t*.9), 1. - .3*smoothstep(3.55, 3.7, A), 1.08*smoothstep(3.12, 3.18, A)*(1. - smoothstep(3.84, 3.97, A)));

  // The small boat: ashore in age 0, drawn up on the beach, gone with the storm; a motor boat in the last two.
  float row = smoothstep(.40, .53, A), flee = smoothstep(4.53, 4.92, A), dry = span(A, .52, .60, 4.46, 4.55); vec2 bt = mix(mix(vec2(.30, 1.42), vec2(-1.04, 1.36), row), vec2(.9, 2.7), flee); bt = mix(bt, vec2(-1.43, 1.32), dry); float bh = mix(4.75, 7.26, flee) - 1.40*dry;      // rowed in, then pulled up onto the flat sand
  float bs = smoothstep(.38, .42, A)*(1. - smoothstep(4.86, 4.92, A)); if (A > 5.5){ float go = smoothstep(6.36, 6.46, A), home = smoothstep(6.90, 7.02, A); bt = mix(mix(vec2(1.0, 2.72), WRECK + vec2(-.40, .52), go), vec2(-.98, 1.90), home); bh = mix(mix(3.0, 4.3, go), 5.2, home); bs = smoothstep(6.34, 6.38, A); }
  // Afloat it lies level. On the beach it leans as the sand does: the height is taken under bow, stern and both sides.
  vec2 fw = vec2(sin(bh), cos(bh)), sd = vec2(fw.y, -fw.x); float sea = wave(bt)*.8, h0 = max(sea, ground(bt + fw*.16) + KEEL), h1 = max(sea, ground(bt - fw*.13) + KEEL), h2 = max(sea, ground(bt + sd*.05) + KEEL), h3 = max(sea, ground(bt - sd*.05) + KEEL);
  gBoat[0] = vec4(bt.x, max(max(sea, ground(bt) + KEEL), max(mix(h1, h0, .13/.29), .5*(h2 + h3))), bt.y, bh); gBoat[1] = vec4(bs, step(5.5, A), atan(h0 - h1, .29), atan(h2 - h3, .10));

  // Seven people. Round the fire, round the hole, at the tavern, in the water, on the beach.
  float shore = span(A, .54, .60, 4.44, 4.52), dig = span(A, 1.56, 1.66, 1.95, 1.99), modern = smoothstep(6.98, 7.06, A);
  for (int i = 0; i < 7; i++){
    float f = float(i), an = f*.898 + .3 + .10*sin(t*.31 + f*2.); vec2 c = mix(CAMP, MARK, max(dig, modern)), m = c + (.25 + .03*sin(t*.4 + f))*vec2(cos(an), sin(an)), see = c - m; float y = max(ground(m), TIDE - .05), s = shore;
    if (A > 5.5 && A < 6.95){ m = WRECK + vec2(.42, .34)*vec2(cos(f*2.1 + t*.07), sin(f*2.1 + t*.07)) + vec2(-.05, .10); y = wave(m) - .105 + .012*sin(t*1.4 + f); s = gDive*step(f, 3.5); see = WRECK - m; }
    else if (A > 6.95) s = modern*step(f, 3.5)*(i == 0 ? .72 : 1.);
    gMan[i] = vec4(m.x, y, m.y, atan(see.x, see.y)); if (i < 4) gHalf[i] = s; else gBase.w = s;
  }
  for (int i = 0; i < 5; i++){ float f = float(i), w = t*(.24 + .02*f) + f*1.3; vec2 r = vec2(1.35 + .16*f, 1.0 + .12*f); gGull[i] = vec4(.2 + r.x*cos(w), 1.42 + .12*f + .08*sin(t*.5 + f), .2 + r.y*sin(w), atan(-r.x*sin(w), r.y*cos(w))); }
  gLean = sin(t*.7)*(.012 + .05*gRain);
  float beach = max(span(A, 1.55, 1.72, 2.02, 2.15), smoothstep(7.45, 7.62, A)), wreck = span(A, 6.30, 6.44, 6.86, 7.0); vec3 look = mix(vec3(.02, .26, .55), vec3(MARK.x*.62, .20, MARK.y*.75), beach); look = mix(look, vec3(WRECK.x*.8, .10, WRECK.y), wreck*.8); gLook = wor(look);
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
// The host runs setClock in a vertex shader, captures these rows in a buffer, and
// every pass reads them back. Add a clock global here when you add one above.
// Lists are read straight from the buffer: copied into global arrays they would not fit the registers.
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i < 4) return gShip[i];
  if (i < 11) return gMan[i - 4];
  if (i < 16) return gGull[i - 11];
  if (i < 18) return gBoat[i - 16];
  if (i == 18) return gMoon;
  if (i == 19) return gHalf;
  if (i == 20) return gBase;
  if (i == 21) return vec4(gL, gT);
  if (i == 22) return vec4(gLCol, gAge);
  if (i == 23) return vec4(gLook, gS);
  if (i == 24) return vec4(gHour, gNight, gRain, gFall);
  if (i == 25) return vec4(gHome, gRuin, gWild, gBreak);
  if (i == 26) return vec4(gWar, gFlash, gFire, gHole);
  if (i == 27) return vec4(gChest, gGold, gNew, gWave);
  if (i == 28) return vec4(gLean, gDive, 0., 0.);
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gMoon = uClockRow[18];
  gHalf = uClockRow[19];
  gBase = uClockRow[20];
  gL = uClockRow[21].xyz; gT = uClockRow[21].w;
  gLCol = uClockRow[22].xyz; gAge = uClockRow[22].w;
  gLook = uClockRow[23].xyz; gS = uClockRow[23].w;
  gHour = uClockRow[24].x; gNight = uClockRow[24].y; gRain = uClockRow[24].z; gFall = uClockRow[24].w;
  gHome = uClockRow[25].x; gRuin = uClockRow[25].y; gWild = uClockRow[25].z; gBreak = uClockRow[25].w;
  gWar = uClockRow[26].x; gFlash = uClockRow[26].y; gFire = uClockRow[26].z; gHole = uClockRow[26].w;
  gChest = uClockRow[27].x; gGold = uClockRow[27].y; gNew = uClockRow[27].z; gWave = uClockRow[27].w;
  gLean = uClockRow[28].x; gDive = uClockRow[28].y;
}
#endif
#endif
#if defined(DIORAMARCH_HOST) && PASS > 0
  #define SHIP(i) uClockRow[(i)]
  #define MAN(i) uClockRow[4 + (i)]
  #define GULL(i) uClockRow[11 + (i)]
  #define BOAT(i) uClockRow[16 + (i)]
#else
  #define SHIP(i) gShip[i]
  #define MAN(i) gMan[i]
  #define GULL(i) gGull[i]
  #define BOAT(i) gBoat[i]
#endif

// ---- Ground ----------------------------------------------------------------
void land(inout vec3 res, vec3 p, vec3 q){ put(res, max(length(p.xz) - SEA_R, (q.y - gGround)*gSteep), M_LAND, 0.); }
void rocks(inout vec3 res, vec3 q){
  for (int i = 0; i < 5; i++){ own(res, O_ROCK, float(i)); vec4 K = ROCKS[i]; vec3 l = q - vec3(K.x, 0., K.y); if (far(res, sdCapsule(l, vec3(0, -.4, 0), vec3(0, K.z*.3, 0), K.z*1.6, K.z*1.4), .06)) continue; l.xz = turn(l.xz, K.w); l /= K.z;
    float d = sdBox(l - vec3(0, -1.6, 0), vec3(.50, 2.5, .44)) - .28; l.xz = turn(l.xz, .7); l.xy = turn(l.xy, .35); d = smin(max(d, dot(l, vec3(.36, .80, .48)) - .92), sdBox(l - vec3(.62, -1.75, .2), vec3(.30, 2.0, .34)) - .2, .2); put(res, (d + .05*sin(l.x*7. + l.z*3.)*sin(l.y*6.))*.80*K.z, M_ROCK, K.w); }
}
void skull(inout vec3 res, vec3 q){
  own(res, O_SKULL_ROCK, 0.); vec3 l = q - vec3(SKULL.x, .52, SKULL.y); if (far(res, sdBox(l - vec3(0, -.16, 0), vec3(.50, .78, .62)), .08)) return;
  vec3 m = vec3(abs(l.x), l.yz); float d = length((l - vec3(0, .14, -.08))*vec3(1., 1.03, .86)) - .43; d = smin(d, sdBox(l - vec3(0, -.44, .12), vec3(.19, .42, .22)) - .06, .14); d = smin(d, length((m - vec3(.235, -.075, .215))*vec3(1., 1.2, 1.)) - .125, .08);      // cranium, jaw, cheekbones
  d = smin(d, sdCapsule(m, vec3(.03, .10, .335), vec3(.24, .13, .27), .05, .04), .06);                                                                    // brow
  d = -smin(-d, length((m - vec3(.150, .005, .400))*vec3(1., 1.1, 1.)) - .112, .03); d = max(d, -(max(dot(vec2(m.x, l.y + .10), vec2(.90, .436)) - .020, abs(l.y + .12) - .06) + max(.22 - l.z, 0.)));      // sockets, nose
  d = max(d, -(sdBox(l - vec3(0, -.52, .30), vec3(.125, .20, .34)) - .03));                                                                              // the mouth is a cave
  d += .012*sin(l.x*17. + l.y*5.)*sin(l.y*15. + 1.)*sin(l.z*16.); put(res, d*.80, M_SKULL, 0.);
  float x = m.x - .058*clamp(floor(m.x/.058), 0., 1.) - .029; put(res, sdBox(vec3(x, l.y + .305, l.z - .355), vec3(.013, .040, .012)) - .010, M_SKULL, 1.);
}

// ---- Ships -----------------------------------------------------------------
// The bow looks along +z, y = 0 is the waterline.
void ship(inout vec3 res, vec3 q, vec4 P, vec4 T, float id){
  float s = T.w; if (s < .05) return; vec3 l = q - P.xyz; if (far(res, length(l - vec3(0, .24*s, 0)) - .70*s, .08)) return; own(res, id < .5 ? O_GALLEON : O_NAVY_SHIP, 0.);
  l.xz = turn(l.xz, P.w); l.yz = turn(l.yz, T.y); l.xy = turn(l.xy, T.x); l /= s; float ax = abs(l.x), brk = id < .5 ? gBreak : 0.;
  float d = (length(vec2(ax + .934 + .42*max(.05 - l.y, 0.), l.z)) - 1.069)*.90; d = max(max(d, -l.y - .11), -l.z - .46); float deck = min(min(l.y - .045, max(l.y - .150, l.z + .20)), min(max(l.y - .205, l.z + .36), max(l.y - .100, .30 - l.z)));
  if (brk > .01) d = max(d, .13*brk - length(l - vec3(.12, .02, .06)));                                                                                       // the hole
  put(res, max(d, deck)*s, M_HULL, id); put(res, sdCapsule(l, vec3(0, .085, .42), vec3(0, .18, .42 + .24*(1. - .7*brk)), .0125, .0070)*s, M_WOOD, 0.); put(res, (length(l - vec3(0, .240, -.455)) - .018)*s, M_LAMP, 1. - brk);
  float sail = T.z*(1. - brk);
  for (int i = 0; i < 3; i++){
    float f = float(i), z = i == 0 ? .235 : i == 1 ? -.045 : -.300, h = (i == 0 ? .60 : i == 1 ? .70 : .52)*(1. - brk*(i == 1 ? .45 : .78)); vec3 v = l - vec3(0, 0, z); put(res, sdCapsule(v, vec3(0), vec3(0, h, 0), .0130, .0085)*s, M_WOOD, 0.); if (brk > .6) continue;
    for (int k = 0; k < 2; k++){ float g = float(k), w = (.165 - .045*g)*(i == 2 ? .78 : 1.)*(1. - brk), top = h*(k == 0 ? .60 : .95), hh = .006 + .5*h*(k == 0 ? .35 : .28)*sail; vec3 u = v - vec3(0, top - hh, .016); float x = min(abs(u.x), .17), b = .040*sail*(1. - (u.y*u.y)/(.012 + hh*hh)); if (abs(u.y) > hh) b = 0.;
      put(res, sdCapsule(v, vec3(-w, top + .004, .012), vec3(w, top + .004, .012), .0062, .0062)*s, M_WOOD, 0.); float bell = 1.30*sail*x*x; put(res, (sdBox(vec3(u.x, u.y, u.z - .040*sail + bell), vec3(w*.95, hh, .0035 + .004*(1. - sail))) - .0015)*.86*s, M_SAIL, id + 2.*g); }
    if (i == 1 && brk < .5){ vec3 u = v - vec3(0, h + .030, -.075); u.x += .018*sin(u.z*38. + gT*5.)*smoothstep(.08, -.06, u.z); put(res, (sdBox(u, vec3(.0025, .038, .070)) - .001)*.70*s, M_FLAG, id); }
  }
}
vec3 aboard(vec3 q){ vec4 B = BOAT(0), T = BOAT(1); vec3 l = q - B.xyz; l.xz = turn(l.xz, B.w); float c = cos(T.z), s = sin(T.z); l.yz = vec2(c*l.y - s*l.z, s*l.y + c*l.z); c = cos(T.w); s = sin(T.w); l.xy = vec2(c*l.x + s*l.y, c*l.y - s*l.x); return l; }
void boat(inout vec3 res, vec3 q){
  float s = BOAT(1).x; if (s < .05) return; vec4 B = BOAT(0); vec3 l = q - B.xyz; if (far(res, length(l) - .26*s, .06)) return; own(res, O_BOAT, 0.); l = aboard(q)/s; float kind = BOAT(1).y, ax = abs(l.x);
  float d = (length(vec2(ax + .330 + .5*max(.04 - l.y, 0.), l.z)) - .385)*.88; d = max(max(d, abs(l.y - .012) - .034), -l.z - .16); d = max(d, -max((length(vec2(ax + .354, l.z)) - .385), max(.012 - l.y, -l.z - .14))); put(res, d*s, M_BOAT, kind);
  if (kind < .5) put(res, min(sdBox(vec3(l.x, l.y - .030, abs(l.z + .02) - .05), vec3(.045, .004, .012)), sdCapsule(vec3(ax, l.yz), vec3(.03, .048, 0), vec3(.17, .010, -.05), .0055, .0070))*s, M_WOOD, 0.);
  else { put(res, (sdBox(l - vec3(0, .058, .015), vec3(.028, .022, .030)) - .008)*s, M_BOAT, 2.); put(res, (sdBox(l - vec3(0, .030, -.170), vec3(.016, .034, .014)) - .004)*s, M_BOAT, 3.); }
}

// ---- The hideout -----------------------------------------------------------
// A box on four posts under a pyramid of palm leaves. The door looks along +z.
void hut(inout vec3 res, vec3 l, float leg, float ruin){
  vec3 m = vec3(abs(l.x), l.y, abs(l.z)); put(res, sdCapsule(m, vec3(.105, -leg, .105), vec3(.095, .18 - .10*ruin, .095), .0110, .0100), M_WOOD, 0.); put(res, sdBox(l, vec3(.150, .009, .150)), M_WOOD, 1.); if (ruin > .97) return;
  put(res, sdBox(l - vec3(0, .075 - .10*ruin, -.01), vec3(.088, .080, .080)) , M_WOOD, 2.); float a = max(m.x, m.z), y = l.y - .30 + .25*ruin; put(res, max(dot(vec2(a, y), vec2(.60, .80)), -y - .145)*.92, M_THATCH, 0.);
}
void hideout(inout vec3 res, vec3 q){
  if (gHome < .02) return; float up = smoothstep(0., 1., gHome), rot = smoothstep(4.95, 5.2, gAge);
  own(res, O_LOOKOUT, 0.); vec3 l = q - vec3(TOWER.x, ROPE_A.y - 1.0*(1. - up), TOWER.y); if (!far(res, sdBox(l - vec3(0, -.25, 0), vec3(.18, .58, .18)), .06)){ hut(res, l, .66, 0.); }
  own(res, O_LOOKOUT, 1.); l = q - vec3(SKULL.x - .02, 1.085 - .50*(1. - up), SKULL.y - .10); if (!far(res, sdBox(l - vec3(0, .06, 0), vec3(.18, .27, .18)), .06)) hut(res, l, .15, 0.);
  own(res, O_ROPE_BRIDGE, 0.); vec3 A = ROPE_A, ab = ROPE_B - ROPE_A; float L = length(ab.xz); vec2 u = ab.xz/L, e = q.xz - A.xz; float x = dot(e, u), z = dot(e, vec2(-u.y, u.x)), k = clamp(x/L, 0., 1.), y = A.y - .15*4.*k*(1. - k) + gLean*sin(k*PI)*.5 - 1.1*(1. - up); z -= gLean*sin(k*PI);
  if (up < .5 || far(res, max(max(abs(z) - .06, abs(q.y - y - .04)*.80 - .06), max(-x, x - L)), .05)) return;
  float px = x - (floor(clamp(x, .01, L - .01)/.040) + .5)*.040; put(res, sdBox(vec3(px, (q.y - y)*.84, z), vec3(.0135, .005, .040)), M_WOOD, 1.); put(res, max(length(vec2(abs(z) - .042, (q.y - y - .085)*.84)) - .0060, max(-x, x - L)), M_ROPE, 0.);
}
void tavern(inout vec3 res, vec3 q){
  float up = gHome; if (up < .02) return; own(res, O_TAVERN, 0.); vec3 l = q - vec3(TAVERN.x, .20 - .75*(1. - up), TAVERN.y); if (far(res, sdBox(l - vec3(.14, .06, 0), vec3(.62, .48, .32)), .08)) return; l.xz = turn(l.xz, -.32);
  vec3 m = vec3(abs(l.x), l.y, abs(l.z)); put(res, sdCapsule(vec3(abs(m.x - .13), l.y, m.z), vec3(.12, -.42, .19), vec3(.12, .02, .17), .0130, .0120), M_WOOD, 0.); put(res, sdBox(l, vec3(.30, .010, .23)), M_WOOD, 1.);
  put(res, sdBox(l - vec3(0, .085, -.03), vec3(.215, .085, .135)), M_WOOD, 3.); vec2 n = vec2(.62, .785); float d = max(max(m.x - .262, abs(l.z + .03) - .225), abs(dot(vec2(abs(l.z + .03), l.y), n) - .258) - .014); d = min(d, max(max(max(m.x - .205, abs(l.z + .03) - .135), dot(vec2(abs(l.z + .03), l.y), n) - .250), .165 - l.y)); put(res, d, M_THATCH, 0.);
  put(res, sdBox(l - vec3(.52, -.075, .10), vec3(.26, .008, .055)), M_WOOD, 1.); float x = l.x - .52; x -= .16*clamp(floor(x/.16 + .5), -1., 1.); put(res, sdCapsule(vec3(x, l.y, abs(l.z - .10) - .045), vec3(0, -.42, 0), vec3(0, -.05, 0), .0100, .0100), M_WOOD, 0.);      // the pier
  vec3 b = vec3(abs(l.x - .10) - .052, l.y - .036, l.z - .185); put(res, sdCyl(b, .024, .030, .006), M_WOOD, 4.); put(res, sdCapsule(l, vec3(-.255, 0, .205), vec3(-.255, .165, .205), .0085, .0075), M_WOOD, 0.); put(res, length(l - vec3(-.255, .182, .205)) - .0190, M_LAMP, 0.);
}

// ---- Plants ----------------------------------------------------------------
bool clear_(vec2 m, float r){
  if (length(m) > 2.92 - r || length(m - SKULL) < .52 + r || length(m - TOWER) < .20 + r || length(m - TAVERN) < .36 + r || length(m - CAMP) < .34 + r || length(m - MARK) < .36 + r) return false;
  return abs(dot(m - ROPE_A.xz, vec2(.192, .981))) > .10 + r || abs(m.x + .2) > .6;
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
void bushes(inout vec3 res, vec3 q){
  if (far(res, max((q.y - gGround - .16)*gSteep, length(q.xz) - 3.02), .06)) return;
  const float C = .235; vec2 g = turn(q.xz, .85); float row = floor(g.y/C), off = h11(row + 51.)*C; vec2 c = vec2(floor((g.x + off)/C), row), mid = (c + .5)*C - vec2(off, 0.), e = .5*C - abs(g - mid); own(res, O_BUSH, c.x + 64.*c.y);
  float wall = min(e.x, e.y) + .012; if (wall < res.x && gFree < .5) res = vec3(wall, 0., 0.);
  vec2 m = turn(mid + (h22(c + 21.) - .5)*.024, -.85); if (length(q.xz - m) - .098 > res.x) return; float k = h21(c + 13.), h = ground(m), n = noise(m*1.7 + 3.), s = smoothstep(.0, .22, gWild - .22 - .58*k + .60*(n - .5) + .30*smoothstep(.2, .5, h)); if (s < .05 || h < .135 || !clear_(m, .06)) return;
  vec3 l = q - vec3(m.x, h + .015, m.y); float r = (.046 + .046*h11(k*91.))*s; vec3 a = l*(1./r); put(res, (length(l*vec3(1., 1.15, 1.)) - r*(1. + .13*sin(a.x*3.6 + k*9.)*sin(a.y*3.9 + 1.)*sin(a.z*3.6)))*.74, M_BUSH, k);
}

// ---- People and small things -----------------------------------------------
void person(inout vec3 res, vec3 v, float s, float f, float swing, float hat){
  v /= s; vec3 m = vec3(abs(v.x), v.yz); float g = v.x > 0. ? 1. : -1., d = sdCapsule(m, vec3(.010, .058, 0), vec3(.011, .008, g*swing), .0105, .0095); d = min(d, sdCapsule(v, vec3(0, .066, 0), vec3(0, .096, .003), .0205, .0170)); d = min(d, sdCapsule(m, vec3(.020, .098, 0), vec3(.030, .070, .018 - g*swing), .0085, .0070)); put(res, d*s, M_PEOPLE, f);
  vec3 h = v - vec3(0, .130, .003); put(res, (length(h) - .0160)*s, M_PEOPLE, 20.); if (hat > .5) put(res, min(sdCyl(h - vec3(0, .009, 0), .0290, .0025, .001), length((h - vec3(0, .012, 0))*vec3(1., .9, 1.)) - .0150)*s, M_PEOPLE, 21.); else put(res, max(length(h - vec3(0, .003, -.002)) - .0180, -h.y + .004)*s, M_PEOPLE, 22. + f);
}
void people(inout vec3 res, vec3 q){
  for (int i = 0; i < 7; i++){ float s = 1.12*(i < 4 ? gHalf[i] : gBase.w); if (s < .05) continue; own(res, O_PERSON, float(i)); vec4 F = MAN(i); vec3 v = q - F.xyz; if (far(res, length(v - vec3(0, .08, 0)) - .11, .04)) continue; v.xz = turn(v.xz, F.w); person(res, v, s, float(i) + (gAge > 5.5 ? gAge > 6.95 ? 7. : 14. : 0.), .012*sin(gT*3. + float(i)*2.), step(gAge, 5.5)); }
}
void camp(inout vec3 res, vec3 q){
  if (gFire > .02){ own(res, O_CAMP_FIRE, 0.); vec3 l = q - vec3(CAMP.x, gBase.z, CAMP.y); if (!far(res, length(l) - .14, .05)){ vec3 m = l; m.xz = abs(m.xz); put(res, sdCapsule(m, vec3(.050, .004, .050), vec3(.004, .040, .004), .0095, .0080), M_WOOD, 0.); l.x += .010*sin(l.y*40. - gT*9.); put(res, sdCapsule(l, vec3(0, .020, 0), vec3(0, .020 + .072*gFire, 0), .0220*gFire, .0030)*.85, M_FIRE, 0.); } }
  if (gChest > .02){ own(res, O_TREASURE, 0.); float under = .15*smoothstep(1.84, 1.93, gAge)*step(gAge, 5.) + .15*(1. - smoothstep(7.71, 7.79, gAge))*step(5., gAge); vec3 l = q - vec3(MARK.x, gBase.y - under - .1*(1. - gChest), MARK.y); if (!far(res, length(l - vec3(0, .05, 0)) - .15, .05)){ l.xz = turn(l.xz, -.45); put(res, sdBox(l - vec3(0, .030, 0), vec3(.062, .036, .040)) - .003, M_CHEST, 0.); put(res, (length((l - vec3(0, .050, 0))*vec3(.62, 1.25, 1.)) - .0355)*.8, M_GOLD, 0.);
    vec3 v = l - vec3(0, .070, -.040); v.yz = turn(v.yz, 1.45*gGold); v.z -= .040; put(res, max(max(length(vec2(v.y, v.z)) - .043, -v.y), abs(v.x) - .065), M_CHEST, 1.); } }
  if (gNew > .02){ own(res, O_PARASOL, 0.); for (int i = 0; i < 2; i++){ vec2 at = i == 0 ? vec2(-1.62, 1.12) : vec2(-1.98, .82); vec3 l = q - vec3(at.x, ground(at) - .5*(1. - gNew), at.y); if (far(res, length(l - vec3(0, .12, 0)) - .23, .05)) continue; put(res, sdBox(l - vec3(.03, .006, .04), vec3(.050, .004, .095)), M_SHADE, 2. + float(i)); l.xy = turn(l.xy, .16); put(res, sdCapsule(l, vec3(0, -.03, 0), vec3(0, .235, 0), .0070, .0070), M_PEOPLE, 20.); float r = length(l.xz); put(res, max(abs(dot(vec2(r, l.y - .240), vec2(.37, .929))) - .0050, r - .145), M_SHADE, float(i)); } }
}
void sky(inout vec3 res, vec3 p, vec3 q){
  if (gCoarse < .5) for (int i = 0; i < 5; i++){ own(res, O_GULL, float(i)); vec4 G = GULL(i); vec3 l = q - G.xyz; if (gRain > .5 || far(res, length(l) - .09, .05)) continue; l.xz = turn(l.xz, G.w); float ax = abs(l.x), f = .030*sin(gT*4. + float(i)*2.); put(res, min(sdCapsule(l, vec3(0, 0, -.022), vec3(0, .003, .026), .0085, .0065), min(sdCapsule(vec3(ax, l.yz), vec3(.004, 0, .004), vec3(.036, .012 + f*.5, .008), .0060, .0045), sdCapsule(vec3(ax, l.yz), vec3(.036, .012 + f*.5, .008), vec3(.072, .004 + f, -.010), .0045, .0020))), M_GULL, 0.); }
  if (gMoon.w > .03){ own(res, O_MOON, 0.); put(res, length(q - gMoon.xyz) - .22*gMoon.w, M_MOON, 0.); }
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
  palms(res, q); bushes(res, q);
  float b = (q.y - max(gGround, TIDE) - .36)*gSteep;        // everything small and low
  if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); } else { rocks(res, q); people(res, q); camp(res, q); boat(res, q); }
  skull(res, q); tavern(res, q); hideout(res, q);
  ship(res, q, SHIP(0), SHIP(1), 0.); ship(res, q, SHIP(2), SHIP(3), 1.);
  b = 1.20 - q.y; if (b > min(.15, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); } else sky(res, p, q);
  own(res, 0., 0.);
  if (gSea > .5) put(res, max(length(p.xz) - SEA_R + .002, (q.y - TIDE - wave(q.xz))*.96), M_WATER, 0.);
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
  vec3 day = mix(vec3(.70, .80, .82), vec3(.20, .50, .72), smoothstep(-.25, .45, rd.y)), dusk = mix(vec3(1., .48, .24), vec3(.36, .24, .46), smoothstep(-.2, .35, rd.y)), night = mix(vec3(.040, .070, .125), vec3(.010, .020, .058), smoothstep(-.2, .4, rd.y));
  vec3 c = mix(mix(day, dusk, smoothstep(0., .45, gNight)), night, smoothstep(.45, 1., gNight)); c = mix(c, mix(vec3(.20, .24, .27), vec3(.035, .045, .062), gNight), .88*gRain); return c + vec3(.55, .62, .80)*.55*gFlash;
}
vec3 skyLight(){ return mix(mix(vec3(.36, .44, .52), vec3(.060, .088, .170), gNight), mix(vec3(.24, .28, .32), vec3(.075, .095, .140), gNight), gRain) + vec3(.55, .62, .80)*.9*gFlash; }
float lampsOn(){ return smoothstep(.25, .75, max(gNight, gRain*.8)); }
float lived(){ return smoothstep(.6, 1., gHome)*(1. - smoothstep(4.28, 4.50, gAge)); }

struct Surf { vec3 col, glow; float spec, gloss; };
void landColor(vec3 p, vec3 n, vec3 q, inout Surf s){
  float nz = noise(q.xz*9.)*.6 + noise(q.xz*37.)*.4, r = length(q.xz), h = ground(q.xz), a = atan(q.z, q.x);
  if (r > SEA_R - .02 && n.y < .6){ float y = h - p.y, k = p.y*15. + 2.*sin(a*3.) + .8*noise(vec2(a*6., p.y*5.)), l = h11(floor(k) + 2.); vec3 c = mix(vec3(.30, .23, .16), vec3(.52, .42, .30), l)*(.8 + .35*noise(vec2(a*24., p.y*40.))); s.col = mix(vec3(.58, .47, .31), c, smoothstep(.03, .09, y)); return; }
  vec3 sand = mix(vec3(.62, .49, .31), vec3(.80, .68, .47), nz)*(.92 + .10*noise(q.xz*90.)); sand *= mix(.60, 1., smoothstep(-.005, .045, h - TIDE + .02*(nz - .5)));
  vec3 grass = mix(vec3(.040, .105, .026), vec3(.115, .195, .048), nz)*(.55 + .9*noise(q.xz*44.)), rock = mix(vec3(.24, .21, .18), vec3(.50, .45, .38), noise(vec2(p.y*22. + 2.*nz, q.x*4. + q.z*3.)))*(.7 + .5*nz);
  vec3 col = mix(sand, grass, smoothstep(.15, .235, h + .06*(nz - .5))); col = mix(col, rock, smoothstep(.76, .66, n.y + .2*(nz - .5))*smoothstep(.1, .3, h));
  vec2 e = q.xz - MARK; float d = length(e); col = mix(col, vec3(.20, .135, .080)*(.7 + .5*nz), gHole*smoothstep(.125, .095, d + .03*(nz - .5))); col = mix(col, vec3(.68, .56, .38)*(.8 + .3*nz), gHole*smoothstep(.030, .0, abs(d - .165)));
  float seen = span(gAge, 1.96, 2.0, 4.8, 5.2); vec2 x = abs(turn(e, .7)); if (d < .16) col = mix(col, vec3(.36, .09, .05), seen*step(min(x.x, x.y), .014 + .006*nz)*.8);
  col *= 1. - .55*gFire*smoothstep(.13, .05, length(q.xz - CAMP)); s.col = col*(1. - .30*gRain); s.spec = .25*gRain + .15*smoothstep(.03, .0, abs(h - TIDE)); s.gloss = 24.;
}
// Paint belongs to the thing it is on: patterns are drawn in the coordinates of what moves, not of the ground under it.
vec3 body(float id, float k, vec3 q){
  if (k == M_GULL){ vec4 F = GULL(0); for (int i = 1; i < 5; i++){ vec4 G = GULL(i); if (length(q - G.xyz) < length(q - F.xyz)) F = G; } q -= F.xyz; q.xz = turn(q.xz, F.w); }
  if (k == M_BOAT || k == M_WOOD && id < .5 && length(q - BOAT(0).xyz) < .26) return aboard(q);
  if (k == M_HULL || k == M_SAIL || k == M_WOOD && id < .5) for (int i = 0; i < 2; i++){
    vec4 P = SHIP(2*i), T = SHIP(2*i + 1); if (T.w < .05) continue; vec3 l = q - P.xyz; l.xz = turn(l.xz, P.w); l.yz = turn(l.yz, T.y); l.xy = turn(l.xy, T.x); l /= T.w;
    if (k == M_WOOD ? max(max(abs(l.x) - .32, abs(l.z) - .75), abs(l.y - .5) - .7) < 0. : mod(id, 2.) == float(i)) return l; }
  return q;
}
Surf surface(vec4 hit, vec3 p, vec3 n){
  Surf s = Surf(vec3(.4), vec3(0), .1, 20.); vec3 q = loc(p), m = loc(n); float id = hit.z, k = hit.y; vec3 bq = body(id, k, q); float nz = noise(bq.xz*23. + bq.y*19.)*.6 + noise(bq.xy*61. + bq.z*47.)*.4;
  if (k == M_LAND) landColor(p, n, q, s);
  else if (k == M_WATER) s.col = vec3(.03, .22, .25);
  else if (k == M_SKULL){ vec3 l = q - vec3(SKULL.x, .52, SKULL.y); s.col = mix(vec3(.40, .36, .29), vec3(.72, .67, .56), nz)*(.80 + .30*noise(vec2(l.x*5., l.y*17.))); if (id < .5){ float moss = smoothstep(.45, .75, n.y*.7 + .55*noise(q.xz*7.))*(.35 + .5*gWild); s.col = mix(s.col, vec3(.12, .19, .06)*(.7 + .6*nz), moss);
      vec3 v = vec3(abs(l.x), l.yz); float dee = length(v - vec3(.150, .005, .400)), eye = smoothstep(.135, .105, dee)*smoothstep(.375, .345, l.z + .2*v.x), in_ = smoothstep(.17, .13, v.x)*smoothstep(-.27, -.31, l.y)*smoothstep(.37, .33, l.z); s.col *= 1. - .62*eye; s.glow = vec3(1., .40, .10)*eye*lived()*lampsOn()*(.55 + 1.1*smoothstep(.10, -.10, l.y) + .3*sin(gT*8.)*sin(gT*5.3)); s.glow += vec3(1., .42, .12)*in_*lived()*lampsOn()*.45*smoothstep(-.30, -.60, l.y); }
    s.col *= mix(.55, 1., smoothstep(-.02, .06, q.y)); }
  else if (k == M_HULL || k == M_WOOD || k == M_ROPE){
    s.col = mix(vec3(.20, .115, .060), vec3(.38, .24, .13), nz)*(.75 + .3*noise(vec2(bq.y*70., bq.x*9. + bq.z*7.)));
    if (k == M_ROPE) s.col = vec3(.42, .33, .20); if (k == M_WOOD && id == 1.) s.col = mix(vec3(.30, .20, .12), vec3(.48, .34, .20), h11(floor(q.x*34. + q.z*9.)))*(.7 + .5*nz);
    if (k == M_WOOD && id > 1.5 && id < 3.5 && abs(m.y) < .5){ bool big = id > 2.5; vec3 l = big ? q - vec3(TAVERN.x, .20, TAVERN.y) : q; if (big) l.xz = turn(l.xz, -.32); vec3 t = m; if (big) t.xz = turn(m.xz, -.32); s.col *= .85 + .3*step(.12, fract((abs(t.x) > .5 ? l.z : l.x)*32.));
      float u = big ? (abs(t.x) > .5 ? l.z + .03 : l.x) : 1., x = u - .130*clamp(floor(u/.130 + .5), -1., 1.), y = l.y - .095; if (big){ bool door = abs(t.z) > .5 && abs(u) < .065; float w = door ? max(abs(x) - .030, abs(l.y - .070) - .060) : max(abs(x) - .025, abs(y) - .025); if (abs(u) < .17){ s.col = mix(s.col, vec3(.05, .035, .025), step(w, 0.)); s.glow = vec3(1., .54, .18)*step(w, 0.)*lived()*lampsOn()*(door ? .9 : 1.25); } }
      else { float a = abs(m.x) > .5 ? q.z : q.x, c = abs(m.x) > .5 ? (q.x < 0. ? TOWER.y : SKULL.y - .10) : (q.x < 0. ? TOWER.x : SKULL.x - .02); float w = max(abs(a - c + (abs(m.x) > .5 ? .01 : 0.)) - .026, abs(q.y - (q.x < 0. ? 1.105 : 1.170)) - .034); s.col = mix(s.col, vec3(.05, .035, .025), step(w, 0.)); s.glow = vec3(1., .54, .18)*step(w, 0.)*lived()*lampsOn(); } }
    if (k == M_HULL){ vec4 P = SHIP(id < .5 ? 0 : 2), T = SHIP(id < .5 ? 1 : 3); vec3 l = q - P.xyz; l.xz = turn(l.xz, P.w); l.yz = turn(l.yz, T.y); l.xy = turn(l.xy, T.x); l /= max(T.w, .1); vec3 t = m; t.xz = turn(t.xz, P.w); bool side = abs(t.y) < .6; vec3 paint = id < .5 ? vec3(.30, .055, .035) : vec3(.74, .56, .16);
      s.col = side ? mix(vec3(.145, .085, .050), vec3(.25, .155, .090), h11(floor(l.y*62.)))*(.7 + .5*nz) : mix(vec3(.40, .28, .17), vec3(.52, .38, .24), h11(floor(l.x*60.)))*(.75 + .4*nz);
      if (side){ s.col = mix(s.col, paint, step(abs(l.y - .012), .017)); s.col = mix(s.col, vec3(.62, .43, .13), step(abs(l.y - .040), .0045) + step(abs(l.y - .143), .005)*step(l.z, -.19)); vec2 g = vec2(l.z - .085*(floor(l.z/.085) + .5), l.y - .012); s.col = mix(s.col, vec3(.03), step(max(abs(g.x), abs(g.y)) , .012)*step(abs(l.z), .36));
        if (l.z < -.452){ vec2 w = vec2(l.x - .045*floor(l.x/.045 + .5), l.y - (l.y > .125 ? .160 : .085)); float o = step(abs(w.x), .015)*step(abs(w.y), .019)*step(abs(l.x), .095); s.col = mix(s.col, vec3(.10, .08, .06), o); s.glow = vec3(1., .60, .22)*o*lampsOn()*(1. - gBreak*step(id, .5)); } }
      if (id < .5) s.col = mix(s.col, vec3(.10, .15, .10)*(.6 + .7*nz), .75*smoothstep(4.6, 5.4, gAge)); }
    s.col = mix(s.col, vec3(.10, .15, .05)*(.7 + .6*nz), .55*smoothstep(4.9, 5.2, gAge)*step(gAge, 6.)); }
  else if (k == M_SAIL) s.col = mix(vec3(.66, .58, .44), vec3(.80, .74, .62), nz)*(mod(id, 2.) < .5 ? 1. : 1.12);
  else if (k == M_FLAG){ vec4 P = SHIP(id < .5 ? 0 : 2), T = SHIP(id < .5 ? 1 : 3); vec3 l = q - P.xyz; l.xz = turn(l.xz, P.w); l.yz = turn(l.yz, T.y); l /= max(T.w, .1); vec2 v = l.zy - vec2(-.110, .735); if (id < .5){ float d = min(length(v*vec2(1., 1.1)) - .0165, max(abs(v.x) - .009, abs(v.y + .015) - .008)); d = max(d, -(length(vec2(abs(v.x) - .0065, v.y - .001)) - .0045)); s.col = mix(vec3(.022), vec3(.85), step(d, 0.)); } else s.col = min(abs(v.x), abs(v.y)) < .009 ? vec3(.70, .05, .05) : vec3(.84); }
  else if (k == M_THATCH) s.col = mix(mix(vec3(.38, .28, .13), vec3(.62, .48, .25), noise(vec2(q.x*50. + q.z*50., q.y*9.)))*(.75 + .35*nz), vec3(.12, .17, .06), .7*smoothstep(4.8, 5.1, gAge));
  else if (k == M_PALM) s.col = id > .5 ? vec3(.24, .13, .06) : mix(vec3(.27, .20, .13), vec3(.42, .33, .22), step(.35, fract(q.y*46.)))*(.8 + .3*nz);
  else if (k == M_LEAF) s.col = mix(vec3(.075, .200, .035), vec3(.210, .330, .065), .6*nz + .4*id);
  else if (k == M_BUSH) s.col = mix(vec3(.030, .115, .028), vec3(.120, .245, .050), .55*nz + .45*fract(id*7.))*(.65 + .7*noise(q.xz*50. + q.y*33.));
  else if (k == M_ROCK) s.col = mix(vec3(.17, .155, .14), vec3(.38, .345, .30), nz)*mix(.5, 1., smoothstep(.0, .07, q.y));
  else if (k == M_PEOPLE){ float f = mod(id, 7.); s.col = id > 21.5 ? mix(vec3(.10, .055, .03), vec3(.45, .30, .12), step(.6, h11(id))) : id > 20.5 ? vec3(.055, .045, .04) : id > 19.5 ? vec3(.62, .40, .28) : id > 13.5 ? vec3(.03, .035, .045) : id > 6.5 ? (f < 1. ? vec3(.90, .72, .10) : f < 2. ? vec3(.85, .20, .16) : f < 3. ? vec3(.10, .45, .62) : vec3(.85)) : (f < 1. ? vec3(.44, .06, .05) : f < 2. ? vec3(.70, .66, .56) : f < 3. ? vec3(.08, .14, .28) : f < 4. ? vec3(.34, .22, .10) : f < 5. ? vec3(.52, .36, .10) : vec3(.16, .24, .16)); }
  else if (k == M_CHEST){ vec3 l = q - vec3(MARK.x, 0., MARK.y); l.xz = turn(l.xz, -.45); s.col = mix(vec3(.28, .15, .07)*(.7 + .5*nz), vec3(.52, .40, .16), step(abs(abs(l.x) - .038), .006) + step(.0605, abs(l.x))); }
  else if (k == M_GOLD){ s.col = mix(vec3(.90, .56, .10), vec3(1., .80, .30), step(.5, noise(q.xz*130.))); s.spec = 1.; s.gloss = 24.; s.glow = vec3(1., .62, .12)*.34*gGold; }
  else if (k == M_FIRE){ s.col = vec3(.2); s.glow = mix(vec3(1., .72, .26), vec3(1., .22, .03), smoothstep(.02, .09, q.y - gBase.z))*3.4*gFire; }
  else if (k == M_GULL) s.col = mix(vec3(.80), vec3(.18), smoothstep(.0, 1., step(.62, nz)));
  else if (k == M_BOAT) s.col = id < .5 ? mix(vec3(.26, .15, .08), vec3(.42, .27, .15), h11(floor(bq.y*90.)))*(.8 + .3*nz) : id < 1.5 ? vec3(.80, .81, .80) : id < 2.5 ? vec3(.10, .16, .20) : vec3(.05);
  else if (k == M_SHADE){ vec2 at = mod(id, 2.) < .5 ? vec2(-1.62, 1.12) : vec2(-1.98, .82), v = q.xz - at; vec3 c = mod(id, 2.) < .5 ? vec3(.85, .13, .09) : vec3(.08, .40, .62); s.col = mix(c, vec3(.88), step(.5, fract(id > 1.5 ? v.y*14. : (atan(v.y, v.x)/TAU + .5)*6.))); }
  else if (k == M_LAMP){ s.col = vec3(.60, .46, .20); s.glow = vec3(1., .60, .22)*2.6*lampsOn()*(id > .5 ? id > 1.5 ? 0. : 1. : lived()); if (id > .5) s.glow *= id; }
  else if (k == M_MOON){ vec3 l = (q - gMoon.xyz)/.22; float sea = noise(l.xy*2.6 + 4.)*.65 + noise(l.xy*6.)*.35; s.col = vec3(.8); s.glow = vec3(.95, .93, .82)*mix(1.25, .70, smoothstep(.42, .66, sea))*gMoon.w; }
  else if (k == M_CLOUD) s.col = mix(vec3(.76, .77, .79), vec3(.22, .24, .28), gRain);
  else if (k == M_PLINTH){ float a = atan(p.z, p.x), brass = smoothstep(.022, .018, abs(p.y + .60))*step(3.2, length(p.xz)); s.col = mix(vec3(.105, .058, .032)*(.65 + .7*noise(vec2(a*5., p.y*60.))), vec3(.62, .42, .15), brass); s.spec = mix(.25, .9, brass); s.gloss = 40.; }
  return s;
}

vec3 tavernLamp(){ return vec3(TAVERN.x, .40, TAVERN.y + .26); }
void lamp(inout vec3 lit, vec3 q, vec3 m, vec3 at, vec3 tone, float reach){ vec3 d = at - q; float r = dot(d, d); lit += tone*(.35 + .65*max(dot(m, d)*inversesqrt(r), 0.))/(r + .015)*smoothstep(reach, reach*.2, sqrt(r)); }
vec3 localLight(vec3 p, vec3 n){                                                             // fire, lanterns, the cave, gold
  vec3 lit = vec3(0), q = loc(p), m = loc(n); float on = lampsOn(), live = lived()*on;
  if (gFire > .01) lamp(lit, q, m, vec3(CAMP.x, gBase.z + .10, CAMP.y), vec3(1., .46, .14)*.075*gFire*(.2 + .8*on)*(1. + .12*sin(gT*11.)*sin(gT*7.3)), 1.6);
  if (live > .01){ lamp(lit, q, m, tavernLamp(), vec3(1., .56, .20)*.070*live, 1.5); lamp(lit, q, m, vec3(SKULL.x, .12, SKULL.y + .30), vec3(1., .42, .12)*.050*live, 1.2); lamp(lit, q, m, vec3(TOWER.x, 1.15, TOWER.y + .22), vec3(1., .56, .20)*.020*live, .8); }
  if (gChest*gGold > .01) lamp(lit, q, m, vec3(MARK.x, gBase.y + .13, MARK.y), vec3(1., .62, .15)*.007*gChest*gGold, .6);
  if (gNew*on > .01) lamp(lit, q, m, vec3(-1.62, gBase.y + .16, 1.12), vec3(1., .62, .30)*.030*on*gNew, 1.3);
  return lit;
}
vec3 shadeSolid(vec3 rd, vec4 hit, vec3 p, vec3 n){
  Surf s = surface(hit, p, n); float ndl = max(dot(n, gL), 0.), sh = gSun, ao = gAO; if (hit.y == M_CLOUD || hit.y == M_SAIL) ndl = .35 + .55*ndl;
  vec3 lit = gLCol*ndl*sh + skyLight()*(.65 + .35*n.y)*ao*.95 + gLCol*vec3(.8, .75, .6)*.14*max(.4 - .5*n.y, 0.)*ao + localLight(p, n)*ao;
  return s.col*lit + (gLCol*sh + .5*localLight(p, n))*s.spec*pow(max(dot(n, normalize(gL - rd)), 0.), s.gloss) + s.glow;
}
// The bay. It asks map() nothing: the bed is ground(), and the wreck on it is painted.
vec3 shadeWater(vec3 rd, vec3 p, out vec3 n){
  vec3 q = loc(p); vec2 w = p.xz*17.; float e = .01, h0 = wave(q.xz); vec2 g = vec2(wave(q.xz + vec2(e, 0)) - h0, wave(q.xz + vec2(0, e)) - h0)/e;
  n = normalize(wor(vec3(-g.x, 1., -g.y)) + (.022 + .045*gRain)*vec3(sin(w.x + .6*w.y + gT*1.5) + sin(w.y*1.7 - gT*1.2), 0, cos(w.y - .5*w.x + gT*1.3) + sin(w.x*1.9 + gT*.9)));
  if (length(p.xz) > SEA_R - .01 && p.y < TIDE + h0 - .006) n = normalize(vec3(p.x, 0, p.z));
  vec3 sun = gLCol*gSun*max(gL.y, 0.), amb = skyLight(), rf = refract(rd, n, .75); float dep = max(p.y - ground(q.xz), 0.), run = min(dep/max(-rf.y, .3), 1.); vec2 at = q.xz + loc(rf*run).xz; float nz = noise(at*9.)*.6 + noise(at*31.)*.4;
  vec3 bed = mix(vec3(.62, .52, .34), vec3(.80, .70, .48), nz); bed = mix(bed, vec3(.10, .17, .08), .55*smoothstep(.58, .72, noise(at*3.2 + 5.))); float caust = pow(max(0., 1. - abs(sin(at.x*15. + 2.*sin(at.y*9. + gT)) + sin(at.y*17. + 2.*sin(at.x*8. - gT*.8)))*.8), 3.); 
  float sunk = smoothstep(4.34, 4.46, gAge); if (sunk > .01){ vec4 P = SHIP(0); vec2 v = turn(at - P.xz, P.w)/1.15; float hull = length(vec2(abs(v.x - .05) + .92, v.y)) - 1.069; bed = mix(bed, vec3(.075, .052, .034)*(.6 + .8*step(.25, fract(v.y*15.))), sunk*smoothstep(.02, -.02, max(hull, -v.y - .46))); }
  vec3 light = sun*(1. + 1.1*caust*exp(-dep*3.)*(1. - gRain)) + amb; if (gDive > .01) for (int i = 0; i < 4; i++){ vec4 M = MAN(i); vec2 v = at - M.xz; light += vec3(.75, 1., .90)*gDive*.05/(dot(v, v) + .02)*(.4 + .6*gNight); }
  vec3 deep = mix(vec3(.010, .200, .225), vec3(.020, .085, .100), gRain)*(sun*.75 + amb*1.1), col = mix(deep, bed*light*mix(vec3(1.), vec3(.35, .85, .82), 1. - exp(-run*5.)), exp(-run*vec3(4.2, 2.2, 2.0)*(1. + 1.5*gRain)));
  float fr = .03 + .97*pow(1. - max(dot(n, -rd), 0.), 5.); col = mix(col, backdrop(reflect(rd, n)), fr*.85); col += gLCol*gSun*pow(max(dot(n, normalize(gL - rd)), 0.), 220.)*1.6;
  vec3 lit = localLight(p, vec3(0, 1, 0)); col += lit*.10*(.5 + .5*sin(q.x*40. + 3.*sin(q.z*26. + gT*2.)));
  float edge = smoothstep(.050 + .018*sin(gT*.9 + q.x*3. + q.z*2.), .0, dep), line = .5 + .5*sin(dep*150. - gT*1.6 + 4.*noise(q.xz*6.)), crest = gRain*smoothstep(-.012, .034, h0)*smoothstep(.56, .80, noise(vec2(q.x*7. + q.z*4. + gT*.4, q.z*26. - q.x*14. - gT*1.2))); 
  for (int i = 0; i < 2; i++){ vec4 K = ROCKS[i]; float r = length(q.xz - K.xy) - K.z*1.05; edge = max(edge, .8*smoothstep(.05 + .05*gRain, .0, abs(r))); } vec2 v = vec2(abs(q.x - SKULL.x) - .30, q.z - SKULL.y - .42); edge = max(edge, .6*smoothstep(.04, .0, abs(max(v.x, v.y))));
  float foam = clamp(edge*(.45 + .55*line) + crest, 0., 1.)*smoothstep(.30, .60, noise(q.xz*34. + gT*.3) + .25); return mix(col, vec3(.86, .90, .90)*(sun + amb + lit*.5), .85*foam);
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
  vec3 tone = (gLCol*.55 + skyLight()*.9)*.95; float on = lampsOn();
  if (gWar > .01) for (int i = 0; i < 12; i++){                                                      // the two broadsides: flash, smoke, and a splash beside the other ship
    float f = float(i), c = gT*.23 + h11(f + 3.), k = fract(c), n = floor(c); bool ours = i % 2 == 0; vec4 A = SHIP(ours ? 0 : 2), B = SHIP(ours ? 2 : 0); vec2 al = vec2(sin(A.w), cos(A.w)), to = normalize(vec2(al.y, -al.x)*(ours ? 1. : -1.)); if (dot(to, B.xz - A.xz) < 0.) to = -to;
    vec2 at = A.xz + al*(h11(f*7. + n) - .5)*.56 + to*(.10 + .34*sqrt(k)); float s = .035 + .13*k; puff(col, ro, rd, tHit, vec3(at.x + .10*k, A.y + .035 + .22*k*k, at.y), s, tone*1.05, .75*gWar*smoothstep(0., .02, k)*(1. - k)); if (k < .05) halo(col, ro, rd, tHit, vec3(at.x, A.y + .03, at.y), vec3(1., .62, .20)*.0060*gWar*(1. - k/.05), .003);
    float j = (k - .16)/.22; if (j > 0. && j < 1.){ vec2 b = B.xz - to*(.20 + .20*h11(n + f)) + al*(h11(n*3. + f) - .5)*.9; for (int u = 0; u < 3; u++){ float y = float(u); puff(col, ro, rd, tHit, vec3(b.x, .02 + (.09 + .09*y)*4.*j*(1. - j), b.y), .030 + .012*j + .008*y, vec3(.90, .94, .95)*(gLCol*.6 + skyLight()), .8*gWar*(1. - j)); } }
  }
  if (gRain > .2) for (int i = 0; i < 6; i++){ float f = float(i), c = gT*.42 + h11(f + 9.), k = fract(c); vec4 K = ROCKS[i % 3]; puff(col, ro, rd, tHit, vec3(K.x - .10 + .24*(h11(floor(c) + f) - .5), .03 + .75*k*(1. - k), K.y + K.z + .02), .05 + .06*k, vec3(.85, .90, .92)*(gLCol*.7 + skyLight()), .65*gRain*(1. - k)); }
  if (gFire > .01){ halo(col, ro, rd, tHit, vec3(CAMP.x, gBase.z + .05, CAMP.y), vec3(1., .46, .14)*.0034*gFire*(.3 + .7*on), .006); for (int i = 0; i < 8; i++){ float k = fract(gT*.14 + float(i)/8.); puff(col, ro, rd, tHit, vec3(CAMP.x + .10*k*k + .015*sin(k*9. + float(i)), gBase.z + .12 + .55*k, CAMP.y), .02 + .07*k, tone, .22*gFire*(1. - k)*smoothstep(0., .1, k)); } }
  if (gChest*gGold > .01) halo(col, ro, rd, tHit, vec3(MARK.x, gBase.y + .07, MARK.y), vec3(1., .66, .18)*.0006*gChest*gGold, .004);
  if (on < .01) return col; float live = lived()*on;
  if (live > .01){ halo(col, ro, rd, tHit, tavernLamp(), vec3(1., .56, .20)*.0012*live, .004); for (int i = 0; i < 2; i++) halo(col, ro, rd, tHit, vec3(SKULL.x + (i == 0 ? -.15 : .15), .525, SKULL.y + .32), vec3(1., .40, .10)*.0011*live, .006); }
  halo(col, ro, rd, tHit, gMoon.xyz, vec3(.46, .52, .70)*.010*gMoon.w, .09);
  return col;
}

// ---- Safety view -----------------------------------------------------------
// f(p) claims a ball of radius f(p) around p is empty. So for any solid point q, f(p) <= |p - q| must hold. A quarter of
// the samples test the land, a quarter what stands on it, a quarter the built and moving things, a quarter the sea.
// Returns the violation, 0 if safe, -1 if no sample.
float safetyTest(vec2 px, float seed){
  int kind = int(mod(px.x, 4.)); gSea = kind == 3 ? 1. : 0.;
  for (int i = 0; i < 8; i++){
    vec3 a = h33(vec3(px, seed + float(i)*13.)); float r = 3.05*sqrt(a.x), g = a.y*TAU; vec3 q = vec3(r*cos(g), 0., r*sin(g)); q.y = kind == 3 ? TIDE - .08*a.z : ground(q.xz) + (kind == 0 ? -.05*a.z : a.z*a.z*.7);
    if (kind == 2){
      int k = int(a.x*31.99); vec3 c = k < 5 ? SHIP(0).xyz + vec3(0, .25, 0) : k < 8 ? SHIP(2).xyz + vec3(0, .25, 0) : k < 15 ? MAN(k - 8).xyz + vec3(0, .07, 0) : k < 17 ? BOAT(0).xyz : k < 20 ? vec3(TAVERN.x + .1, .15, TAVERN.y) : k < 24 ? vec3(SKULL.x, .55, SKULL.y + .1) : k < 25 ? vec3(TOWER.x, .95, TOWER.y) : k < 27 ? mix(ROPE_A, ROPE_B, a.y) - vec3(0, .1, 0) : k < 28 ? vec3(MARK.x, gBase.y + .06, MARK.y) : k < 29 ? vec3(CAMP.x, gBase.z + .06, CAMP.y) : k < 31 ? vec3(ROCKS[k - 29].x, .1, ROCKS[k - 29].y) : gMoon.xyz;
      q = c + (h33(vec3(px + 7., seed + float(i)*5.)) - .5)*(k < 8 || k > 19 && k < 24 ? vec3(1.1, 1.2, 1.1) : vec3(.6, .5, .6));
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
  setClock(iTime, iTime/45., .2175 + iTime/DAY_SECONDS);
  o = vec4(render(frag, iResolution.xy, vec3((m.x - .5)*TAU + .5, mix(.12, 1.2, m.y), 8.2)).rgb, 1.);
  o.rgb += (h21(frag) - .5)/255.;
}
#endif
