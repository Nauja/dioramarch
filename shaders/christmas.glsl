// Dioramarch, seventeenth scene: a village in the mountains, and its Christmas.
// One 4D signed distance field, f(x, y, z, t). Like the others it is a complete file:
// paste it into Shadertoy's Image tab.
//
// The year starts on 1 March: s = 0 spring, 0.25 summer, 0.50 autumn, 0.75 winter. Christmas Eve is at 0.8164.
// The page runs this year in 144 s, exactly three days, and opens so that Christmas Eve comes at half past nine at night.
// Falling snow, smoke and glows are drawn after the march.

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
#define M_WALL     3.
#define M_ROOF     4.
#define M_SNOW     5.
#define M_SPRUCE   6.
#define M_TREE     7.
#define M_BALL     8.
#define M_STAR     9.
#define M_STALL    10.
#define M_AWNING   11.
#define M_PEOPLE   12.
#define M_COW      13.
#define M_IRON     14.
#define M_CABIN    15.
#define M_SLEIGH   16.
#define M_DEER     17.
#define M_MOON     18.
#define M_CLOUD    19.
#define M_LAMP     20.
#define M_PLINTH   21.
#define M_BARK     22.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_CHALET         1.
#define O_CHURCH         2.
#define O_CHRISTMAS_TREE 3.
#define O_SPRUCE         4.
#define O_STALL          5.
#define O_PERSON         6.
#define O_SKATER         7.
#define O_SKIER          8.
#define O_COW            9.
#define O_CABLE_CAR      10.
#define O_LAMP           11.
#define O_SNOWMAN        12.
#define O_SLEIGH         13.
#define O_MOON           14.
#define O_CLOUD          15.

// ---- Layout ----------------------------------------------------------------
// Local axes: x to the right, z towards the opening camera.
const vec2  D = vec2(.58104, .81388), R = vec2(.81388, -.58104);
vec3 loc(vec3 p){ return vec3(dot(p.xz, R), p.y, dot(p.xz, D)); }
vec3 wor(vec3 q){ vec2 w = q.x*R + q.z*D; return vec3(w.x, q.y, w.y); }
const float SEA_R   = 3.1;
const float TABLE_Y = -0.78;
const float BOUND_R = 3.35;
const float BOUND_Y = 2.75;
const vec2  PEAK   = vec2(-.95, -1.72);
const vec2  PEAKB  = vec2(1.25, -1.90);
const vec2  SQUARE = vec2(-.10, .42);            // the great tree
const vec2  POND   = vec2(.62, 1.42);
const float PONDY  = .165;
const vec2  CHURCH = vec2(.62, -.62);
const vec2  LOW    = vec2(-2.12, -.42), TOP_ = vec2(-1.20, -1.42);      // the two stations of the cable car
const vec2  MAN_   = vec2(-.12, 1.52);           // the snowman
const vec4  HOUSE[11] = vec4[11](vec4(-1.28, 1.10, 1.25, 1.05), vec4(-1.42, .30, 1.45, .95), vec4(-.88, -.42, .70, 1.10), vec4(-.10, -.72, .05, .90), vec4(1.38, -.42, -.65, 1.05), vec4(1.72, .38, -1.35, 1.10),
                                 vec4(1.80, 1.18, -1.75, .95), vec4(-.98, 1.92, 2.35, .90), vec4(2.36, -.32, -.90, .85), vec4(-2.14, .84, 1.35, .90), vec4(-2.02, 1.56, 1.80, .85));      // place, turn, size
const float STEEP = .565;                        // ground() is never steeper than 1.45: 1/sqrt(1 + 1.46^2)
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
float gNight, gRain, gSnow, gFall, gYule, gIce, gEve, gTurn, gBloom, gLine, gSea;      // gYule: market and lights. gEve: the one night. gTurn: larches
vec3  gL, gLCol, gLook;
vec4  gPlot[11], gSkate[5], gSki[3], gFolk[7], gCar[2], gBeast[5];      // place and heading; cabins: place and swing
vec4  gMoon, gSleigh, gBase;                     // gBase: ground under church, tree, both stations

float hill(vec2 q, vec2 c, float k){ q -= c; return exp(-dot(q, q)*k); }
float cone(vec2 q, vec2 c, float k, float w){ q -= c; float r = dot(q, q); return exp(-k*r/(sqrt(r) + w)); }
float ground(vec2 q){
  float r = length(q - SQUARE), flat_ = smoothstep(.9, 2.1, r);
  return .24 + 1.55*cone(q, PEAK, 1.62, .32) + 1.00*cone(q, PEAKB, 1.75, .30) + flat_*(.030*sin(2.9*q.x + 1.)*sin(2.6*q.y) + .012*sin(6.1*q.x - 2.*q.y)) + .22*hill(q, vec2(-2.35, 1.0), 1.4) + .20*hill(q, vec2(2.35, .1), 1.4) - .19*hill(q, POND, 3.2) + .022*gSnow;
}
float built(float i){ return smoothstep(.030*i, .030*i + .10, gAge); }

