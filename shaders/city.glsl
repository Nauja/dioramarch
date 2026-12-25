// Dioramarch, twelfth scene: one piece of land through fourteen centuries, from a farm to
// neon towers and back to a forest. One 4D signed distance field, f(x, y, z, t). Like the
// others it is a complete file: paste it into Shadertoy's Image tab.
//
// Here `age` counts chapters, not years; the whole part picks the chapter. Every lot has
// its own clock, a little ahead of or behind the others. Only an oak and a church stay.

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

#define MAX_STEPS   150
#define SHADOW_STEPS 34
#define WATER_STEPS  8
#define STEP_SCALE  0.95

// ---- Material IDs ----------------------------------------------------------
#define M_LAND     1.
#define M_WATER    2.
#define M_WALL     3.
#define M_ROOF     4.
#define M_CHURCH   5.
#define M_TREE     6.
#define M_TRUNK    7.
#define M_LAMP     8.
#define M_CAR      9.
#define M_SIGN     10.
#define M_METAL    11.
#define M_SKIN     12.
#define M_CLOTH    13.
#define M_DEER     14.
#define M_WOOD     15.
#define M_CLOUD    16.
#define M_PLINTH   17.
#define M_STONE    18.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_TREE         1.
#define O_CHURCH       2.
#define O_LAMP         3.
#define O_BUILDING     4.
#define O_FOUNTAIN     5.
#define O_MARKET_STALL 6.
#define O_OAK          7.
#define O_WINDMILL     8.
#define O_HAYSTACK     9.
#define O_CART         10.
#define O_CAR          11.
#define O_PERSON       12.
#define O_DEER         13.
#define O_CLOUD        14.

// ---- Layout ----------------------------------------------------------------
// Local axes: x to the right, z towards the opening camera.
const vec2  D = vec2(.58104, .81388), R = vec2(.81388, -.58104);
vec3 loc(vec3 p){ return vec3(dot(p.xz, R), p.y, dot(p.xz, D)); }
vec3 wor(vec3 q){ vec2 w = q.x*R + q.z*D; return vec3(w.x, q.y, w.y); }
const float SEA_R   = 3.1;
const float TABLE_Y = -0.78;
const float BOUND_R = 3.35;
const float BOUND_Y = 2.62;
const float LOT    = .46;                        // one building per lot, streets along the borders
const float BASE   = .06;
const float gTide  = 0.;
const vec2  OAK    = vec2(.23, .23), CHURCH = vec2(-.69, .23), FOUNT = vec2(-.23, .23), MILL = vec2(1.15, .69);
const vec2  WORKS[3] = vec2[3](vec2(1.61, .23), vec2(-1.61, -.69), vec2(.23, -1.61));
float gFree = 0.;                                // 1: occlusion() asks, lot borders do not count. 2: the FBX export, no borders at all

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
float gNight, gRain, gA;
vec3  gL, gLCol;
float gSea;                                     // 1: map() includes the water (there is none here)
float gCeil, gOak, gChurch, gWild;              // tallest roof, size of the oak, church, nature
float gWorks, gCarts, gCars, gFly, gFolk, gDeer, gNeon, gLamps;
vec3  gLook;

float span(float x, float a, float b, float c, float d){ return smoothstep(a, b, x)*(1. - smoothstep(c, d, x)); }
float ground(vec2 q){ return BASE; }

void setClock(float t, float age, float day){
  gT = t; gAge = age; gS = fract(age); gHour = fract(day)*24.; float A = min(age, 7.999); gA = A;
  float a = (gHour - 6.)/12.*PI, up = sin(a), e = up;
  bool isDay = up > 0.; gNight = 1. - smoothstep(-.2, .22, e); up = abs(up); if (!isDay) a -= PI;
  gWorks = span(A, 3.08, 3.30, 4.25, 4.50);
  gRain  = span(A, 6.36, 6.42, 6.74, 6.80);
  gL = normalize(vec3(-cos(a), .14 + up*1.10, .62));
  gLCol = isDay ? mix(vec3(1., .42, .16), vec3(1., .92, .78), smoothstep(.05, .6, up))*1.9*smoothstep(0., .22, up)
                : vec3(.30, .42, .75)*.62*smoothstep(0., .25, up);
  gLCol *= 1. - .62*max(gRain, .35*gWorks);
  float T[8] = float[8](.50, .66, .66, .70, .92, 1.36, 1.92, 1.92); gCeil = max(T[int(max(A - .2, 0.))], T[int(min(A + .2, 7.))]);
  gOak = .30 + .62*smoothstep(0., 3., A) + .55*smoothstep(6.9, 7.8, A);
  gChurch = smoothstep(1.02, 1.40, A);
  gWild = smoothstep(6.98, 7.55, A);
  gCarts = span(A, .10, .20, 3.85, 4.); gCars = span(A, 4.05, 4.20, 6.05, 6.20); gFly = span(A, 6.02, 6.20, 6.88, 6.98);
  gFolk = span(A, .05, .12, 6.86, 6.95); gDeer = smoothstep(7.35, 7.50, A);
  gNeon = span(A, 5.95, 6.25, 6.88, 7.02); gLamps = span(A, 2.95, 3.15, 6.9, 7.0);
  gLook = wor(vec3(0, .20 + .25*span(A, 4.9, 5.4, 6.9, 7.2), .10));
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
// The host runs setClock in a vertex shader, captures these rows in a buffer, and
// every pass reads them back. Add a clock global here when you add one above.
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i == 0) return vec4(gL, gT);
  if (i == 1) return vec4(gLCol, gAge);
  if (i == 2) return vec4(gLook, gS);
  if (i == 3) return vec4(gHour, gNight, gRain, gA);
  if (i == 4) return vec4(gCeil, gOak, gChurch, gWild);
  if (i == 5) return vec4(gWorks, gCarts, gCars, gFly);
  if (i == 6) return vec4(gFolk, gDeer, gNeon, gLamps);
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gL = uClockRow[0].xyz;
  gT = uClockRow[0].w;
  gLCol = uClockRow[1].xyz;
  gAge = uClockRow[1].w;
  gLook = uClockRow[2].xyz;
  gS = uClockRow[2].w;
  gHour = uClockRow[3].x;
  gNight = uClockRow[3].y;
  gRain = uClockRow[3].z;
  gA = uClockRow[3].w;
  gCeil = uClockRow[4].x;
  gOak = uClockRow[4].y;
  gChurch = uClockRow[4].z;
  gWild = uClockRow[4].w;
  gWorks = uClockRow[5].x;
  gCarts = uClockRow[5].y;
  gCars = uClockRow[5].z;
  gFly = uClockRow[5].w;
  gFolk = uClockRow[6].x;
  gDeer = uClockRow[6].y;
  gNeon = uClockRow[6].z;
  gLamps = uClockRow[6].w;
}
#endif
#endif

