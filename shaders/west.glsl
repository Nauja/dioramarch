// Dioramarch, nineteenth scene: a town in the Wild West, from the first nugget to the film, in eight ages.
// One 4D signed distance field, f(x, y, z, t). Like the others it is a complete file:
// paste it into Shadertoy's Image tab.
//
// age counts chapters: 0 creek, 1 rush, 2 town, 3 railway, 4 duel, 5 robbery, 6 ghost town, 7 film.
// The sun moves on its own clock, and stands at noon for both duels. Rain, steam, dust and glows are drawn after the march.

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
#define M_BUTTE    3.
#define M_SHOP     4.
#define M_PLANK    5.
#define M_ROOF     6.
#define M_IRON     7.
#define M_RAIL     8.
#define M_TRAIN    9.
#define M_CAR      10.
#define M_CACTUS   11.
#define M_SAGE     12.
#define M_PEOPLE   13.
#define M_HORSE    14.
#define M_TENT     15.
#define M_DARK     16.
#define M_WEED     17.
#define M_LAMP     18.
#define M_SAIL     19.
#define M_PLINTH   20.
#define M_CLOUD    21.
#define M_MOON     22.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_BUTTE       1.
#define O_SHOP        2.
#define O_WATER_TOWER 3.
#define O_WINDMILL    4.
#define O_CHURCH      5.
#define O_MINE        6.
#define O_STATION     7.
#define O_TRAIN       8.
#define O_RAILWAY     9.
#define O_CACTUS      10.
#define O_SAGEBRUSH   11.
#define O_PERSON      12.
#define O_HORSE       13.
#define O_TENT        14.
#define O_TUMBLEWEED  15.
#define O_FILM_LAMP   16.
#define O_FILM_CAMERA 17.
#define O_MOON        18.
#define O_CLOUD       19.

// ---- Layout ----------------------------------------------------------------
// Local axes: x to the right, z towards the opening camera.
const vec2  D = vec2(.58104, .81388), R = vec2(.81388, -.58104);
vec3 loc(vec3 p){ return vec3(dot(p.xz, R), p.y, dot(p.xz, D)); }
vec3 wor(vec3 q){ vec2 w = q.x*R + q.z*D; return vec3(w.x, q.y, w.y); }
const float SEA_R   = 3.1;
const float TABLE_Y = -0.78;
const float BOUND_R = 3.35;
const float BOUND_Y = 2.75;
const float TIDE   = .150;                       // the creek
const float FLOOR  = .24;                        // the street
const float TRACK  = 1.78;                       // the railway runs along x
const float STREET = .66;
const vec2  MINE   = vec2(-1.22, -.66);
const vec2  TOWER  = vec2(-1.30, 1.40);
const vec2  MILL   = vec2(2.12, .42);
const vec2  CHURCH = vec2(1.42, -.86);
const vec2  STATION = vec2(1.30, 1.42);
const vec4  SHOP[6] = vec4[6](vec4(-1.04, .10, .150, .27), vec4(-.60, .07, .185, .25), vec4(-.06, .08, .240, .40), vec4(.52, .10, .200, .44), vec4(.98, .06, .150, .25), vec4(1.40, .10, .170, .30));      // bank, store, saloon, hotel, sheriff, undertaker: place, half width, height
const vec4  BUTTE[3] = vec4[3](vec4(.18, -2.02, .46, 1.22), vec4(1.62, -1.96, .32, .88), vec4(1.00, -2.44, .13, 1.02));      // place, radius, height
const float STEEP = .626;                        // ground() is never steeper than 1.24: 1/sqrt(1 + 1.25^2)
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
float gNight, gRain, gFall, gTown, gRust, gRail, gCamp, gShot, gBlast, gFilm, gRide, gLive, gDown, gMine, gLamp, gPan, gSea;
vec3  gL, gLCol, gLook;
vec4  gMan[7], gHorse[4], gWeed[3], gTent[5];    // place and heading; tents: place and turn
vec4  gMoon, gHalf, gHalf2, gBase, gTrain, gCart;       // gHalf: sizes of the people. gBase: ground at mine, tower, church, mill. gTrain: place, on the road, speed, size of the horses

float hill(vec2 q, vec2 c, float k){ q -= c; return exp(-dot(q, q)*k); }
float cone(vec2 q, vec2 c, float k, float w){ q -= c; float r = dot(q, q); return exp(-k*r/(sqrt(r) + w)); }
float span(float x, float a, float b, float c, float d){ return smoothstep(a, b, x)*(1. - smoothstep(c, d, x)); }
float creek(float z){ return -2.02 + .13*sin(2.1*z + .6); }
float ground(vec2 q){
  float x = q.x - .2, z = q.y - .85, r = sqrt(x*x*.42 + z*z), wild = smoothstep(.95, 1.75, r), c = q.x + 2.02 - .13*sin(2.1*q.y + .6);
  float h = FLOOR + wild*(.035*sin(2.7*q.x + 1.)*sin(2.4*q.y + .5) + .012*sin(6.3*q.x - 2.*q.y)) + 1.02*cone(q, vec2(-1.42, -1.42), 1.7, .32) + .34*hill(q, vec2(.18, -2.02), 2.2) + .24*hill(q, vec2(1.62, -1.96), 3.) + .16*hill(q, vec2(1.0, -2.44), 5.); return mix(h, TIDE - .065, exp(-19.*c*c)*smoothstep(-.80, .10, q.y));
}

