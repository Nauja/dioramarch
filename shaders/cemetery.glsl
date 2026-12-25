// Dioramarch, fifteenth scene: an old cemetery in the fog, through the year and through Halloween night.
// One 4D signed distance field, f(x, y, z, t). Like the others it is a complete file:
// paste it into Shadertoy's Image tab.
//
// The year starts on 1 March: s = 0 spring, 0.25 summer, 0.50 autumn, 0.75 winter. Halloween is at 0.668.
// The page runs this year in 144 s, exactly three days, so that every Halloween falls at night.
// There is no water. Fog, rain and glows are drawn after the march.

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
#define SHADOW_STEPS 27
#define STEP_SCALE  0.95

// ---- Material IDs ----------------------------------------------------------
#define M_LAND     1.
#define M_WATER    2.
#define M_STONE    3.
#define M_BARK     4.
#define M_CROW     5.
#define M_PUMPKIN  6.
#define M_IRON     7.
#define M_WALL     8.
#define M_ROOF     9.
#define M_LAMP     10.
#define M_GHOST    11.
#define M_MOON     12.
#define M_WOOD     13.
#define M_CLOTH    14.
#define M_BONE     15.
#define M_PLINTH   16.
#define M_EARTH    17.
#define M_CAT      18.
#define M_CLOUD    19.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_GRAVE          1.
#define O_DEAD_TREE      2.
#define O_CROW           3.
#define O_JACK_O_LANTERN 4.
#define O_FENCE          5.
#define O_GATE           6.
#define O_CHAPEL         7.
#define O_CRYPT          8.
#define O_LAMP           9.
#define O_GHOST          10.
#define O_MOON           11.
#define O_OPEN_GRAVE     12.
#define O_KEEPER         13.
#define O_BLACK_CAT      14.
#define O_BAT            15.
#define O_WITCH          16.
#define O_CLOUD          17.

// ---- Layout ----------------------------------------------------------------
// Local axes: x to the right, z towards the opening camera.
const vec2  D = vec2(.58104, .81388), R = vec2(.81388, -.58104);
vec3 loc(vec3 p){ return vec3(dot(p.xz, R), p.y, dot(p.xz, D)); }
vec3 wor(vec3 q){ vec2 w = q.x*R + q.z*D; return vec3(w.x, q.y, w.y); }
const float SEA_R   = 3.1;
const float TABLE_Y = -0.78;
const float BOUND_R = 3.35;
const float BOUND_Y = 2.75;
const float gTide   = 0.;
const vec2  CHAPEL = vec2(.85, -1.62);
const vec2  CRYPT  = vec2(2.02, .10);
const float CRYPT_A = -.55;                      // it looks towards the path
const vec2  PIT    = vec2(-.72, 1.42);           // the open grave
const vec2  TOMB   = vec2(1.12, 1.62);           // the flat tomb where the cat sits
const float FR     = 2.84;                       // the fence
const vec4  TREES[8] = vec4[8](vec4(-1.22, -1.32, 1.14, .13), vec4(-2.26, .42, .92, .71), vec4(-1.80, 1.66, .80, .37), vec4(1.98, 1.40, .90, .52),
                               vec4(-.20, -2.36, .86, .91), vec4(2.06, -1.32, .90, .27), vec4(-.62, -.30, .66, .64), vec4(-2.28, -.95, .70, .45));     // place, size, seed
const vec4  PUMPS[11] = vec4[11](vec4(-.42, 2.52, .078, .1), vec4(.47, 2.46, .062, -.3), vec4(.62, 2.40, .044, .5), vec4(-.32, 1.02, .064, .5), vec4(.52, .62, .055, -.6), vec4(1.22, -.98, .070, .1),
                                 vec4(.58, -1.02, .052, .4), vec4(1.58, .52, .060, -.4), vec4(-1.02, -.92, .072, .3), vec4(-1.62, 1.22, .050, .6), vec4(1.36, 1.98, .056, -.2));     // place, size, turn
float gGround;                                   // ground() under the point map() works on
float gFree = 0.;                                // 1: occlusion() asks, cell walls do not count
const float STEEP = .70;                         // ground() is never steeper than .97: 1/sqrt(1 + 1.02^2)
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
float gNight, gRain, gSnow, gFall, gFog, gHallow, gRipe, gLeaf, gSea, gGrow, gFlash;      // gHallow: Halloween night. gRipe: size of the pumpkins
vec3  gL, gLCol, gLook;
vec4  gBase;                                     // ground under chapel, crypt, gate, flat tomb
vec4  gMoon, gWitch, gKeeper;                    // place and size; place and heading twice
vec4  gTree[8], gCrow[8], gWing[2], gPump[11], gGhost[5], gLamp[4], gBat[5];      // foot and size; place and heading; how much each crow flies

float hill(vec2 q, vec2 c, float k){ q -= c; return exp(-dot(q, q)*k); }
float pathX(float z){ return .82*smoothstep(1.4, -1.0, z) + .20*sin(2.2*z)*smoothstep(2.7, 2., z)*smoothstep(-1.1, -.4, z); }
float ground(vec2 q){
  return .16 + .78*hill(q, vec2(-1.25, -1.35), 1.55) + .90*hill(q, vec2(.85, -1.70), 1.40) + .44*hill(q, vec2(2.15, .05), 2.0) + .46*hill(q, vec2(-2.15, .95), 1.9)
       + .30*hill(q, vec2(1.55, 1.55), 2.4) + .20*hill(q, vec2(-.95, .15), 3.4)
       + .020*sin(2.9*q.x + 1.)*sin(2.6*q.y) + .010*sin(6.1*q.x - 2.*q.y);
}
vec3 perch(int i){                               // where each crow sits
  if (i < 3) return gTree[0].xyz + gTree[0].w*(vec3(0, .290, 0) + (.42 + .24*float(i))*vec3(.60, .27, .26));      // side by side on the long branch
  if (i == 3) return vec3(CHAPEL.x + .01, gBase.x + .586, CHAPEL.y - .16);
  if (i == 4) return vec3(-.30, gBase.z + .370, FR);
  if (i == 5) return vec3(CRYPT.x, gBase.y + .371, CRYPT.y);
  if (i == 6) return vec3(PIT.x + .02, ground(PIT + vec2(.02, -.24)) + .172, PIT.y - .24);
  return vec3(TOMB.x + .02, gBase.w + .089, TOMB.y + .10);
}
vec3 crowAt(int i, float t, out float fly){      // every 29 s they all go up, circle the hills and come back
  float f = float(i), x = fract(t/29. + .30 + .008*f); fly = smoothstep(.52, .60, x)*(1. - smoothstep(.86, .96, x));
  float a = t*(.75 + .02*f) + f*.8; vec3 up = vec3(-.15 + (1.25 + .09*f)*cos(a), 1.70 + .06*f + .08*sin(t*.7 + f*2.), -.55 + (1.05 + .07*f)*sin(a));
  return mix(perch(i), up, fly) + vec3(0, .30*sin(PI*fly), 0);
}