void setClock(float t, float age, float day){
  gT = t; gAge = age; gS = fract(age); gHour = fract(day)*24.;
  float s = gS, a = (gHour - 6.)/12.*PI, up = sin(a), e = up; bool isDay = up > 0.; gNight = 1. - smoothstep(-.2, .22, e); up = abs(up); if (!isDay) a -= PI;
  gSnow  = pulse(s, .705, .755, .985, 1.075); gRain = 0.;
  gFall  = max(pulse(s, .700, .730, .780, .815), .55*pulse(s, .805, .815, .905, .935));
  gIce   = pulse(s, .735, .775, .980, 1.040);
  gYule  = pulse(s, .752, .778, .872, .892);
  gEve   = pulse(s, .800, .806, .826, .834)*gNight;
  gTurn  = pulse(s, .54, .62, .70, .75);
  gBloom = pulse(s, .06, .13, .30, .40);
  gLine  = smoothstep(.30, .44, age);

  gBase = vec4(ground(CHURCH), ground(SQUARE), ground(LOW), ground(TOP_));
  gMoon = vec4(-1.25*cos(a) + .15, 1.80 + .50*up, -2.10 + .20*up, smoothstep(.35, .95, gNight));
  gL = isDay ? normalize(vec3(-cos(a)*.9, .28 + up*.85, .55)) : normalize(vec3(gMoon.x*.8, 1.6, -.85)); gL = wor(gL);
  gLCol = isDay ? mix(vec3(1., .48, .22), vec3(1., .94, .82), smoothstep(.05, .6, up))*1.42*smoothstep(0., .22, up) : vec3(.44, .54, .84)*.72*smoothstep(0., .25, up);
  gLCol *= 1. - .30*gFall;

  for (int i = 0; i < 11; i++) gPlot[i] = vec4(HOUSE[i].x, ground(HOUSE[i].xy) - .52*(1. - built(float(i))), HOUSE[i].y, HOUSE[i].w*1.06*step(.02, built(float(i))));
  for (int i = 0; i < 5; i++){ float f = float(i), k = t*(.62 + .05*f)*(i == 3 ? -1. : 1.) + f*1.6, r = .12 + .056*f; vec2 m = POND + vec2(r*1.15, r)*vec2(cos(k), sin(k)), v = vec2(-1.15*sin(k), cos(k))*(i == 3 ? -1. : 1.); gSkate[i] = vec4(m.x, PONDY + .004, m.y, atan(v.x, v.y)); }
  for (int i = 0; i < 3; i++){                                      // down the slope in long curves, then up again out of sight
    float f = float(i), k = fract(t*.050 + f/3.), z = mix(-1.36, -.22, k), x = -.52 + .13*k + .085*sin(k*26. + f), dx = .13 + .085*26.*cos(k*26. + f); gSki[i] = vec4(x, ground(vec2(x, z)), z, atan(dx, 1.14)); }
  for (int i = 0; i < 7; i++){ float f = float(i), an = f*.898 + .35, r = .60 + .04*sin(t*.23 + f*2.); an += .10*sin(t*.17 + f*3.); vec2 m = SQUARE + r*vec2(cos(an), sin(an)); gFolk[i] = vec4(m.x, ground(m), m.y, -an + (i % 2 == 0 ? 1.57 : -1.57) + .4*sin(t*.3 + f)); }
  for (int i = 0; i < 2; i++){ float k = .5 - .5*cos(t*.11 + PI*float(i)); vec3 A = vec3(LOW.x, gBase.z + .30, LOW.y), B = vec3(TOP_.x, gBase.w + .30, TOP_.y); vec2 side = normalize(vec2(B.z - A.z, A.x - B.x))*(i == 0 ? .055 : -.055); vec3 c = mix(A, B, .05 + .90*k); c.y -= .10*4.*(.05 + .9*k)*(.95 - .9*k); gCar[i] = vec4(c.x + side.x, c.y, c.z + side.y, .06*sin(t*1.3 + float(i)*2.)); }
  for (int i = 0; i < 5; i++){ float f = float(i); vec2 m = (i < 3 ? vec2(1.02 + .27*f, 2.12 - .13*f) : vec2(-1.72 + .30*(f - 3.), 2.18)) + .05*vec2(sin(t*.05 + f*2.), cos(t*.04 + f)); gBeast[i] = vec4(m.x, ground(m), m.y, f*2.3 + .3*sin(t*.06 + f)); }
  float w = t*.24; gSleigh = vec4(1.70*sin(w), 2.02 + .10*sin(t*.45), -1.05 - .55*cos(w), atan(cos(w)*1.70, sin(w)*.55));
  gLook = wor(vec3(.05, .42, .62));
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
// The host runs setClock in a vertex shader, captures these rows in a buffer, and
// every pass reads them back. Add a clock global here when you add one above.
// Lists are read straight from the buffer: copied into global arrays they would not fit the registers.
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i < 11) return gPlot[i];
  if (i < 16) return gSkate[i - 11];
  if (i < 19) return gSki[i - 16];
  if (i < 26) return gFolk[i - 19];
  if (i < 28) return gCar[i - 26];
  if (i < 33) return gBeast[i - 28];
  if (i == 33) return gMoon;
  if (i == 34) return gSleigh;
  if (i == 35) return gBase;
  if (i == 36) return vec4(gL, gT);
  if (i == 37) return vec4(gLCol, gAge);
  if (i == 38) return vec4(gLook, gS);
  if (i == 39) return vec4(gHour, gNight, gRain, gSnow);
  if (i == 40) return vec4(gFall, gYule, gIce, gEve);
  if (i == 41) return vec4(gTurn, gBloom, gLine, 0.);
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gMoon = uClockRow[33];
  gSleigh = uClockRow[34];
  gBase = uClockRow[35];
  gL = uClockRow[36].xyz; gT = uClockRow[36].w;
  gLCol = uClockRow[37].xyz; gAge = uClockRow[37].w;
  gLook = uClockRow[38].xyz; gS = uClockRow[38].w;
  gHour = uClockRow[39].x; gNight = uClockRow[39].y; gRain = uClockRow[39].z; gSnow = uClockRow[39].w;
  gFall = uClockRow[40].x; gYule = uClockRow[40].y; gIce = uClockRow[40].z; gEve = uClockRow[40].w;
  gTurn = uClockRow[41].x; gBloom = uClockRow[41].y; gLine = uClockRow[41].z;
}
#endif
#endif
#if defined(DIORAMARCH_HOST) && PASS > 0
  #define PLOT(i) uClockRow[(i)]
  #define SKATE(i) uClockRow[11 + (i)]
  #define SKI(i) uClockRow[16 + (i)]
  #define FOLK(i) uClockRow[19 + (i)]
  #define CAR(i) uClockRow[26 + (i)]
  #define BEAST(i) uClockRow[28 + (i)]
#else
  #define PLOT(i) gPlot[i]
  #define SKATE(i) gSkate[i]
  #define SKI(i) gSki[i]
  #define FOLK(i) gFolk[i]
  #define CAR(i) gCar[i]
  #define BEAST(i) gBeast[i]
#endif

// ---- Ground ----------------------------------------------------------------
void land(inout vec3 res, vec3 p, vec3 q){ put(res, max(length(p.xz) - SEA_R, (q.y - gGround)*gSteep), M_LAND, 0.); }

// ---- Houses ----------------------------------------------------------------
// The front looks along +z. Stone below, timber above, a wide low roof with its load of snow.
void chalet(inout vec3 res, vec3 l, float s, float i){
  l /= s; vec2 n = vec2(.485, .8745); float ax = abs(l.x), d = sdBox(l - vec3(0, .07, 0), vec3(.150, .150, .135)); put(res, d*s, M_WALL, i);
  d = max(max(max(ax - .165, abs(l.z) - .148), dot(vec2(ax, l.y), n) - .272), .150 - l.y); put(res, d*s, M_WALL, i + 20.);
  d = max(max(abs(l.z) - .200, ax - .232), abs(dot(vec2(ax, l.y), n) - .281) - .0085); put(res, d*s, M_ROOF, i);
  if (gSnow > .02){ d = max(max(abs(l.z) - .197, ax - .229), abs(dot(vec2(ax, l.y), n) - .272 - .033*gSnow) - .001 - .016*gSnow); put(res, d*s, M_SNOW, 0.); }
  put(res, min(sdBox(l - vec3(0, .158, .175), vec3(.160, .005, .034)), min(sdBox(l - vec3(0, .200, .205), vec3(.160, .005, .004)), sdBox(vec3(ax - .076, l.y - .180, l.z - .205), vec3(.0045, .022, .004))))*s, M_WALL, i + 40.);
  put(res, sdBox(l - vec3(.090, .300, -.060), vec3(.022, .055, .022))*s, M_WALL, i + 60.);
}
void houses(inout vec3 res, vec3 q){
  for (int i = 0; i < 11; i++){ own(res, O_CHALET, float(i));
    vec4 P = PLOT(i); float s = P.w; vec3 l = q - P.xyz; if (s < .1 || far(res, length(l - vec3(0, .14*s, 0)) - .345*s, .06)) continue; l.xz = turn(l.xz, HOUSE[i].z); chalet(res, l, s, float(i)); }
}
void church(inout vec3 res, vec3 q){
  float up = smoothstep(.20, .42, gAge); if (up < .02) return; own(res, O_CHURCH, 0.);
  vec3 l = q - vec3(CHURCH.x, gBase.x - .95*(1. - up), CHURCH.y); if (far(res, sdBox(l - vec3(0, .40, 0), vec3(.24, .58, .32)), .08)) return; l.xz = turn(l.xz, -.25);
  vec2 n = vec2(.78, .626); float ax = abs(l.x), d = sdBox(l - vec3(0, .08, -.05), vec3(.115, .20, .19)); d = min(d, max(max(max(ax - .115, abs(l.z + .05) - .19), dot(vec2(ax, l.y), n) - .262), .20 - l.y)); d = min(d, sdBox(l - vec3(0, .22, .17), vec3(.062, .34, .062))); put(res, d, M_WALL, 80.);
  d = max(max(abs(l.z + .05) - .210, ax - .150), abs(dot(vec2(ax, l.y), n) - .270) - .0085); put(res, d, M_ROOF, 80.); if (gSnow > .02) put(res, max(max(abs(l.z + .05) - .207, ax - .147), abs(dot(vec2(ax, l.y), n) - .262 - .030*gSnow) - .001 - .013*gSnow), M_SNOW, 0.);
  vec3 t = l - vec3(0, .56, .17); float m = max(abs(t.x), abs(t.z)); d = max(dot(vec2(m, t.y - .30), vec2(.960, .280)), -t.y)*.94; put(res, d, M_ROOF, 81.); put(res, min(sdCapsule(t, vec3(0, .28, 0), vec3(0, .375, 0), .0060, .0050), sdCapsule(t, vec3(-.022, .345, 0), vec3(.022, .345, 0), .0050, .0050)), M_STAR, 1.);
}