void setClock(float t, float age, float day){
  gT = t; gAge = age; gS = fract(age); gHour = fract(day)*24.;
  float A = age, a = (gHour - 6.)/12.*PI, up = sin(a), e = up; bool isDay = up > 0.; gNight = 1. - smoothstep(-.2, .22, e); up = abs(up); if (!isDay) a -= PI;
  gRain  = span(A, 6.32, 6.43, 6.52, 6.62); gFall = 0.;
  gCamp  = smoothstep(.90, 1.10, A)*(1. - smoothstep(1.90, 2.05, A));
  gTown  = smoothstep(1.92, 2.45, A);
  gRust  = smoothstep(5.92, 6.25, A);
  gRail  = smoothstep(2.66, 3.22, A);
  gMine  = smoothstep(1.35, 1.60, A);
  gLive  = span(A, 2.30, 2.45, 5.88, 6.02);
  gFilm  = smoothstep(6.94, 7.06, A);
  gLamp  = smoothstep(.25, .75, gNight)*gLive;
  gShot  = max(exp(-900.*max(A - 4.575, 0.))*step(4.575, A), max(exp(-900.*max(A - 7.775, 0.))*step(7.775, A), exp(-900.*max(A - 7.952, 0.))*step(7.952, A)));
  gDown  = max(span(A, 4.578, 4.588, 4.72, 4.76), max(span(A, 7.778, 7.788, 7.83, 7.845), span(A, 7.955, 7.965, 7.99, 8.)));
  gBlast = smoothstep(5.614, 5.626, A)*(1. - smoothstep(5.64, 5.76, A));
  gPan   = 1. - smoothstep(1.84, 1.92, A);

  gBase = vec4(ground(MINE), ground(TOWER), ground(CHURCH), ground(MILL));
  gMoon = vec4(-1.5*cos(a) + .2, 1.80 + .52*up, -2.15 + .20*up, smoothstep(.35, .95, gNight)*(1. - gRain));
  gL = isDay ? normalize(vec3(-cos(a)*.95, .24 + up*1.05, .50)) : normalize(vec3(gMoon.x*.7, 1.5, -.55)); gL = wor(gL);
  gLCol = isDay ? mix(vec3(1., .44, .18), vec3(1., .93, .78), smoothstep(.05, .6, up))*1.50*smoothstep(0., .22, up) : vec3(.40, .52, .82)*.70*smoothstep(0., .25, up);
  gLCol *= 1. - .60*gRain;

  // The cart on the slope before the mine: height of the rails under it, how far out, and the slope between its wheels.
  float cz = .34 + .13*sin(t*.25)*max(gLive, gCamp), c0 = ground(MINE + turn(vec2(0, cz - .036), -.20)), c1 = ground(MINE + turn(vec2(0, cz + .036), -.20)); gCart = vec4(.5*(c0 + c1) + .014, cz, normalize(vec2(.072, c1 - c0)));

  // The train runs along +x. In age 3 it stops at the station, in age 5 it is stopped on the way.
  float x = A < 4.5 ? mix(-4.6, .95, 1. - pow(1. - clamp((A - 3.24)/.32, 0., 1.), 2.)) + 5.2*pow(clamp((A - 3.80)/.36, 0., 1.), 2.) : mix(-4.6, .30, 1. - pow(1. - clamp((A - 5.34)/.24, 0., 1.), 2.)) + 5.4*pow(clamp((A - 5.80)/.34, 0., 1.), 2.);
  float moving = max(span(A, 3.20, 3.24, 3.48, 3.56), max(smoothstep(3.80, 3.84, A)*step(A, 4.5), max(span(A, 5.32, 5.34, 5.52, 5.58), smoothstep(5.80, 5.84, A)*step(5., A))));
  gRide = span(A, 5.36, 5.48, 5.76, 5.94); gTrain = vec4(x, step(3.2, A)*step(A, 4.17) + step(5.3, A)*step(A, 6.15), moving, 0.);

  // Seven people. At the creek, in the street, at the station, face to face, round the train, behind the camera.
  float duel = max(span(A, 4.34, 4.42, 4.76, 4.84), span(A, 7.52, 7.60, 8., 8.1)), s0 = smoothstep(.12, .18, A), s1 = gCamp, s2 = gLive;
  for (int i = 0; i < 7; i++){
    float f = float(i), z = -.30 + .42*f + .05*sin(t*.11 + f*3.), s = 0.; vec2 m = vec2(creek(z) + (i % 2 == 0 ? .27 : -.27), z), see = vec2(i % 2 == 0 ? -1. : 1., 0.);
    if (A < 1.92){ s = i == 2 ? s0*(1. - smoothstep(1.86, 1.92, A)) : i == 4 ? smoothstep(.66, .72, A)*(1. - smoothstep(1.86, 1.92, A)) : s1*(1. - smoothstep(1.86, 1.92, A)); }
    else if (A < 6.5){
      float w = t*.10 + f*.9; m = vec2(-.9 + .36*f + .20*sin(w*2.), STREET + .05 + .10*sin(f*2.4) + .04*cos(w)); see = vec2(cos(w*2.), .3); s = s2;
      float st = span(A, 3.08, 3.30, 3.84, 4.10); m = mix(m, vec2(.55 + .20*f, 1.52 + .04*sin(f*5.)), st); see = mix(see, vec2(0, 1), st);
      if (i < 2){ m = mix(m, vec2(i == 0 ? -.62 : .66, STREET + .02), duel); see = mix(see, vec2(i == 0 ? 1. : -1., 0.), duel); } else { m = mix(m, vec2(SHOP[i - 1].x + .05, .33), duel); see = mix(see, vec2(.1*(3. - f), 1.), duel); }
      if (i > 2){ float rob = gRide; m = mix(m, vec2(-1.02 + .24*(f - 3.) + .03*sin(t*.5 + f), 1.52), rob); see = mix(see, vec2(0, 1), rob); }
    } else {
      s = gFilm; m = vec2(-.25 + .30*(f - 2.) + .02*sin(t*.4 + f), 1.36 + .06*sin(f*4.)); see = vec2(.05, -1.); if (i < 2){ m = vec2(i == 0 ? -.62 : .66, STREET + .02); see = vec2(i == 0 ? 1. : -1., 0.); }
    }
    gMan[i] = vec4(m.x, max(ground(m), TIDE - .04), m.y, atan(see.x, see.y)); if (i < 4) gHalf[i] = s; else gHalf2[i - 4] = s;
  }
  for (int i = 0; i < 4; i++){ float f = float(i); vec2 m = vec2(i < 2 ? -.24 + .31*f : .48 + .37*(f - 2.), .445), w = vec2(-1.42 + .30*f, 1.30 - .10*sin(f*2.)); float go = smoothstep(5.36, 5.56, A)*(1. - smoothstep(5.80, 6.02, A)); vec2 from = vec2(-2.35 + .2*f, .95); vec2 at = A < 5.2 || A > 6.03 ? m : mix(from, w, go); float hd = A < 5.2 ? (i % 2 == 0 ? -1.57 : 1.57) + .06*sin(t*.2 + f) : 1.57;      // along the porches, not into them
    gHorse[i] = vec4(at.x, ground(at), at.y, hd); }
  gHalf2.w = span(A, 2.40, 2.50, 5.06, 5.16) + span(A, 5.32, 5.40, 5.92, 6.02);
  for (int i = 0; i < 3; i++){ float f = float(i), k = fract(t*(.045 + .010*f) + f*.37), x = mix(-1.75, 2.5, k); vec2 m = vec2(x, STREET + .16*sin(f*4.) + .10*sin(x*2.)); float r = .060*smoothstep(0., .08, k)*smoothstep(1., .92, k)*gRust*(1. - .999*gFilm); gWeed[i] = vec4(m.x, ground(m) + r + .06*abs(sin(x*6. + f)), m.y, r); }
  for (int i = 0; i < 5; i++){ float f = float(i); vec2 m = i < 3 ? vec2(-1.42 + .08*sin(f*3.), -.02 + .46*f) : vec2(-.92, .30 + .52*(f - 3.)); gTent[i] = vec4(m.x, ground(m), m.y, 1.2 + .5*sin(f*2.6)); }
  float mid = max(span(A, 4.34, 4.44, 4.80, 4.92), span(A, 7.5, 7.62, 8., 8.1)); vec3 look = mix(vec3(.02, .44, .42), vec3(.0, .30, .60), mid); look = mix(look, vec3(-1.2, .28, .7), .60*(1. - smoothstep(1.70, 2.0, A))); look = mix(look, vec3(-.45, .30, 1.35), span(A, 5.42, 5.52, 5.84, 5.98)); gLook = wor(look);
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
// The host runs setClock in a vertex shader, captures these rows in a buffer, and
// every pass reads them back. Add a clock global here when you add one above.
// Lists are read straight from the buffer: copied into global arrays they would not fit the registers.
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i < 7) return gMan[i];
  if (i < 11) return gHorse[i - 7];
  if (i < 14) return gWeed[i - 11];
  if (i < 19) return gTent[i - 14];
  if (i == 19) return gMoon;
  if (i == 20) return gHalf;
  if (i == 21) return gBase;
  if (i == 22) return gHalf2;
  if (i == 23) return gTrain;
  if (i == 24) return gCart;
  if (i == 25) return vec4(gL, gT);
  if (i == 26) return vec4(gLCol, gAge);
  if (i == 27) return vec4(gLook, gS);
  if (i == 28) return vec4(gHour, gNight, gRain, gFall);
  if (i == 29) return vec4(gTown, gRust, gRail, gCamp);
  if (i == 30) return vec4(gShot, gBlast, gFilm, gRide);
  if (i == 31) return vec4(gLive, gDown, gMine, gLamp);
  if (i == 32) return vec4(gPan, 0., 0., 0.);
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gMoon = uClockRow[19];
  gHalf = uClockRow[20];
  gBase = uClockRow[21];
  gHalf2 = uClockRow[22];
  gTrain = uClockRow[23];
  gCart = uClockRow[24];
  gL = uClockRow[25].xyz; gT = uClockRow[25].w;
  gLCol = uClockRow[26].xyz; gAge = uClockRow[26].w;
  gLook = uClockRow[27].xyz; gS = uClockRow[27].w;
  gHour = uClockRow[28].x; gNight = uClockRow[28].y; gRain = uClockRow[28].z; gFall = uClockRow[28].w;
  gTown = uClockRow[29].x; gRust = uClockRow[29].y; gRail = uClockRow[29].z; gCamp = uClockRow[29].w;
  gShot = uClockRow[30].x; gBlast = uClockRow[30].y; gFilm = uClockRow[30].z; gRide = uClockRow[30].w;
  gLive = uClockRow[31].x; gDown = uClockRow[31].y; gMine = uClockRow[31].z; gLamp = uClockRow[31].w;
  gPan = uClockRow[32].x;
}
#endif
#endif
#if defined(DIORAMARCH_HOST) && PASS > 0
  #define MAN(i) uClockRow[(i)]
  #define HORSE(i) uClockRow[7 + (i)]
  #define WEED(i) uClockRow[11 + (i)]
  #define TENT(i) uClockRow[14 + (i)]
#else
  #define MAN(i) gMan[i]
  #define HORSE(i) gHorse[i]
  #define WEED(i) gWeed[i]
  #define TENT(i) gTent[i]
#endif

// ---- Ground ----------------------------------------------------------------
void land(inout vec3 res, vec3 p, vec3 q){ put(res, max(length(p.xz) - SEA_R, (q.y - gGround)*gSteep), M_LAND, 0.); }
void buttes(inout vec3 res, vec3 q){
  for (int i = 0; i < 3; i++){ own(res, O_BUTTE, float(i)); vec4 B = BUTTE[i]; vec3 l = q - vec3(B.x, .18, B.y); if (far(res, sdCyl(l - vec3(0, B.w*.5, 0), B.z*1.06 + .165, B.w*.5 + .10, .02), .08)) continue; l.xz = turn(l.xz, .3 + float(i));
    float flute = .022*sin(l.x*24. + 2.*sin(l.z*9.))*sin(l.z*21. + 1.) + .006*sin(l.x*47. + l.z*39.) + .005*sin(l.y*42.); float d = sdBox(l - vec3(0, B.w*.30, 0), vec3(B.z*.86, B.w*.34, B.z*.62)) - .055; d = min(d, sdBox(l - vec3(B.z*.06, B.w*.5, 0), vec3(B.z*.66, B.w*.46, B.z*.46)) - .045); put(res, (d + flute)*.56, M_BUTTE, float(i)); }
}