void setClock(float t, float age, float day){
  gT = t; gAge = age; gS = fract(age); gHour = fract(day)*24.;
  float s = gS, a = (gHour - 6.)/12.*PI, up = sin(a), e = up; bool isDay = up > 0.; gNight = 1. - smoothstep(-.2, .22, e); up = abs(up); if (!isDay) a -= PI;
  gSnow  = pulse(s, .80, .86, .95, 1.03);
  gFall  = pulse(s, .79, .82, .92, .95);
  gRain  = pulse(s, .365, .385, .420, .440);
  gLeaf  = pulse(s, .56, .62, .73, .78);
  gRipe  = pulse(s, .42, .56, .77, .83)*smoothstep(.2, .5, age);
  gHallow = pulse(s, .600, .630, .755, .790)*gNight;
  gFog   = .55 + .30*pulse(s, .42, .46, .78, .84) + .30*gHallow + .20*gNight - .35*gRain;
  gGrow  = smoothstep(0., .5, age);

  gBase = vec4(ground(CHAPEL), ground(CRYPT), ground(vec2(0, FR)), ground(TOMB));
  float rise = smoothstep(.35, .95, gNight); gMoon = vec4(-1.35*cos(a), 1.62 + .62*up, -2.05 + .25*up, rise*(1. - gRain));      // a prop, like the clouds
  gL = isDay ? normalize(vec3(-cos(a)*.9, .30 + up*.95, .50)) : normalize(vec3(gMoon.x*.9, 1.55, -1.05)); gL = wor(gL);
  gLCol = isDay ? mix(vec3(1., .46, .20), mix(vec3(1., .93, .80), vec3(1., .74, .46), pulse(s, .46, .56, .76, .84)), smoothstep(.05, .6, up))*1.25*smoothstep(0., .22, up)
                : mix(vec3(.42, .52, .86), vec3(.60, .60, .74), gHallow)*.80*smoothstep(0., .25, up);
  gLCol *= 1. - .55*max(gRain, .4*gFall);
  float strike = fract(t/11.); gFlash = gRain*gNight*smoothstep(0., .008, strike)*smoothstep(.085, .015, strike);      // one soft flash every 11 s

  for (int i = 0; i < 8; i++){ vec4 T = TREES[i]; gTree[i] = vec4(T.x, ground(T.xy) - .02, T.y, T.z*(.72 + .28*smoothstep(0., 1.5, age))); }
  for (int i = 0; i < 8; i++){
    float f0, f1; vec3 at = crowAt(i, t, f0), to = crowAt(i, t + .06, f1) - at; float sit = i == 4 ? 2.6 : i == 3 ? 1.2 : -.5 + 1.1*h11(float(i) + 3.), h = atan(to.x, to.z + 1e-5), w = h - sit; w -= TAU*floor(w/TAU + .5);
    gCrow[i] = vec4(at, sit + w*smoothstep(0., .12, f0)); gWing[i/4][i%4] = f0;
  }
  for (int i = 0; i < 11; i++){ vec4 P = PUMPS[i]; float z = P.z*gRipe*smoothstep(0., .4, gRipe*1.3 - .3*h11(float(i))); gPump[i] = vec4(P.x, ground(P.xy) + z*.70, P.y, z); }
  for (int i = 0; i < 4; i++){ float z = 2.05 - .98*float(i), x = pathX(z) + (i % 2 == 0 ? .25 : -.25); gLamp[i] = vec4(x, ground(vec2(x, z)), z, 1.); }
  for (int i = 0; i < 5; i++){
    float f = float(i), k = t*(.16 + .015*f) + f*2.1; vec2 c = i == 0 ? vec2(-1.35, .55) : i == 1 ? vec2(1.00, .85) : i == 2 ? vec2(-.30, -1.10) : i == 3 ? vec2(1.75, -.65) : vec2(-1.30, 2.02), m = c + vec2(.36*cos(k), .26*sin(k*1.3 + f));
    float on = max(gHallow, .75*gNight*smoothstep(.65, .9, sin(f*2.3 + age*21.)))*smoothstep(.3, .6, age); gGhost[i] = vec4(m.x, ground(m) + .20 + .035*sin(t*.8 + f*2.) - .12*(1. - on), m.y, on);
    k = t*(.85 + .06*f) + f*1.3; gBat[i] = vec4(CHAPEL.x + (.52 + .10*f)*cos(k), gBase.x + .86 + .16*sin(k*1.7 + f), CHAPEL.y + .15 + (.46 + .06*f)*sin(k), -k);
  }
  float w = t*.21; gWitch = vec4(1.75*sin(w), 2.16 + .10*sin(t*.5), -1.10 - .62*cos(w), atan(cos(w)*1.75, sin(w)*.62));
  float k = t*.055, tri = abs(fract(k)*2. - 1.), z = mix(2.25, -.85, smoothstep(.04, .96, tri)), way = fract(k) < .5 ? 1. : -1.; float dx = pathX(z + .02) - pathX(z - .02);
  gKeeper = vec4(pathX(z), ground(vec2(pathX(z), z)), z, atan(dx, .04) + (way > 0. ? 0. : PI));
  gLook = wor(vec3(.05, .55, .55));
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
// The host runs setClock in a vertex shader, captures these rows in a buffer, and
// every pass reads them back. Add a clock global here when you add one above.
// Lists are read straight from the buffer: copied into global arrays they would not fit the registers.
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i < 8) return gTree[i];
  if (i < 16) return gCrow[i - 8];
  if (i < 18) return gWing[i - 16];
  if (i < 29) return gPump[i - 18];
  if (i < 34) return gGhost[i - 29];
  if (i < 38) return gLamp[i - 34];
  if (i < 43) return gBat[i - 38];
  if (i == 43) return gBase;
  if (i == 44) return gMoon;
  if (i == 45) return gWitch;
  if (i == 46) return gKeeper;
  if (i == 47) return vec4(gL, gT);
  if (i == 48) return vec4(gLCol, gAge);
  if (i == 49) return vec4(gLook, gS);
  if (i == 50) return vec4(gHour, gNight, gRain, gSnow);
  if (i == 51) return vec4(gFall, gFog, gHallow, gRipe);
  if (i == 52) return vec4(gLeaf, gGrow, gFlash, 0.);
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gBase = uClockRow[43]; gMoon = uClockRow[44]; gWitch = uClockRow[45]; gKeeper = uClockRow[46];
  gL = uClockRow[47].xyz; gT = uClockRow[47].w;
  gLCol = uClockRow[48].xyz; gAge = uClockRow[48].w;
  gLook = uClockRow[49].xyz; gS = uClockRow[49].w;
  gHour = uClockRow[50].x; gNight = uClockRow[50].y; gRain = uClockRow[50].z; gSnow = uClockRow[50].w;
  gFall = uClockRow[51].x; gFog = uClockRow[51].y; gHallow = uClockRow[51].z; gRipe = uClockRow[51].w;
  gLeaf = uClockRow[52].x; gGrow = uClockRow[52].y; gFlash = uClockRow[52].z;
}
#endif
#endif
#if defined(DIORAMARCH_HOST) && PASS > 0
  #define TREE(i) uClockRow[i]
  #define CROW(i) uClockRow[8 + (i)]
  #define WING(i) uClockRow[16 + (i)/4][(i)%4]
  #define PUMP(i) uClockRow[18 + (i)]
  #define GHOST(i) uClockRow[29 + (i)]
  #define LAMP(i) uClockRow[34 + (i)]
  #define BAT(i) uClockRow[38 + (i)]
#else
  #define TREE(i) gTree[i]
  #define CROW(i) gCrow[i]
  #define WING(i) gWing[(i)/4][(i)%4]
  #define PUMP(i) gPump[i]
  #define GHOST(i) gGhost[i]
  #define LAMP(i) gLamp[i]
  #define BAT(i) gBat[i]
#endif

// ---- Ground ----------------------------------------------------------------
vec3 inPit(vec3 q){ vec3 l = q - vec3(PIT.x, ground(PIT), PIT.y); l.xz = turn(l.xz, -.18); return l; }
void land(inout vec3 res, vec3 p, vec3 q){
  float d = max(length(p.xz) - SEA_R, (q.y - gGround)*gSteep);
  if (length(q.xz - PIT) < .5) d = max(d, -sdBox(inPit(q), vec3(.080, .20, .165)));
  put(res, d, M_LAND, 0.);
}