// ---- Trees -----------------------------------------------------------------
bool plot(vec2 m, float k){
  if (length(m) > 2.76 || length(m - SQUARE) < 1.02 || length(m - POND) < .90 || length(m - CHURCH) < .48 || length(m - LOW) < .40 || length(m - TOP_) < .36 || length(m - MAN_) < .4) return false;
  if (abs(m.x + .50) < .30 && m.y < -.10 || m.y > 1.60 && k > .13) return false;                      // the ski slope; the pasture
  for (int i = 0; i < 11; i++) if (length(m - HOUSE[i].xy) < .44*HOUSE[i].w + .06) return false;
  return k < .35 + .65*smoothstep(.32, .58, noise(m*1.6 + 7.));
}
void spruces(inout vec3 res, vec3 q){
  if (far(res, max((q.y - gGround - .63)*gSteep, length(q.xz) - 2.92), .08)) return;
  const float C = .33; vec2 g = turn(q.xz, .47); float row = floor(g.y/C), off = h11(row + 71.)*C; vec2 c = vec2(floor((g.x + off)/C), row), mid = (c + .5)*C - vec2(off, 0.), e = .5*C - abs(g - mid); own(res, O_SPRUCE, c.x + 64.*c.y);
  float wall = min(e.x, e.y) + .034; if (wall < res.x && gFree < .5) res = vec3(wall, 0., 0.);
  vec2 j = h22(c + 5.), m = turn(mid + (j - .5)*.07, -.47); float r = length(q.xz - m); if (r - .095 > res.x) return;
  float k = h21(c + 11.), k2 = h21(c + 37.), h = ground(m); if (!plot(m, k) || h > 1.02 + .3*k2) return;
  float z = .74 + .50*k2; vec3 l = vec3(r, q.y - h, 0.)/z; put(res, max(r/z - .013, abs(l.y - .02) - .07)*z, M_BARK, 0.);
  float y = l.y - .115, i = clamp(floor(y/.085 + 1.), 0., 3.), d = 9.;
  for (int n = 0; n < 2; n++){ vec2 v = vec2(l.x, y - i*.085); d = min(d, max(dot(v - vec2(.074 - .0165*i, -.040), vec2(.80, .60)), -v.y - .042)); i = max(i - 1., 0.); }      // the skirts above and below
  put(res, d*.92*z, M_SPRUCE, k + (k2 > .52 ? 1. : 0.));
}
void greatTree(inout vec3 res, vec3 q){
  own(res, O_CHRISTMAS_TREE, 0.);
  float z = .62 + .38*smoothstep(0., 2., gAge); vec3 l = q - vec3(SQUARE.x, gBase.y, SQUARE.y); if (far(res, max(length(l.xz) - .36*z, l.y - 1.22*z), .08)) return; l /= z;
  float r = length(l.xz), a = atan(l.z, l.x), y = l.y - .14, i = clamp(floor(y/.135 + 1.), 0., 6.); put(res, max(r - .030, abs(l.y - .04) - .10)*z, M_BARK, 0.);
  for (int two = 0; two < 2; two++){                                                           // the skirts above and below
    vec2 v = vec2(r, y - i*.135); float w = .325 - .041*i + .010*(1. - .14*i)*sin(a*9. + i*2.); put(res, max(dot(v - vec2(w, -.040), vec2(.62, .785)), -v.y - .045 + .010*(1. - .14*i)*sin(a*11. + i))*.74*z, M_TREE, i);
    if (gYule > .02){ float n = 11. - i, u = a/TAU*n + .37*i, c = floor(u), A = (c + .5 - .37*i)/n*TAU, R0 = w - .012; vec3 b = vec3(R0*cos(A), i*.135 + .14 - .060, R0*sin(A)); put(res, (length(l - b) - .0175*gYule)*z, M_BALL, i*16. + mod(c, 16.)); }
    i = max(i - 1., 0.);
  }
  if (gYule > .02){
    vec3 t = l - vec3(0, 1.135, 0); float th = atan(t.x, t.y), q5 = TAU/5., k = th - q5*floor(th/q5 + .5), rr = length(t.xy); vec2 st = rr*vec2(abs(sin(k)), cos(k)); float sd = max(dot(st - vec2(0, .070), vec2(.86, .50)), abs(t.z) - .010)*.85; put(res, (sd + .06*(1. - gYule))*z, M_STAR, 0.);
  }
}

// ---- The square ------------------------------------------------------------
void stalls(inout vec3 res, vec3 q){
  vec2 o = q.xz - SQUARE; if (gYule < .02 || far(res, abs(length(o) - .84) - .15, .05)) return;
  {                                                                                             // the nearest in angle; the others are behind the line between two
    float x = atan(o.y, o.x); if (x < -.75) x += TAU; float f = clamp(floor((x - 1.95)/.80 + .5), 0., 5.), an = 1.95 + f*.80, wall = length(o)*sin(max(.40 - abs(x - an), 0.)) + .17; own(res, O_STALL, f); if (wall < res.x && gFree < .5 && abs(x - an) < .41) res = vec3(wall, 0., 0.);
    vec2 at = SQUARE + .84*vec2(cos(an), sin(an)); vec3 l = q - vec3(at.x, ground(at) - .30*(1. - gYule), at.y); if (far(res, length(l - vec3(0, .09, 0)) - .20, .05)) return; l.xz = turn(l.xz, 1.571 + an);
    float d = sdBox(l - vec3(0, .035, .030), vec3(.105, .045, .034)); d = min(d, sdBox(l - vec3(0, .070, -.062), vec3(.105, .090, .006))); d = min(d, sdBox(vec3(abs(l.x) - .100, l.y - .070, l.z - .058), vec3(.0055, .090, .0055))); put(res, d, M_STALL, f);
    vec3 v = l - vec3(0, .175, 0); d = max(abs(dot(vec2(abs(v.z + .002), v.y), vec2(.447, .894)) - .016) - .0060, max(abs(v.x) - .122, abs(v.z) - .100)); put(res, d, M_AWNING, f);
  }
}
void person(inout vec3 res, vec3 v, float s, float f, float swing){
  v /= s; vec3 m = vec3(abs(v.x), v.yz); float g = v.x > 0. ? 1. : -1., d = sdCapsule(m, vec3(.010, .058, 0), vec3(.011, .008, g*swing), .0105, .0095); d = min(d, sdCapsule(v, vec3(0, .066, 0), vec3(0, .096, .003), .0215, .0175)); d = min(d, sdCapsule(m, vec3(.020, .098, 0), vec3(.029, .066, -g*swing*.8 + .008), .0085, .0070)); put(res, d*s, M_PEOPLE, f);
  vec3 h = v - vec3(0, .130, .003); put(res, (length(h) - .0160)*s, M_PEOPLE, 20.); put(res, min(max(length(h - vec3(0, .004, -.002)) - .0185, -h.y + .004), length(h - vec3(0, .026, -.004)) - .0065)*s, M_PEOPLE, f + 10.);
}
void people(inout vec3 res, vec3 q){
  if (!far(res, abs(length(q.xz - SQUARE) - .60) - .09, .04)) for (int i = 0; i < 7; i++){ own(res, O_PERSON, float(i)); float s = 1.10*smoothstep(.3, .5, gAge)*(i < 3 ? 1. : gYule); if (s < .05) continue; vec4 F = FOLK(i); vec3 v = q - F.xyz; if (far(res, length(v - vec3(0, .08, 0)) - .11, .04)) continue; v.xz = turn(v.xz, F.w); person(res, v, s, float(i), .010*sin(gT*3. + float(i))); }
  if (gIce > .6 && !far(res, length(q.xz - POND) - .58, .04)) for (int i = 0; i < 5; i++){ own(res, O_SKATER, float(i)); float s = 1.05*smoothstep(.6, .95, gIce)*smoothstep(.6, .7, gAge); if (s < .05) continue; vec4 F = SKATE(i); vec3 v = q - F.xyz; if (far(res, length(v - vec3(0, .08, 0)) - .12, .04)) continue; v.xz = turn(v.xz, F.w); v.yz = turn(v.yz, .16); person(res, v, s, float(i) + 1., .030*sin(gT*2.6 + float(i)*2.)); }
  if (gSnow > .6 && gLine > .9 && !far(res, sdBox(vec3(q.x + .45, 0., q.z + .79), vec3(.27, 1., .69)), .04)) for (int i = 0; i < 3; i++){ own(res, O_SKIER, float(i)); vec4 F = SKI(i); float k = clamp((F.z + 1.36)/1.14, 0., 1.), s = 1.05*smoothstep(.6, .9, gSnow)*smoothstep(0., .08, k)*smoothstep(1., .92, k); if (s < .05) continue; vec3 v = q - F.xyz; if (far(res, length(v - vec3(0, .08, 0)) - .14, .04)) continue; v.xz = turn(v.xz, F.w); v.yz = turn(v.yz, -.45);
    person(res, v, s, float(i) + 3., 0.); vec3 m = vec3(abs(v.x) - .012*s, v.y - .002, v.z); put(res, sdBox(m, vec3(.0050, .0035, .075)*s), M_SLEIGH, 1.); }
}
void snowman(inout vec3 res, vec3 q){
  float s = smoothstep(.3, .9, gSnow); if (s < .05) return; own(res, O_SNOWMAN, 0.); vec3 l = q - vec3(MAN_.x, ground(MAN_), MAN_.y); if (far(res, length(l - vec3(0, .11, 0)) - .20, .05)) return; l.xz = turn(l.xz, .1); l /= s;
  put(res, min(min(length(l - vec3(0, .040, 0)) - .062, length(l - vec3(0, .120, 0)) - .046), length(l - vec3(0, .186, 0)) - .034)*s, M_SNOW, 1.); put(res, sdCapsule(l, vec3(0, .184, .030), vec3(0, .180, .072), .0075, .002)*s, M_BALL, 1.); put(res, min(sdCyl(l - vec3(0, .240, 0), .024, .024, .002), sdCyl(l - vec3(0, .217, 0), .040, .0040, .001))*s, M_IRON, 1.);
  put(res, sdCapsule(vec3(abs(l.x), l.yz), vec3(.040, .130, 0), vec3(.105, .165, .015), .0055, .0040)*s, M_BARK, 0.); put(res, length(vec2(length(l.xz) - .036, l.y - .154)*vec2(1., .8)) - .0095*s, M_AWNING, 0.);
}
void lamps(inout vec3 res, vec3 q){
  for (int i = 0; i < 4; i++){ own(res, O_LAMP, float(i));
    vec2 at = i == 0 ? vec2(-.62, 1.16) : i == 1 ? vec2(1.18, .82) : i == 2 ? vec2(.72, -.02) : vec2(-.82, .20); vec3 l = q - vec3(at.x, ground(at), at.y); if (far(res, max(length(l.xz) - .035, l.y - .40), .05)) continue;
    put(res, min(sdCapsule(l, vec3(0, -.03, 0), vec3(0, .33, 0), .0100, .0080), sdCyl(l - vec3(0, .381, 0), .026, .0060, .002)), M_IRON, 0.); put(res, sdCapsule(l, vec3(0, .345, 0), vec3(0, .365, 0), .0165, .0165), M_LAMP, 0.); }
}