// ---- One lot ---------------------------------------------------------------
// x: chapter this lot lives in, y: how far its building has risen, z: decay
vec3 lotClock(vec2 c){
  float k = h21(c + 17.), r = length((c + .5)*LOT), L = gA + .30*k - .15; if (k > .84 && L > 4.) L = max(L - 1. + smoothstep(6.0, 6.9, L), 4.);              // some owners sell late
  float s = floor(clamp(L, 0., 7.)), f = clamp(L - s, 0., 1.), g = (s < 1. || s > 6.5 ? 1. : smoothstep(0., .16, f))*(s > 5.5 ? 1. : 1. - smoothstep(.88, 1., f));
  if (s > .5 && s < 2.5 && r > .75 + .75*s) return vec3(0., s < 1.5 ? 1. : g, 0.);                                                // fields, not yet built over
  return vec3(s, g, s > 6.5 ? smoothstep(0., .35, f) : 0.);
}
float gable(vec3 l, vec3 b, float rise){ return max(max(abs(l.x) - b.x, dot(vec2(abs(l.z), l.y - b.y - rise), vec2(rise, b.z)/length(vec2(rise, b.z)))), b.y - l.y); }
void treeAt(inout vec3 res, vec3 l, float z, float id){
  own(res, O_TREE, id);
  if (z < .03) return; l /= z; float d = sdCapsule(l, vec3(0), vec3(0, .10, 0), .010, .007)*z; if (d < res.x) res = vec3(d, M_TRUNK, id);
  d = (length((l - vec3(0, .145, 0))*vec3(1., .86, 1.)) - .050 - .005*sin(l.x*70.)*sin(l.y*60.)*sin(l.z*70.))*.74*z; if (d < res.x) res = vec3(d, M_TREE, id);
}
void church(inout vec3 res, vec3 l){
  own(res, O_CHURCH, 0.);
  if (gChurch < .02) return; l.y += .66*(1. - gChurch); float d = sdBox(l - vec3(.045, .085, 0), vec3(.115, .085, .062)); d = min(d, sdBox(l - vec3(.045, .045, 0), vec3(.095, .045, .095))); d = min(d, sdBox(l - vec3(-.105, .15, 0), vec3(.040, .15, .040))); if (d < res.x) res = vec3(d, M_CHURCH, 0.);
  if (gWild < .5){ d = gable(l - vec3(.045, 0, 0), vec3(.122, .168, .072), .085); if (d < res.x) res = vec3(d, M_ROOF, 2.5); }
  vec3 v = l - vec3(-.105, 0, 0); d = max(dot(vec2(max(abs(v.x), abs(v.z)), v.y - .60), vec2(.989, .148)), .29 - v.y); if (d < res.x) res = vec3(d, M_ROOF, 9.);
}
void lots(inout vec3 res, vec3 q){
  float b = q.y - BASE - gCeil; if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  vec2 c = floor(q.xz/LOT), m = (c + .5)*LOT; vec3 l = vec3(q.x - m.x, q.y - BASE, q.z - m.y); float wall = .5*LOT - max(abs(l.x), abs(l.z)) + .030; if (wall < res.x && gFree < .5) res = vec3(wall, 0., 0.);
  if (length(m) > 2.76) return; float k = h21(c + 3.), k2 = h21(c + 29.), d; vec3 L = lotClock(c); float s = L.x, g = L.y;
  if (gLamps > .02){ own(res, O_LAMP, c.x + 257.*c.y); vec3 v = l - vec3(.188, 0, .188); d = min(sdCapsule(v, vec3(0), vec3(0, .085*gLamps, 0), .0040, .0030), sdCapsule(v, vec3(0, .085*gLamps, 0), vec3(-.020, .092*gLamps, 0), .003, .003)); if (d < res.x) res = vec3(d, M_METAL, 0.); d = length(v - vec3(-.018, .087*gLamps, 0)) - .0085*gLamps; if (d < res.x) res = vec3(d, M_LAMP, 0.); }
  if (gWild > .02) { treeAt(res, l - vec3(.128, -.01, .128 - .256*step(.5, k2)), gWild*(.95 + .27*k), k); treeAt(res, l - vec3(-.128, -.01, .128*sin(k2*40.)), gWild*(.85 + .35*k2)*step(k2, .80), k2); }
  own(res, O_BUILDING, c.x + 257.*c.y); if (abs(m.y - .23) < .1 && abs(m.x) < .75){                                                  // the square: church, fountain, oak
    if (m.x < -.5) church(res, l);
    else if (m.x < 0.){
      own(res, O_FOUNTAIN, 0.); float up = smoothstep(2.05, 2.30, gA); if (up > .02){ float r = length(l.xz); d = max(abs(r - .070) - .008, abs(l.y - .012) - .016*up); d = min(d, sdCapsule(l, vec3(0), vec3(0, .070*up, 0), .012, .008)); d = min(d, sdCyl(l - vec3(0, .062*up, 0), .030, .006, .002)); if (d < res.x) res = vec3(d, M_STONE, 0.); }
      up = span(gA, 1.10, 1.30, 3.7, 3.9); for (int i = 0; i < 3; i++){ own(res, O_MARKET_STALL, float(i)); vec3 v = l - vec3(-.13 + .13*float(i), 0, .145); if (up < .02) break; d = sdBox(v - vec3(0, .022*up, 0), vec3(.030, .020, .018)*up); if (d < res.x) res = vec3(d, M_WOOD, 0.); d = max(gable(v, vec3(.036, .062, .028), .022), -1.)*up + .1*(1. - up); if (d < res.x) res = vec3(d, M_CLOTH, float(i)); }   // market
    } else {
      own(res, O_OAK, 0.); l.y += .01; vec3 v = l/gOak; d = min(sdCapsule(v, vec3(0), vec3(.004, .085, 0), .020, .012), min(sdCapsule(v, vec3(.004, .08, 0), vec3(.055, .15, .02), .010, .005), sdCapsule(v, vec3(.004, .08, 0), vec3(-.05, .16, -.02), .010, .005)))*gOak; if (d < res.x) res = vec3(d, M_TRUNK, 2.);
      d = smin(length(v - vec3(0, .205, 0)) - .080, smin(length(v - vec3(.065, .165, .03)) - .055, length(v - vec3(-.062, .170, -.022)) - .058, .03), .03); d = min(d, length(v - vec3(.0, .165, -.07)) - .045); d = (d + .007*sin(v.x*55.)*sin(v.y*50.)*sin(v.z*55.))*.72*gOak; if (d < res.x) res = vec3(d, M_TREE, 2.);
    }
    return;
  }
  own(res, O_BUILDING, c.x + 257.*c.y); float near_ = m.y > .5 ? .42 : 1., id = s + k*.98;                                            // keep the view of the square open
  if (s < .5){                                                                                  // farm land
    if (length(m - MILL) < .1){ own(res, O_WINDMILL, 0.);
      float up = 1. - smoothstep(1.7, 1.9, gA); if (up < .02) return; l /= up; d = max(length(l.xz) - .062 + .16*l.y, max(-l.y, l.y - .20))*.95; d = min(d, max(length(l - vec3(0, .20, 0)) - .036, .195 - l.y))*up; if (d < res.x) res = vec3(d, M_CHURCH, 1.);
      vec3 v = l - vec3(0, .195, .052); float w = gT*.7, a = atan(v.y, v.x) - w; a -= TAU/4.*floor(a/(TAU/4.) + .5); vec2 e = length(v.xy)*vec2(cos(a), sin(a)); d = min(sdBox(vec3(e.x - .072, e.y - .012, v.z), vec3(.058, .013, .0025)), sdCapsule(v, vec3(0, 0, -.03), vec3(0, 0, .004), .006, .006))*.95*up; if (d < res.x) res = vec3(d, M_WOOD, 1.); return;
    }
    if (k < .16 || length(m) < .7 && k < .45){ vec3 e = vec3(.085, .060, .055)*g; d = sdBox(l - vec3(0, e.y*.5, 0), vec3(e.x, e.y*.5, e.z)); if (d < res.x) res = vec3(d, M_WALL, id); d = gable(l, e + vec3(.012, -.004, .012), .060*g); if (d < res.x) res = vec3(d, M_ROOF, .5); }
    else if (k > .80) treeAt(res, l - vec3(.05, 0, -.06), 1.1*g, k);
    else if (k > .66){ own(res, O_HAYSTACK, c.x + 257.*c.y); vec3 v = l - vec3(.08*(k2 - .5), 0, .05); d = max(length(v*vec3(1., .85, 1.)) - .034*g, -v.y); if (d < res.x) res = vec3(d*.95, M_WOOD, 2.); }
    return;
  }
  if (k2 < .13 && s > 1.5){ for (int i = 0; i < 3; i++){ float w = float(i)*2.1 + k*9.; treeAt(res, l - vec3(.085*cos(w), 0, .085*sin(w)), (.72 + .3*h11(w))*smoothstep(1.9, 2.4, gA), .3 + .2*float(i)); } return; }          // a small park
  if (g < .01) return; bool works = min(min(length(m - WORKS[0]), length(m - WORKS[1])), length(m - WORKS[2])) < .1 && s > 2.5 && s < 3.5;
  if (s < 3.5){                                                                                 // timber, stone, brick: walls and a roof
    vec3 e = s < 1.5 ? vec3(.105 + .03*k2, .105 + .05*k, .075) : s < 2.5 ? vec3(.135, .19 + .10*k, .095) : vec3(.150, .22 + .10*k, .105); float rise = s < 1.5 ? .085 : s < 2.5 ? .075 : .045; if (works){ e = vec3(.155, .150, .145); rise = 0.; }
    l.y += (e.y + rise + .02)*(1. - g); if (k2 > .5 && !works) l.xz = vec2(l.z, -l.x);
    d = sdBox(l - vec3(0, e.y*.5, 0), vec3(e.x, e.y*.5, e.z)); if (d < res.x) res = vec3(d, M_WALL, works ? 3.99 : id);
    if (works){ float z = l.z - .0967*clamp(floor(l.z/.0967 + .5), -1., 1.); d = max(max(abs(l.x) - .155, dot(vec2(z + .048, l.y - e.y), vec2(-.52, .854)) - .0), max(abs(z) - .048, e.y - .01 - l.y))*.95; d = max(d, l.y - e.y - .06); if (d < res.x) res = vec3(d, M_ROOF, 3.5);
      vec3 v = l - vec3(.105, 0, -.10); d = max(length(v.xz) - .024 + .012*l.y, l.y - .60)*.95; if (d < res.x) res = vec3(d, M_WALL, 3.98); }
    else { d = gable(l, e + vec3(.012, -.003, .012), rise); if (d < res.x) res = vec3(d, M_ROOF, id); d = sdBox(l - vec3(e.x*.6, e.y + rise*.8, e.z*.3), vec3(.012, .035, .012)); if (d < res.x) res = vec3(d, M_WALL, 3.97); }
    return;
  }
  // Towers: boxes on boxes.
  float H = (s < 4.5 ? .34 + .42*k : s < 5.5 ? .46 + .72*k*k + .1*k2 : .70 + 1.0*k*k + .1*k2)*near_*(1. - .35*smoothstep(1.4, 2.7, length(m))), w = s < 4.5 ? .150 : s < 5.5 ? .128 + .02*k2 : .140; l.y += H*(1. - g) + .10*(1. - g);
  if (s < 4.5){ d = sdBox(l - vec3(0, H*.30, 0), vec3(w, H*.30, w)); d = min(d, sdBox(l - vec3(0, H*.40, 0), vec3(w*.74, H*.40, w*.74))); d = min(d, sdBox(l - vec3(0, H*.49, 0), vec3(w*.44, H*.49, w*.44))); d = min(d, sdCapsule(l, vec3(0, H*.95, 0), vec3(0, H + .07, 0), .008, .002)); }
  else if (s < 5.5){ d = sdBox(l - vec3(0, H*.5, 0), vec3(w, H*.5, w*(.72 + .28*step(.5, k2)))); d = min(d, sdBox(l - vec3(.02, H*.5 + .012, 0), vec3(.05, H*.5 + .012, .045))); }
  else {
    float cut_ = 1e3; if (L.z > 0.){ vec3 n = normalize(vec3(k - .5, 1., k2 - .5)); cut_ = dot(l - vec3(0, H*mix(1.15, .10 + .72*k2*k2*k2 + .10*k, L.z), 0), n) + .018*sin(l.x*42.)*sin(l.z*37. + k*9.); }
    vec3 v = l; if (k2 > .55){ vec2 a = abs(v.xz); v.xz = vec2(max(a.x, dot(a, vec2(.7071))), min(a.x, a.y)*0.); d = max(v.x - w, abs(l.y - H*.28) - H*.28); d = min(d, max(max(max(a.x, a.y)*.98, dot(a, vec2(.7071))) - w*.72, abs(l.y - H*.5) - H*.5)); d = max(d, max(a.x, a.y) - w); }
    else { d = sdBox(l - vec3(0, H*.24, 0), vec3(w, H*.24, w)); d = min(d, sdBox(l - vec3(.02, H*.39, -.01), vec3(w*.78, H*.39, w*.72))); d = min(d, sdBox(l - vec3(-.02, H*.5, .01), vec3(w*.44, H*.5, w*.50))); }
    d = min(d, sdCapsule(l, vec3(0, H, 0), vec3(0, H + .12, 0), .005, .002)); if (L.z > 0.) d = max(d, cut_*.70);
    if (gNeon > .02 && k > .25){ float hy = min(H*.30, .30); vec3 u = l - vec3((k2 - .5)*.12, hy, w + .012); float e = sdBox(u, vec3(.026, .5*hy, .005)*gNeon); if (e < res.x) res = vec3(e, M_SIGN, k); }
  }
  d *= .95; if (d < res.x) res = vec3(d, M_WALL, id);
}