// ---- Graves ----------------------------------------------------------------
// One in a cell, in rows that are shifted at random. A grave stays .034 inside its cell.
bool plot(vec2 m, float k){                      // is this ground free, and in use?
  if (length(m) > 2.56 || abs(m.x - pathX(m.y)) < .30 && m.y > -1.3 || length((m - CHAPEL)*vec2(1., .85)) < .56 || length(m - CRYPT) < .52 || length(m - PIT) < .46 || length(m - TOMB) < .40) return false;
  for (int i = 0; i < 8; i++) if (length(m - TREES[i].xy) < .20) return false;
  return k < .30 + .75*smoothstep(.30, .62, noise(m*1.3 + 11.));
}
float slab(vec3 v){ return max(max(length(vec2(v.x, max(v.y - .125, 0.))) - .047, -v.y - .06), abs(v.z) - .013); }
void graves(inout vec3 res, vec3 q){
  if (far(res, max((q.y - gGround - .50)*gSteep, length(q.xz) - 2.80), .08)) return;
  const vec2 C = vec2(.40, .50); float row = floor(q.z/C.y), off = h11(row + 50.)*C.x; vec2 c = vec2(floor((q.x + off)/C.x), row), mid = (c + .5)*C - vec2(off, 0.), e = .5*C - abs(q.xz - mid); own(res, O_GRAVE, c.x + 64.*c.y);
  float wall = min(e.x, e.y) + .034; if (wall < res.x && gFree < .5) res = vec3(wall, 0., 0.);
  vec2 j = h22(c + 17.), m = mid + (j - .5)*vec2(.10, .06); if (length(max(abs(q.xz - m) - vec2(.135, .18), 0.)) > res.x) return;      // the cheap question first
  float k = h21(c + 3.), k2 = h21(c + 29.), up = smoothstep(0., .22, gAge*.9 + .30 - k2); if (up < .03 || !plot(mid, k)) return;
  vec3 l = q - vec3(m.x, ground(m) - .30*(1. - up), m.y); l.xz = turn(l.xz, (j.x - .5)*.5);
  put(res, egg(vec3(l.x, q.y - gGround + .30*(1. - up) + .010, l.z - .045), vec3(.066, .030, .125))*STEEP, M_EARTH, k);      // the mound follows the slope
  vec3 v = l - vec3(0, 0, -.085); v.xy = turn(v.xy, (j.y - .5)*.30); v.yz = turn(v.yz, (k2 - .5)*.34); int kind = int(h21(c + 41.)*7.99); float z = 1.05 + .45*h21(c + 53.), d; v /= z;
  if (kind < 3) d = slab(v);
  else if (kind == 3) d = min(sdBox(v - vec3(0, .075, 0), vec3(.012, .130, .012)), sdBox(v - vec3(0, .145, 0), vec3(.050, .012, .012)));
  else if (kind == 4) d = min(sdBox(v, vec3(.038, .030, .038)), max(max(dot(vec2(max(abs(v.x), abs(v.z)), v.y), vec2(.9950, .0995)) - .0275, -v.y), dot(vec2(max(abs(v.x), abs(v.z)), v.y - .225), vec2(.707))));
  else if (kind == 5) d = max(max(length(vec2(abs(v.x) + .045, max(v.y - .09, 0.))) - .092, -v.y - .06), abs(v.z) - .013);
  else if (kind == 6) d = max(slab(v), dot(v.xy - vec2(0, .075), vec2(.45, .893)));
  else d = min(min(sdBox(v - vec3(0, .075, 0), vec3(.013, .125, .013)), sdBox(v - vec3(0, .150, 0), vec3(.046, .012, .012))), length(vec2(length(v.xy - vec2(0, .150)) - .031, v.z)) - .0075);
  put(res, d*z*.98, M_STONE, k);
}
void openGrave(inout vec3 res, vec3 q){
  own(res, O_OPEN_GRAVE, 0.);
  vec3 l = inPit(q); if (far(res, sdBox(l - vec3(.07, .0, -.02), vec3(.32, .24, .29)), .06)) return;
  put(res, egg(l - vec3(.215, -.02, .01), vec3(.10, .085, .17))*.95, M_EARTH, 2.);                    // what came out of it
  vec3 v = l - vec3(0, 0, -.225); v.yz = turn(v.yz, -.10); put(res, slab(v), M_STONE, .33);
  v = l - vec3(0, -.155, 0); float c = max(max(abs(v.x) - .055, dot(vec2(abs(v.x), v.z), vec2(.93, .37)) - .082), max(abs(v.z) - .145, dot(vec2(abs(v.x), -v.z), vec2(.96, .28)) - .078)); put(res, max(c, abs(v.y) - .030), M_WOOD, 1.);      // the coffin
  v = l - vec3(-.105, .012, .05); v.xy = turn(v.xy, -.42); v.yz = turn(v.yz, .15); put(res, max(max(max(abs(v.z) - .145, abs(v.x) - .050), dot(vec2(abs(v.x), v.z), vec2(.93, .37)) - .080), abs(v.y) - .006), M_WOOD, 2.);      // and its lid
  v = l - vec3(.20, .06, .06); put(res, sdCapsule(v, vec3(0), vec3(.045, .20, .03), .0055, .0055), M_WOOD, 0.); put(res, sdBox(v - vec3(.048, .205, .032), vec3(.020, .005, .005)), M_WOOD, 0.);      // spade
  float up = gHallow; if (up > .03){                                                                     // on one night somebody wants out
    v = l - vec3(.005, -.17 + .19*up, .05); v.x += .010*sin(gT*2.3); float d = sdCapsule(v, vec3(0, -.12, 0), vec3(0, .020, 0), .0085, .0075); d = smin(d, length(v - vec3(0, .032, 0)) - .013, .008);
    for (int i = 0; i < 5; i++){ float f = float(i) - 2., b = .010*sin(gT*3. + f*.9); vec3 A = vec3(.0065*f, .038, 0), B = vec3(.0115*f, .062 - .004*abs(f), .006 + b); d = min(d, min(sdCapsule(v, A, B, .0036, .0034), sdCapsule(v, B, B + vec3(.002*f, .014, .012 + b), .0034, .0028))); }
    put(res, d, M_BONE, 0.);
  }
}
void flatTomb(inout vec3 res, vec3 q){
  own(res, O_GRAVE, 999.);
  vec3 l = q - vec3(TOMB.x, gBase.w, TOMB.y); if (far(res, sdBox(l - vec3(0, .08, 0), vec3(.13, .17, .20)), .06)) return;
  put(res, sdBox(l, vec3(.085, .070, .150)), M_STONE, .7); put(res, sdBox(l - vec3(0, .078, 0), vec3(.102, .010, .168)) - .002, M_STONE, .2);
  own(res, O_BLACK_CAT, 0.); l -= vec3(-.010, .088, -.055); l.xz = turn(l.xz, .5); float w = .012*sin(gT*1.4);
  float d = smin(egg(l - vec3(0, .022, -.012), vec3(.023, .024, .030)), sdCapsule(l, vec3(0, .020, .006), vec3(0, .052, .014), .017, .012), .015); d = min(d, sdCapsule(vec3(abs(l.x), l.yz), vec3(.008, .030, .018), vec3(.009, .003, .022), .006, .006));
  vec3 h = l - vec3(0, .072, .020); d = min(d, length(h) - .0175); vec3 m = vec3(abs(h.x), h.yz); d = min(d, sdCapsule(m, vec3(.010, .008, 0), vec3(.014, .026, -.002), .0065, .0015));
  d = min(d, min(sdCapsule(l, vec3(0, .008, -.036), vec3(.030, .008, -.060), .006, .005), sdCapsule(l, vec3(.030, .008, -.060), vec3(.050 + w, .032, -.050), .005, .004))); put(res, d*.95, M_CAT, 0.);
  put(res, length(m - vec3(.0068, .002, .0150)) - .0040, M_CAT, 1.);
}

// ---- Trees -----------------------------------------------------------------
// Six generations of bare branches. Each fork is one fold of space, and a fold never lengthens a distance.
float bare(vec3 p, float k){
  p.x += .030*sin(p.y*8. + k*31.); p.z += .026*sin(p.y*7. + k*17.); float L = .33, r = .036, d = sdCapsule(p, vec3(0, -.06, 0), vec3(0, .12, 0), .066, .030);
  int twigs = gCoarse > .5 ? 5 : 6;
  for (int i = 0; i < twigs; i++){
    vec4 a = fract(vec4(17.13, 9.71, 23.37, 0.)*k + float(i)*vec4(.618, .382, .271, 0.));
    d = smin(d, sdCapsule(p, vec3(0), vec3(0, L, 0), r, r*.66), .3*r); p.y -= L*(i == 0 ? .94 : .86);
    p.xz = turn(p.xz, 1.1 + 5.*a.x); p.x = abs(p.x); p.xy = turn(p.xy, .40 + .34*a.y); p.z += .10*p.y*(a.z - .5); L *= .745; r = max(r*.635, .0042);
  }
  return d*.86;
}
void trees(inout vec3 res, vec3 q){
  for (int i = 0; i < 8; i++){ own(res, O_DEAD_TREE, float(i));
    vec4 T = TREE(i); vec3 l = q - T.xyz; float s = T.w, b = max(length(vec3(l.x, l.y - .52*s, l.z)) - .74*s, -l.y - .1); if (far(res, b, .09)) continue;
    float k = TREES[i].w; vec3 v = l/s; float d = bare(v, k)*s;
    if (i == 0){ d = min(d, sdCapsule(v, vec3(0, .27, 0), vec3(.60, .54, .26), .024, .010)*s); d = min(d, sdCapsule(v, vec3(.60, .54, .26), vec3(.70, .52, .34), .010, .005)*s); }      // the long branch
    put(res, d, M_BARK, k);
  }
}