// ---- The mountain ----------------------------------------------------------
void lift(inout vec3 res, vec3 q){
  if (gLine < .02) return; own(res, O_CABLE_CAR, 9.);
  vec3 A = vec3(LOW.x, gBase.z + .30, LOW.y), B = vec3(TOP_.x, gBase.w + .30, TOP_.y), ab = B - A; float L = length(ab.xz); vec2 u = ab.xz/L; vec2 e = q.xz - A.xz; float x = dot(e, u), z = dot(e, vec2(u.y, -u.x));      // along the line and across it
  float b = max(max(abs(z) - .20, max(-x - .24, x - L - .24)), (abs(q.y - mix(A.y, B.y, clamp(x/L, 0., 1.)) + .12) - .48)*.55); if (far(res, b, .08)) return;
  float k = clamp(x/L, 0., 1.), y = mix(A.y, B.y, k) - .10*4.*k*(1. - k); put(res, max(length(vec2(abs(z) - .055, (q.y - y)*.66)) - .0055, max(-x, x - L))*.80, M_IRON, 0.);
  for (int i = 0; i < 2; i++){ vec3 l = i == 0 ? vec3(z, q.y - gBase.z, x) : vec3(z, q.y - gBase.w, x - L); l.y += .6*(1. - gLine); float d = sdBox(l - vec3(0, .06, i == 0 ? -.10 : .10), vec3(.105, .16, .090)); d = min(d, sdBox(l - vec3(0, .300, i == 0 ? -.10 : .10), vec3(.105, .012, .110))); put(res, d, M_WALL, i == 0 ? 90. : 91.);
    d = min(sdBox(vec3(abs(l.x) - .096, l.y - .25, l.z + (i == 0 ? .10 : -.10)), vec3(.008, .06, .085)), sdBox(l - vec3(0, .322, i == 0 ? -.095 : .095), vec3(.140, .013, .130))); put(res, d, M_ROOF, 90.); if (gSnow > .02) put(res, sdBox(l - vec3(0, .318 + .028*gSnow, i == 0 ? -.095 : .095), vec3(.136, .001 + .012*gSnow, .126)), M_SNOW, 0.); }
  for (int i = 0; i < 2; i++){ own(res, O_CABLE_CAR, float(i)); vec4 C = CAR(i); vec3 l = q - C.xyz; if (far(res, length(l + vec3(0, .07, 0)) - .13, .04)) continue; l = vec3(dot(l.xz, vec2(u.y, -u.x)), l.y, dot(l.xz, u)); l.xy = turn(l.xy, C.w*.5); l.yz = turn(l.yz, C.w); put(res, min(sdCapsule(l, vec3(0), vec3(0, -.060, 0), .0055, .0055), sdBox(l, vec3(.009, .006, .022))), M_IRON, 0.); put(res, (sdBox(l - vec3(0, -.100, 0), vec3(.026, .028, .042)) - .010), M_CABIN, float(i)); }
}
void cows(inout vec3 res, vec3 q){
  float s = pulse(gS, .11, .17, .56, .62)*smoothstep(.10, .2, gAge)*.90; if (s < .05 || far(res, 1.72 - q.z, .04)) return;
  for (int i = 0; i < 5; i++){ own(res, O_COW, float(i)); vec4 C = BEAST(i); vec3 l = q - C.xyz; if (far(res, length(l - vec3(0, .06, 0)) - .13, .04)) continue; l.xz = turn(l.xz, C.w); l /= s; vec3 m = vec3(abs(l.x), l.yz); float eat = .5 + .5*sin(gT*.3 + float(i)*2.);
    float d = sdBox(l - vec3(0, .074, 0), vec3(.012, .011, .042)) - .017; vec3 H = vec3(0, mix(.100, .040, eat), .088); d = smin(d, sdCapsule(l, vec3(0, .084, .050), H, .017, .013), .01); d = min(d, sdCapsule(l, H, H + vec3(0, -.014, .024), .0145, .0110)); d = min(d, sdCapsule(vec3(m.x, l.y, abs(l.z) - .042), vec3(.017, .058, 0), vec3(.018, .005, 0), .0085, .0065)); d = min(d, sdCapsule(m, H + vec3(.008, .010, 0), H + vec3(.022, .020, 0), .0045, .0025)); put(res, d*.95*s, M_COW, float(i)); }
}