// ---- The town --------------------------------------------------------------
// The front looks along +z: a box, a taller false front, a porch.
void shop(inout vec3 res, vec3 l, float w, float h, float i){
  float ax = abs(l.x); bool two = h > .35; put(res, sdBox(l - vec3(0, h*.42 - .03, -.02), vec3(w - .012, h*.42 + .03, .135)), M_SHOP, i); put(res, max(sdBox(l - vec3(0, h*.5, .120), vec3(w, h*.5 + .03, .010)), dot(vec2(ax - w*.55, l.y - h), vec2(.64, .768)) - .012), M_SHOP, i + 10.);
  put(res, sdBox(l - vec3(0, .012, .195), vec3(w, .014, .070)), M_PLANK, 1.); vec3 v = l - vec3(0, .165, .200); v.yz = turn(v.yz, -.16); put(res, sdBox(v, vec3(w + .012, .006, .078)), M_ROOF, i); if (two){ put(res, sdBox(l - vec3(0, .235, .262), vec3(w, .005, .004)), M_PLANK, 0.); put(res, sdBox(vec3(l.x - .05*clamp(floor(l.x/.05 + .5), -floor(w/.05), floor(w/.05)), l.y - .205, l.z - .262), vec3(.0045, .034, .0040)), M_PLANK, 0.); }
  float n = w > .19 ? 3. : 2., c = 2.*w/n; float x = n > 2.5 ? min(abs(ax - w + .012), abs(ax - c*.5)) : min(abs(ax - w + .012), ax); put(res, sdBox(vec3(x, l.y - .085, l.z - .255), vec3(.0065, .080, .0065)), M_PLANK, 0.);
}
void town(inout vec3 res, vec3 q){
  if (gTown < .01) return; float lie = .05*gRust*(1. - gFilm);
  if (!far(res, sdBox(q - vec3(.18, .40, .12), vec3(1.42, .44, .28)), .08)) for (int i = 0; i < 6; i++){ own(res, O_SHOP, float(i)); vec4 H = SHOP[i]; float f = float(i), up = smoothstep(.10*f, .10*f + .45, gTown); if (up < .02) continue; vec3 l = q - vec3(H.x, FLOOR - (H.w + .16)*(1. - up), H.y); if (far(res, sdBox(l - vec3(0, H.w*.5, .05), vec3(H.z + .03, H.w*.5 + .05, .23)), .04)) continue; l.xy = turn(l.xy, lie*sin(f*2.3 + 1.)); shop(res, l, H.z, H.w, f); }
  own(res, O_CHURCH, 0.); { vec3 l = q - vec3(CHURCH.x, gBase.z - .85*(1. - smoothstep(.5, 1., gTown)), CHURCH.y); if (!far(res, sdBox(l - vec3(0, .34, 0), vec3(.20, .42, .26)), .06)){ l.xz = turn(l.xz, -.22); l.xy = turn(l.xy, lie*.7); vec2 n = vec2(.74, .673); float ax = abs(l.x), d = sdBox(l - vec3(0, .08, -.05), vec3(.115, .14, .17)); d = min(d, max(max(max(ax - .115, abs(l.z + .05) - .17), dot(vec2(ax, l.y), n) - .222), .15 - l.y)); d = min(d, sdBox(l - vec3(0, .20, .135), vec3(.050, .26, .050))); put(res, d, M_SHOP, 7.); put(res, max(max(abs(l.z + .05) - .185, ax - .145), abs(dot(vec2(ax, l.y), n) - .230) - .008), M_ROOF, 7.); vec3 t = l - vec3(0, .46, .135); put(res, max(dot(vec2(max(abs(t.x), abs(t.z)), t.y - .19), vec2(.94, .34)), -t.y)*.92, M_ROOF, 7.); put(res, min(sdCapsule(t, vec3(0, .17, 0), vec3(0, .255, 0), .0065, .0065), sdCapsule(t, vec3(-.022, .225, 0), vec3(.022, .225, 0), .0060, .0060)), M_PLANK, 2.); } }
  own(res, O_WINDMILL, 0.); { vec3 l = q - vec3(MILL.x, gBase.w - .95*(1. - smoothstep(.3, .9, gTown)), MILL.y); if (!far(res, sdBox(l - vec3(0, .42, 0), vec3(.20, .48, .20)), .06)){ vec3 m = vec3(abs(l.x), l.y, abs(l.z)); put(res, sdCapsule(m, vec3(.090, -.05, .090), vec3(.012, .64, .012), .0085, .0075), M_PLANK, 0.); float y = l.y - .20*clamp(floor(l.y/.20 + .5), 1., 2.), k = .090 - .122*(l.y - y); put(res, min(sdBox(vec3(m.x - k, y, m.z), vec3(.005, .005, k)), sdBox(vec3(m.x, y, m.z - k), vec3(k, .005, .005)))*.9, M_PLANK, 0.);
    vec3 v = l - vec3(0, .67, 0); v.xz = turn(v.xz, .5 + .1*sin(gT*.13)); put(res, sdCapsule(v, vec3(0, 0, -.14), vec3(0, 0, .055), .0085, .0085), M_IRON, 0.); put(res, sdBox(v - vec3(0, 0, -.16), vec3(.0035, .034, .045)), M_SAIL, 1.); vec3 b = v - vec3(0, 0, .060); b.xy = turn(b.xy, gT*.9); float a = atan(b.y, b.x), S = TAU/10., r = length(b.xy); a -= S*floor(a/S + .5); vec2 w = r*vec2(cos(a), sin(a)); put(res, sdBox(vec3(w.x - .092, w.y, b.z + .35*w.y), vec3(.058, .021, .0035))*.90, M_SAIL, 0.); } }
}
vec3 inCart(vec3 q){ vec3 c = q - vec3(MINE.x, gCart.x + .050 - .36*(1. - gMine), MINE.y); c.xz = turn(c.xz, .20); c.z -= gCart.y; return vec3(c.x, c.y*gCart.z - c.z*gCart.w, c.z*gCart.z + c.y*gCart.w); }
void works(inout vec3 res, vec3 q){                                                          // the mine, the water tower, the station
  if (gMine > .01){ own(res, O_MINE, 0.); vec3 l = q - vec3(MINE.x, gBase.x - .36*(1. - gMine), MINE.y); if (!far(res, sdBox(l - vec3(.03, .0, .20), vec3(.24, .34, .50)), .06)){ l.xz = turn(l.xz, .20); vec3 m = vec3(abs(l.x), l.yz); float d = sdBox(m - vec3(.100, .08, .02), vec3(.014, .13, .014)); d = min(d, sdBox(l - vec3(0, .205, .02), vec3(.135, .014, .016))); d = min(d, sdBox(vec3(m.x - .100, l.y - .08, l.z + .10), vec3(.012, .13, .014))); put(res, d, M_PLANK, 0.); put(res, sdBox(l - vec3(0, .06, -.10), vec3(.095, .135, .10)), M_DARK, 0.);
    vec3 c = inCart(q);
    float up = (q.y - gGround)/max(gMine, .05); put(res, max(max(abs(abs(l.x) - .034) - .0048, (abs(up - .006) - .008)*gSteep), abs(l.z - .310) - .260), M_RAIL, 0.); put(res, max(max(abs(l.x) - .054, (abs(up - .001) - .005)*gSteep), max(abs(l.z - .310) - .260, abs(l.z - .055*floor(l.z/.055 + .5)) - .011)), M_PLANK, 0.); put(res, max(sdBox(c, vec3(.040, .028, .054)) - .004, -sdBox(c - vec3(0, .030, 0), vec3(.034, .024, .048))), M_IRON, 1.); put(res, sdCyl(vec3(c.y + .034, abs(c.x) - .034, abs(c.z) - .034), .016, .005, .001), M_IRON, 0.); put(res, (length((c - vec3(0, .012, 0))*vec3(1., 1.3, .8)) - .040)*.76, M_IRON, 3.); } }
  if (gRail < .01) return;
  own(res, O_WATER_TOWER, 0.); vec3 l = q - vec3(TOWER.x, gBase.y - .85*(1. - smoothstep(.2, .8, gRail)), TOWER.y); if (!far(res, sdBox(l - vec3(0, .34, .06), vec3(.17, .42, .22)), .06)){ vec3 m = vec3(abs(l.x), l.y, abs(l.z)); l.xy = turn(l.xy, .04*gRust*(1. - gFilm)); put(res, sdCapsule(m, vec3(.100, -.06, .100), vec3(.078, .40, .078), .0110, .0110), M_PLANK, 0.); put(res, sdBox(vec3(m.x, l.y - .20, m.z), vec3(.092, .007, .092)), M_PLANK, 0.); put(res, sdCyl(l - vec3(0, .505, 0), .130, .105, .006), M_PLANK, 3.); float r = length(l.xz); put(res, max(dot(vec2(r, l.y - .705), vec2(.50, .866)), .610 - l.y), M_ROOF, 8.); put(res, sdCapsule(l, vec3(0, .43, .12), vec3(0, .36, .27), .0130, .0110), M_IRON, 0.); }
  own(res, O_STATION, 0.); l = q - vec3(STATION.x, FLOOR - .5*(1. - smoothstep(.3, .9, gRail)), STATION.y); if (!far(res, sdBox(l - vec3(-.12, .13, .04), vec3(.62, .22, .24)), .06)){ put(res, sdBox(l - vec3(-.15, .010, .14), vec3(.56, .022, .085)), M_PLANK, 1.); put(res, sdBox(l - vec3(.05, .09, -.08), vec3(.20, .12, .095)), M_SHOP, 8.); vec3 v = l - vec3(.05, .236, -.01); put(res, sdBox(v, vec3(.27, .010, .205)), M_ROOF, 9.); put(res, sdBox(vec3(abs(l.x - .05) - .25, l.y - .12, l.z - .175), vec3(.008, .11, .008)), M_PLANK, 0.); put(res, sdBox(l - vec3(-.40, .20, .06), vec3(.10, .028, .006)), M_SHOP, 9.); put(res, sdBox(vec3(abs(l.x + .40) - .08, l.y - .10, l.z - .06), vec3(.006, .11, .006)), M_PLANK, 0.); }
}
void railway(inout vec3 res, vec3 p, vec3 q){
  if (gRail < .01) return; own(res, O_RAILWAY, 0.); vec3 l = q - vec3(0, FLOOR, TRACK); float end = max(length(p.xz) - SEA_R + .01, l.x - mix(-3.2, 3.2, gRail)); if (far(res, max(max(abs(l.z) - .11, abs(l.y - .01) - .04), end), .05)) return;
  put(res, max(max(abs(l.y - .030) - .006, abs(abs(l.z) - .055) - .0055), end), M_RAIL, 0.); float x = l.x - (floor(l.x/.0769) + .5)*.0769;
  put(res, max(sdBox(vec3(x, l.y - .014, l.z), vec3(.018, .011, .090)), end), M_PLANK, 0.); float c = abs(l.x + 2.10) - .34; put(res, max(sdBox(vec3(abs(l.x + 2.05) - .10, l.y + .10, abs(l.z) - .07), vec3(.011, .11, .011)), max(c, end)), M_PLANK, 0.);      // sleepers, and the posts of the bridge
}
void train(inout vec3 res, vec3 p, vec3 q){
  if (gTrain.y < .5) return; vec3 l = q - vec3(gTrain.x, FLOOR + .036, TRACK); float cut = length(p.xz) - SEA_R + .02; if (far(res, max(sdBox(l - vec3(-.80, .12, 0), vec3(1.08, .17, .10)), cut), .08)) return;
  vec3 m = vec3(l.x, l.y, abs(l.z)); own(res, O_TRAIN, 0.); vec3 b = l - vec3(.02, .098, 0); float d = sdCyl(b.yxz, .046, .165, .006); put(res, max(d, cut), M_TRAIN, 0.); d = sdBox(l - vec3(-.195, .118, 0), vec3(.062, .072, .060)); d = max(d, -sdBox(l - vec3(-.215, .145, 0), vec3(.050, .026, .10))); put(res, max(d, cut), M_TRAIN, 1.); put(res, max(sdBox(l - vec3(-.200, .200, 0), vec3(.085, .007, .074)), cut), M_TRAIN, 2.); put(res, max(sdBox(l - vec3(-.03, .042, 0), vec3(.225, .012, .052)), cut), M_TRAIN, 2.);
  d = min(sdCapsule(l, vec3(.120, .13, 0), vec3(.120, .185, 0), .0130, .0150), max(abs(l.y - .205) - .022, (length(l.xz - vec2(.120, 0)) - .038 + .55*abs(l.y - .200))*.86)); d = min(d, sdCapsule(l, vec3(.010, .13, 0), vec3(.010, .160, 0), .0180, .0140)); put(res, max(d, cut), M_TRAIN, 3.); put(res, max(max(max(dot(vec2(l.x - .195, l.y - .055), vec2(.64, .768)) - .030, abs(l.z) - .056 + .35*(l.x - .19)), max(-l.y + .002, .185 - l.x))*.9, cut), M_TRAIN, 4.); put(res, max(length(l - vec3(.198, .150, 0)) - .0170, cut), M_LAMP, 1.);
  float wx = l.x - (l.x > .055 ? .115 : -.055 - .11*clamp(floor(-l.x/.11), 0., 1.)); put(res, max(sdCyl(vec3(wx, m.z - .056, l.y - (l.x > .055 ? .020 : .036)), l.x > .055 ? .022 : .038, .006, .001), cut), M_TRAIN, 5.);
  for (int i = 0; i < 3; i++){ own(res, O_TRAIN, float(i) + 1.); float f = float(i), c = i == 0 ? -.385 : -.385 - .43*f - .055, w = i == 0 ? .100 : .185; vec3 v = l - vec3(c, 0, 0); if (far(res, max(sdBox(v - vec3(0, .11, 0), vec3(w + .03, .13, .085)), cut), .04)) continue; d = i == 0 ? sdBox(v - vec3(0, .082, 0), vec3(w, .040, .055)) : sdBox(v - vec3(0, .116, 0), vec3(w, .072, .062)); if (i == 2 && gAge > 5.) d = max(d, .062*smoothstep(5.622, 5.628, gAge) - length((v - vec3(0, .12, .06))*vec3(.8, .8, 1.))); put(res, max(d, cut), M_CAR, f); if (i > 0) put(res, max(sdBox(v - vec3(0, .196, 0), vec3(w + .016, .009, .070)) - .003, cut), M_CAR, 4.); else put(res, max((length((v - vec3(0, .115, 0))*vec3(.55, 1.2, 1.)) - .046)*.8, cut), M_IRON, 2.); put(res, max(sdBox(v - vec3(0, .040, 0), vec3(w + .028, .010, .040)), cut), M_TRAIN, 2.);
    float u = abs(abs(v.x) - w + .055) - (i == 0 ? 0. : .028); put(res, max(sdCyl(vec3(u, abs(v.z) - .056, v.y - .020), .021, .006, .001), cut), M_TRAIN, 5.); }
}