// ---- Iron ------------------------------------------------------------------
void fence(inout vec3 res, vec3 q){
  own(res, O_FENCE, 0.);
  float r = length(q.xz), a = atan(q.x, q.z), b = max(abs(r - FR) - .045, max((q.y - gGround - .27)*gSteep, (abs(a) - 1.94)*2.)); if (far(res, b, .06)) return;
  const float DA = .036; float i = clamp(floor(abs(a)/DA + .5), 4., 53.)*(a < 0. ? -1. : 1.), c = i*DA, wall = (.5*DA - abs(a - c))*2.6 + .022; if (abs(a) > .13 && abs(a) < 1.90 && wall < res.x && gFree < .5) res = vec3(wall, 0., 0.);
  vec2 n = vec2(sin(c), cos(c)); vec3 l = vec3(q.x*n.y - q.z*n.x, q.y - ground(n*FR), dot(q.xz, n) - FR); float k = h11(i + 80.);
  if (k < .93){ l.x -= l.y*.09*(h11(i + 9.) - .5); l.z -= l.y*.10*(h11(i + 31.) - .5); put(res, min(sdCapsule(l, vec3(0, -.05, 0), vec3(0, .185, 0), .0080, .0080), sdCapsule(l, vec3(0, .188, 0), vec3(0, .236, 0), .0105, .001))*.98, M_IRON, 0.); }
  float y = q.y - gGround, e = max(.128 - abs(a), abs(a) - 1.91)*2.6; put(res, max(min(length(vec2(r - FR, (y - .035)*.8)), length(vec2(r - FR, (y - .160)*.8))) - .0075, e)*.80, M_IRON, 0.);
}
void gate(inout vec3 res, vec3 q){
  own(res, O_GATE, 0.);
  vec3 l = q - vec3(0, gBase.z, FR); if (far(res, sdBox(l - vec3(0, .30, -.08), vec3(.38, .42, .24)), .08)) return;
  vec3 m = vec3(abs(l.x), l.yz), v = m - vec3(.30, 0, 0); put(res, min(sdBox(v - vec3(0, .15, 0), vec3(.042, .20, .042)), sdBox(v - vec3(0, .355, 0), vec3(.056, .014, .056))) - .002, M_STONE, .5);
  v = l - vec3(0, .34, 0); float R0 = length(v.xy), d = min(length(vec2(R0 - .285, v.z)), length(vec2(R0 - .225, v.z))) - .0105; float s = atan(v.x, v.y), t = .26*clamp(floor(s/.26 + .5), -5., 5.); vec2 u = vec2(sin(t), cos(t)); d = min(d, sdCapsule(v, vec3(u*.225, 0), vec3(u*.285, 0), .0075, .0075)); put(res, max(d, -v.y - .004), M_IRON, 0.);
  put(res, min(sdCapsule(v, vec3(0, .285, 0), vec3(0, .400, 0), .0095, .0080), sdCapsule(v, vec3(-.035, .360, 0), vec3(.035, .360, 0), .0080, .0080)), M_IRON, 0.);
  v = m - vec3(.250, 0, -.02); v.xz = turn(v.xz, 1.15); float x = -v.x; vec3 w = vec3(x - .042*clamp(floor(x/.042 + .5), 0., 5.), v.y, v.z); d = sdCapsule(w, vec3(0, .02, 0), vec3(0, .235, 0), .0070, .0070);      // the leaves stand open
  d = min(d, min(sdCapsule(v, vec3(0, .055, 0), vec3(-.21, .055, 0), .008, .008), sdCapsule(v, vec3(0, .205, 0), vec3(-.21, .205, 0), .008, .008))); put(res, d, M_IRON, 0.);
}
void lamps(inout vec3 res, vec3 q){
  for (int i = 0; i < 4; i++){ own(res, O_LAMP, float(i));
    vec4 P = LAMP(i); vec3 l = q - P.xyz; if (far(res, length(vec3(l.x, l.y - .20, l.z)) - .27, .06)) continue;
    float s = i % 2 == 0 ? -1. : 1.; l.x *= s; l.x -= .05*l.y*(h11(float(i) + 4.) - .3); float d = min(sdCapsule(l, vec3(0, -.04, 0), vec3(0, .37, 0), .0130, .0105), sdCapsule(l, vec3(0, .37, 0), vec3(.075, .395, 0), .0095, .0080)); d = min(d, sdCapsule(l, vec3(.075, .395, 0), vec3(.075, .365, 0), .0055, .0055));
    d = min(d, sdBox(l, vec3(.020, .018, .020))); vec3 v = l - vec3(.075, .330, 0); d = min(d, max(dot(vec2(max(abs(v.x), abs(v.z)), v.y - .040), vec2(.70, .714)), .020 - v.y)); d = min(d, sdBox(v - vec3(0, -.026, 0), vec3(.017, .004, .017))); put(res, d*.98, M_IRON, 1.);
    put(res, sdBox(v, vec3(.0125, .022, .0125)) - .002, M_LAMP, 0.);
  }
}

// ---- Buildings -------------------------------------------------------------
vec3 atChapel(vec3 q){ return q - vec3(CHAPEL.x, gBase.x, CHAPEL.y); }
vec3 atCrypt(vec3 q){ vec3 l = q - vec3(CRYPT.x, gBase.y, CRYPT.y); l.xz = turn(l.xz, -CRYPT_A); return l; }
float crook(float y){ float k = clamp((y - .50)/.65, 0., 1.); return .11*k*k; }                        // the spire leans
void chapel(inout vec3 res, vec3 q){
  own(res, O_CHAPEL, 0.);
  vec3 l = atChapel(q); if (far(res, sdBox(l - vec3(.03, .48, .09), vec3(.26, .75, .41)), .10)) return;
  vec2 n = vec2(.816, .578); float d = sdBox(l - vec3(0, .05, 0), vec3(.17, .27, .25)); d = min(d, max(max(abs(l.z) - .25, dot(vec2(abs(l.x), l.y - .56), n)), .32 - l.y)); put(res, d, M_WALL, 0.);
  vec2 v = vec2(abs(l.x), l.y - .572); d = max(max(abs(dot(v, n)) - .009, abs(l.z) - .28), dot(v, vec2(n.y, -n.x)) - .345); put(res, d, M_ROOF, 0.);
  vec3 t = l - vec3(0, 0, .24); d = sdBox(t - vec3(0, .17, 0), vec3(.085, .40, .085)); put(res, d, M_WALL, 1.); put(res, sdBox(t - vec3(0, .575, 0), vec3(.098, .010, .098)), M_WALL, 1.);
  t.x -= crook(t.y); d = max(dot(vec2(max(abs(t.x), abs(t.z)), t.y - 1.08), vec2(.977, .215)), .585 - t.y)*.90; put(res, d, M_ROOF, 1.);
  put(res, min(sdCapsule(t, vec3(0, 1.04, 0), vec3(0, 1.17, 0), .005, .005), sdCapsule(t, vec3(-.028, 1.13, 0), vec3(.028, 1.13, 0), .0045, .0045))*.90, M_IRON, 0.);
  put(res, min(sdBox(l - vec3(0, -.06, .36), vec3(.085, .075, .035)), sdBox(l - vec3(0, -.09, .42), vec3(.105, .075, .035))), M_STONE, .6);
}
void crypt(inout vec3 res, vec3 q){
  own(res, O_CRYPT, 0.);
  vec3 l = atCrypt(q); if (far(res, sdBox(l - vec3(0, .10, .02), vec3(.29, .32, .28)), .08)) return;
  put(res, min(sdBox(l - vec3(0, -.06, .03), vec3(.235, .080, .215)), sdBox(l - vec3(0, -.075, .05), vec3(.265, .075, .235))), M_WALL, 2.);
  put(res, sdBox(l - vec3(0, .13, -.03), vec3(.170, .13, .130)), M_WALL, 3.);
  vec3 v = vec3(abs(abs(l.x) - .120) - .040, l.y - .13, l.z - .170); put(res, max(length(v.xz) - .0150 + .03*v.y, abs(v.y) - .125)*.98, M_WALL, 2.);
  put(res, sdBox(l - vec3(0, .268, .03), vec3(.210, .014, .185)), M_WALL, 2.); put(res, max(max(abs(l.z - .03) - .185, dot(vec2(abs(l.x), l.y - .372), vec2(.408, .913))), .27 - l.y), M_WALL, 2.);
}