// ---- The sky ---------------------------------------------------------------
void deer(inout vec3 res, vec3 l, float s, float f){
  vec3 m = vec3(abs(l.x), l.yz); float k = gT*7. + f, d = sdCapsule(l, vec3(0, 0, -.026), vec3(0, .003, .026), .0145, .0135); d = min(d, sdCapsule(l, vec3(0, .006, .030), vec3(0, .040, .048), .0085, .0070)); d = min(d, sdCapsule(l, vec3(0, .042, .047), vec3(0, .035, .070), .0080, .0050));
  for (int i = 0; i < 2; i++){ float z = i == 0 ? .026 : -.026, a = .030*sin(k + float(i)*2.4); d = min(d, sdCapsule(m, vec3(.007, -.006, z), vec3(.007, -.040, z + a), .0050, .0035)); } d = min(d, min(sdCapsule(m, vec3(.004, .048, .046), vec3(.016, .074, .036), .0032, .0026), sdCapsule(m, vec3(.012, .064, .040), vec3(.022, .070, .052), .0026, .0022))); put(res, d*s, M_DEER, 0.);
  if (f < .5) put(res, (length(l - vec3(0, .034, .076)) - .0055)*s, M_BALL, 3.);
}
void sleigh(inout vec3 res, vec3 q){
  float s = 1.15*gEve; if (s < .05) return; vec3 l = q - gSleigh.xyz; if (far(res, length(l) - .46*s, .08)) return; own(res, O_SLEIGH, 0.); l.xz = turn(l.xz, gSleigh.w); l /= s;
  vec3 v = l - vec3(0, 0, -.250); float d = max(max(abs(v.x) - .034, length(vec2(v.y - .050, v.z*.62)) - .058), v.y - .030 - .55*max(-v.z - .02, 0.)); put(res, d*.60*s, M_SLEIGH, 0.); vec3 m = vec3(abs(v.x) - .030, v.yz); put(res, min(sdCapsule(m, vec3(0, -.034, -.070), vec3(0, -.034, .070), .0045, .0045), sdCapsule(m, vec3(0, -.034, .070), vec3(0, -.005, .098), .0045, .0040))*s, M_STAR, 1.);
  put(res, (length((v - vec3(0, .034, -.048))*vec3(1., .85, 1.)) - .036)*.9*s, M_SLEIGH, 2.); d = sdCapsule(v, vec3(0, .020, .016), vec3(0, .052, .014), .0225, .0190); put(res, d*s, M_SLEIGH, 0.); put(res, (length(v - vec3(0, .084, .016)) - .0145)*s, M_PEOPLE, 20.); put(res, (length(v - vec3(0, .074, .024)) - .0135)*s, M_SNOW, 1.); put(res, sdCapsule(v, vec3(0, .092, .013), vec3(0, .114, -.008), .0140, .0040)*s, M_SLEIGH, 0.);
  for (int i = 0; i < 6; i++){ float f = float(i), r = floor(f*.5); vec3 e = l - vec3((i % 2 == 0 ? .027 : -.027), .010*sin(gT*2. + r), .240 - r*.130); if (length(e) - .10 > res.x) continue; deer(res, e, s, r + (i % 2 == 0 ? 0. : .6)); }
  put(res, sdCapsule(vec3(abs(l.x) - .012, l.yz), vec3(0, .004, -.180), vec3(0, .008, .22), .0030, .0030)*s, M_BARK, 0.);
}
void sky(inout vec3 res, vec3 p, vec3 q){
  if (gMoon.w > .03){ own(res, O_MOON, 0.); put(res, length(q - gMoon.xyz) - .25*gMoon.w, M_MOON, 0.); }
  for (int i = 0; i < 2; i++){ own(res, O_CLOUD, float(i));
    float f = float(i), a = gT*.035 + f*2.9 + 2.2, z = .92 - .15*f; vec3 c = vec3(2.0*cos(a), 2.46 - .10*f, 2.0*sin(a)), v = p - c; if (far(res, length(v) - .45, .10)) continue;
    v.xz = vec2(v.x*cos(a) + v.z*sin(a), -v.x*sin(a) + v.z*cos(a)); v /= z; v.y *= 1.4; float d = length(v - vec3(0, .02, 0)) - .15; d = smin(d, length(v - vec3(.02, -.03, .19)) - .115, .08); d = smin(d, length(v - vec3(-.03, -.03, -.20)) - .125, .08); d = smin(d, length(v - vec3(.10, -.03, -.05)) - .10, .08);
    put(res, (d + .014*sin(15.*v.x + gT*.3)*sin(15.*v.y)*sin(15.*v.z))/1.80*z, M_CLOUD, f); }
}