// ---- Plants ----------------------------------------------------------------
bool plot(vec2 m, float r){
  if (length(m) > 2.94 - r || abs(m.y - TRACK) < .16 + r || abs(m.x - creek(m.y)) < .20 + r && m.y > -.7 || length(m - MINE - vec2(.05, .2)) < .42 + r || length(m - CHURCH) < .30 + r || length(m - MILL) < .18 + r || length(m - TOWER) < .22 + r || length(m - STATION) < .55 + r) return false;
  if (m.x > -1.62 - r && m.x < 1.78 + r && m.y > -.26 - r && m.y < 1.48 + r) return false;
  for (int i = 0; i < 3; i++) if (length(m - BUTTE[i].xy) < BUTTE[i].z*1.25 + r) return false; return true;
}
void cacti(inout vec3 res, vec3 q){
  if (far(res, max((q.y - gGround - .42)*gSteep, length(q.xz) - 2.98), .07)) return;
  const float C = .52; vec2 g = turn(q.xz, .55); float row = floor(g.y/C), off = h11(row + 23.)*C; vec2 c = vec2(floor((g.x + off)/C), row), mid = (c + .5)*C - vec2(off, 0.), e = .5*C - abs(g - mid); own(res, O_CACTUS, c.x + 64.*c.y);
  float wall = min(e.x, e.y) + .040; if (wall < res.x && gFree < .5) res = vec3(wall, 0., 0.);
  vec2 m = turn(mid + (h22(c + 3.) - .5)*.20, -.55); if (length(q.xz - m) - .115 > res.x) return; float k = h21(c + 7.), h = ground(m); if (k > .62 || h > .62 || !plot(m, .05)) return;
  float z = .72 + .7*k; vec3 l = (q - vec3(m.x, h, m.y))/z; l.xz = turn(l.xz, k*30.); float d = sdCapsule(l, vec3(0, -.04, 0), vec3(0, .25, 0), .026, .024); d = min(d, min(sdCapsule(l, vec3(0, .10, 0), vec3(.060, .115, 0), .015, .016), sdCapsule(l, vec3(.060, .115, 0), vec3(.062, .20, 0), .0165, .0155))); if (k > .22) d = min(d, min(sdCapsule(l, vec3(0, .145, 0), vec3(-.056, .155, 0), .015, .015), sdCapsule(l, vec3(-.056, .155, 0), vec3(-.058, .215, 0), .0155, .0145))); put(res, d*z, M_CACTUS, k);
}
void sage(inout vec3 res, vec3 q){
  if (far(res, max((q.y - gGround - .10)*gSteep, length(q.xz) - 3.0), .05)) return;
  const float C = .170; vec2 g = turn(q.xz, .95); float row = floor(g.y/C), off = h11(row + 5.)*C; vec2 c = vec2(floor((g.x + off)/C), row), mid = (c + .5)*C - vec2(off, 0.), e = .5*C - abs(g - mid); own(res, O_SAGEBRUSH, c.x + 64.*c.y);
  float wall = min(e.x, e.y) + .012; if (wall < res.x && gFree < .5) res = vec3(wall, 0., 0.);
  vec2 m = turn(mid + (h22(c + 31.) - .5)*.036, -.95); if (length(q.xz - m) - .054 > res.x) return; float k = h21(c + 17.); if (k > .06 + .80*smoothstep(.46, .72, noise(m*2.6 + 5.)) || !plot(m, .02)) return; float h = ground(m); if (h > .7) return;
  vec3 l = q - vec3(m.x, h + .010, m.y); float r = .020 + .026*fract(k*37.); vec3 a = l/r; put(res, (length(l*vec3(1., 1.25, 1.)) - r*(1. + .16*sin(a.x*4.6 + k*9.)*sin(a.y*4.2 + 1.)*sin(a.z*4.6)))*.68, k < .10 ? M_BUTTE : M_SAGE, k < .10 ? 5. : k);
}