// ---- Life, and what is not alive --------------------------------------------
void pumpkins(inout vec3 res, vec3 q){
  if (gRipe < .02) return;
  for (int i = 0; i < 11; i++){ own(res, O_JACK_O_LANTERN, float(i));
    vec4 P = PUMP(i); float s = P.w; if (s < .004) continue; vec3 l = q - P.xyz; if (far(res, length(l) - 1.45*s, .03)) continue;
    l /= s; float r = length(l.xz), a = atan(l.z, l.x), d = (length(vec3(l.x, l.y*1.22, l.z)) - .93 - .055*abs(cos(a*5.))*smoothstep(.15, .6, r) + .16*exp(-9.*r*r)*step(0., l.y))*.70; put(res, d*s, M_PUMPKIN, float(i));
    put(res, sdCapsule(l, vec3(0, .55, 0), vec3(.10, 1.02, .05), .13, .085)*s, M_BARK, .9);
  }
}
void crows(inout vec3 res, vec3 q){
  for (int i = 0; i < 8; i++){ own(res, O_CROW, float(i));
    vec4 C = CROW(i); vec3 l = q - C.xyz; if (far(res, length(l - vec3(0, .035, 0)) - .125, .04)) continue;
    float fly = WING(i), f = float(i), flap = sin(gT*9. + f*2.); l.xz = turn(l.xz, C.w); l /= 1.15; l.y -= .004*flap*fly; vec3 m = vec3(abs(l.x), l.yz); float nod = (1. - fly)*.006*sin(gT*1.7 + f*5.)*smoothstep(.2, .8, sin(gT*.6 + f));
    float d = sdCapsule(l, vec3(0, .026, -.022), vec3(0, .040, .018), .0135, .0145); vec3 H = vec3(0, .058 + nod, .032); d = smin(d, length(l - H) - .0120, .010); d = min(d, sdCapsule(l, H + vec3(0, 0, .009), H + vec3(0, -.004, .029), .0045, .0012));
    d = min(d, sdCapsule(m, vec3(.003, .022, -.030), vec3(.006, .014, -.066), .0065, .0045)); d = min(d, sdCapsule(m, vec3(.006, .016, 0), vec3(.007, .0, .003), .0022, .0022));
    vec3 w = mix(vec3(.014, .022, -.034), vec3(.050, .044 + .018*flap, .004), fly), u = mix(vec3(.013, .020, -.046), vec3(.092, .040 + .046*flap, -.014), fly); vec3 g = vec3(m.x, m.y, m.z*mix(1., .55, fly)); w.z *= mix(1., .55, fly); u.z *= mix(1., .55, fly);
    d = min(d, min(sdCapsule(g, vec3(.010, .040, .004), w, .0075, .0065), sdCapsule(g, w, u, .0065, .0030))); put(res, d*1.15*.97, M_CROW, m.x < .008 && l.z > .036 ? 1. : 0.);
  }
}
void ghosts(inout vec3 res, vec3 q){
  for (int i = 0; i < 5; i++){ own(res, O_GHOST, float(i));
    vec4 G = GHOST(i); if (G.w < .04) continue; float s = G.w*(1. + .12*float(i % 3)); if (s < .05) continue; vec3 l = q - G.xyz; if (far(res, length(l - vec3(0, -.01, 0)) - .19*s, .05)) continue;
    l /= s; float f = float(i), a = atan(l.x, l.z), y = l.y; l.x += .018*sin(gT*1.6 + f + y*14.)*smoothstep(.05, -.12, y); float r = length(l.xz), w = .050 + .16*max(-y - .01, 0.)*(1. + .30*cos(a*6. + gT*.7 + f)*smoothstep(0., .12, -y));
    float d = y > .03 ? length(vec3(l.x, y - .03, l.z)) - .050 : r - w; d = max(d, -y - .115 - .014*sin(a*5. + gT*1.9 + f)); vec3 m = vec3(abs(l.x), l.yz); d = smin(d, sdCapsule(m, vec3(.040, -.005, .015), vec3(.076, .012 + .012*sin(gT*1.3 + f), .052), .016, .009), .02);
    put(res, d*.72*s, M_GHOST, f);
  }
}
void bats(inout vec3 res, vec3 q){
  if (gNight < .05) return; float s = .9*smoothstep(.05, .7, gNight); if (far(res, sdBox(q - vec3(CHAPEL.x, gBase.x + .86, CHAPEL.y + .15), vec3(1.02, .24, .80)), .10)) return;
  for (int i = 0; i < 5; i++){ own(res, O_BAT, float(i));
    vec4 B = BAT(i); vec3 l = q - B.xyz; if (far(res, length(l) - .085*s, .03)) continue; l.xz = turn(l.xz, B.w + PI); l /= s; vec3 m = vec3(abs(l.x), l.yz); float f = sin(gT*13. + float(i)*2.);
    float d = egg(l, vec3(.010, .010, .017)); d = min(d, sdCapsule(m, vec3(.004, .008, .012), vec3(.007, .018, .012), .0035, .001)); vec3 A = vec3(.036, .020*f + .008, .006), E = vec3(.072, .034*f - .004, -.012); m.z *= .5; A.z *= .5; E.z *= .5; d = min(d, min(sdCapsule(m, vec3(.004, 0, 0), A, .0065, .0055), sdCapsule(m, A, E, .0055, .002))); put(res, d*s*.95, M_CAT, 0.);
  }
}
void witch(inout vec3 res, vec3 q){
  float s = 1.25*gHallow; if (s < .05) return; own(res, O_WITCH, 0.); vec3 l = q - gWitch.xyz; if (far(res, length(l) - .20*s, .08)) return;
  l.xz = turn(l.xz, gWitch.w); l /= s; l.yz = turn(l.yz, .10*sin(gT*.9)); vec3 m = vec3(abs(l.x), l.yz);
  put(res, min(sdCapsule(l, vec3(0, -.030, -.085), vec3(0, -.018, .130), .0045, .0040), sdCapsule(l, vec3(0, -.031, -.090), vec3(0, -.036, -.140), .010, .021))*s, M_WOOD, 0.);
  float w = .008*sin(gT*7. + l.z*60.); float d = sdCapsule(l, vec3(0, -.012, -.012), vec3(0, .044, .012), .023, .012); d = min(d, sdCapsule(l, vec3(0, .030, -.004), vec3(0, .012 + w, -.070), .014, .020)); d = min(d, sdCapsule(m, vec3(.012, .034, .012), vec3(.006, -.012, .056), .006, .005)); d = min(d, sdCapsule(m, vec3(.012, -.018, .0), vec3(.016, -.058, .020), .008, .006));
  put(res, d*s*.92, M_CLOTH, 1.); put(res, (length(l - vec3(0, .065, .017)) - .0135)*s, M_CLOTH, 2.);
  vec3 h = l - vec3(0, .077, .013); d = min(max(length(h.xz) - .034, abs(h.y) - .0025), sdCapsule(h, vec3(0), vec3(0, .040, -.010), .0165, .006)); d = min(d, sdCapsule(h, vec3(0, .040, -.010), vec3(0, .054, -.030), .006, .002)); put(res, d*s, M_CLOTH, 1.);
}
void keeper(inout vec3 res, vec3 q){                                                                    // walks the path with a lantern when it is dark
  float s = smoothstep(.25, .6, gNight); if (s < .05) return; own(res, O_KEEPER, 0.); vec3 l = q - gKeeper.xyz; if (far(res, length(l - vec3(0, .10, 0)) - .16, .06)) return;
  l.y += .22*(1. - s); l.xz = turn(l.xz, gKeeper.w + PI); l.y -= .004*abs(sin(gT*3.)); float r = length(l.xz), d = max(max(r - .052 + .20*l.y - .003*sin(atan(l.x, l.z)*7.), l.y - .16), -l.y - .02)*.90; vec3 h = l - vec3(0, .160, .006); d = smin(d, length(h) - .026, .012); d = max(d, .015 - length(h - vec3(0, -.003, .022)));
  d = min(d, sdCapsule(l, vec3(.020, .125, .01), vec3(.050, .100, .060), .011, .008)); put(res, d*.95, M_CLOTH, 0.); vec3 v = l - vec3(.052, .070, .064); put(res, sdBox(v, vec3(.008, .012, .008)) - .002, M_LAMP, 1.); put(res, min(sdCapsule(v, vec3(0, .014, 0), vec3(0, .030, 0), .002, .002), sdBox(v - vec3(0, .016, 0), vec3(.011, .002, .011))), M_IRON, 1.);
}
void sky(inout vec3 res, vec3 p, vec3 q){
  if (gMoon.w > .03){ own(res, O_MOON, 0.); put(res, length(q - gMoon.xyz) - .27*gMoon.w, M_MOON, 0.); }
  for (int i = 0; i < 2; i++){ own(res, O_CLOUD, float(i));
    float f = float(i), a = gT*.035 + f*2.9 + 2.2, z = .85 + .3*gRain - .15*f; vec3 c = vec3(1.95*cos(a), 2.44 - .12*f, 1.95*sin(a)), v = p - c; if (far(res, length(v) - .50, .10)) continue;
    v.xz = vec2(v.x*cos(a) + v.z*sin(a), -v.x*sin(a) + v.z*cos(a)); v /= z; v.y *= 1.5; float d = length(v - vec3(0, .02, 0)) - .15; d = smin(d, length(v - vec3(.02, -.03, .19)) - .115, .08); d = smin(d, length(v - vec3(-.03, -.03, -.20)) - .125, .08); d = smin(d, length(v - vec3(.10, -.03, -.05)) - .10, .08);
    put(res, (d + .014*sin(15.*v.x + gT*.3)*sin(15.*v.y)*sin(15.*v.z))/1.90*z, M_CLOUD, f);
  }
}