// ---- f(x, y, z, t) -> distance, material, instance -------------------------
vec3 map(vec3 p){
  vec3 q = loc(p), res = vec3(sdCyl(p - vec3(0, -.64, 0), 3.28, .14, .035), M_PLINTH, 0.);
  gGround = ground(q.xz);
  land(res, p, q);
  own(res, 0., 0.);                             // the ground ends here
  float b = (q.y - gGround - .66)*gSteep;        // what stands on the ground
  if (b > min(.10, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
  else {
    spruces(res, q); houses(res, q); lamps(res, q);
    b = (q.y - gGround - .30)*gSteep;
    if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
    else { stalls(res, q); snowman(res, q); people(res, q); cows(res, q); }
  }
  church(res, q); greatTree(res, q); lift(res, q);
  b = 1.45 - q.y; if (b > min(.15, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); } else { sleigh(res, q); sky(res, p, q); }
  own(res, 0., 0.);
  if (gSea > .5) put(res, max(length(q.xz - POND) - .80, q.y - PONDY), M_WATER, 0.);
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
  vec3 day = mix(vec3(.72, .78, .82), vec3(.26, .48, .72), smoothstep(-.25, .45, rd.y)); day = mix(day, vec3(.58, .63, .69), .75*gFall);
  vec3 dusk = mix(vec3(1., .50, .30), vec3(.34, .28, .50), smoothstep(-.2, .35, rd.y)), night = mix(vec3(.045, .066, .130), vec3(.012, .020, .062), smoothstep(-.2, .4, rd.y));
  return mix(mix(day, dusk, smoothstep(0., .45, gNight)), night, smoothstep(.45, 1., gNight));
}
vec3 skyLight(){ return mix(vec3(.36, .44, .54), vec3(.060, .086, .175), gNight); }
float lampsOn(){ return smoothstep(.25, .75, gNight); }
vec3 bulb(float k){ k = fract(k); return k < .25 ? vec3(1., .16, .08) : k < .5 ? vec3(1., .70, .16) : k < .75 ? vec3(.16, .80, .24) : vec3(.20, .42, 1.); }

struct Surf { vec3 col, glow; float spec, gloss; };
void landColor(vec3 p, vec3 n, vec3 q, inout Surf s){
  float nz = noise(q.xz*9.)*.6 + noise(q.xz*37.)*.4, r = length(q.xz), h = ground(q.xz), a = atan(q.z, q.x);
  if (r > SEA_R - .02 && n.y < .6){ float y = h - p.y, k = p.y*15. + 2.*sin(a*3.) + .8*noise(vec2(a*6., p.y*5.)), l = h11(floor(k) + 2.); vec3 c = mix(vec3(.20, .19, .19), vec3(.40, .37, .34), l)*(.8 + .35*noise(vec2(a*24., p.y*40.))); s.col = mix(mix(vec3(.15, .10, .065), vec3(.78, .82, .88), gSnow), c, smoothstep(.03, .07, y)); return; }
  vec3 grass = mix(vec3(.085, .165, .042), vec3(.180, .245, .070), nz)*(.8 + .4*noise(q.xz*60.)); grass = mix(grass, vec3(.30, .24, .10)*(.8 + .4*nz), .6*pulse(gS, .56, .68, 1.02, 1.10));
  vec2 g = q.xz*21., c = floor(g); float hh = h21(c); vec3 bloom = hh < .4 ? vec3(.85, .82, .90) : hh < .7 ? vec3(.50, .32, .80) : vec3(.92, .78, .14); grass = mix(grass, bloom, smoothstep(.28, .16, length(fract(g) - .3 - .4*h22(c + 5.)))*step(1.05, h21(c + 9.) + .45*smoothstep(.40, .7, noise(q.xz*2.2)))*gBloom);
  vec3 rock = mix(vec3(.19, .185, .19), vec3(.43, .41, .39), noise(vec2(p.y*24. + 2.*nz, q.x*4. + q.z*3.)))*(.7 + .5*nz); float high = smoothstep(.95, 1.25, h + .25*(nz - .5)); vec3 col = mix(grass, rock, max(smoothstep(.76, .66, n.y + .2*(nz - .5)), high));
  float d = length(q.xz - SQUARE); vec2 cb = turn(q.xz, .4)*19.; cb.x += .5*mod(floor(cb.y), 2.); vec2 cf = abs(fract(cb) - .5); vec3 paving = mix(vec3(.24, .23, .22), vec3(.40, .37, .34), h21(floor(cb)))*(1. - .4*smoothstep(.36, .48, max(cf.x, cf.y))); float path = min(d - .98, abs(q.x - .22 - .12*sin(q.z*2.3)) + step(q.z, 1.1)*9. - .085); path = min(path, max(abs(q.z - .42 + .10*q.x) - .080, abs(q.x) - 1.55)); path = min(path, length(q.xz - POND) < .66 ? 1. : path); 
  col = mix(col, paving, smoothstep(.05, -.01, path + .05*(nz - .5)));
  float snow = max(gSnow*smoothstep(.50, .74, n.y + .30*(nz - .5)), smoothstep(1.00, 1.20, h + .30*(nz - .5))*smoothstep(.45, .66, n.y + .25*(nz - .5))*(1. - .55*pulse(gS, .22, .34, .50, .60))); vec3 white = vec3(.64, .69, .77)*(.90 + .16*nz);
  float tread = smoothstep(.06, -.06, path + .06*(nz - .5))*gSnow; white = mix(white, vec3(.47, .47, .49), .55*tread*smoothstep(.2, .7, noise(q.xz*26.))); float piste = smoothstep(.20, .12, abs(q.x + .50 + .05*sin(q.z*3.)))*smoothstep(-.05, -.25, q.z)*smoothstep(-1.5, -1.3, q.z); white *= 1. - .10*piste*step(.5, fract(q.x*46.)); 
  s.col = mix(col, white, snow); s.col = mix(s.col, vec3(.34, .29, .20), smoothstep(.05, .0, h - PONDY)*step(length(q.xz - POND), .85)*(1. - gSnow)); s.spec = .10*snow; s.gloss = 12.;
}
// Paint belongs to the thing it is on: patterns are drawn in the coordinates of what moves, not of the ground under it.
vec3 body(float id, float k, vec3 q){
  if (k == M_COW){ vec4 F = BEAST(int(id)); q -= F.xyz; q.xz = turn(q.xz, F.w); }
  if (k == M_DEER){ q -= gSleigh.xyz; q.xz = turn(q.xz, gSleigh.w); }
  if (k == M_CABIN) q -= CAR(int(id)).xyz;
  return q;
}
Surf surface(vec4 hit, vec3 p, vec3 n){
  Surf s = Surf(vec3(.4), vec3(0), .1, 20.); vec3 q = loc(p), m = loc(n); float id = hit.z, k = hit.y; vec3 bq = body(id, k, q); float nz = noise(bq.xz*23. + bq.y*19.)*.6 + noise(bq.xy*61. + bq.z*47.)*.4;
  if (k == M_LAND) landColor(p, n, q, s);
  else if (k == M_WATER) s.col = mix(vec3(.05, .16, .20), vec3(.60, .72, .80), gIce);
  else if (k == M_WALL){
    float part = floor(id/20.); if (id > 79.5) part = 5.; int i = int(mod(id, 20.)); vec3 l, t = m; float w = 1.;
    if (id < 79.){ vec4 H = HOUSE[min(i, 10)]; l = q - vec3(H.x, ground(H.xy), H.y); l.xz = turn(l.xz, H.z)/(H.w*1.06); l.y /= H.w*1.06; t.xz = turn(m.xz, H.z); } else if (id < 85.){ l = q - vec3(CHURCH.x, gBase.x, CHURCH.y); l.xz = turn(l.xz, -.25); t.xz = turn(m.xz, -.25); } else { l = q; }
    bool side = abs(t.x) > abs(t.z); float u = side ? l.z : l.x; float kk = h11(float(i) + 3.);
    vec3 plaster = mix(vec3(.72, .69, .62), vec3(.70, .58, .42), kk), wood = mix(vec3(.24, .125, .062), vec3(.38, .22, .115), h11(floor(l.y*46.) + kk*9.))*(.7 + .5*noise(vec2(u*14., l.y*90.)))*(1. - .4*smoothstep(.40, .49, abs(fract(l.y*46.) - .5)));
    s.col = part < .5 ? plaster*(.85 + .25*nz) : part < 1.5 ? wood : part < 2.5 ? vec3(.22, .12, .065)*(.7 + .5*nz) : part < 3.5 ? vec3(.36, .33, .31)*(.6 + .6*nz) : id < 85. ? vec3(.74, .72, .66)*(.85 + .25*nz) : mix(vec3(.30, .28, .27), vec3(.45, .42, .39), nz);
    if (part < 1.5 && abs(t.y) < .5){                                                     // windows with shutters; a door in front
      float y = part < .5 ? l.y - .075 : l.y - .205, c = side ? clamp(floor(u/.088 + .5), -1., 1.)*.088 : (part < .5 ? sign(u)*.088 : clamp(floor(u/.086 + .5), -1., 1.)*.086), x = u - c; vec2 b = abs(vec2(x, y)) - vec2(.0190, .0235); w = max(b.x, b.y); float cross_ = min(abs(x), abs(y - .004)); float lit = step(.28, h21(vec2(float(i)*7. + c*50. + (side ? sign(t.x)*3. : sign(t.z)), part)));
      vec2 sh = abs(vec2(abs(x) - .0285, y)) - vec2(.0085, .0245); s.col = mix(s.col, mix(vec3(.10, .28, .15), vec3(.50, .09, .06), step(.5, kk)), step(max(sh.x, sh.y), 0.));
      float win = step(w, 0.)*step(.0024, cross_); s.col = mix(s.col, vec3(.70, .66, .58), step(w, .004)); s.col = mix(s.col, vec3(.045, .055, .075), win); s.glow = vec3(1., .60, .22)*win*lit*lampsOn()*1.35; if (win > .5) s.spec = .5;
      if (part < .5 && !side && t.z > 0.){ vec2 dr = abs(vec2(u, l.y - .050)) - vec2(.026, .060); float dd = max(dr.x, dr.y); s.col = mix(s.col, vec3(.26, .14, .07)*(.7 + .5*step(.3, fract(u*110.))), step(dd, 0.)); if (dd < 0.) s.glow = vec3(0); float ring = abs(length(vec2(u, l.y - .080)) - .0125); s.col = mix(s.col, vec3(.06, .26, .08), step(ring, .0042)*gYule); }
    }
    if (id > 79.5 && id < 85. && abs(t.y) < .5){ float x = side ? u + .05 - .100*clamp(floor((u + .05)/.100 + .5), -1., 1.) : u, y = l.y - (side ? .15 : l.y > .33 ? .46 : .24); w = max(abs(x) - .017, max(-y - .045, length(vec2(x, max(y - .02, 0.))) - .021)); bool front = t.z > .5 && l.z > .1; if (side && l.z < .11 || front){ s.col = mix(s.col, vec3(.05, .05, .07), step(w, 0.)); float pane = step(w, 0.)*step(.0022, abs(fract(x*70.) - .5)/70.); s.glow = (l.y > .33 ? vec3(1., .72, .32) : mix(vec3(1., .42, .12), vec3(.35, .45, 1.), step(.5, fract(y*24.))))*pane*lampsOn()*1.2; } if (front && l.y < .14 && abs(u) < .026) s.col = vec3(.24, .13, .07); }
    if (id > 85. && abs(m.y) < .5 && abs(fract(q.y*7. - .1) - .5) < .22) { s.col = vec3(.06, .08, .10); s.glow = vec3(1., .66, .30)*lampsOn()*.7; }
  }
  else if (k == M_ROOF){ vec3 l = q; if (id < 79.){ vec4 H = HOUSE[int(id)]; l = q - vec3(H.x, ground(H.xy), H.y); l.xz = turn(l.xz, H.z)/(H.w*1.06); } s.col = id > 80.5 && id < 82. ? mix(vec3(.10, .26, .22), vec3(.18, .38, .32), nz) : mix(vec3(.19, .115, .075), vec3(.33, .215, .14), h21(floor(vec2(l.z*42., l.y*60. + abs(l.x)*30.))))*(.7 + .5*nz);
    if (id < 79. && gYule > .01 && (abs(l.x) > .222 || abs(l.z) > .192)){ float u = abs(l.x) > .222 ? l.z : l.x*1.1, x = fract(u*26.) - .5; s.glow = bulb(h11(floor(u*26.) + id*3.))*smoothstep(.34, .20, abs(x))*gYule*lampsOn()*2.0; } }
  else if (k == M_SNOW){ s.col = vec3(.66, .71, .79)*(.92 + .12*nz); s.spec = .10; s.gloss = 12.; if (id > .5 && q.y > 0.){ vec3 l = q - vec3(MAN_.x, ground(MAN_), MAN_.y); l.xz = turn(l.xz, .1); if (l.z > 0. && l.y < .4 && length(l.xz) < .1){ float e = min(length(vec2(abs(l.x) - .012, l.y - .194)) - .0052, min(length(l.xy - vec2(0, .105)), length(l.xy - vec2(0, .130))) - .0055); s.col = mix(s.col, vec3(.02), step(e, 0.)); } } }
  else if (k == M_SPRUCE){ bool larch = id > 1.; vec3 c = mix(vec3(.030, .100, .050), vec3(.065, .165, .065), fract(id*7.)); if (larch) c = mix(mix(c*1.7, vec3(.80, .42, .05), gTurn), vec3(.20, .13, .08), pulse(gS, .73, .77, 1.02, 1.12)); s.col = c*(.65 + .6*nz); }
  else if (k == M_TREE){ s.col = mix(vec3(.022, .090, .040), vec3(.050, .150, .055), nz)*(.8 + .4*noise(vec2(atan(q.z - SQUARE.y, q.x - SQUARE.x)*22., q.y*60.)));
    if (gYule > .01){ float a = atan(q.z - SQUARE.y, q.x - SQUARE.x), y = (q.y - gBase.y)*22.; vec2 g = vec2(a*7. + .5*mod(floor(y), 2.), y), c = floor(g); vec2 f = (fract(g) - .3 - .4*h22(c + 3.))*vec2(length(q.xz - SQUARE)*6.5 + .3, 1.); float tw = .55 + .45*sin(gT*(1.2 + h21(c)) + h21(c + 5.)*20.); s.glow = mix(vec3(1., .62, .20), bulb(h21(c + 8.)), .60)*step(.30, h21(c + 12.))*smoothstep(.20, .07, length(f))*gYule*tw*mix(.4, 1.9, lampsOn()); } }
  else if (k == M_BALL){ s.col = mod(id, 3.) < 1. ? vec3(.80, .06, .05) : mod(id, 3.) < 2. ? vec3(.90, .52, .08) : vec3(.14, .30, .70); if (id == 1.) s.col = vec3(.90, .32, .04); if (id == 3. && q.y > 1.6){ s.col = vec3(.9, .05, .03); s.glow = vec3(1., .10, .05)*1.5; } s.spec = .9; s.gloss = 40.; }
  else if (k == M_STAR){ s.col = vec3(.90, .62, .14); s.spec = .8; if (id < .5) s.glow = vec3(1., .74, .28)*mix(.4, 2.6, lampsOn()); }
  else if (k == M_STALL){ s.col = mix(vec3(.26, .15, .08), vec3(.40, .25, .14), h11(floor(q.y*60.)))*(.7 + .5*nz); if (n.y > .7) s.col = bulb(h21(floor(q.xz*46.)))*.6; s.glow = vec3(1., .52, .18)*.22*lampsOn()*gYule*step(m.y, .5); }
  else if (k == M_AWNING){ float f = q.x*30. + q.z*22. + q.y*8.; vec3 c = mod(id, 3.) < 1. ? vec3(.72, .07, .06) : mod(id, 3.) < 2. ? vec3(.07, .36, .16) : vec3(.74, .42, .08); s.col = mix(c, vec3(.82, .79, .72), step(.5, fract(f))); }
  else if (k == M_PEOPLE){ float f = mod(id, 10.); s.col = id > 19.5 ? vec3(.74, .50, .37) : (mod(f, 5.) < 1. ? vec3(.62, .09, .07) : mod(f, 5.) < 2. ? vec3(.10, .26, .52) : mod(f, 5.) < 3. ? vec3(.12, .40, .20) : mod(f, 5.) < 4. ? vec3(.70, .44, .08) : vec3(.44, .16, .46)); if (id > 9.5 && id < 19.5) s.col = s.col.gbr*.8 + .06; }
  else if (k == M_COW) s.col = mix(vec3(.72, .67, .60), vec3(.30, .16, .08), smoothstep(.46, .54, noise(bq.xz*28. + bq.y*22. + id*5.)));
  else if (k == M_IRON) s = Surf(id > .5 ? vec3(.03) : vec3(.10, .11, .12), vec3(0), .4, 30.);
  else if (k == M_CABIN){ vec3 l = q - CAR(int(id)).xyz; bool win = l.y > -.104 && l.y < -.078; s.col = win ? vec3(.06, .09, .12) : id < .5 ? vec3(.70, .08, .06) : vec3(.86, .60, .10); s.spec = .6; s.gloss = 40.; if (win && abs(m.y) < .6) s.glow = vec3(1., .70, .36)*.9*lampsOn(); }
  else if (k == M_SLEIGH) s.col = id > 1.5 ? vec3(.34, .20, .10) : id > .5 ? vec3(.15, .30, .60) : vec3(.62, .04, .04);
  else if (k == M_DEER) s.col = mix(vec3(.26, .155, .085), vec3(.42, .28, .17), nz);
  else if (k == M_MOON){ vec3 l = (q - gMoon.xyz)/.25; float sea = noise(l.xy*2.6 + 4.)*.65 + noise(l.xy*6.)*.35; s.col = vec3(.8); s.glow = vec3(.95, .93, .82)*mix(1.25, .70, smoothstep(.42, .66, sea))*gMoon.w; }
  else if (k == M_CLOUD) s.col = vec3(.74, .76, .80);
  else if (k == M_LAMP){ s.col = vec3(.80, .70, .46); s.glow = vec3(1., .66, .30)*2.6*lampsOn(); }
  else if (k == M_BARK) s.col = vec3(.17, .115, .075)*(.7 + .5*nz);
  else if (k == M_PLINTH){ float a = atan(p.z, p.x), brass = smoothstep(.022, .018, abs(p.y + .60))*step(3.2, length(p.xz)); s.col = mix(vec3(.120, .035, .030)*(.65 + .7*noise(vec2(a*5., p.y*60.))), vec3(.62, .42, .15), brass); s.spec = mix(.25, .9, brass); s.gloss = 40.; }
  if (k == M_SPRUCE || k == M_TREE || k == M_BARK || k == M_STALL || k == M_AWNING || k == M_WALL || k == M_ROOF || k == M_CABIN){ float w = (k == M_ROOF ? smoothstep(.0, .28, gSnow) : gSnow)*smoothstep(.30, .70, n.y + .40*(nz - .5))*(k == M_AWNING ? .55 : k == M_TREE ? .16 : k == M_ROOF ? 1. : .92); s.col = mix(s.col, vec3(.64, .69, .77), w); }
  return s;
}

vec3 lampAt(int i){ vec2 at = i == 0 ? vec2(-.62, 1.16) : i == 1 ? vec2(1.18, .82) : i == 2 ? vec2(.72, -.02) : vec2(-.82, .20); return vec3(at.x, ground(at) + .355, at.y); }
vec3 localLight(vec3 p, vec3 n){                                                             // street lamps, the great tree, the stalls, light from the windows
  float on = lampsOn(); if (on < .01) return vec3(0); vec3 lit = vec3(0), q = loc(p), m = loc(n);
  for (int i = 0; i < 4; i++){ vec3 d = lampAt(i) - q; float r = dot(d, d); lit += vec3(1., .62, .28)*.050*(.35 + .65*max(dot(m, d)*inversesqrt(r), 0.))/(r + .015)*smoothstep(1.5, .3, sqrt(r)); }
  if (gYule > .01){ vec2 e = q.xz - SQUARE; float r = length(e); vec3 d = vec3(-e.x, gBase.y + .45 - q.y, -e.y); lit += vec3(1., .58, .24)*gYule*.13*(.45 + .55*max(dot(m, normalize(d)), 0.))/(r*r + .12)*smoothstep(1.9, .3, r);
    for (int i = 0; i < 6; i++){ float an = 1.95 + float(i)*.80; vec2 at = SQUARE + .80*vec2(cos(an), sin(an)); d = vec3(at.x, gBase.y + .13, at.y) - q; r = dot(d, d); lit += vec3(1., .56, .20)*gYule*.012*(.5 + .5*max(dot(m, d)*inversesqrt(r), 0.))/(r + .008)*smoothstep(.8, .2, sqrt(r)); } }
  for (int i = 0; i < 11; i++){ vec4 H = HOUSE[i]; vec2 f = turn(vec2(0, 1), -H.z)*.26; vec3 d = vec3(H.x + f.x, q.y + .04, H.y + f.y) - q; float r = dot(d, d); if (r < .5) lit += vec3(1., .58, .22)*.010*built(float(i))/(r + .03)*smoothstep(.7, .2, sqrt(r))*smoothstep(.5, .1, abs(q.y - ground(H.xy))); }
  return lit*on;
}
vec3 shadeSolid(vec3 rd, vec4 hit, vec3 p, vec3 n){
  Surf s = surface(hit, p, n); float ndl = max(dot(n, gL), 0.), sh = gSun, ao = gAO; if (hit.y == M_CLOUD) ndl = .4 + .5*ndl;
  vec3 lit = gLCol*ndl*sh + skyLight()*(.65 + .35*n.y)*ao*.95 + gLCol*vec3(.7, .75, .8)*mix(.12, .20, gSnow)*max(.4 - .5*n.y, 0.)*ao + localLight(p, n)*ao;
  return s.col*lit + (gLCol*sh + .5*localLight(p, n))*s.spec*pow(max(dot(n, normalize(gL - rd)), 0.), s.gloss) + s.glow;
}
// The pond: open water in summer, a sheet of ice with skate marks in winter. It asks map() nothing.
vec3 shadeWater(vec3 rd, vec3 p, out vec3 n){
  vec3 q = loc(p); vec2 w = p.xz*24.; n = normalize(vec3(0, 1, 0) + (1. - gIce)*.016*vec3(sin(w.x + .6*w.y + gT*1.3) + sin(w.y*1.7 - gT), 0, cos(w.y - .5*w.x + gT*1.1) + sin(w.x*1.9 + gT*.8)));
  float dep = max(PONDY - ground(q.xz), 0.); vec3 sun = gLCol*gSun*max(gL.y, 0.), amb = skyLight(), lamp = localLight(p, vec3(0, 1, 0)); vec3 water = mix(vec3(.30, .26, .18)*(sun + amb), vec3(.016, .085, .100)*(sun + amb*1.4), 1. - exp(-dep*16.));
  float cut = 0.; for (int i = 0; i < 5; i++){ float f = float(i), r = .12 + .056*f; vec2 e = (q.xz - POND)/vec2(1.15, 1.); cut = max(cut, smoothstep(.0045, .0015, abs(length(e + .012*sin(f*3.)) - r - .010*sin(atan(e.y, e.x)*3. + f)))); } float nz = noise(q.xz*7.)*.6 + noise(q.xz*23.)*.4;
  vec3 ice = mix(vec3(.30, .44, .54), vec3(.52, .64, .72), nz); ice = mix(ice, vec3(.80, .86, .90), .55*cut*smoothstep(.6, .9, gIce) + .5*smoothstep(.07, .02, dep)); vec3 col = mix(water, ice*(sun*.95 + amb + lamp), gIce);
  col = mix(col, backdrop(reflect(rd, n)), (.04 + .80*pow(1. - max(dot(n, -rd), 0.), 4.))*mix(1., .7, gIce)); return col + (gLCol*gSun*pow(max(dot(n, normalize(gL - rd)), 0.), 180.)*.8 + lamp*.10*(1. - gIce));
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
vec3 air(vec3 col, vec3 ro, vec3 rd, vec3 right, vec2 lim, float tHit, float jitter){
  float cold = pulse(gS, .60, .74, 1.0, 1.10); vec3 tone = gLCol*.45 + skyLight()*.95;                // chimneys
  if (cold > .01) for (int i = 0; i < 20; i++){ int h = (i % 5)*2; float k = fract(gT*.10 + float(i)*.37), s = .016 + .060*k; vec4 H = HOUSE[h]; vec2 o = turn(vec2(.095, -.064)*H.w, -H.z); vec3 c = vec3(H.x + o.x + .16*k*k + .02*sin(k*9. + float(i)), ground(H.xy) + .385*H.w + .42*k, H.y + o.y), d = wor(c) - ro; float t = dot(d, rd); if (t > tHit + s) continue; float e = dot(d, d) - t*t; col = mix(col, tone, .42*cold*built(float(h))*smoothstep(0., .1, k)*(1. - k)*exp(-e/(s*s)*2.)*smoothstep(-s, s, tHit - t)); }
  float on = lampsOn(); if (on < .01) return col;
  for (int i = 0; i < 4; i++) halo(col, ro, rd, tHit, lampAt(i), vec3(1., .60, .26)*.0010*on, .0035);
  halo(col, ro, rd, tHit, gMoon.xyz, vec3(.46, .52, .70)*.012*gMoon.w, .10);
  if (gYule > .01){ float z = .62 + .38*smoothstep(0., 2., gAge); halo(col, ro, rd, tHit, vec3(SQUARE.x, gBase.y + 1.135*z, SQUARE.y), vec3(1., .72, .30)*.0035*on*gYule, .006); halo(col, ro, rd, tHit + .4, vec3(SQUARE.x, gBase.y + .45, SQUARE.y), vec3(1., .60, .26)*.007*on*gYule, .16); }
  if (gEve > .01) for (int i = 0; i < 16; i++){                                                      // a trail of sparks behind the sleigh
    float f = float(i)/16., w = gT*.24 - .10 - f*.62; vec3 c = vec3(1.70*sin(w), 2.02 + .10*sin((gT - .4 - f*2.6)*.45) - .05 - .10*f + .03*sin(f*40.), -1.05 - .55*cos(w)); halo(col, ro, rd, tHit, c, vec3(1., .78, .40)*.00010*gEve*(1. - f)*(.5 + .5*sin(gT*6. + f*60.)), .0004); }
  return col;
}

// ---- Safety view -----------------------------------------------------------
// f(p) claims a ball of radius f(p) around p is empty. So for any solid point q, f(p) <= |p - q| must hold. A quarter of
// the samples test the land, a quarter what stands on it, a quarter small and moving things, a quarter the pond.
// Returns the violation, 0 if safe, -1 if no sample.
float safetyTest(vec2 px, float seed){
  int kind = int(mod(px.x, 4.)); gSea = kind == 3 ? 1. : 0.;
  for (int i = 0; i < 8; i++){
    vec3 a = h33(vec3(px, seed + float(i)*13.)); float r = 3.05*sqrt(a.x), g = a.y*TAU; vec3 q = vec3(r*cos(g), 0., r*sin(g)); if (kind == 3) q.xz = POND + .6*sqrt(a.x)*vec2(cos(g), sin(g)); q.y = kind == 3 ? PONDY - .08*a.z : ground(q.xz) + (kind == 0 ? -.05*a.z : a.z*a.z*.9);
    if (kind == 2){
      int k = int(a.x*39.99); vec3 c = k < 5 ? SKATE(k).xyz + vec3(0, .07, 0) : k < 8 ? SKI(k - 5).xyz + vec3(0, .07, 0) : k < 15 ? FOLK(k - 8).xyz + vec3(0, .07, 0) : k < 17 ? CAR(k - 15).xyz : k < 22 ? BEAST(k - 17).xyz + vec3(0, .05, 0) : k < 33 ? vec3(HOUSE[k - 22].x, ground(HOUSE[k - 22].xy) + .15, HOUSE[k - 22].y) : k == 33 ? gMoon.xyz : k == 34 ? gSleigh.xyz : k == 35 ? vec3(MAN_.x, ground(MAN_) + .1, MAN_.y) : k < 38 ? vec3(SQUARE.x, gBase.y + .2 + .8*a.y, SQUARE.y) : k == 38 ? vec3(CHURCH.x, gBase.x + .4, CHURCH.y) : vec3(TOP_.x, gBase.w + .2, TOP_.y);
      q = c + (h33(vec3(px + 7., seed + float(i)*5.)) - .5)*vec3(.6, .5, .6);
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
vec3 cameraTarget(float dist){ return mix(gLook, vec3(0, .60, 0), smoothstep(4.6, 7.6, dist)); }   // closer means closer to the story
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
  setClock(iTime, 1.795 + iTime/YEAR_SECONDS, .832 + iTime/DAY_SECONDS);
  o = vec4(render(frag, iResolution.xy, vec3((m.x - .5)*TAU + .5, mix(.12, 1.2, m.y), 8.2)).rgb, 1.);
  o.rgb += (h21(frag) - .5)/255.;
}
#endif