// ---- People and small things -----------------------------------------------
void person(inout vec3 res, vec3 v, float s, float f, float swing, float hat){
  v /= s; vec3 m = vec3(abs(v.x), v.yz); float g = v.x > 0. ? 1. : -1., d = sdCapsule(m, vec3(.010, .058, 0), vec3(.011, .008, g*swing), .0105, .0095); d = min(d, sdCapsule(v, vec3(0, .066, 0), vec3(0, .096, .003), .0205, .0170)); d = min(d, sdCapsule(m, vec3(.020, .098, 0), vec3(.030, .070, .018 - g*swing), .0085, .0070)); put(res, d*s, M_PEOPLE, f);
  vec3 h = v - vec3(0, .130, .003); put(res, (length(h) - .0160)*s, M_PEOPLE, 20.); if (hat > .5) put(res, min(sdCyl(h - vec3(0, .009, 0), .0290, .0025, .001), length((h - vec3(0, .012, 0))*vec3(1., .9, 1.)) - .0150)*s, M_PEOPLE, 21.); else put(res, max(length(h - vec3(0, .003, -.002)) - .0180, -h.y + .004)*s, M_PEOPLE, 22. + f);
}
void horse(inout vec3 res, vec3 l, float s, float f, float run){
  l /= s; vec3 m = vec3(abs(l.x), l.yz); float d = sdCapsule(l, vec3(0, .118, -.052), vec3(0, .120, .048), .0310, .0290); vec3 H = vec3(0, .188 - .055*(1. - run)*step(.5, fract(f*.5)), .112); d = smin(d, sdCapsule(l, vec3(0, .128, .056), H, .0200, .0135), .012); d = min(d, sdCapsule(l, H, H + vec3(0, -.022, .040), .0145, .0105)); d = min(d, sdCapsule(m, H + vec3(.006, .008, -.004), H + vec3(.009, .026, -.006), .0050, .0030));
  for (int i = 0; i < 2; i++){ float z = i == 0 ? .046 : -.054, a = .040*run*sin(gT*9. + f + float(i)*2.6 + (l.x > 0. ? 0. : .9)); d = min(d, sdCapsule(m, vec3(.015, .100, z), vec3(.016, .008, z + a), .0115, .0080)); } put(res, d*s, M_HORSE, f); put(res, min(sdCapsule(l, vec3(0, .130, -.082), vec3(0, .065, -.105 - .03*run), .0085, .0060), sdCapsule(l, vec3(0, .160, .064), H + vec3(0, .016, -.012), .0095, .0070))*s, M_HORSE, 9.); put(res, sdBox(l - vec3(0, .146, -.004), vec3(.017, .008, .024)) *s, M_HORSE, 8.);
}
void folk(inout vec3 res, vec3 q){
  for (int i = 0; i < 7; i++){ float s = 1.12*(i < 4 ? gHalf[i] : gHalf2[i - 4]); if (s < .05) continue; own(res, O_PERSON, float(i)); vec4 F = MAN(i); vec3 v = q - F.xyz; if (far(res, length(v - vec3(0, .07, 0)) - (i == 1 ? .20 : .11), .04)) continue; v.xz = turn(v.xz, F.w); if (i == 1) { v.y -= .022*gDown; v.yz = turn(v.yz, 1.50*gDown); } person(res, v, s, float(i) + (gAge > 6.5 && i > 1 ? 7. : 0.), .012*sin(gT*3. + float(i)*2.)*(1. - gDown), gAge < 6.5 || i < 2 ? 1. : 0.); }
  float hs = 1.05*gHalf2.w; if (hs > .05) for (int i = 0; i < 4; i++){ own(res, O_HORSE, float(i)); vec4 H = HORSE(i); vec3 v = q - H.xyz; if (far(res, length(v - vec3(0, .13, 0)) - .20, .05)) continue; v.xz = turn(v.xz, H.w); float run = gTrain.z*step(5.3, gAge); v.y -= .012*abs(sin(gT*9. + float(i)))*run; horse(res, v, hs, float(i), run); if (gAge > 5.2 && i > 0) person(res, v - vec3(0, .092, -.004), hs*.9, float(i) + 1., 0., 1.); }
}
void camp(inout vec3 res, vec3 q){
  if (gCamp > .02) for (int i = 0; i < 5; i++){ own(res, O_TENT, float(i)); vec4 T = TENT(i); vec3 l = q - T.xyz; l.y += .22*(1. - smoothstep(.12*float(i), .12*float(i) + .5, gCamp)); if (far(res, length(l - vec3(0, .06, 0)) - .19, .05)) continue; l.xz = turn(l.xz, T.w); float ax = abs(l.x), d = max(dot(vec2(ax, l.y - .165), vec2(.82, .572)), max(abs(l.z) - .115, -l.y - .03)); d = max(d, -max(dot(vec2(ax, l.y - .125), vec2(.90, .436)), .09 - l.z)); put(res, d, M_TENT, float(i)); put(res, sdCapsule(vec3(l.x, l.y, abs(l.z) - .118), vec3(0, -.02, 0), vec3(0, .185, 0), .0065, .0055), M_PLANK, 0.); }
  if (gRust > .02 && gFilm < .98) for (int i = 0; i < 3; i++){ own(res, O_TUMBLEWEED, float(i)); vec4 W = WEED(i); if (W.w < .006) continue; vec3 l = q - W.xyz; if (far(res, length(l) - W.w*1.1, .03)) continue; l.xy = turn(l.xy, W.x/.06); vec3 a = l/W.w; put(res, (abs(length(l) - W.w*.80) - W.w*.10 + W.w*.16*sin(a.x*6. + 2.*a.y)*sin(a.y*6. + a.z)*sin(a.z*6. + 1.))*.52, M_WEED, 0.); }
  if (gFilm > .02){
    for (int i = 0; i < 2; i++){ own(res, O_FILM_LAMP, float(i)); vec2 at = i == 0 ? vec2(-1.12, 1.18) : vec2(1.12, 1.12); vec3 l = q - vec3(at.x, ground(at) - .6*(1. - gFilm), at.y); if (far(res, sdBox(l - vec3(0, .22, 0), vec3(.10, .28, .10)), .05)) continue; float a = atan(l.z, l.x), S = TAU/3.; a -= S*floor(a/S + .5); vec3 v = vec3(length(l.xz)*cos(a), l.y, length(l.xz)*sin(a)); put(res, min(sdCapsule(l, vec3(0, .08, 0), vec3(0, .40, 0), .0070, .0070), sdCapsule(v, vec3(0, .12, 0), vec3(.075, .0, 0), .0065, .0065)), M_IRON, 0.); vec3 b = l - vec3(0, .43, 0); b.xz = turn(b.xz, i == 0 ? 2.35 : -2.35); b.yz = turn(b.yz, .35); put(res, sdBox(b, vec3(.060, .045, .020)) - .004, M_IRON, 0.); put(res, sdBox(b - vec3(0, 0, .024), vec3(.052, .037, .003)), M_LAMP, 2.); }
    own(res, O_FILM_CAMERA, 0.); vec2 at = vec2(.02, 1.18); vec3 l = q - vec3(at.x, FLOOR - .4*(1. - gFilm), at.y); if (!far(res, sdBox(l - vec3(0, .12, 0), vec3(.09, .16, .12)), .05)){ float a = atan(l.z, l.x), S = TAU/3.; a -= S*floor(a/S + .5); vec3 v = vec3(length(l.xz)*cos(a), l.y, length(l.xz)*sin(a)); put(res, sdCapsule(v, vec3(0, .15, 0), vec3(.070, .0, 0), .0065, .0065), M_IRON, 0.); put(res, min(sdBox(l - vec3(0, .185, .010), vec3(.024, .026, .045)) - .003, sdCyl((l - vec3(0, .185, -.055)).xzy, .015, .020, .001)), M_IRON, 0.); put(res, sdCyl(vec3(abs(l.z - .012) - .026, l.x, l.y - .238), .024, .007, .001), M_IRON, 0.); }
  }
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
  cacti(res, q); sage(res, q);
  float b = (q.y - gGround - .36)*gSteep;        // everything small and low
  if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); } else { folk(res, q); railway(res, p, q); }
  camp(res, q); buttes(res, q); town(res, q); works(res, q); train(res, p, q);
  b = 1.50 - q.y; if (b > min(.15, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); } else { if (gMoon.w > .03){ own(res, O_MOON, 0.); put(res, length(q - gMoon.xyz) - .22*gMoon.w, M_MOON, 0.); } clouds(res, p); }
  own(res, 0., 0.);
  if (gSea > .5) put(res, max(max(length(p.xz) - SEA_R + .002, q.y - TIDE), max(abs(q.x - creek(q.z))*.95 - .24, -.95 - q.z)), M_WATER, 0.);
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
  vec3 day = mix(vec3(.84, .80, .70), vec3(.24, .50, .68), smoothstep(-.25, .45, rd.y)), dusk = mix(vec3(1., .42, .18), vec3(.40, .22, .40), smoothstep(-.2, .35, rd.y)), night = mix(vec3(.060, .066, .120), vec3(.012, .018, .056), smoothstep(-.2, .4, rd.y));
  vec3 c = mix(mix(day, dusk, smoothstep(0., .45, gNight)), night, smoothstep(.45, 1., gNight)); return mix(c, mix(vec3(.32, .32, .33), vec3(.04, .046, .062), gNight), .85*gRain);
}
vec3 skyLight(){ return mix(mix(vec3(.38, .42, .48), vec3(.066, .084, .160), gNight), mix(vec3(.28, .30, .32), vec3(.06, .075, .115), gNight), gRain); }
float filmOn(){ return gFilm*(.35 + .65*smoothstep(.2, .7, gNight)); }