// ---- f(x, y, z, t) -> distance, material, instance -------------------------
vec3 map(vec3 p){
  vec3 q = loc(p), res = vec3(sdCyl(p - vec3(0, -.64, 0), 3.28, .14, .035), M_PLINTH, 0.);
  gGround = ground(q.xz);
  land(res, p, q);
  own(res, 0., 0.);                             // the ground ends here
  float b = (q.y - gGround - .52)*gSteep;        // small things on the ground
  if (b > min(.10, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
  else {
  graves(res, q);
  fence(res, q);
  lamps(res, q);
  keeper(res, q);
  ghosts(res, q);
  flatTomb(res, q);
  b = (q.y - gGround - .30)*gSteep;              // and the lowest of them
  if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
  else { pumpkins(res, q); openGrave(res, q); }
  }
  gate(res, q);
  trees(res, q);
  chapel(res, q);
  crypt(res, q);
  if (gCoarse < .5) crows(res, q);              // too small for a shadow, like the bats
  b = 1.30 - q.y;                                // moon, witch and clouds live above this
  if (b > min(.15, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
  else { witch(res, q); sky(res, p, q); }
  if (gCoarse < .5) bats(res, q);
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
    if (h.x < .0003*t) return vec4(t, h.yz, h.x);      // tolerance: half a pixel at full HD, or the thin iron looks fat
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
  vec3 day = mix(vec3(.50, .51, .49), vec3(.27, .34, .41), smoothstep(-.25, .45, rd.y));
  day = mix(day, mix(vec3(.50, .39, .28), vec3(.25, .25, .32), smoothstep(-.25, .45, rd.y)), .8*pulse(gS, .46, .56, .76, .84));
  day = mix(day, vec3(.46, .49, .53), .75*gSnow);
  vec3 dusk = mix(vec3(.95, .42, .18), vec3(.30, .20, .38), smoothstep(-.2, .35, rd.y));
  vec3 night = mix(mix(vec3(.034, .044, .078), vec3(.010, .014, .036), smoothstep(-.2, .4, rd.y)), mix(vec3(.050, .022, .052), vec3(.012, .008, .028), smoothstep(-.2, .4, rd.y)), gHallow);
  vec3 c = mix(day, dusk, smoothstep(0., .45, gNight));
  return mix(c, night, smoothstep(.45, 1., gNight)) + vec3(.30, .34, .46)*.35*gFlash;
}
vec3 skyLight(){ return mix(vec3(.27, .31, .37), mix(vec3(.045, .066, .125), vec3(.050, .046, .105), gHallow), gNight) + vec3(.55, .62, .85)*.5*gFlash; }
float lampsOn(){ return smoothstep(.25, .75, gNight); }
float carved(){ return pulse(gS, .590, .615, .765, .790); }
float flicker(float i){ return .85 + .15*sin(gT*7. + i*2.1)*sin(gT*4.3 + i); }

struct Surf { vec3 col, glow; float spec, gloss; };
float snowOn(vec3 n, float nz){ return gSnow*smoothstep(.35, .75, n.y + .35*(nz - .5)); }
void landColor(vec3 p, vec3 n, vec3 q, inout Surf s){
  float nz = noise(q.xz*9.)*.6 + noise(q.xz*37.)*.4, r = length(q.xz), h = ground(q.xz), a = atan(q.z, q.x);
  if (r > SEA_R - .02 && n.y < .6){                                                          // cut edge: soil, roots, and older graves
    float y = h - p.y, k = p.y*15. + 1.6*sin(a*3.) + .8*noise(vec2(a*6., p.y*5.)), l = h11(floor(k) + 2.); vec3 c = mix(vec3(.105, .078, .060), vec3(.215, .165, .122), l)*(.8 + .35*noise(vec2(a*24., p.y*40.)));
    vec2 g = vec2(a*7., (y - .24)*8.), id = vec2(floor(g.x), 0.); g.x = fract(g.x) - .5; float b = h21(id + 7.), coffin = max(abs(g.x) - .30, abs(g.y) - .28);
    if (b > .45 && r > SEA_R - .01){ c = mix(c, vec3(.115, .070, .045)*(.7 + .5*step(.5, fract(g.y*5.))), smoothstep(.02, 0., coffin)); c = mix(c, vec3(.62, .58, .48), smoothstep(.02, 0., max(abs(g.y + .02) - .035, abs(g.x) - .20))*step(.7, b) + smoothstep(.02, 0., length((g - vec2(.23, .0))*vec2(1.4, 1.)) - .09)*step(.7, b)); }
    s.col = mix(vec3(.085, .070, .048), c, smoothstep(.03, .07, y)); return;
  }
  if (length(q.xz - PIT) < .30 && h - p.y > .008){ s.col = vec3(.155, .110, .080)*(.55 + .7*noise(vec2((q.x + q.z)*60., p.y*50.))); return; }
  vec3 grass = mix(vec3(.070, .105, .042), vec3(.150, .165, .070), nz)*(.75 + .5*noise(q.xz*60.)); grass = mix(grass, vec3(.165, .138, .078)*(.7 + .6*nz), .75*pulse(gS, .50, .64, 1.00, 1.10));
  vec2 g = q.xz*19., c = floor(g); float hh = h21(c); vec3 bloom = hh < .4 ? vec3(.90, .90, .92) : hh < .7 ? vec3(.55, .36, .80) : vec3(.90, .76, .16);
  grass = mix(grass, bloom, smoothstep(.28, .16, length(fract(g) - .3 - .4*h22(c + 5.)))*step(1.06, h21(c + 9.) + .45*smoothstep(.45, .75, noise(q.xz*2.2)))*pulse(gS, .06, .13, .27, .34)*.9);
  g = turn(q.xz, .6)*19.; c = floor(g); hh = h21(c + 4.); vec3 leaf = hh < .35 ? vec3(.34, .13, .035) : hh < .7 ? vec3(.36, .22, .05) : vec3(.18, .075, .04); vec2 f = turn(fract(g) - .3 - .4*h22(c + 8.), 6.*hh);
  vec3 col = mix(grass, leaf*(.7 + .5*nz), smoothstep(1., .75, length(f*vec2(3.2, 6.)))*step(h21(c + 13.), gLeaf*(.12 + .9*smoothstep(.35, .75, noise(q.xz*2.3 + 5.)))));
  float w = q.z > -1.25 ? abs(q.x - pathX(q.z)) : 9.; col = mix(col, vec3(.245, .220, .190)*(.55 + .8*noise(q.xz*42.)), smoothstep(.135, .085, w + .05*(nz - .5)));      // the path
  col = mix(col, vec3(.165, .125, .090)*(.7 + .6*nz), .8*smoothstep(.34, .22, length(q.xz - PIT) + .08*(nz - .5)));
  s.col = mix(col, vec3(.60, .64, .70)*(.85 + .25*nz), .92*snowOn(n, nz)*mix(1., .55, smoothstep(.12, .06, w))); s.spec = .25*gRain; s.gloss = 30.;
}
vec3 stoneColor(vec3 q, vec3 n, float id, float nz){
  vec3 c = mix(vec3(.235, .240, .250), vec3(.400, .390, .365), fract(id*7.3))*(.70 + .55*nz); c = mix(c, vec3(.140, .175, .075), .7*smoothstep(.52, .72, noise(q.xy*17. + q.z*13. + id*9.))*smoothstep(-.6, .3, n.y + .4)); return c;
}
// Paint belongs to the thing it is on: patterns are drawn in the coordinates of what moves, not of the ground under it.
vec3 body(float id, float k, vec3 q){
  if (k == M_CLOTH && id < .5){ q -= gKeeper.xyz; q.xz = turn(q.xz, gKeeper.w + PI); }
  if (k == M_WOOD && gHallow > .04 && length(q - gWitch.xyz) < .3){ q -= gWitch.xyz; q.xz = turn(q.xz, gWitch.w); q.yz = turn(q.yz, .10*sin(gT*.9)); }
  return q;
}
Surf surface(vec4 hit, vec3 p, vec3 n){
  Surf s = Surf(vec3(.4), vec3(0), .1, 20.); vec3 q = loc(p), m = loc(n); float id = hit.z, k = hit.y; vec3 bq = body(id, k, q); float nz = noise(bq.xz*23. + bq.y*19.)*.6 + noise(bq.xy*61. + bq.z*47.)*.4;
  if (k == M_LAND) landColor(p, n, q, s);
  else if (k == M_STONE) s.col = stoneColor(q, n, id, nz);
  else if (k == M_EARTH) s.col = id > 1.5 ? vec3(.185, .130, .090)*(.55 + .8*nz) : vec3(0);
  if (k == M_EARTH && id < 1.5){ landColor(p, vec3(0, 1, 0), q, s); s.col = mix(s.col, vec3(.120, .090, .062)*(.6 + .8*nz), .55*(1. - .8*gSnow)); }
  else if (k == M_BARK) s.col = mix(vec3(.090, .078, .072), vec3(.215, .190, .170), noise(vec2(atan(m.z, m.x)*5., q.y*24.)))*(.7 + .5*nz);
  else if (k == M_CROW){ s.col = id > .5 ? vec3(.10, .095, .085) : vec3(.022, .024, .034); s.spec = .55; s.gloss = 22.; }
  else if (k == M_PUMPKIN){
    vec4 P = PUMP(int(id)); vec3 l = (q - P.xyz)/P.w; float a = atan(l.z, l.x), rib = abs(cos(a*5.)); s.col = mix(vec3(.62, .17, .015), vec3(.95, .40, .04), smoothstep(.1, .8, rib))*(.75 + .4*nz); s.col = mix(vec3(.28, .30, .06), s.col, smoothstep(.45, .95, gRipe)); s.spec = .3;
    vec2 f = turn(l.xz, PUMPS[int(id)].w); float x = abs(f.x), y = l.y, e = max(dot(vec2(x - .33, y - .10), vec2(.80, .60))*1., max(-(x - .13), .08 - y));      // eyes, nose, a mouth with teeth
    e = max(max(dot(vec2(abs(x - .33) , y - .38), vec2(.86, .50)), .08 - y), -1.); e = min(e, max(dot(vec2(x, y - .06), vec2(.86, .50)), -.10 - y));
    float smile = y + .34 - .55*x*x; float tooth = .10 - .085*step(.55, fract(x*3.2 + .25))*(fract(id*.5) < .3 ? step(0., smile) : step(smile, 0.)); e = min(e, max(abs(smile) - tooth, x - .60));
    float cut = smoothstep(.025, -.010, e)*step(.2, f.y)*carved(); s.col = mix(s.col, vec3(.16, .055, .010), cut); s.glow = vec3(1., .46, .07)*cut*lampsOn()*2.6*flicker(id) + vec3(1., .26, .02)*.10*lampsOn()*carved()*rib;
  }
  else if (k == M_IRON) s = Surf(mix(vec3(.040, .042, .048), vec3(.170, .085, .045), smoothstep(.48, .75, nz)), vec3(0), .35, 24.);
  else if (k == M_WALL){
    vec3 l = id < 1.5 ? atChapel(q) : atCrypt(q); vec3 t = m; if (id > 1.5) t.xz = turn(m.xz, -CRYPT_A); bool side = abs(t.x) > abs(t.z); vec2 u = vec2(side ? l.z : l.x, l.y);
    vec2 g = u*vec2(17., 26.); g.x += .5*mod(floor(g.y), 2.); vec2 c = floor(g), e = abs(fract(g) - .5); vec3 wall = mix(vec3(.225, .215, .215), vec3(.360, .340, .315), h21(c + id*7.))*(.75 + .5*nz); if (abs(t.y) < .5 && id < 2.5 && id < 1.5 || id > 2.5) wall *= 1. - .45*smoothstep(.40, .48, max(e.x*.96, e.y));
    s.col = id > 1.5 && id < 2.5 ? vec3(.40, .39, .37)*(.70 + .5*nz) : wall; s.col = mix(s.col, vec3(.070, .100, .040), .8*smoothstep(.62, .72, noise(u*7. + 3. + id*5.)*.7 + noise(u*31.)*.3 + .16*smoothstep(.25, .0, l.y)));      // ivy
    if (abs(t.y) < .5){
      float w = 1., arch; vec3 light = vec3(1., .56, .16)*1.5*(.55*lampsOn() + .75*gHallow);
      if (id < .5 && side){ vec2 v = vec2(u.x - .150*clamp(floor(u.x/.150 + .5), -1., 0.) + .0, u.y - .15); arch = max(length(vec2(abs(v.x) + .028, max(v.y - .06, 0.))) - .058, -.055 - v.y); w = arch; }
      if (id > .5 && id < 1.5 && t.z > .5){ vec2 v = vec2(u.x, u.y - .06); w = max(length(vec2(abs(v.x) + .030, max(v.y - .06, 0.))) - .078, -.12 - v.y); s.col = mix(s.col, vec3(.120, .070, .040)*(.6 + .5*step(.25, fract(u.x*55.))), smoothstep(.004, -.004, w)); w = length(u - vec2(0, .32)) - .034; }
      if (id > .5 && id < 1.5 && u.y > .40){ vec2 v = vec2(u.x, u.y - .46); w = max(length(vec2(abs(v.x) + .020, max(v.y - .02, 0.))) - .050, -.045 - v.y); light *= .0; }
      if (id > 2.5 && t.z > .5){ vec2 v = vec2(u.x, u.y - .08); w = max(abs(v.x) - .055, abs(v.y - .0) - .105); light = vec3(.20, 1., .45)*(.55 + .25*sin(gT*1.3))*gHallow*smoothstep(.030, .052, abs(v.x)); }
      if (id < 1.5 || id > 2.5){ float in_ = smoothstep(.003, -.003, w), bars = id > 2.5 ? 1. : step(.0035, abs(fract(u.x*20. + .5) - .5)/20.)*step(.003, abs(fract(u.y*18.) - .5)/18.); s.col = mix(s.col, vec3(.030, .032, .040), in_); s.glow += light*in_*bars; s.col = mix(s.col, vec3(.44, .42, .39), smoothstep(.014, .010, w)*(1. - in_)); }
    }
  }
  else if (k == M_ROOF){ vec3 l = atChapel(q); float v = (id > .5 ? l.y : abs(l.x)*1.4)*34., u = (id > .5 ? (abs(m.x) > abs(m.z) ? l.z : l.x) : l.z)*30. + .5*mod(floor(v), 2.); s.col = mix(vec3(.080, .082, .105), vec3(.165, .155, .175), h21(floor(vec2(u, v))))*(.7 + .4*nz)*(1. - .4*smoothstep(.35, .5, abs(fract(v) - .5))); s.spec = .3; }
  else if (k == M_LAMP){ s.col = vec3(.80, .66, .36); s.glow = vec3(1., .62, .24)*2.6*lampsOn()*(id > .5 ? 1. : flicker(q.x*9.)); }
  else if (k == M_GHOST){ vec3 l = q - GHOST(int(id)).xyz; float a = GHOST(int(id)).w; bool eye = m.z > 0. && min(length(vec2(abs(l.x) - .019, l.y - .040)) - .009, length(vec2(l.x, (l.y - .010)*.7)) - .009) < 0.; s.col = eye ? vec3(.02, .03, .05) : vec3(.72, .82, .90); if (!eye) s.glow = vec3(.36, .60, .74)*a*(.18 + .42*smoothstep(-.12, .06, l.y)); }
  else if (k == M_MOON){ vec3 l = (q - gMoon.xyz)/.27; float sea = noise(l.xy*2.6 + 4.)*.65 + noise(l.xy*6.)*.35; s.col = vec3(.8); s.glow = mix(vec3(.92, .92, .84), vec3(1., .70, .34), gHallow)*mix(1.25, .70, smoothstep(.42, .66, sea))*gMoon.w; }
  else if (k == M_WOOD) s.col = (id > .5 ? vec3(.165, .100, .062) : vec3(.260, .180, .110))*(.6 + .7*noise(vec2(bq.x*70. + bq.z*20., bq.z*9.)));
  else if (k == M_CLOTH) s.col = id > 1.5 ? vec3(.34, .52, .20) : id > .5 ? vec3(.055, .030, .085) : vec3(.085, .070, .060)*(.7 + .5*nz);
  else if (k == M_BONE) s.col = vec3(.46, .56, .38)*(.7 + .5*nz);
  else if (k == M_CAT){ s.col = vec3(.018, .017, .020); s.spec = .3; if (id > .5){ s.col = vec3(.75, .85, .15); s.glow = vec3(.70, .95, .12)*(.25 + 1.2*gNight); } }
  else if (k == M_CLOUD) s.col = mix(vec3(.42, .42, .45), vec3(.22, .23, .27), gRain);
  else if (k == M_PLINTH){
    float a = atan(p.z, p.x), brass = smoothstep(.022, .018, abs(p.y + .60))*step(3.2, length(p.xz));
    s.col = mix(vec3(.050, .040, .046)*(.65 + .7*noise(vec2(a*5., p.y*60.))), vec3(.50, .36, .16), brass); s.spec = mix(.25, .9, brass); s.gloss = 40.;
  }
  if (k == M_STONE || k == M_WALL || k == M_ROOF || k == M_BARK || k == M_EARTH || k == M_WOOD || k == M_PUMPKIN) s.col = mix(s.col, vec3(.62, .66, .72), .9*snowOn(n, nz));
  return s;
}

vec3 lampAt(int i){ return LAMP(i).xyz + vec3(i % 2 == 0 ? -.080 : .080, .325, 0); }
vec3 keeperLamp(){ vec2 v = turn(vec2(.052, .064), -(gKeeper.w + PI)); return gKeeper.xyz + vec3(v.x, .070, v.y); }
float glowOf(vec3 d, vec3 m, float soft){ float r = dot(d, d); return (.35 + .65*max(dot(m, d)*inversesqrt(r), 0.))/(r + soft)*smoothstep(1.3, .3, sqrt(r)); }
vec3 localLight(vec3 p, vec3 n){
  float on = lampsOn(); if (on < .01) return vec3(0); vec3 lit = vec3(0), q = loc(p), m = loc(n);
  for (int i = 0; i < 4; i++) lit += vec3(1., .60, .24)*.030*flicker(lampAt(i).x*9.)*glowOf(lampAt(i) - q, m, .010);
  float c = carved(); if (c > .01) for (int i = 0; i < 11; i++){ vec4 P = PUMP(i); vec2 f = turn(vec2(0, 1), -PUMPS[i].w); lit += vec3(1., .42, .07)*c*1.9*P.w*P.w*flicker(float(i))*glowOf(P.xyz + vec3(f.x, .1, f.y)*P.w*1.5 - q, m, .006); }
  lit += vec3(1., .66, .30)*.018*smoothstep(.25, .6, gNight)*glowOf(keeperLamp() - q, m, .006);
  if (gHallow > .01) lit += vec3(.20, 1., .45)*.018*gHallow*glowOf(vec3(CRYPT.x, gBase.y + .10, CRYPT.y) + vec3(-sin(-CRYPT_A), 0, cos(CRYPT_A))*.20 - q, m, .02);
  return lit*on;
}
vec3 shadeSolid(vec3 rd, vec4 hit, vec3 p, vec3 n){
  Surf s = surface(hit, p, n); float ndl = max(dot(n, gL), 0.), sh = gSun, ao = gAO; vec3 sun = gLCol;
  if (hit.y == M_CLOUD) ndl = .4 + .5*ndl;
  if (hit.y == M_GHOST) s.glow += vec3(.30, .55, .70)*.5*pow(1. - max(dot(n, -rd), 0.), 2.);
  vec3 lit = sun*ndl*sh + skyLight()*(.65 + .35*n.y)*ao*.95 + sun*vec3(.7, .7, .6)*.12*max(.4 - .5*n.y, 0.)*ao + localLight(p, n)*ao;
  return s.col*lit + sun*s.spec*pow(max(dot(n, normalize(gL - rd)), 0.), s.gloss)*sh + s.glow;
}

vec3 table(vec3 p, vec3 rd, float t){
  float r = length(p.xz), plank = floor(p.x*.55), g = noise(vec2(p.x*9., p.z*.7 + plank*7.))*.6 + noise(vec2(p.x*34., p.z*1.6))*.4;
  vec3 c = mix(vec3(.075, .058, .050), vec3(.200, .155, .125), g)*(.85 + .3*h11(plank + 40.));   // old oak
  c *= .55 + .45*smoothstep(0., .018, .5 - abs(fract(p.x*.55) - .5));
  float ao = 1. - .7*exp(-3.2*max(r - 3.28, 0.));
  vec3 col = c*(gLCol*max(gL.y, 0.)*gSun + skyLight()*ao);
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

// Ground fog: slow banks that lie in the hollows and slide off the edge of the land.
vec3 fog(vec3 col, vec3 ro, vec3 rd, vec2 lim, float tHit, float jitter){
  float y0 = (1.30 - ro.y)/rd.y, y1 = (-.15 - ro.y)/rd.y, t0 = max(lim.x, min(y0, y1)), t1 = min(min(lim.y, max(y0, y1)), tHit); if (t1 <= t0) return col;
  const int N = 10; float dt = (t1 - t0)/float(N), through = 1.; vec3 air = vec3(0), tone = skyLight()*.95 + gLCol*mix(.20, .13, gNight);
  for (int i = 0; i < N; i++){
    vec3 q = loc(ro + rd*(t0 + dt*(float(i) + jitter))); float h = q.y - ground(q.xz), r = length(q.xz);
    vec2 u = q.xz*1.35 + vec2(gT*.050, gT*.022); float n = noise(u + q.y*1.4)*.62 + noise(u*2.7 - vec2(gT*.04, 0.) + q.y*3.)*.38;
    float d = smoothstep(-.05, 0., h)*smoothstep(.44, .80, n)*1.25*exp(-8.*max(h, 0.))*smoothstep(3.08, 2.60, r)*smoothstep(1.35, .55, q.y) + .07*exp(-2.6*max(h, 0.))*smoothstep(3.1, 2.5, r);
    float a = 1. - exp(-d*dt*3.6*gFog); air += through*a*tone; through *= 1. - a;
  }
  return col*through + air;
}
void halo(inout vec3 col, vec3 ro, vec3 rd, float tHit, vec3 at, vec3 tone, float soft){
  vec3 d = wor(at) - ro; float t = dot(d, rd); if (t < tHit + .06) col += tone*(1. + gFog)/(dot(d, d) - t*t + soft);
}
vec3 glows(vec3 col, vec3 ro, vec3 rd, float tHit){
  float on = lampsOn();
  if (on > .01){
    for (int i = 0; i < 4; i++) halo(col, ro, rd, tHit, lampAt(i), vec3(1., .58, .22)*.00075*on, .0035);
    float c = on*carved(); if (c > .01) for (int i = 0; i < 11; i++){ vec4 P = PUMP(i); halo(col, ro, rd, tHit, P.xyz, vec3(1., .40, .06)*.075*P.w*P.w*c, .006); }
    halo(col, ro, rd, tHit, keeperLamp(), vec3(1., .64, .28)*.0006*on, .0030);
    halo(col, ro, rd, tHit, gMoon.xyz, mix(vec3(.42, .50, .70), vec3(.80, .44, .18), gHallow)*.012*gMoon.w, .10);
    for (int i = 0; i < 9; i++){                       // will-o'-the-wisps between the graves
      float f = float(i), k = gT*.11 + f*1.7; vec2 m = vec2(2.3*sin(k*.9 + f*2.4), 1.5*cos(k*.7 + f*4.1) + .5); halo(col, ro, rd, tHit, vec3(m.x, ground(m) + .11 + .05*sin(gT*.9 + f*3.), m.y), vec3(.20, .85, .65)*.00005*on*(1. - gRain)*pow(.5 + .5*sin(gT*.5 + f*2.), 2.), .00025);
    }
  }
  if (gFlash > .01){                                   // lightning finds the spire
    vec3 c = wor(vec3(CHAPEL.x + crook(1.17), gBase.x, CHAPEL.y + .24)), nh = normalize(vec3(rd.x, 0, rd.z)); float t = dot(c - ro, nh)/dot(rd, nh); vec3 p = ro + rd*t; float y = p.y - gBase.x - 1.17, id = floor(gT/11.);
    if (t > 0. && t < tHit && y > 0. && p.y < 3.6){ float x = dot(p - c, normalize(cross(nh, vec3(0, 1, 0)))) + (noise(vec2(y*7., id*3.)) - .5)*.55*smoothstep(0., .5, y) + (noise(vec2(y*31., id)) - .5)*.09*smoothstep(0., .1, y); col += vec3(.62, .72, 1.)*gFlash*(smoothstep(.016, .003, abs(x))*2.5 + .0012/(x*x + .0025))*smoothstep(3.6, 3.1, p.y); }
  }
  return col;
}

// ---- Safety view -----------------------------------------------------------
// f(p) claims a ball of radius f(p) around p is empty. So for any solid point q,
// f(p) <= |p - q| must hold. A third of the samples test the land from just under its surface, a third test
// what stands on it, a third aim at the small, moving things. Returns the violation, 0 if safe, -1 if no sample.
float safetyTest(vec2 px, float seed){
  gSea = 0.; int kind = int(mod(px.x, 3.));
  for (int i = 0; i < 8; i++){
    vec3 a = h33(vec3(px, seed + float(i)*13.)); float r = 3.05*sqrt(a.x), g = a.y*TAU; vec3 q = vec3(r*cos(g), 0., r*sin(g));
    q.y = ground(q.xz) + (kind == 0 ? -.05*a.z : a.z*a.z*1.3);
    if (kind == 2){
      int k = int(a.x*47.99); vec3 c = k < 8 ? CROW(k).xyz : k < 16 ? TREE(k - 8).xyz + vec3(0, .55*TREE(k - 8).w, 0) : k < 27 ? PUMP(k - 16).xyz : k < 32 ? GHOST(k - 27).xyz : k < 36 ? LAMP(k - 32).xyz + vec3(0, .2, 0) : k < 41 ? BAT(k - 36).xyz : k == 41 ? gWitch.xyz : k == 42 ? gKeeper.xyz + vec3(0, .1, 0) : k == 43 ? vec3(PIT.x, ground(PIT), PIT.y) : k == 44 ? vec3(TOMB.x, gBase.w + .08, TOMB.y) : k == 45 ? vec3(0, gBase.z + .2, FR) : k == 46 ? gMoon.xyz : vec3(CHAPEL.x, gBase.x + .8, CHAPEL.y + .2);
      q = c + (h33(vec3(px + 7., seed + float(i)*5.)) - .5)*vec3(.5, .4, .5);
    }
    vec3 p = wor(q); if (kind != 0 && q.y < ground(q.xz) + .012 || map(p).x > 0.) continue;
    vec3 b = h33(vec3(px.yx, seed + 57.)); float z = 2.*b.x - 1., w = b.y*TAU, len = .02 + .9*b.z;
    vec3 v = vec3(sqrt(1. - z*z)*vec2(cos(w), sin(w)), z).xzy;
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
vec3 cameraTarget(float dist){ return mix(gLook, vec3(0, .62, 0), smoothstep(4.6, 7.6, dist)); }   // closer means closer to the story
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
    col = fog(col, ro, rd, lim, tHit, h21(frag));
    col = glows(col, ro, rd, tHit);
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