// ---- Streets ---------------------------------------------------------------
void traffic(inout vec3 res, vec3 q){
  float on = max(gCarts, max(gCars, gFly)); if (on < .02) return;
  for (int i = 0; i < 2; i++){                                                                  // two streets, both ways; no crossings
    float z = i == 0 ? .46 : -.46, b = length(max(vec2(abs(q.z - z) - .040, q.y - BASE - (gFly > .02 ? 1.0 : .06)), 0.)); if (b > min(.05, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    float side = q.z > z ? 1. : -1., mid = abs(q.z - z) + .003; if (mid < res.x && gFree < 1.5) res = vec3(mid, 0., 0.);
    float lift = 0., fl = 0.; if (gFly > .02){ fl = clamp(floor((q.y - BASE - .20)/.30 + .5), 0., 2.); lift = .20 + .30*fl; }
    float v = gCarts > .02 ? .045 : gCars > .02 ? .16 : .26 + .06*fl, gap = gCarts > .02 ? .95 : gCars > .02 ? .42 : .60, x = q.x*side - gT*v + fl*.27 + float(i)*.2, n = floor(x/gap + .5), far = abs((n*gap + gT*v - fl*.27 - float(i)*.2)), h = h11(n + 40.*float(i) + 7.*side);
    float zz = on*smoothstep(2.86, 2.66, far), wall = .5*gap - abs(x - n*gap) - .030; if (wall < res.x && gFree < 1.5) res = vec3(max(wall, .012), 0., 0.); if (h > .72 || zz < .03) continue;
    vec3 l = vec3(x - n*gap, q.y - BASE - lift - .015*sin(gT + n)*gFly, abs(q.z - z) - .021)/zz; float d;
    own(res, gCarts > .02 ? O_CART : O_CAR, n*64. + fl*8. + float(i)*2. + step(0., side)); if (gCarts > .02){ d = sdBox(l - vec3(-.012, .020, 0), vec3(.020, .007, .010)); d = min(d, max(length(l.xy - vec2(-.012, .010)) - .010, abs(l.z) - .013)); if (d*zz < res.x) res = vec3(d*zz, M_WOOD, 0.); d = min(sdCapsule(l, vec3(.014, .021, 0), vec3(.034, .021, 0), .0065, .0065), min(sdCapsule(l, vec3(.034, .022, 0), vec3(.044, .034, 0), .004, .004), sdCapsule(vec3(abs(l.x - .024) - .009, l.yz), vec3(0, .018, 0), vec3(.003*sin(gT*4.), .002, 0), .003, .002))); if (d*zz < res.x) res = vec3(d*zz, M_DEER, 1.); }
    else { d = min(sdBox(l - vec3(0, .012, 0), vec3(.026, .005, .010)) - .003, sdBox(l - vec3(-.003, .021, 0), vec3(.013, .005, .008)) - .003)*zz; if (d < res.x) res = vec3(d, M_CAR, h + (l.y > .0175 && l.y < .026 ? 2. : l.x > .026 ? 4. : l.x < -.026 ? 6. : 0.)); if (gFly < .02){ d = max(length(vec2(abs(l.x) - .016, l.y - .006)) - .006, abs(l.z) - .0135)*zz; if (d < res.x) res = vec3(d, M_CAR, 8.); } }
  }
}
// l: z forward, feet at 0. hump 0 is a deer.
void beast(inout vec3 res, vec3 l, float hump, float gait, float graze, float id){
  vec3 m = vec3(abs(l.x), l.yz);
  float d = sdCapsule(l, vec3(0, .108, .040), vec3(0, .108, -.045), .027, .025); d = smin(d, length((l - vec3(0, .140, -.004))*vec3(1.2, 1., .9)) - .026*hump - .004, .02);
  vec3 c = mix(vec3(0, .125, .095), vec3(0, .095, .090), graze), h = mix(vec3(0, .185, .112), vec3(0, .020, .118), graze);
  d = min(d, min(sdCapsule(l, vec3(0, .108, .055), c, .016, .012), sdCapsule(l, c, h, .012, .010))); d = min(d, sdCapsule(l, h, h + mix(vec3(0, -.004, .030), vec3(0, -.010, .016), graze), .012, .008));
  for (int k = 0; k < 2; k++){ float s = k == 0 ? 1. : -1., w = .020*sin(gait + (l.x > 0. ? 0. : PI) + s*1.3); d = min(d, sdCapsule(m, vec3(.014, .095, .036*s), vec3(.015, .004, .036*s + w), .010, .006)); }
  if (d < res.x) res = vec3(d, M_DEER, hump > .5 ? 0. : 1.);
  if (hump < .5){ d = sdCapsule(m, h + vec3(.004, .010, 0), h + vec3(.012, .048, -.012), .003, .0015); if (d < res.x) res = vec3(d, M_WOOD, 1.); }
}
void folk(inout vec3 res, vec3 q){
  float b = length(q - vec3(.10, BASE, .27)) - .42; if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  if (gFolk > .02) for (int i = 0; i < 6; i++){ own(res, O_PERSON, float(i));
    float f = float(i), w = gT*(.10 + .03*f)*(i % 2 == 0 ? 1. : -1.) + f*1.7; vec2 c = i < 3 ? OAK + (.10 + .025*f)*vec2(cos(w), sin(w)) : FOUNT + (.095 + .012*(f - 3.))*vec2(cos(w), sin(w)); vec3 l = q - vec3(c.x, BASE + .002*abs(sin(gT*4. + f)), c.y); b = length(l - vec3(0, .02, 0)) - .036; if (b > min(.02, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    l /= gFolk; float d = sdCapsule(l, vec3(0, .008, 0), vec3(0, .027, 0), .0075, .0058)*gFolk; if (d < res.x) res = vec3(d, M_CLOTH, 4. + f); d = (length(l - vec3(0, .039, 0)) - .0062)*gFolk; if (d < res.x) res = vec3(d, M_SKIN, f);
  }
  if (gDeer > .02) for (int i = 0; i < 2; i++){ own(res, O_DEER, float(i)); float f = float(i); vec3 l = q - vec3(.05 - .20*f, BASE, .36 - .02*f); b = length(l - vec3(0, .05, 0)) - .10; if (b > min(.03, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; } float z = .62*gDeer, a = 1.1 + 2.4*f; l = vec3(cos(a)*l.x - sin(a)*l.z, l.y, sin(a)*l.x + cos(a)*l.z)/z; vec3 r = vec3(res.x/z, res.yz); beast(r, l, 0., 1.5, smoothstep(-.3, .3, sin(gT*.35 + f*2.1)), f); res = vec3(r.x*z, r.yz); }
}
void clouds(inout vec3 res, vec3 p){
  for (int i = 0; i < 2; i++){ own(res, O_CLOUD, float(i));
    float f = float(i), a = gT*.045 + f*2.7 + 1.9, z = .62 + .38*gRain - .12*f;
    vec3 q = p - vec3(1.78*cos(a), 2.28, 1.78*sin(a));
    float b = length(q) - .56;
    if (b > min(.12, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    q = vec3(q.x*cos(a) + q.z*sin(a), q.y, -q.x*sin(a) + q.z*cos(a))/z;
    float d = length(q - vec3(0, .02, 0)) - .20;
    d = smin(d, length(q - vec3(.02, -.03, .21)) - .145, .08);
    d = smin(d, length(q - vec3(-.03, -.03, -.22)) - .155, .08);
    d = smin(d, length(q - vec3(.13, -.05, -.06)) - .120, .08);
    d = (d + .018*sin(13.*q.x + gT*.3)*sin(13.*q.y)*sin(13.*q.z))/1.24*z;
    if (d < res.x) res = vec3(d, M_CLOUD, f);
  }
}



// ---- f(x, y, z, t) -> distance, material, instance -------------------------
vec3 map(vec3 p){
  vec3 q = loc(p), res = vec3(sdCyl(p - vec3(0, -.64, 0), 3.28, .14, .035), M_PLINTH, 0.);
  float d = sdCyl(p - vec3(0, BASE - .62, 0), SEA_R, .62, .01); if (d < res.x) res = vec3(d, M_LAND, 0.);
  own(res, 0., 0.);                             // the ground ends here
  lots(res, q);
  traffic(res, q);
  folk(res, q);
  float b = p.y - 1.66;                          // clouds live above this
  if (-b > min(.15, res.x)){ if (-b < res.x) res = vec3(-b, 0., 0.); }
  else clouds(res, p);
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

vec3 normalAt(vec3 p, float e){
  // The loop keeps the compiler from inlining map() four times.
  vec3 n = vec3(0);
  for (int i = 0; i < 4; i++){
    vec3 k = .5773*(2.*vec3(((i + 3) >> 1) & 1, (i >> 1) & 1, i & 1) - 1.);
    n += k*map(p + k*e).x;
  }
  return normalize(n);
}

float shadow(vec3 ro, vec3 rd){
  vec2 lim = clipBound(ro, rd, 0.);
  if (lim.y < lim.x) return 1.;
  float t = max(lim.x, .012), k = 1.;
  for (int i = 0; i < SHADOW_STEPS; i++){
    vec3 m = map(ro + rd*t); float h = m.x;
    if (m.y > 0.) k = min(k, .5 + .5*h/(.045*t + .002));      // the edge of an empty cell casts no shadow
    if (k < 0.) break;
    // small steps near an edge: a longer one can jump over a thin roof, and that draws stripes
    float w = .045*t + .002; t += clamp(h, abs(h) < w ? max(.4*w, .0035) : .015, .4);
    if (t > lim.y) break;
  }
  k = max(k, 0.);
  return k*k*(3. - 2.*k);
}

float occlusion(vec3 p, vec3 n){
  float o = 0., w = 1.; gFree = 1.;
  for (int i = 1; i <= 4; i++){ float h = .04*float(i); o += w*(h - map(p + n*h).x); w *= .7; }
  gFree = 0.;
  return clamp(1. - 2.6*o, 0., 1.);
}

// ---- Shading ---------------------------------------------------------------
vec3 backdrop(vec3 rd){
  float y = rd.y; vec3 day = mix(vec3(.74, .76, .73), vec3(.30, .53, .72), smoothstep(-.25, .45, y));
  day = mix(day, vec3(.55, .48, .38), .60*gWorks); day = mix(day, vec3(.50, .54, .58), .8*gRain);
  vec3 dusk = mix(vec3(1., .48, .25), vec3(.38, .27, .46), smoothstep(-.2, .35, y));
  vec3 night = mix(mix(vec3(.045, .055, .110), vec3(.012, .018, .052), smoothstep(-.2, .4, y)), mix(vec3(.15, .045, .16), vec3(.020, .020, .070), smoothstep(-.25, .35, y)), gNeon);
  vec3 c = mix(day, dusk, smoothstep(0., .45, gNight));
  return mix(c, night, smoothstep(.45, 1., gNight));
}
vec3 skyLight(){ return mix(mix(vec3(.40, .49, .58), vec3(.40, .37, .32), .6*gWorks), mix(vec3(.070, .095, .19), vec3(.105, .070, .19), gNeon), gNight); }
float lampsOn(){ return smoothstep(.25, .75, gNight); }
vec3 neon(float k){ k = fract(k*5.7); return k < .3 ? vec3(1., .06, .48) : k < .55 ? vec3(.05, .80, 1.) : k < .75 ? vec3(.55, .16, 1.) : k < .9 ? vec3(1., .42, .05) : vec3(.15, 1., .45); }

struct Surf { vec3 col, glow; float spec, gloss; };
void landColor(vec3 p, vec3 n, vec3 q, inout Surf s){
  float nz = noise(q.xz*9.)*.6 + noise(q.xz*37.)*.4;
  if (length(p.xz) > SEA_R - .02 && n.y < .6){                                                // cut edge: what each age left behind
    float a = atan(p.z, p.x), y = BASE - p.y + .010*sin(a*9.) + .008*sin(a*23.); vec3 c = vec3(.26, .17, .10); vec2 g = vec2(a*3.1, p.y);
    c = mix(c, vec3(.36, .28, .20), step(.12, y)*step(y, .19)); c = mix(c, vec3(.17, .12, .09), step(.19, y)*step(y, .24)); c = mix(c, vec3(.42, .36, .28), step(.24, y)); c *= .72 + .5*noise(vec2(a*40., p.y*60.));
    vec2 b = vec2(g.x*22., p.y*36.); b.x += .5*mod(floor(b.y), 2.); vec2 f = abs(fract(b) - .5); float old = step(.5, noise(vec2(a*2.6, 3.)))*step(.10, y)*step(y, .23)*smoothstep(1.9, 2.4, gA); c = mix(c, vec3(.48, .24, .15)*(.7 + .5*h21(floor(b)))*(1. - .5*smoothstep(.36, .48, max(f.x, f.y))), old);
    float metro = smoothstep(4.0, 4.4, gA), run = abs(p.y + .30); if (metro > 0. && y > .24){ c = mix(c, vec3(.30, .29, .28), metro*smoothstep(.088, .080, run)); c = mix(c, vec3(.05), metro*smoothstep(.072, .066, run)); float x = a*3.1 - gT*.5*(1. - gWild), car = smoothstep(.05, .06, abs(fract(x/2.6) - .5))*0. + step(fract(x/2.6), .42); if (run < .040 && gWild < .5){ c = mix(c, vec3(.60, .62, .64), car*metro); float win = step(abs(p.y + .285), .015)*step(.22, fract(x*9.))*car*metro; s.glow = mix(vec3(1., .75, .42), vec3(.5, .8, 1.), gNeon)*win*1.4; } }
    s.col = c; return;
  }
  vec2 c = floor(q.xz/LOT), l = q.xz - (c + .5)*LOT; vec3 L = lotClock(c); float k = h21(c + 3.), k2 = h21(c + 29.), edge = max(abs(l.x), abs(l.y)), r = length((c + .5)*LOT); bool sq = abs(c.y) < .5 && c.x > -2.5 && c.x < .5; if (k2 < .13 && L.x > 1.5 && !sq) L.x = 0.;
  vec3 grass = mix(vec3(.080, .150, .038), vec3(.17, .23, .065), nz)*(.8 + .4*noise(q.xz*60.)); vec3 crop = k2 < .3 ? mix(vec3(.46, .34, .09), vec3(.62, .48, .15), nz) : k2 < .55 ? vec3(.16, .26, .05) : k2 < .75 ? vec3(.25, .155, .085) : vec3(.34, .36, .08);
  float row = sin((k > .5 ? l.x : l.y)*150.); vec3 field = mix(grass, crop*(.75 + .30*row*.6 + .3*nz), smoothstep(.205, .195, edge)*step(k, .80)*step(.16, k)*(sq || r < .7 || k2 < .13 && gA > 1.9 ? 0. : 1.));
  vec3 dirt = vec3(.33, .25, .165)*(.8 + .4*nz); vec2 g = q.xz*46.; g.x += .5*mod(floor(g.y), 2.); vec2 f = abs(fract(g) - .5); vec3 cob = vec3(.34, .32, .29)*(.65 + .55*h21(floor(g)))*(1. - .45*smoothstep(.34, .48, max(f.x, f.y))); vec3 tar = vec3(.060, .062, .068)*(.8 + .4*nz), slab = vec3(.40, .39, .37)*(.85 + .2*nz)*(1. - .25*smoothstep(.45, .48, max(abs(fract(q.x*17.) - .5), abs(fract(q.z*17.) - .5))));
  float A = gA, road = smoothstep(.176, .182, edge); vec3 street = mix(mix(grass, dirt, smoothstep(.2, 1.2, A)*smoothstep(1.2 + A, .6 + A*.8, length(q.xz))), cob, smoothstep(1.8, 2.3, A)*smoothstep(1.3*A - 1., 1.3*A - 1.6, length(q.xz))); street = mix(street, tar, smoothstep(3.85, 4.15, A));
  vec3 yard = L.x < .5 ? field : L.x < 1.5 ? mix(grass, dirt, .5) : L.x < 3.5 ? cob*.9 : slab; if (sq) yard = c.x < -.5 ? mix(grass, cob, smoothstep(1.7, 2.2, A)) : mix(grass, mix(cob, grass, smoothstep(.120, .112, length(l))), smoothstep(1.7, 2.2, A));
  vec3 col = mix(yard, street, road);
  if (A > 4.){ float mark = max(step(abs(edge - .23), .0035)*step(.5, fract((abs(l.x) > abs(l.y) ? q.z : q.x)*14.)), 0.); col = mix(col, vec3(.75, .72, .60), mark*road*smoothstep(4.0, 4.2, A)*step(min(abs(l.x), abs(l.y)), .17)); if (gNeon > 0.) s.glow = neon(floor(q.z/LOT + .5)*.31)*mark*gNeon*lampsOn()*1.0; }
  if (gLamps > 0.){ vec2 v = l - vec2(.170, .188); vec3 tone = mix(vec3(1., .62, .28), neon(k + .3), gNeon); s.glow += col*tone*gLamps*lampsOn()*.0042*(1. + gNeon)/(dot(v, v) + .0045); }
  if (gWild > 0.){ float moss = smoothstep(.0, .4, gWild*1.5 - noise(q.xz*5.)*.5 - .25*nz); col = mix(col, mix(grass, vec3(.24, .20, .10), .3*nz), moss); vec2 h = q.xz*20., i = floor(h); col = mix(col, h21(i) < .5 ? vec3(.92, .86, .30) : vec3(.82, .55, .85), smoothstep(.22, .12, length(fract(h) - .3 - .4*h22(i)))*step(.72, h21(i + 7.))*moss); }
  s.col = col*(1. - .35*gRain); s.spec = .3*gRain; s.gloss = 60.;
}

vec3 wallColor(vec3 q, vec3 n, float id, inout Surf s){
  vec2 c = floor(q.xz/LOT); vec3 l = vec3(q.x - (c.x + .5)*LOT, q.y - BASE, q.z - (c.y + .5)*LOT); float st = floor(id), k = h21(c + 3.), k2 = h21(c + 29.), on = lampsOn(); vec3 L = lotClock(c); bool top = n.y > .6; float u = abs(n.x) > abs(n.z) ? l.z : l.x, nz = noise(q.xz*30. + q.y*24.);
  if (id > 3.955 && id < 3.985){ vec2 g = vec2(atan(l.z + .1, l.x - .105)*8., l.y*50.); return vec3(.24, .095, .062)*(.75 + .4*nz)*(l.y > .56 ? .4 : 1.); }
  vec2 cell, f, e; vec3 col, pane = vec3(.045, .065, .085); float lit = 0.; vec3 tone = vec3(1., .60, .26); bool win = false; float seed = k*31. + (abs(n.x) > abs(n.z) ? 5. : 0.) + (n.x + n.z > 0. ? 3. : 0.);
  if (st < 1.5){ col = st < .5 ? vec3(.62, .54, .42) : mix(vec3(.78, .72, .60), vec3(.70, .56, .38), k2); vec2 g = abs(fract(vec2(u*17. + .5, l.y*17.)) - .5); if (max(g.x, g.y) > .42 || (st > .5 && abs(g.x - g.y) < .045)) col = vec3(.17, .105, .065); cell = vec2(u*17. + .5, l.y*17.); f = fract(cell); win = f.x > .30 && f.x < .70 && f.y > .32 && f.y < .74 && h21(floor(cell) + seed) > .45; lit = .6; }
  else if (st < 2.5){ col = k2 < .3 ? vec3(.78, .62, .40) : k2 < .55 ? vec3(.72, .42, .32) : k2 < .8 ? vec3(.62, .66, .62) : vec3(.82, .76, .64); cell = vec2(u/.052 + .5, l.y/.066); f = fract(cell); win = f.x > .30 && f.x < .70 && f.y > .28 && f.y < .80; if (!win && f.x > .24 && f.x < .76 && f.y > .22 && f.y < .86) col = vec3(.88, .85, .78); if (f.y < .07) col *= .75; lit = .6; }
  else if (st < 3.5){ vec2 g = vec2(u*90., l.y*110.); g.x += .5*mod(floor(g.y), 2.); col = mix(vec3(.25, .095, .062), vec3(.34, .215, .135), k2*k2)*(.72 + .5*h21(floor(g))); bool big = id > 3.985; cell = big ? vec2(u/.100 + .5, l.y/.13) : vec2(u/.050 + .5, l.y/.062); f = fract(cell); win = big ? f.x > .18 && f.x < .82 && f.y > .25 && f.y < .85 : f.x > .32 && f.x < .68 && f.y > .26 && f.y < .78; if (win && big && (abs(fract(f.x*4.) - .5) > .42 || abs(fract(f.y*4.) - .5) > .42)){ win = false; col = vec3(.08); } lit = big ? .9 : .5; if (big) tone = vec3(1., .46, .14); }
  else if (st < 4.5){ col = mix(vec3(.66, .58, .46), vec3(.54, .44, .36), k2)*(.9 + .2*nz); cell = vec2(u/.030 + .5, l.y/.045); f = fract(cell); win = f.x > .30 && f.x < .72 && f.y > .16 && f.y < .80; if (f.x < .14) col *= 1.18; lit = .45; }
  else if (st < 5.5){ col = mix(vec3(.18, .27, .33), vec3(.34, .36, .36), k2); cell = vec2(u/.024 + .5, l.y/.040); f = fract(cell); win = f.x > .08 && f.x < .92 && f.y > .14 && f.y < .90; pane = mix(vec3(.055, .11, .15), vec3(.10, .10, .09), k2); lit = .40; tone = vec3(1., .84, .62); s.spec = .8; s.gloss = 90.; }
  else { col = mix(vec3(.060, .065, .085), vec3(.16, .15, .18), k2); cell = vec2(u/.021 + .5, l.y/.034); f = fract(cell); win = f.x > .16 && f.x < .84 && f.y > .28 && f.y < .74; lit = .30; tone = mix(vec3(1., .62, .34), neon(k + .13*floor(h21(floor(cell/vec2(1., 6.)) + seed)*4.)), .55); s.spec = .7; s.gloss = 70.; }
  if (top){ col = st > 3.5 ? vec3(.20, .20, .21)*(.8 + .4*nz) : col; win = false; }
  float dead = L.z; if (win){ col = dead > .3 ? vec3(.02) : pane; if (st > 1.5) s.spec = .7; s.gloss = 90.; if (h21(floor(cell) + seed*7. + floor(gT*.05)) < lit) s.glow = tone*on*(st > 5.5 ? 1.5 : 1.9)*(1. - smoothstep(0., .1, dead)); }
  if (st > 5.5 && gNeon > 0. && !top){ vec3 ne = neon(k); float strip = max(step(abs(abs(u) - .118), .0035), step(abs(fract(l.y/.27) - .5), .012)); s.glow = mix(s.glow, ne*2.6*(.25 + .75*on), strip*step(.35, k2)*gNeon); }
  if (dead > 0.){ float vine = smoothstep(.0, .12, dead*.66 - noise(vec2(u*23. + seed, l.y*4.))*.75 - .25*noise(vec2(u*70., l.y*30. + seed)) - .40*l.y - .10*k2); col = mix(mix(col, vec3(.27, .235, .195)*(.55 + .6*nz)*(1. - .35*smoothstep(.45, .7, noise(vec2(u*40. + seed, l.y*3.)))), (win ? .15 : .85)*dead), mix(vec3(.050, .120, .030), vec3(.16, .24, .06), nz), max(vine, top ? smoothstep(.2, .6, dead)*smoothstep(.30, .55, noise(q.xz*16.)) : 0.)); s.spec *= 1. - dead; }
  return col;
}
Surf surface(vec4 hit, vec3 p, vec3 n){
  float m = hit.y, id = hit.z, on = lampsOn(); vec3 q = loc(p), ln = loc(n); Surf s = Surf(vec3(.5), vec3(0), .03, 12.); float nz = noise(q.xz*40. + q.y*33.);
  if (m == M_LAND) landColor(p, n, q, s);
  else if (m == M_WALL) s.col = wallColor(q, ln, id, s);
  else if (m == M_ROOF){ s.col = id > 8.5 ? vec3(.12, .20, .19) : id < 1. ? vec3(.44, .33, .16) : id < 2. ? mix(vec3(.44, .32, .15), vec3(.42, .17, .09), step(.5, fract(id*7.))) : id < 3. ? vec3(.44, .16, .085) : vec3(.16, .17, .19); s.col *= .72 + .42*step(.35, fract(q.y*70.)); if (id < 9.5 && id > 8.5) s.col = mix(s.col, vec3(.10, .17, .05), .6*gWild*step(.4, nz)); }
  else if (m == M_CHURCH){ s.col = vec3(.60, .56, .48)*(.78 + .4*nz); if (id < .5){ vec3 l = q - vec3(CHURCH.x, BASE, CHURCH.y); float u = abs(ln.x) > .6 ? l.z : l.x - .045, w = max(abs(fract(u/.052 + .5) - .5)*.052 - .008, abs(l.y - .085) - .035); if (w < 0. && l.y < .16){ s.col = vec3(.05); s.glow = (fract(u/.052 + .5) < .5 ? vec3(1., .35, .12) : vec3(.30, .45, 1.))*1.4*on*(1. - gWild); } if (l.x < -.06 && length(vec2(abs(ln.x) > .6 ? l.z : l.x + .105, l.y - .245)) < .022){ s.col = vec3(.90, .87, .76); s.glow = vec3(1., .85, .55)*.8*on*(1. - gWild); } s.col = mix(s.col, vec3(.10, .17, .05), gWild*smoothstep(.45, .7, noise(q.xz*19. + q.y*15.))); } }
  else if (m == M_TREE){ float warm = id > 1.5 ? 0. : id; s.col = mix(vec3(.050, .125, .032), vec3(.17, .26, .06), nz); if (warm > .5) s.col *= vec3(1.4, 1.1, .8); }
  else if (m == M_TRUNK) s.col = vec3(.22, .15, .10)*(.7 + .6*nz);
  else if (m == M_LAMP){ s.col = vec3(.85, .80, .68); s.glow = mix(vec3(1., .66, .30), vec3(.60, .85, 1.), gNeon)*3.*on; }
  else if (m == M_SIGN){ vec2 g = floor(vec2(q.x*110., q.y*70. + floor(gT*1.5)*(id > .6 ? 1. : 0.))); s.col = vec3(.03); s.glow = neon(id)*(step(.42, h21(g + id*40.))*.85 + .30)*(.5 + 2.*on)*gNeon; }
  else if (m == M_METAL) s.col = vec3(.07, .08, .085);
  else if (m == M_CAR){ float w = floor(id), h = fract(id); vec3 body = h < .2 ? vec3(.62, .07, .05) : h < .4 ? vec3(.09, .22, .45) : h < .55 ? vec3(.85, .62, .08) : vec3(.72); if (gA < 4.95) body *= .35; s.col = w > 7. ? vec3(.03) : w > 1. && w < 3. ? vec3(.05, .07, .09) : body; s.spec = .7; s.gloss = 60.; if (w > 3. && w < 5.) s.glow = vec3(1., .92, .75)*(.1 + 4.*on); if (w > 5. && w < 7.) s.glow = vec3(1., .04, .02)*(.1 + 3.*on); if (gFly > .02 && n.y < -.6) s.glow = vec3(.1, .7, 1.)*2.*gFly; }
  else if (m == M_SKIN) s.col = mix(vec3(.64, .44, .32), vec3(.32, .20, .13), step(3.5, id));
  else if (m == M_CLOTH){ s.col = id < .5 ? vec3(.72, .13, .08) : id < 1.5 ? vec3(.86, .66, .14) : id < 2.5 ? vec3(.14, .34, .48) : id < 5. ? vec3(.44, .10, .08) : id < 6. ? vec3(.12, .22, .38) : id < 7. ? vec3(.62, .54, .38) : id < 8. ? vec3(.16, .30, .15) : vec3(.55, .42, .55); if (id < 3. && fract(q.x*60.) < .5) s.col = vec3(.88, .85, .76); if (id > 3.) s.glow = neon(id*.37)*.7*gNeon*on; }
  else if (m == M_DEER) s.col = id < 1.5 && gDeer < .5 ? vec3(.30, .18, .10) : mix(vec3(.80, .72, .60), vec3(.46, .25, .12), smoothstep(-.4, .1, n.y));
  else if (m == M_WOOD) s.col = id > 1.5 ? vec3(.62, .47, .17)*(.7 + .5*nz) : id > .5 ? vec3(.74, .68, .56) : vec3(.34, .22, .13)*(.7 + .6*nz);
  else if (m == M_STONE){ s.col = vec3(.56, .53, .47)*(.8 + .35*nz); if (length(q.xz - FOUNT) < .062 && n.y > .7 && q.y < BASE + .03) s.col = vec3(.10, .30, .36); s.col = mix(s.col, vec3(.10, .17, .05), .7*gWild*step(.45, nz)); }
  else if (m == M_CLOUD) s.col = mix(vec3(.95), vec3(.30, .32, .37), max(gRain, .6*gWorks));
  else if (m == M_PLINTH){
    float a = atan(p.z, p.x), brass = smoothstep(.022, .018, abs(p.y + .60))*step(3.2, length(p.xz));
    s.col = mix(vec3(.075, .050, .055)*(.65 + .7*noise(vec2(a*5., p.y*60.))), vec3(.62, .40, .14), brass); s.spec = mix(.25, .9, brass); s.gloss = 40.;
  }
  return s;
}

// Furnaces, neon at six corners, and the square. No shadow rays.
vec3 localLight(vec3 p, vec3 n){
  float on = lampsOn(); vec3 lit = vec3(0); if (on < .01) return lit; vec3 q = loc(p), m = loc(n);
  for (int i = 0; i < 6; i++){
    vec3 c, tone; float w;
    if (gNeon > .02){ float f = float(i); c = vec3(-1.38 + .92*mod(f, 4.), .26, f < 3.5 ? .46 : -.46); if (i > 3) c.x += .46; tone = neon(f*.173 + .05); w = .055*gNeon; }
    else if (i < 3){ c = vec3(WORKS[i].x, .16, WORKS[i].y + .20); tone = vec3(1., .42, .12); w = .030*gWorks; }
    else if (i == 3){ c = vec3(-.05, .20, .30); tone = vec3(1., .64, .30); w = .022*smoothstep(1., 1.4, gA)*(1. - gWild); } else continue;
    if (w < .0005) continue; vec3 d = c - q; float k = dot(d, d); lit += tone*on*w*(.35 + .65*max(dot(m, d)*inversesqrt(k), 0.))/(k + .025);
  }
  return lit;
}
vec3 shadeSolid(vec3 rd, vec4 hit, vec3 p, vec3 n){
  Surf s = surface(hit, p, n); bool cloud = hit.y == M_CLOUD;
  float ndl = dot(n, gL); ndl = cloud ? .5 + .5*ndl : max(ndl, 0.);
  float sh = cloud ? 1. : ndl > 0. && dot(gLCol, vec3(1)) > .01 ? shadow(p + n*.006, gL) : 0., ao = cloud ? .75 + .25*n.y : occlusion(p, n);
  vec3 amb = skyLight(), lit = gLCol*ndl*sh + amb*(.65 + .35*n.y)*ao*.95 + gLCol*.13*max(.4 - .5*n.y, 0.)*ao + localLight(p, n)*ao;
  vec3 col = s.col*lit + gLCol*s.spec*pow(max(dot(n, normalize(gL - rd)), 0.), s.gloss)*sh + s.glow;
  float wet = hit.y == M_LAND && n.y > .9 ? gRain*smoothstep(.30, .60, noise(loc(p).xz*7.) + .25) : 0., glassy = hit.y == M_WALL && hit.z >= 5. && s.spec > .5 ? 1. - gWild : 0.;
  if (wet > .02){                                                                              // puddles: one short march along the mirrored ray
    vec2 w = p.xz*90.; vec3 k = normalize(n + .020*vec3(sin(w.x + gT*9.), 0, sin(w.y - gT*8.))), rl = reflect(rd, k); float steps; vec4 g = march(p + n*.008, rl, vec2(.01, 2.6), 36, steps); vec3 see = backdrop(rl);
    if (g.x > 0.){ vec3 x = p + rl*g.x, e = normalAt(x, .003); Surf o = surface(g, x, e); see = o.col*(amb + localLight(x, e)) + o.glow; }
    col = mix(col, see, wet*(.22 + .70*pow(1. - max(dot(k, -rd), 0.), 3.)));
  }
  if (glassy > 0.) col += backdrop(reflect(rd, n))*glassy*(.05 + .55*pow(1. - max(dot(n, -rd), 0.), 4.));
  return col;
}
// map() has no water, so nothing calls this. The frame needs the name.
vec3 shadeWater(vec3 rd, vec3 p, out vec3 n){ n = vec3(0, 1, 0); return vec3(0); }


vec3 table(vec3 p, vec3 rd, float t){
  float r = length(p.xz), plank = floor(p.x*.55), g = noise(vec2(p.x*9., p.z*.7 + plank*7.))*.6 + noise(vec2(p.x*34., p.z*1.6))*.4;
  vec3 c = mix(vec3(.092, .078, .070), vec3(.235, .195, .170), g)*(.85 + .3*h11(plank + 40.));   // an old drawing table
  c *= .55 + .45*smoothstep(0., .018, .5 - abs(fract(p.x*.55) - .5));
  float sh = r < 9. ? shadow(p + vec3(0, .002, 0), gL) : 1.;
  float ao = 1. - .7*exp(-3.2*max(r - 3.28, 0.));
  vec3 col = c*(gLCol*max(gL.y, 0.)*sh + skyLight()*ao + localLight(p, vec3(0, 1, 0))*smoothstep(3.2, 3.8, r));
  return mix(backdrop(normalize(vec3(rd.x, -.10, rd.z))), col, exp(-.0009*t*t)*smoothstep(26., 9., r));
}

// ---- Air --------------------------------------------------------------------
float gFlake = 0.;                                      // rain in front of this pixel
vec3 weather(vec3 col, vec3 ro, vec3 rd, vec3 right, vec3 up, vec3 fwd, float dist, vec2 lim, float tHit, float px){
  if (gRain <= 0. || lim.y < lim.x) return col;
  float a = 0.;
  for (int i = 0; i < 6; i++){
    float f = float(i), t = (dist + (f - 3.)*1.1)/dot(rd, fwd);    // flat slices, each at one constant speed
    if (t > tHit) break;
    vec3 p = ro + rd*t; vec2 g = vec2(dot(p, right), dot(p, up));
    g = vec2(g.x + .42*g.y, g.y + gT*(2.7 + .1*f))*vec2(15., 2.6) + f*17.3;
    g.y += 7.*h11(floor(g.x) + f*5.);
    vec2 c = floor(g); float h = h21(c + f*31.); vec2 q = fract(g) - vec2(.2 + .6*h21(c + 3.), .5);
    float w = max(.055, .55*15.*px*t);                      // thinner than a pixel, a slanted streak breaks into dots
    a += .5*sqrt(.055/w)*smoothstep(h, h + .1, gRain*.85)*smoothstep(1.64*w, .36*w, abs(q.x))*smoothstep(.42, .1, abs(q.y))*smoothstep(BOUND_R, 2.6, length(p.xz))*smoothstep(BOUND_Y, 1.9, p.y);
  }
  gFlake = a;
  return mix(col, mix(vec3(.80, .86, .90), vec3(.36, .42, .60), gNight), min(a, 1.)*.8);
}


// Coal smoke: soft balls that leave a chimney, lean with the wind and thin out.
vec3 smoke(vec3 col, vec3 ro, vec3 rd, float tHit){
  if (gWorks < .02) return col; vec3 tone = (gLCol*.42 + skyLight()*.80)*vec3(.23, .215, .21);
  for (int i = 0; i < 27; i++){
    float f = float(i), k = fract(gT*.09 + f/9. + h11(floor(f/9.))*.5); vec2 m = WORKS[i/9]; vec3 c = wor(vec3(m.x + .105 + .50*k*k + .03*sin(f*5. + k*5.), BASE + .61 + .62*k, m.y - .10 - .10*k)), d = c - ro; float t = dot(d, rd), s = .040 + .24*k; if (t < 0. || t > tHit + s) continue;
    float e = dot(d, d) - t*t; col = mix(col, tone*(1. + .5*k), min(1.7*gWorks*smoothstep(0., .06, k)*pow(1. - k, 1.3), 1.)*exp(-2.*e/(s*s))*smoothstep(-s, s, tHit - t));
  }
  return col;
}
// After people: fireflies between the walls.
vec3 fireflies(vec3 col, vec3 ro, vec3 rd, float tHit){
  float on = gWild*lampsOn(); if (on < .02) return col;
  for (int i = 0; i < 30; i++){
    float f = float(i), a = TAU*h11(f*3. + 1.) + gT*.03*sin(f), r = 2.6*sqrt(h11(f + 20.)); vec3 c = vec3(r*cos(a), .12 + .30*h11(f*7. + 3.) + .03*sin(gT*.6 + f), r*sin(a)), d = c - ro; float t = dot(d, rd); if (t > tHit) continue;
    col += vec3(.75, 1., .25)*on*pow(.5 + .5*sin(gT*(.8 + h11(f)) + f*4.), 3.)*.000080/(dot(d, d) - t*t + .000030);
  }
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
    vec3 q = vec3(r*cos(g), wet ? mix(-.1, .1, a.z) + gTide : mix(-.4, 2.0, a.z), r*sin(g));
    if (wet && mod(px.y, 2.) > .5) q.y = ground(loc(q).xz) - .05*a.z;     // half of the wet samples test dry land
    if (!wet && h11(px.y + seed) > .5){          // half of these aim at the small, moving things
      int k = int(a.x*7.99); vec2 e = (floor((a.yz - .5)*9.) + .5)*LOT;
      vec3 c = k < 4 ? vec3(e.x, .1 + gCeil*.7*h11(a.y*91.), e.y) : k == 4 ? vec3((a.y - .5)*5., gFly > .5 ? .1 + a.z : .08, a.z > .5 ? .46 : -.46) : k == 5 ? vec3(CHURCH.x, .3*a.y, CHURCH.y) : k == 6 ? vec3(OAK.x, .2, OAK.y) : vec3(FOUNT.x, .08, FOUNT.y);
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
vec3 cameraTarget(float dist){ return mix(gLook, vec3(0, .22, 0), smoothstep(4.6, 7.6, dist)); }   // closer means closer to the story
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

  if (hit.x > 0.){
    tHit = hit.x;
    vec3 p = ro + rd*tHit, n;
    if (VIEW == 3) return vec4(.5 + .5*cos(hit.y*2.4 + hit.z*.35 + vec3(0, 2.1, 4.2)), 0.);
    bool water = hit.y == M_WATER;
    if (!water) n = normalAt(p, max(.0008, .00035*tHit));
    gSea = 0.;                                           // light and refraction pass through water
    if (water) col = shadeWater(rd, p, n);
    else {
      n = normalize(n - rd*max(dot(n, rd), 0.));
      if (VIEW == 0) col = shadeSolid(rd, hit, p, n);
    }
    if (VIEW == 2) return vec4(n*.5 + .5, 0.);
  } else if (rd.y < 0.){
    gSea = 0.;
    tHit = (TABLE_Y - ro.y)/rd.y;
    if (VIEW == 0) col = table(ro + rd*tHit, rd, tHit);
  }
  if (VIEW == 1){
    float x = steps/float(MAX_STEPS);
    return vec4(clamp(vec3(3.*x - 1., 1.6*x*(2.2 - 2.*x), .25 + .9*x - 2.*x*x), 0., 1.), 0.);
  }
  if (VIEW > 1) return vec4(.05, .05, .06, 0.);

  if (lim.y > lim.x){
    col = smoke(col, ro, rd, tHit);
    col = fireflies(col, ro, rd, tHit);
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