struct Surf { vec3 col, glow; float spec, gloss; };
vec3 strata(float y, vec2 at, float nz){ float k = y*24. + .6*sin(at.x*2.3) + .5*sin(at.y*2.9) + .5*nz, l = mix(h11(floor(k) + 4.), h11(floor(k) + 5.), smoothstep(.55, 1., fract(k))); return mix(mix(vec3(.36, .100, .045), vec3(.56, .205, .090), l), vec3(.66, .38, .22), smoothstep(.82, .96, l))*(.82 + .30*nz); }
void landColor(vec3 p, vec3 n, vec3 q, inout Surf s){
  float nz = noise(q.xz*9.)*.6 + noise(q.xz*37.)*.4, r = length(q.xz), h = ground(q.xz), a = atan(q.z, q.x);
  if (r > SEA_R - .02 && n.y < .6){ float y = h - p.y; s.col = mix(vec3(.62, .34, .19), strata(p.y, q.xz, noise(vec2(a*24., p.y*40.))), smoothstep(.02, .06, y)); return; }
  vec3 sand = mix(vec3(.44, .185, .085), vec3(.60, .300, .150), nz)*(.88 + .16*noise(q.xz*80.)); sand = mix(sand, vec3(.50, .40, .20)*(.75 + .5*nz), .38*smoothstep(.40, .85, noise(q.xz*3.1 + 9.) + .25*(nz - .5)));
  vec3 col = mix(sand, strata(p.y, q.xz, nz), smoothstep(.80, .68, n.y + .2*(nz - .5)));
  float street = smoothstep(.36, .24, abs(q.z - STREET + .03*sin(q.x*3.)))*smoothstep(1.95, 1.65, abs(q.x - .15)); street = max(street, smoothstep(.10, .05, abs(q.x - 1.02 - .1*sin(q.z*3.)))*step(q.z, STREET)*smoothstep(-.85, -.7, q.z)); float rut = smoothstep(.35, .5, abs(fract((q.z - STREET)*11. + .3*sin(q.x*2.)) - .5)); col = mix(col, vec3(.58, .345, .200)*(.82 + .2*nz)*(1. - .18*rut), .8*street*smoothstep(.1, .6, gTown));
  float bed = smoothstep(.14, .10, abs(q.z - TRACK))*smoothstep(q.x - .1, q.x + .1, mix(-3.4, 3.4, gRail))*step(.01, gRail); col = mix(col, vec3(.34, .29, .25)*(.6 + .8*noise(q.xz*95.)), bed); col = mix(col, vec3(.20, .125, .075)*(.7 + .6*nz), bed*step(abs(fract(q.x*13.) - .5), .23)*step(abs(q.z - TRACK), .092));
  float dig = gMine*smoothstep(.50, .15, length((q.xz - MINE - vec2(.10, .40))*vec2(1.3, 1.))); col = mix(col, vec3(.50, .40, .32)*(.7 + .5*nz), dig*.8);
  col = mix(col, vec3(.13, .17, .06)*(.7 + .7*nz), smoothstep(.36, .20, abs(q.x - creek(q.z)) + .10*(nz - .5))*smoothstep(-.75, -.25, q.z + .2*(nz - .5))*smoothstep(TIDE - .01, TIDE + .035, h)*.8); col *= mix(.62, 1., smoothstep(-.005, .03, h - TIDE));
  s.col = col*(1. - .30*gRain); s.spec = .25*gRain; s.gloss = 20.;
}
// Paint belongs to the thing it is on: patterns are drawn in the coordinates of what moves, not of the ground under it.
vec3 body(float id, float k, vec3 q){
  if (k == M_HORSE){ vec4 F = HORSE(0); for (int i = 1; i < 4; i++){ vec4 G = HORSE(i); if (length(q - G.xyz) < length(q - F.xyz)) F = G; } q -= F.xyz; q.xz = turn(q.xz, F.w); }
  if (k == M_WEED){ vec4 F = WEED(0); for (int i = 1; i < 3; i++){ vec4 G = WEED(i); if (length(q - G.xyz) < length(q - F.xyz)) F = G; } q -= F.xyz; q.xy = turn(q.xy, F.x/.06); }
  if (k == M_CAR || k == M_IRON && id > 1.5 && id < 2.5) q.x -= gTrain.x;
  if (k == M_IRON && id > 2.5) q = inCart(q);
  return q;
}
Surf surface(vec4 hit, vec3 p, vec3 n){
  Surf s = Surf(vec3(.4), vec3(0), .08, 20.); vec3 q = loc(p), m = loc(n); float id = hit.z, k = hit.y; vec3 bq = body(id, k, q); float nz = noise(bq.xz*23. + bq.y*19.)*.6 + noise(bq.xy*61. + bq.z*47.)*.4, old = gRust*(1. - .7*gFilm);
  if (k == M_LAND) landColor(p, n, q, s);
  else if (k == M_WATER) s.col = vec3(.10, .16, .14);
  else if (k == M_BUTTE) s.col = id > 4.5 ? vec3(.46, .25, .15)*(.7 + .5*nz) : mix(strata(p.y, q.xz, nz), vec3(.66, .38, .21), .7*smoothstep(.6, .9, n.y))*(.72 + .4*noise(vec2(q.x*21. + q.z*17., q.y*3.)));
  else if (k == M_SHOP){
    int i = int(mod(id, 10.)); bool front = id > 9.5 && m.z > .5; vec3 l = q; float h = .3, w = .2; if (i < 6){ vec4 H = SHOP[i]; l = q - vec3(H.x, FLOOR, H.y); h = H.w; w = H.z; } else if (i == 7){ l = q - vec3(CHURCH.x, gBase.z, CHURCH.y); l.xz = turn(l.xz, -.22); m.xz = turn(m.xz, -.22); } else l = q - vec3(STATION.x, FLOOR, STATION.y);
    vec3 paint = i == 0 ? vec3(.62, .55, .42) : i == 1 ? vec3(.24, .40, .34) : i == 2 ? vec3(.56, .13, .085) : i == 3 ? vec3(.62, .46, .15) : i == 4 ? vec3(.30, .36, .46) : i == 5 ? vec3(.20, .17, .16) : i == 7 ? vec3(.78, .75, .68) : i == 9 ? vec3(.80, .74, .60) : vec3(.55, .30, .14);
    float board = fract(l.y*44.); vec3 wood = mix(vec3(.30, .20, .13), vec3(.45, .32, .21), h11(floor(l.y*44.) + float(i)*7.)), grey = vec3(.36, .33, .30)*(.6 + .6*h11(floor(l.y*44.) + float(i))); bool fresh = gFilm > .5 && front; s.col = mix(front || i > 6 ? paint : wood, grey, (front ? .80 : .9)*(fresh ? 0. : gRust)*(.55 + .45*nz))*(.80 + .3*nz)*(1. - .35*smoothstep(.40, .49, abs(board - .5)));
    float u = abs(m.x) > .5 ? l.z : l.x, lit = 0.;
    if (front){
      float y1 = l.y - .082, c = w*.62, x = abs(l.x) - c, win = max(abs(x) - w*.17, abs(y1) - .036), door = max(abs(l.x) - .030, l.y - .125); bool two = h > .35; float g = clamp(floor(l.x/(w*.62) + .5), -1., 1.)*w*.62, up = two ? max(abs(l.x - g) - .026, abs(l.y - .232) - .036) : 9.; float o = min(min(win, door), up);
      s.col = mix(s.col, mix(vec3(.78, .72, .60), grey, old), step(o, .007)*step(0., o)); s.col = mix(s.col, vec3(.045, .045, .05), step(o, 0.)); if (i == 2 && door < 0. && l.y < .10 && l.y > .035) s.col = vec3(.34, .18, .09)*(.6 + .5*step(.3, fract(l.y*90.))); else lit = step(o, 0.);
      vec2 v = vec2(l.x, l.y - (two ? h - .072 : h - .045)); float b = max(abs(v.x) - w*.66, abs(v.y) - .026); s.col = mix(s.col, mix(i == 2 ? vec3(.86, .66, .22) : vec3(.84, .80, .68), grey, old), step(b, 0.)); float cx = v.x*52., ch = h21(vec2(floor(cx), float(i))); vec2 t = vec2(fract(cx) - .5, v.y/.026); float ink = step(abs(t.x), .36)*step(abs(t.y), .62)*step(b, -.006)*step(.10, ch)*(1. - step(abs(t.x), .14)*step(abs(t.y - (ch > .5 ? .25 : -.2)), .30)); s.col = mix(s.col, vec3(.10, .05, .035), ink*.9);
    } else if (abs(m.y) < .5 && i < 9){ float c = i == 7 ? clamp(floor((u + .05)/.10 + .5), -1., 1.)*.10 - .05 : clamp(floor(u/.13 + .5), -1., 1.)*.13, y = l.y - (i == 7 ? .12 : .10); bool f = i == 7 && m.z > .5; float o = f ? max(abs(l.x) - .024, l.y - .13) : max(abs(u - c) - .017, abs(y) - .032); if (i == 7 && f && l.y > .3) o = max(abs(l.x) - .018, abs(l.y - .38) - .030); s.col = mix(s.col, vec3(.05, .05, .055), step(o, 0.)); lit = step(o, 0.)*(i == 7 ? .6 : .9); if (i == 9) lit = 0.; }
    s.glow = vec3(1., .56, .20)*lit*gLamp*(i == 2 ? 1.5 : .95); if (gFilm > .5) s.glow = vec3(0);
    if (i == 9 && abs(m.z) > .5){ vec2 v = vec2(q.x - STATION.x + .40, q.y - FLOOR - .20); float ink = step(.3, h21(floor(vec2(v.x*70., 1.))))*step(abs(v.y), .012)*step(abs(v.x), .08); s.col = mix(s.col, vec3(.08), ink); }
  }
  else if (k == M_PLANK) s.col = (id > 1.5 && id < 2.5 ? vec3(.80, .77, .70) : id > 2.5 ? mix(vec3(.34, .20, .11), vec3(.50, .32, .19), h11(floor(atan(q.z - TOWER.y, q.x - TOWER.x)*7.)))*(1. - .5*step(.42, abs(fract(q.y*9.) - .5))) : mix(vec3(.26, .165, .10), vec3(.46, .33, .215), id > .5 ? h11(floor(q.x*42.)) : nz))*(.75 + .4*nz)*mix(vec3(1.), vec3(.85, .92, 1.), .5*old);
  else if (k == M_ROOF) s.col = mix(id == 9. ? vec3(.36, .10, .07) : vec3(.27, .185, .13), vec3(.32, .30, .28), .7*old)*(.6 + .6*h21(floor(vec2(q.x*38., q.z*26. + q.y*30.))));
  else if (k == M_IRON) s = Surf(id > 2.5 ? mix(vec3(.30, .24, .20), vec3(.9, .62, .15), step(.72, noise(bq.xz*70.))) : id > 1.5 ? vec3(.24, .15, .08)*(.6 + .7*nz) : id > .5 ? vec3(.20, .12, .08) : vec3(.045), vec3(0), .5, 30.);
  else if (k == M_RAIL) s = Surf(mix(vec3(.32, .31, .31), vec3(.30, .14, .07), old), vec3(0), .8, 30.);
  else if (k == M_TRAIN){ s.col = id < .5 ? mix(vec3(.050, .055, .065), vec3(.70, .46, .14), step(abs(fract((q.x - gTrain.x)*9.) - .5), .07)) : id < 1.5 ? vec3(.42, .055, .035) : id < 2.5 ? vec3(.07) : id < 3.5 ? vec3(.055) : id < 4.5 ? vec3(.55, .075, .04) : vec3(.46, .065, .04); s.spec = .6; s.gloss = 30.; }
  else if (k == M_CAR){ if (id > 3.5) s.col = vec3(.10, .09, .085); else { float f = id, c = -.385 - .43*f - .055, x = q.x - gTrain.x - c, y = q.y - FLOOR - .036; s.col = id < .5 ? vec3(.055, .06, .07) : id < 1.5 ? vec3(.55, .42, .12) : vec3(.30, .11, .06); s.col *= .8 + .3*nz; if (id > .5 && id < 1.5 && abs(m.z) > .5){ float o = max(abs(fract(x*15.) - .5)/15. - .021, abs(y - .135) - .026); s.col = mix(s.col, vec3(.05, .06, .08), step(o, 0.)*step(abs(x), .17)); s.glow = vec3(1., .62, .26)*step(o, 0.)*step(abs(x), .17)*smoothstep(.3, .7, gNight); } if (id > 1.5 && abs(m.z) > .5){ s.col *= 1. - .35*step(.42, abs(fract(x*34.) - .5)); float o = abs(max(abs(x) - .060, abs(y - .115) - .056)); s.col = mix(s.col, vec3(.62, .48, .20), step(o, .004)); } s.spec = .3; if (id > 1.5) s.col *= 1. - .85*smoothstep(5.622, 5.628, gAge)*smoothstep(.13, .06, length(vec2(x, y - .12))); } }
  else if (k == M_CACTUS) s.col = mix(vec3(.080, .185, .070), vec3(.170, .300, .115), nz)*(.72 + .4*step(.35, fract(atan(m.z, m.x)*3.5)));
  else if (k == M_SAGE) s.col = mix(vec3(.21, .235, .125), vec3(.40, .37, .20), .6*nz + .4*fract(id*17.))*(.65 + .7*noise(q.xz*70. + q.y*43.));
  else if (k == M_PEOPLE){ float f = mod(id, 7.); s.col = id > 21.5 ? mix(vec3(.10, .055, .03), vec3(.45, .30, .12), step(.6, h11(id))) : id > 20.5 ? vec3(.16, .095, .05) : id > 19.5 ? vec3(.66, .43, .30) : id > 6.5 ? (f < 3. ? vec3(.10, .12, .16) : f < 4. ? vec3(.75, .30, .10) : f < 5. ? vec3(.15, .40, .50) : f < 6. ? vec3(.80, .78, .72) : vec3(.35, .12, .30)) : (f < 1. ? vec3(.055, .055, .065) : f < 2. ? vec3(.72, .66, .54) : f < 3. ? vec3(.42, .12, .07) : f < 4. ? vec3(.15, .22, .36) : f < 5. ? vec3(.36, .26, .13) : f < 6. ? vec3(.46, .15, .30) : vec3(.24, .32, .20)); }
  else if (k == M_HORSE) s.col = (id > 8.5 ? vec3(.05, .035, .025) : id > 7.5 ? vec3(.30, .10, .05) : id < 1. ? vec3(.34, .17, .08) : id < 2. ? vec3(.62, .50, .36) : id < 3. ? vec3(.13, .085, .06) : vec3(.40, .22, .11))*(.75 + .4*nz);
  else if (k == M_TENT){ s.col = mix(vec3(.58, .50, .37), vec3(.76, .69, .55), nz); s.glow = vec3(1., .52, .18)*.42*smoothstep(.3, .8, gNight)*gCamp*step(.3, h11(id + 2.)); }
  else if (k == M_DARK) s.col = vec3(.018, .013, .010);
  else if (k == M_WEED) s.col = mix(vec3(.30, .20, .09), vec3(.55, .41, .22), nz);
  else if (k == M_SAIL) s.col = mix(vec3(.62, .60, .55), vec3(.42, .22, .12), .7*old)*(id > .5 ? .8 : 1.);
  else if (k == M_LAMP){ s.col = vec3(.8, .75, .6); s.glow = id > 1.5 ? vec3(1., .92, .76)*3.2*filmOn() : vec3(1., .74, .36)*(.4 + 2.2*smoothstep(.3, .7, gNight)); }
  else if (k == M_MOON){ vec3 l = (q - gMoon.xyz)/.22; float sea = noise(l.xy*2.6 + 4.)*.65 + noise(l.xy*6.)*.35; s.col = vec3(.8); s.glow = vec3(.95, .93, .82)*mix(1.25, .70, smoothstep(.42, .66, sea))*gMoon.w; }
  else if (k == M_CLOUD) s.col = mix(vec3(.80, .77, .73), vec3(.30, .31, .34), gRain);
  else if (k == M_PLINTH){ float a = atan(p.z, p.x), brass = smoothstep(.022, .018, abs(p.y + .60))*step(3.2, length(p.xz)); s.col = mix(vec3(.105, .058, .032)*(.65 + .7*noise(vec2(a*5., p.y*60.))), vec3(.62, .42, .15), brass); s.spec = mix(.25, .9, brass); s.gloss = 40.; }
  return s;
}

void lamp(inout vec3 lit, vec3 q, vec3 m, vec3 at, vec3 tone, float reach){ vec3 d = at - q; float r = dot(d, d); lit += tone*(.35 + .65*max(dot(m, d)*inversesqrt(r), 0.))/(r + .015)*smoothstep(reach, reach*.2, sqrt(r)); }
vec3 localLight(vec3 p, vec3 n){                                                             // the saloon and its neighbours, the film's lamps, the blast
  vec3 lit = vec3(0), q = loc(p), m = loc(n);
  if (gLamp > .01) for (int i = 0; i < 6; i++) lamp(lit, q, m, vec3(SHOP[i].x, FLOOR + .13, .42), vec3(1., .56, .20)*(i == 2 ? .034 : .013)*gLamp, i == 2 ? 1.2 : .8);
  if (gCamp*gNight > .01) for (int i = 0; i < 5; i++) lamp(lit, q, m, TENT(i).xyz + vec3(0, .10, 0), vec3(1., .52, .18)*.014*gCamp*gNight, .8);
  float on = filmOn(); if (on > .01) for (int i = 0; i < 2; i++) lamp(lit, q, m, i == 0 ? vec3(-1.02, FLOOR + .42, 1.06) : vec3(1.02, FLOOR + .42, 1.00), vec3(1., .90, .72)*.15*on, 2.2);
  if (gBlast > .01) lamp(lit, q, m, vec3(gTrain.x - 1.30, FLOOR + .16, TRACK + .16), vec3(1., .55, .18)*.30*gBlast*gBlast*(1. - smoothstep(5.63, 5.66, gAge)), 2.);
  return lit;
}
vec3 shadeSolid(vec3 rd, vec4 hit, vec3 p, vec3 n){
  Surf s = surface(hit, p, n); float ndl = max(dot(n, gL), 0.), sh = gSun, ao = gAO; if (hit.y == M_CLOUD || hit.y == M_TENT) ndl = .35 + .55*ndl;
  vec3 local = localLight(p, n), lit = gLCol*ndl*sh + skyLight()*(.65 + .35*n.y)*ao*.95 + gLCol*vec3(.85, .55, .35)*.17*max(.4 - .5*n.y, 0.)*ao + local*ao;
  return s.col*lit + (gLCol*sh + .5*local)*s.spec*pow(max(dot(n, normalize(gL - rd)), 0.), s.gloss) + s.glow;
}
// The creek. It asks map() nothing: its bed is ground().
vec3 shadeWater(vec3 rd, vec3 p, out vec3 n){
  vec3 q = loc(p); float c = creek(q.z); vec2 w = vec2((q.x - c)*30., q.z*13. - gT*1.6); n = normalize(wor(vec3(.050*sin(w.x + 1.7*sin(w.y)), 1., .050*cos(w.y + .8*sin(w.x)))));
  if (length(p.xz) > SEA_R - .01 && p.y < TIDE - .004) n = normalize(vec3(p.x, 0, p.z));
  vec3 sun = gLCol*gSun*max(gL.y, 0.), amb = skyLight(); float dep = max(TIDE - ground(q.xz), 0.), nz = noise(q.xz*30.); vec3 bed = mix(vec3(.30, .20, .12), vec3(.55, .40, .25), nz); bed = mix(bed, vec3(1., .70, .15), .8*gPan*step(.90, noise(q.xz*62. + 3.)));
  vec3 col = mix(bed*(sun + amb), vec3(.05, .17, .17)*(sun + amb*1.3), 1. - exp(-dep*17.)); col = mix(col, backdrop(reflect(rd, n)), .06 + .80*pow(1. - max(dot(n, -rd), 0.), 4.)); col += gLCol*gSun*pow(max(dot(n, normalize(gL - rd)), 0.), 160.)*1.3 + localLight(p, vec3(0, 1, 0))*.08;
  float foam = smoothstep(.62, .80, noise(vec2((q.x - c)*24., q.z*7. - gT*.9)))*.45 + smoothstep(.018, .0, dep)*.35; return mix(col, vec3(.86, .88, .86)*(sun + amb), foam);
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
  vec3 tone = (gLCol*.55 + skyLight()*.9)*.95, dust = tone*vec3(.95, .66, .44);
  if (gTrain.y > .5){ float X = gTrain.x + .12, go = .35 + .65*gTrain.z; if (X > -3.2 && X < 3.6) for (int i = 0; i < 14; i++){ float k = fract(gT*.33 + float(i)/14.), x = X - (1.3*k)*gTrain.z - .10*k; if (abs(x) > 2.75) continue; puff(col, ro, rd, tHit, vec3(x, FLOOR + .29 + .42*sqrt(k), TRACK - .10*k + .03*sin(k*9. + float(i))), .030 + .110*k, tone*1.05, .62*go*(1. - k)*smoothstep(0., .06, k)); }
    if (gBlast > .01){ float b = clamp((gAge - 5.622)/.14, 0., 1.); for (int i = 0; i < 9; i++){ float f = float(i), an = f*2.4, r = .30*sqrt(b); puff(col, ro, rd, tHit, vec3(gTrain.x - 1.30 + r*cos(an), FLOOR + .14 + .55*sqrt(b)*(.3 + .7*h11(f)), TRACK + .06 + .6*r*sin(an)), .05 + .16*sqrt(b), mix(vec3(1.6, .70, .18), dust*.7, smoothstep(.0, .25, b)), .75*gBlast); } halo(col, ro, rd, tHit + .2, vec3(gTrain.x - 1.30, FLOOR + .16, TRACK + .10), vec3(1., .60, .20)*.020*gBlast*gBlast*(1. - smoothstep(5.628, 5.65, gAge)), .01); } }
  if (gRide*gTrain.z > .01) for (int i = 0; i < 8; i++){ vec4 H = HORSE(i % 4); float k = fract(gT*.9 + float(i)*.31); puff(col, ro, rd, tHit, vec3(H.x - .10 - .25*k, H.y + .02 + .06*k, H.z), .03 + .06*k, dust, .45*gRide*gTrain.z*(1. - k)); }
  if (gRust > .01) for (int i = 0; i < 10; i++){ float f = float(i), k = fract(gT*.05 + f*.1); vec2 at = vec2(mix(-1.8, 2.3, k), STREET + .5*(h11(f + 2.) - .5)); puff(col, ro, rd, tHit, vec3(at.x, FLOOR + .05 + .05*sin(k*9. + f), at.y), .12 + .08*h11(f), dust, .20*gRust*(1. - gFilm)*(1. - gRain)*smoothstep(0., .2, k)*smoothstep(1., .8, k)); }
  if (gShot > .01) for (int i = 0; i < 2; i++){ vec4 M = MAN(i); halo(col, ro, rd, tHit, vec3(M.x + (i == 0 ? .07 : -.07), M.y + .11, M.z), vec3(1., .72, .30)*.0030*gShot, .0010); }
  float sm = max(span(gAge, 4.574, 4.576, 4.585, 4.62), span(gAge, 7.774, 7.776, 7.785, 7.82)); if (sm > .01) for (int i = 0; i < 2; i++){ vec4 M = MAN(i); puff(col, ro, rd, tHit, vec3(M.x + (i == 0 ? .10 : -.10), M.y + .13, M.z), .05, tone, .6*sm); }
  if (gLamp > .01) halo(col, ro, rd, tHit, vec3(SHOP[2].x, FLOOR + .13, .40), vec3(1., .56, .20)*.0016*gLamp, .010);
  float on = filmOn(); if (on > .01) for (int i = 0; i < 2; i++) halo(col, ro, rd, tHit, i == 0 ? vec3(-1.10, FLOOR + .43, 1.16) : vec3(1.10, FLOOR + .43, 1.10), vec3(1., .90, .72)*.0022*on, .005);
  halo(col, ro, rd, tHit, gMoon.xyz, vec3(.46, .52, .70)*.010*gMoon.w, .09);
  return col;
}

// ---- Safety view -----------------------------------------------------------
// f(p) claims a ball of radius f(p) around p is empty. So for any solid point q, f(p) <= |p - q| must hold. A quarter of
// the samples test the land, a quarter what stands on it, a quarter the built and moving things, a quarter the creek.
// Returns the violation, 0 if safe, -1 if no sample.
float safetyTest(vec2 px, float seed){
  int kind = int(mod(px.x, 4.)); gSea = kind == 3 ? 1. : 0.;
  for (int i = 0; i < 8; i++){
    vec3 a = h33(vec3(px, seed + float(i)*13.)); float r = 3.05*sqrt(a.x), g = a.y*TAU; vec3 q = vec3(r*cos(g), 0., r*sin(g)); if (kind == 3) q = vec3(creek(mix(-.7, 2.2, a.y)) + .2*(a.x - .5), 0., mix(-.7, 2.2, a.y)); q.y = kind == 3 ? TIDE - .08*a.z : ground(q.xz) + (kind == 0 ? -.05*a.z : a.z*a.z*.6);
    if (kind == 2){
      int k = int(a.x*39.99); vec3 c = k < 7 ? MAN(k).xyz + vec3(0, .07, 0) : k < 11 ? HORSE(k - 7).xyz + vec3(0, .12, 0) : k < 14 ? WEED(k - 11).xyz : k < 19 ? TENT(k - 14).xyz + vec3(0, .08, 0) : k < 25 ? vec3(SHOP[k - 19].x, FLOOR + .2, SHOP[k - 19].y + .1) : k < 30 ? vec3(gTrain.x - .22*float(k - 25), FLOOR + .12, TRACK) : k < 33 ? vec3(BUTTE[k - 30].x, .8, BUTTE[k - 30].y) : k == 33 ? vec3(MINE.x, gBase.x + .1, MINE.y) : k == 34 ? vec3(TOWER.x, gBase.y + .4, TOWER.y) : k == 35 ? vec3(MILL.x, gBase.w + .5, MILL.y) : k == 36 ? vec3(CHURCH.x, gBase.z + .3, CHURCH.y) : k == 37 ? vec3(STATION.x, FLOOR + .15, STATION.y) : k == 38 ? vec3(0, .4, 1.18) : gMoon.xyz;
      q = c + (h33(vec3(px + 7., seed + float(i)*5.)) - .5)*(k > 29 && k < 33 ? vec3(1.1, 1.3, 1.1) : vec3(.6, .5, .6));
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
