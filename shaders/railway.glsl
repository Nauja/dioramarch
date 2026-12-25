// Dioramarch, ninth scene: a steam railway in the mountains through the year.
// One 4D signed distance field, f(x, y, z, t). Like the others it is a complete file:
// paste it into Shadertoy's Image tab.
//
// The year starts on 1 March: s = 0 spring, 0.25 summer, 0.50 autumn, 0.75 winter.
// The line is a circle, so angle and radius give the exact place on it everywhere.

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
#define SHADOW_STEPS 30
#define WATER_STEPS  28
#define STEP_SCALE  0.95

// ---- Material IDs ----------------------------------------------------------
#define M_LAND     1.
#define M_WATER    2.
#define M_RAIL     3.
#define M_TIE      4.
#define M_STONE    5.
#define M_LOCO     6.
#define M_BRASS    7.
#define M_WHEEL    8.
#define M_COACH    9.
#define M_WALL     10.
#define M_ROOF     11.
#define M_WOOD     12.
#define M_PINE     13.
#define M_TRUNK    14.
#define M_LAMP     15.
#define M_BALLOON  16.
#define M_CLOUD    17.
#define M_PLINTH   18.
#define M_SHEEP    19.
#define M_CAR      20.
#define M_SKIN     21.
#define M_CLOTH    22.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_TRACK          1.
#define O_VIADUCT        2.
#define O_TUNNEL         3.
#define O_LOCOMOTIVE     4.
#define O_WAGON          5.
#define O_HOUSE          6.
#define O_CHURCH         7.
#define O_STATION        8.
#define O_PERSON         9.
#define O_LEVEL_CROSSING 10.
#define O_CAR            11.
#define O_BALLOON        12.
#define O_TREE           13.
#define O_SHEEP          14.
#define O_CLOUD          15.

// ---- Layout ----------------------------------------------------------------
// Local axes: x to the right, z towards the opening camera.
const vec2  D = vec2(.58104, .81388), R = vec2(.81388, -.58104);
vec3 loc(vec3 p){ return vec3(dot(p.xz, R), p.y, dot(p.xz, D)); }
vec3 wor(vec3 q){ vec2 w = q.x*R + q.z*D; return vec3(w.x, q.y, w.y); }
const float SEA_R   = 3.1;
const float TABLE_Y = -0.78;
const float BOUND_R = 3.35;
const float BOUND_Y = 2.45;
const float TR     = 2.30, TY = .40;             // the line: radius, height of the rails
const float TUN_A  = -2.93, TUN_B = -1.43;       // tunnel, as angles
const float VIA_A  = -.24, VIA_B = .52;          // viaduct
const float GATE   = 2.33;                       // level crossing
const float CAR_L  = .40;                        // spacing of the carriages
const float LEVEL  = .00;                        // river
const float gTide  = LEVEL;
float gGround;                                  // ground() under the point map() works on
float gFree = 0.;                               // 1: occlusion() asks, cell walls do not count
const float PINE_C = .19;
const vec2  CHURCH = vec2(-.42, .30);
const vec3  HOUSES[6] = vec3[6](vec3(-.98, 1.02, .5), vec3(-1.32, .48, 1.2), vec3(.42, 1.02, -.3), vec3(-.42, 1.18, .1), vec3(.98, 1.30, -.7), vec3(-.96, .02, .9));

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
float gNight, gRain, gSnow, gFall, gGold, gWind;
vec3  gL, gLCol;
float gSea;                                     // 1: map() includes the water
float gHead, gSpeed, gLine, gRun, gGate;        // head of the train (angle), speed 0..1, track laid, train in service, barriers
vec4  gPuff[14];                                // smoke: place and age, 0..1; negative when unseen
vec4  gHome[7];                                 // houses and church: place on the ground, turn
vec4  gBall;                                    // balloon and its size
vec3  gLook;

float built(float a, float b){ return smoothstep(a, b, gAge); }
float wrapA(float a){ return a - TAU*floor(a/TAU + .5); }
float river(float x){ return -.42 + .30*x + .10*sin(2.6*x); }
float bank(vec2 q){ return q.x > .15 ? abs(q.y - river(q.x))*.80 : length(q - vec2(.15, river(.15)))*.80; }
float seaH(vec2 q){ return LEVEL + .004*sin(9.*q.x - 3.4*gT) + .003*sin(17.*q.x + 11.*q.y - 4.3*gT); }
float peak(vec2 q, float x, float z, float h){ return h - length(q - vec2(x, z)); }
float ground(vec2 q){
  float r = length(q), a = atan(q.y, q.x), h = .30 + .018*sin(3.*q.x + 1.)*sin(2.7*q.y) + .10*smoothstep(1.6, .4, length(q - vec2(-.4, .1)));
  float m = max(max(peak(q, -1.18, -1.42, 1.52), peak(q, -.15, -1.98, 1.20)), max(peak(q, -2.15, -.62, 1.02), peak(q, .85, -2.35, .62)));
  vec2 e = q + .08*sin(q.yx*4.3 + vec2(0., 1.7));
  m += smoothstep(.2, .8, m)*(.10 - .080*abs(sin(4.1*e.x + 2.6*e.y)) - .045*abs(sin(6.7*e.y - 4.4*e.x + 1.)));
  h = max(h, m);
  float in_ = min(a - TUN_A, TUN_B - a)*TR, d = abs(r - TR) - .15;                      // a level bed for the line, open cuttings up to the portals
  h = min(h, TY - .045 + 1.2*max(max(d, in_), 0.)); h = max(h, TY - .045 - 1.2*max(d, 0.));
  return max(min(h, -.14 + 1.45*max(bank(q) - .13, 0.)), -.14);
}
// One lap takes 44 s: stand in the station, pull out, run, brake.
float lap(float t){
  float x = fract(t/44.)*44. - 7.; if (x < 0.) return floor(t/44.);
  float v = 1./32.; return floor(t/44.) + (x < 5. ? v*x*x*.1 : x < 32. ? v*(x - 2.5) : 1. - v*(37. - x)*(37. - x)*.1);
}
float headAt(float t){ return TAU*fract(lap(t)) + 2.02; }

void setClock(float t, float age, float day){
  gT = t; gAge = age; gS = fract(age); gHour = fract(day)*24.;
  float s = gS, h = gHour;
  gSnow  = pulse(s, .74, .83, .95, 1.03);
  gFall  = pulse(s, .73, .77, .915, .945);
  gRain  = pulse(s, .515, .535, .560, .580);
  gGold  = pulse(s, .54, .62, .70, .78);
  gWind  = .006*sin(t*1.1) + .02*gRain*sin(t*2.3);

  float len = 12. + 3.2*cos(TAU*(s - .31)), rise = 12. - .5*len, set = 12. + .5*len;
  bool isDay = h > rise && h < set;
  float a = isDay ? (h - rise)/len*PI : mod(h - set, 24.)/(24. - len)*PI, up = sin(a), e = isDay ? up : -up;
  gNight = 1. - smoothstep(-.2, .22, e);
  gL = normalize(vec3(-cos(a), .12 + up*(isDay ? .95 + .25*cos(TAU*(s - .31)) : .9), .62));
  gLCol = isDay ? mix(vec3(1., .42, .16), vec3(1., .92, .78), smoothstep(.05, .6, up))*1.9*smoothstep(0., .22, up)
                : vec3(.30, .42, .75)*.65*smoothstep(0., .25, up);
  gLCol *= 1. - .62*max(gRain, .45*gFall);

  gLine = smoothstep(.02, .42, age); gRun = smoothstep(.46, .50, age);
  gHead = headAt(t); gSpeed = clamp((lap(t + .05) - lap(t - .05))*320., 0., 1.);
  float ahead = wrapA(GATE - gHead + .55); gGate = gRun*smoothstep(-.02, .22, ahead + .95)*(1. - smoothstep(1.35, 1.75, ahead + .55));
  for (int i = 0; i < 14; i++){                 // each puff stays where the chimney was when it left
    float per = .36, f = float(i), born = (floor(t/per) - f)*per, old = (t - born)/(14.*per), b = headAt(born) + .108/TR;
    float hid = step(TUN_A - .02, wrapA(b))*step(wrapA(b), TUN_B + .02);
    vec2 q = TR*vec2(cos(b), sin(b)); float k = old*(1. + .4*h11(floor(t/per) - f));
    gPuff[i] = vec4(q.x + .20*k*k + .04*sin(born*9.), TY + .20 + .55*sqrt(old)*.9, q.y - .10*k*k, hid > .5 ? -1. : old);
  }
  for (int i = 0; i < 7; i++){ vec3 H = i < 6 ? HOUSES[i] : vec3(CHURCH, 0.); gHome[i] = vec4(H.x, ground(H.xy) - .02, H.y, H.z); }
  float fly = (1. - gNight)*pulse(s, .16, .19, .60, .63)*(1. - gRain)*smoothstep(.55, .65, age);
  gBall = vec4(.75 + .75*cos(t*.05), 1.55 + .10*sin(t*.21), .35 + .60*sin(t*.05), fly);
  gLook = wor(vec3(.10, .30, .55));
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
// The host runs setClock in a vertex shader, captures these rows in a buffer, and
// every pass reads them back. Add a clock global here when you add one above.
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i == 0) return vec4(gPuff[0]);
  if (i == 1) return vec4(gPuff[1]);
  if (i == 2) return vec4(gPuff[2]);
  if (i == 3) return vec4(gPuff[3]);
  if (i == 4) return vec4(gPuff[4]);
  if (i == 5) return vec4(gPuff[5]);
  if (i == 6) return vec4(gPuff[6]);
  if (i == 7) return vec4(gPuff[7]);
  if (i == 8) return vec4(gPuff[8]);
  if (i == 9) return vec4(gPuff[9]);
  if (i == 10) return vec4(gPuff[10]);
  if (i == 11) return vec4(gPuff[11]);
  if (i == 12) return vec4(gPuff[12]);
  if (i == 13) return vec4(gPuff[13]);
  if (i == 14) return vec4(gHome[0]);
  if (i == 15) return vec4(gHome[1]);
  if (i == 16) return vec4(gHome[2]);
  if (i == 17) return vec4(gHome[3]);
  if (i == 18) return vec4(gHome[4]);
  if (i == 19) return vec4(gHome[5]);
  if (i == 20) return vec4(gHome[6]);
  if (i == 21) return vec4(gBall);
  if (i == 22) return vec4(gL, gT);
  if (i == 23) return vec4(gLCol, gAge);
  if (i == 24) return vec4(gLook, gS);
  if (i == 25) return vec4(gHour, gNight, gRain, gSnow);
  if (i == 26) return vec4(gFall, gGold, gWind, gHead);
  if (i == 27) return vec4(gSpeed, gLine, gRun, gGate);
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gPuff[0] = uClockRow[0].xyzw;
  gPuff[1] = uClockRow[1].xyzw;
  gPuff[2] = uClockRow[2].xyzw;
  gPuff[3] = uClockRow[3].xyzw;
  gPuff[4] = uClockRow[4].xyzw;
  gPuff[5] = uClockRow[5].xyzw;
  gPuff[6] = uClockRow[6].xyzw;
  gPuff[7] = uClockRow[7].xyzw;
  gPuff[8] = uClockRow[8].xyzw;
  gPuff[9] = uClockRow[9].xyzw;
  gPuff[10] = uClockRow[10].xyzw;
  gPuff[11] = uClockRow[11].xyzw;
  gPuff[12] = uClockRow[12].xyzw;
  gPuff[13] = uClockRow[13].xyzw;
  gHome[0] = uClockRow[14].xyzw;
  gHome[1] = uClockRow[15].xyzw;
  gHome[2] = uClockRow[16].xyzw;
  gHome[3] = uClockRow[17].xyzw;
  gHome[4] = uClockRow[18].xyzw;
  gHome[5] = uClockRow[19].xyzw;
  gHome[6] = uClockRow[20].xyzw;
  gBall = uClockRow[21].xyzw;
  gL = uClockRow[22].xyz;
  gT = uClockRow[22].w;
  gLCol = uClockRow[23].xyz;
  gAge = uClockRow[23].w;
  gLook = uClockRow[24].xyz;
  gS = uClockRow[24].w;
  gHour = uClockRow[25].x;
  gNight = uClockRow[25].y;
  gRain = uClockRow[25].z;
  gSnow = uClockRow[25].w;
  gFall = uClockRow[26].x;
  gGold = uClockRow[26].y;
  gWind = uClockRow[26].z;
  gHead = uClockRow[26].w;
  gSpeed = uClockRow[27].x;
  gLine = uClockRow[27].y;
  gRun = uClockRow[27].z;
  gGate = uClockRow[27].w;
}
#endif
#endif

// ---- The line --------------------------------------------------------------
// Rail coordinates: x along the line from angle a0, y above the rails, z outward.
vec3 onLine(vec3 q, float a0){ return vec3(wrapA(atan(q.z, q.x) - a0)*TR, q.y - TY, length(q.xz) - TR); }

void track(inout vec3 res, vec3 q){
  own(res, O_TRACK, 0.);
  float r = length(q.xz), b = length(max(vec2(abs(r - TR) - .10, abs(q.y - TY + .02) - .04), 0.)); if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float a = atan(q.z, q.x), late = gLine > .999 ? -1. : (mod(a - 1.2, TAU) - TAU*gLine)*TR*.9;               // laid out from the station
  float d = max(length(max(abs(vec2(abs(r - TR) - .034, q.y - TY + .006)) - vec2(.0035, .006), 0.)) - .0015, late); if (d < res.x) res = vec3(d, M_RAIL, 0.);
  const float N = 180.; float k = (floor(a*N/TAU) + .5)*TAU/N; vec3 l = vec3((a - k)*TR, q.y - TY + .020, r - TR);
  d = max(sdBox(l, vec3(.017, .007, .062))*.95, late); if (d < res.x) res = vec3(d, M_TIE, k);
}
void viaduct(inout vec3 res, vec3 q){
  own(res, O_VIADUCT, 0.);
  vec3 l = onLine(q, .5*(VIA_A + VIA_B)); float hl = .5*(VIA_B - VIA_A)*TR, b = length(max(vec3(abs(l.x) - hl, abs(l.y + .22) - .36, abs(l.z) - .12), 0.))*.92; if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float x = l.x - .29*floor(l.x/.29 + .5), wide = .072 - .06*min(l.y + .10, 0.);
  float d = max(max(abs(l.z) - wide, abs(l.y + .29) - .26), abs(l.x) - hl), hole = l.y > -.215 ? length(vec2(x, l.y + .215)) - .110 : abs(x) - .110;
  d = max(d, -hole); d = min(d, sdBox(l - vec3(0, -.034, 0), vec3(hl, .010, .088))); d = min(d, sdBox(vec3(l.x, l.y - .002, abs(l.z) - .083), vec3(hl, .028, .005)))*.90;
  if (d < res.x) res = vec3(d, M_STONE, 0.);
}
void portals(inout vec3 res, vec3 q){
  for (int i = 0; i < 2; i++){ own(res, O_TUNNEL, float(i));
    vec3 l = onLine(q, i == 0 ? TUN_A - .012 : TUN_B + .012); float b = length(l - vec3(0, .10, 0)) - .32; if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    float hole = l.y > .10 ? length(vec2(l.z, l.y - .10)) - .115 : abs(l.z) - .115, d = max(sdBox(l - vec3(0, .09, 0), vec3(.035, .19, .20)), -hole); d = min(d, sdBox(l - vec3(0, .285, 0), vec3(.045, .012, .215)))*.90;
    if (d < res.x) res = vec3(d, M_STONE, 1.);
  }
}
float wheel(vec3 l, vec3 at, float r){ l -= at; l.z = abs(l.z) - .036; return max(length(l.xy) - r, abs(l.z) - .004); }
void train(inout vec3 res, vec3 q){
  if (gRun < .01) return;
  float r = length(q.xz), b = length(max(vec2(abs(r - TR) - .055, abs(q.y - TY - .09) - .10), 0.)); if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float s = mod(gHead - atan(q.z, q.x) + 1.2, TAU) - 1.2, k = clamp(floor(s*TR/CAR_L + .5), 0., 5.); own(res, k < .5 ? O_LOCOMOTIVE : O_WAGON, k); vec3 l = vec3(k*CAR_L - s*TR, q.y - TY, r - TR);
  float side = .5*CAR_L + .018 - abs(l.x); if (abs(l.x) < .5*CAR_L && side < res.x) res = vec3(side, 0., 0.);               // the next carriage
  if (abs(l.x) > .5*CAR_L + .14){ b = abs(l.x) - .17; if (b < res.x) res = vec3(b*.95, 0., 0.); return; }
  float d, turn = gHead*TR/.024; vec3 m = vec3(l.xy, abs(l.z));
  if (k < .5){
    d = sdBox(l - vec3(.005, .036, 0), vec3(.150, .008, .032)); d = min(d, sdCapsule(l, vec3(-.03, .084, 0), vec3(.115, .084, 0), .031, .031));
    d = min(d, sdBox(l - vec3(-.085, .088, 0), vec3(.040, .046, .040)) - .002); d = min(d, sdBox(m - vec3(.055, .048, .038), vec3(.070, .010, .004)));
    if (d < res.x) res = vec3(d*.95, M_LOCO, 0.);
    d = sdCyl(l - vec3(.108, .135, 0), .010 + .006*smoothstep(.150, .160, l.y), .032, .002)*.8; d = min(d, sdBox(l - vec3(-.088, .141, 0), vec3(.052, .005, .046)) - .002); d = min(d, max(sdBox(l - vec3(.158, .022, 0), vec3(.012, .018, .036)), dot(l.xy - vec2(.170, .004), vec2(.8, .6))));
    if (d < res.x) res = vec3(d*.95, M_LOCO, 1.);
    d = length(l - vec3(.045, .118, 0)) - .013; d = min(d, length(l - vec3(.150, .100, 0)) - .009); d = min(d, sdCyl(l - vec3(.0, .125, 0), .005, .014, .001)); if (d < res.x) res = vec3(d*.95, M_BRASS, l.x > .14 ? 1. : 0.);
    d = min(wheel(l, vec3(-.075, .024, 0), .024), min(wheel(l, vec3(-.018, .024, 0), .024), min(wheel(l, vec3(.039, .024, 0), .024), wheel(l, vec3(.115, .015, 0), .015)))); if (d < res.x) res = vec3(d*.95, M_WHEEL, 0.);
    vec2 o = .012*vec2(cos(turn), -sin(turn)); d = sdBox(m - vec3(-.018 + o.x, .024 + o.y, .043), vec3(.066, .0035, .0025)); if (d < res.x) res = vec3(d*.95, M_BRASS, 0.);
  } else if (k < 1.5){
    d = sdBox(l - vec3(.03, .062, 0), vec3(.115, .034, .038)) - .002; if (d < res.x) res = vec3(d*.95, M_LOCO, 0.);
    d = (length((l - vec3(.03, .090, 0))*vec3(.36, 1., 1.05)) - .036 + .004*sin(l.x*150.)*sin(l.z*170.))*.42; if (d < res.x) res = vec3(d*.95, M_WHEEL, 1.);
    d = min(wheel(l, vec3(-.045, .017, 0), .017), wheel(l, vec3(.095, .017, 0), .017)); if (d < res.x) res = vec3(d*.95, M_WHEEL, 0.);
  } else {
    d = sdBox(l - vec3(0, .080, 0), vec3(.168, .044, .036)) - .004; if (d < res.x) res = vec3(d*.95, M_COACH, k);
    d = max(length(vec2((l.y - .085)*1., l.z)) - .058, max(.128 - l.y, abs(l.x) - .178)); if (d < res.x) res = vec3(d*.95, M_ROOF, 7.);
    d = min(wheel(l, vec3(-.115, .016, 0), .016), wheel(l, vec3(.115, .016, 0), .016)); d = min(d, sdBox(l - vec3(0, .030, 0), vec3(.186, .005, .020))); if (d < res.x) res = vec3(d*.95, M_WHEEL, 0.);
  }
}

// ---- The valley ------------------------------------------------------------
vec3 houseSize(float f){ return vec3(.115 + .02*h11(f + 2.), .130 + .03*h11(f + 5.), .085); }     // half length, height of the walls, half width
void houseAt(inout vec3 res, vec3 l, vec3 b, float id){        // chalet, gable along x
  float d = sdBox(l - vec3(0, b.y*.5 - .05, 0), vec3(b.x, b.y*.5 + .05, b.z)); d = min(d, max(max(abs(l.x) - b.x, dot(vec2(abs(l.z), l.y - b.y - b.z*.75), vec2(.6, .8))), b.y - l.y)); if (d < res.x) res = vec3(d, M_WALL, id);
  vec2 v = vec2(abs(l.z), l.y - b.y - b.z*.75 - .010); d = max(max(abs(dot(v, vec2(.6, .8))) - .007, abs(l.x) - b.x - .035), dot(v, vec2(.8, -.6)) - b.z*1.25 - .040) - .002; if (d < res.x) res = vec3(d, M_ROOF, id);
  if (id == 8.) return;                                         // the church has no chimney
  d = sdBox(l - vec3(b.x*.4, b.y + b.z*.75, b.z*.35), vec3(.012, .045, .012)); if (d < res.x) res = vec3(d, M_STONE, 2.);
}
void village(inout vec3 res, vec3 q){
  float b = length(max(vec2(length(q.xz - vec2(-.15, .85)) - 1.58, q.y - 1.12), 0.)); if (b > min(.10, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  for (int i = 0; i < 6; i++){ own(res, O_HOUSE, float(i));
    vec3 H = HOUSES[i]; float f = float(i), up = built(.44 + .05*f, .52 + .05*f); if (up < .01) continue;
    vec3 l = q - vec3(H.x, 0, H.y); b = length(vec3(l.x, l.y - .42, l.z)) - .30; if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    l.y -= gHome[i].y - .4*(1. - up); float c = cos(H.z), s = sin(H.z); l.xz = vec2(c*l.x - s*l.z, s*l.x + c*l.z); houseAt(res, l, houseSize(f), f);
  }
  vec3 l = q - gHome[6].xyz; b = length(max(vec2(length(l.xz) - .26, l.y - .72), 0.)); if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
  else { own(res, O_CHURCH, 0.);
    l.xz = vec2(.92*l.x - .39*l.z, .39*l.x + .92*l.z); houseAt(res, l - vec3(.04, 0, 0), vec3(.14, .15, .075), 8.);
    vec3 v = l - vec3(-.13, 0, 0); float d = sdBox(v - vec3(0, .12, 0), vec3(.045, .22, .045)); if (d < res.x) res = vec3(d, M_WALL, 8.);
    d = max(max(dot(vec2(max(abs(v.x), abs(v.z)), v.y - .62), vec2(.970, .243)), .33 - v.y), -.1); if (d < res.x) res = vec3(d, M_ROOF, 9.);
  }
  // Station: the platform follows the curve.
  own(res, O_STATION, 0.); l = q - vec3(0, TY - .04, 1.80); b = sdBox(l - vec3(0, .1, .20), vec3(.95, .28, .42)); if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float up = built(.36, .46); vec3 p = onLine(q, 1.571); float d = sdBox(p - vec3(0, .012 - .1*(1. - up), -.165), vec3(.80, .030, .085)) - .003; if (d < res.x) res = vec3(d*.83, M_STONE, 3.);
  if (up < .02) return;
  l.y += .5*(1. - up); houseAt(res, l, vec3(.24, .15, .095), 7.);
  d = sdBox(p - vec3(0, .185, -.20), vec3(.44, .006, .075)) - .002; if (d < res.x) res = vec3(d*.83, M_ROOF, 7.);
  vec3 c = p - vec3(0, 0, -.150); c.x -= .28*clamp(floor(c.x/.28), -2., 1.) + .14; d = sdBox(c - vec3(0, .11, 0), vec3(.005, .075, .005)); if (d < res.x) res = vec3(d*.83, M_WOOD, 1.);
  c = p - vec3(0, .172, -.150); c.x -= .28*clamp(floor(c.x/.28 + .5), -1., 1.); d = length(c) - .011; if (d < res.x) res = vec3(d*.83, M_LAMP, 0.);
  for (int i = 0; i < 4; i++){ own(res, O_PERSON, float(i)); float f = float(i); c = p - vec3(-.50 + .31*f, .042, -.150 + .02*sin(f*4.)); d = sdCapsule(c, vec3(0, .012, 0), vec3(0, .050, 0), .012, .009); if (d < res.x) res = vec3(d*.83, M_CLOTH, f); d = length(c - vec3(0, .072, 0)) - .010; if (d < res.x) res = vec3(d*.83, M_SKIN, 0.); }
}
void crossing(inout vec3 res, vec3 q){
  own(res, O_LEVEL_CROSSING, 0.);
  if (gLine < .5) return;
  vec3 l = onLine(q, GATE); float b = length(l - vec3(0, .08, 0)) - .44; if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float d = sdBox(l - vec3(0, -.010, 0), vec3(.085, .007, .075)); d = max(d, .008 - abs(abs(l.z) - .034)); if (d < res.x) res = vec3(d*.83, M_WOOD, 0.);
  vec3 v = l; if (v.z < 0.) v.xz = -v.xz; v -= vec3(.115, -.03, .125); d = sdCapsule(v, vec3(0), vec3(0, .10, 0), .008, .007); if (d < res.x) res = vec3(d*.83, M_WOOD, 1.);
  float a = 1.45*(1. - gGate); d = sdCapsule(v - vec3(0, .085, 0), vec3(0), .22*vec3(-cos(a), sin(a), 0), .005, .004); if (d < res.x) res = vec3(d*.83, M_CAR, 3.);
  d = length(v - vec3(0, .115, 0)) - .010; if (d < res.x) res = vec3(d*.83, M_LAMP, 1.);
  own(res, O_CAR, 0.); vec3 c = l - vec3(-.035, -.03, -.30); d = min(sdBox(c - vec3(0, .030, 0), vec3(.030, .014, .062)) - .006, sdBox(c - vec3(0, .056, -.008), vec3(.024, .014, .032)) - .006); if (d < res.x) res = vec3(d*.83, M_CAR, c.y > .052 && c.y < .068 ? 1. : 0.);
  d = length(vec3(max(abs(abs(c.x) - .030) - .004, 0.), c.y - .014, abs(c.z) - .038)) - .013; if (d < res.x) res = vec3(d*.83, M_WHEEL, 0.);
}
void balloon(inout vec3 res, vec3 q){
  own(res, O_BALLOON, 0.);
  float z = gBall.w; if (z < .02) return; vec3 l = q - gBall.xyz; float b = length(l - vec3(0, -.05, 0)) - .32; if (b > min(.10, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  l /= z; float d = smin(length(l - vec3(0, .02, 0)) - .195, max(length(l.xz) - .055 - .55*max(l.y + .20, 0.), abs(l.y + .13) - .075), .05)*.86*z; if (d < res.x) res = vec3(d, M_BALLOON, 0.);
  d = sdBox(l - vec3(0, -.300, 0), vec3(.026, .020, .026)) - .004; d = min(d, sdCapsule(vec3(abs(l.x), l.y, abs(l.z)), vec3(.026, -.285, .026), vec3(.040, -.20, .036), .0025, .0025)); d *= z; if (d < res.x) res = vec3(d, M_WOOD, 0.);
}
// Pines, one per cell. They stay .012 inside, so the wall plus that gap bounds all others.
bool woods(vec2 m, float k){ return noise(m*1.5 + 7.)*.75 + .25*k > .47 || ground(m) > .62; }
void forest(inout vec3 res, vec3 q){
  float b = q.y - 1.62; if (b > min(.07, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float open_ = 1.12 - .10 - length(q.xz - vec2(-.15, .92)); if (open_ > .07){ if (open_ < res.x && gFree < .5) res = vec3(open_, 0., 0.); return; }     // no trees in the valley
  float g0 = (q.y - gGround - .36)*.48; if (g0 > min(.07, res.x)){ if (g0 < res.x) res = vec3(g0, 0., 0.); return; }
  vec2 c = floor(q.xz/PINE_C), r2 = h22(c + 19.), m = (c + .5 + (r2 - .5)*.14)*PINE_C, e = abs(q.xz - (c + .5)*PINE_C); own(res, O_TREE, c.x + 257.*c.y); float wall = .5*PINE_C - max(e.x, e.y) + .012; if (wall < res.x && gFree < .5) res = vec3(wall, 0., 0.);
  float k = h21(c + 5.), r = length(m); if (k > .90 || r > 2.98 || abs(r - TR) < .24 || bank(m) < .42 || !woods(m, k)) return;
  if (length(m - vec2(-.15, .92)) < 1.12 || m.y > 1.25 && abs(m.x) < 1.15 && r < TR || abs(wrapA(atan(m.y, m.x) - GATE))*r < .20 && r > 1.2) return;
  float h = ground(m); if (h > 1.12 + .15*k) return;
  float z = (.62 + .38*r2.x)*(.45 + .55*smoothstep(0., 1., gAge)); vec3 l = (q - vec3(m.x, h - .01, m.y))/z; l.x += gWind*l.y*4.;
  float d = sdCapsule(l, vec3(0), vec3(0, .08, 0), .011, .010)*z; if (d < res.x) res = vec3(d, M_TRUNK, k);
  float rr = length(l.xz), wob = .006*sin(atan(l.z, l.x)*7. + k*20.); d = 1e3;
  for (int i = 0; i < 3; i++){ float f = float(i), y = l.y - .055 - .085*f; d = min(d, max(dot(vec2(rr + wob - .068 + .014*f, y), vec2(.862, .507)), -y)); }
  d = (d - .003)*.88*z; if (d < res.x) res = vec3(d, M_PINE, k);
}
void sheep(inout vec3 res, vec3 q){
  float on = 1. - smoothstep(.0, .5, gSnow); if (on < .02) return;
  float b = length(max(vec2(length(q.xz - vec2(1.30, .92)) - .42, q.y - .50), 0.)); if (b > min(.05, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  for (int i = 0; i < 6; i++){ own(res, O_SHEEP, float(i));
    float f = float(i), a = f*2.4 + .15*sin(gT*.11 + f); vec2 c = vec2(1.30, .92) + (.12 + .045*f)*vec2(cos(a), sin(a)); vec3 l = (q - vec3(c.x, ground(c), c.y))/on; b = length(l) - .075; if (b > min(.03, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    a = f*5.; l.xz = vec2(cos(a)*l.x - sin(a)*l.z, sin(a)*l.x + cos(a)*l.z); float d = (length((l - vec3(0, .034, 0))*vec3(1.15, 1.1, .85)) - .023)*.85*on; if (d < res.x) res = vec3(d, M_SHEEP, 0.);
    d = min(length(l - vec3(0, .024 + .012*sin(gT*.5 + f*2.), .032)) - .009, sdCapsule(vec3(abs(l.x) - .010, l.y, abs(l.z) - .013), vec3(0), vec3(0, .02, 0), .003, .003))*on; if (d < res.x) res = vec3(d, M_SHEEP, 1.);
  }
}
void clouds(inout vec3 res, vec3 p){
  for (int i = 0; i < 2; i++){ own(res, O_CLOUD, float(i));
    float f = float(i), a = gT*.045 + f*2.7 + 1.9, z = .62 + .38*gRain - .12*f;
    vec3 q = p - vec3(1.78*cos(a), 2.12, 1.78*sin(a));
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
vec3 seaMap(vec3 p, vec3 q){                     // all that a ray under water can meet
  vec3 res = vec3(sdCyl(p - vec3(0, -.64, 0), 3.28, .14, .035), M_PLINTH, 0.);
  // ground() is never steeper than 1.95, hence 1/sqrt(1 + 1.95^2).
  gGround = ground(q.xz); float d = sdCyl(p - vec3(0, gGround - 1.05, 0), SEA_R, 1.05, .01)*.45, a = atan(q.z, q.x);
  float r = length(q.xz), hole = q.y > TY + .10 ? length(vec2(r - TR, q.y - TY - .10)) - .115 : max(abs(r - TR) - .115, TY - .045 - q.y);
  hole = max(hole, max(TUN_A - .2 - a, a - TUN_B - .2)*1.6); d = max(d, -hole);
  if (d < res.x) res = vec3(d, M_LAND, 0.);
  own(res, 0., 0.);
  viaduct(res, q);
  own(res, 0., 0.);                             // the water comes next
  return res;
}
vec3 map(vec3 p){
  vec3 q = loc(p), res = seaMap(p, q);
  if (gSea > .5){
    float d = max(sdCyl(p - vec3(0, seaH(q.xz) - .20, 0), SEA_R - .004, .20, .010)*.95, (bank(q.xz) - .42)*.9);
    if (d < res.x) res = vec3(d, M_WATER, 0.);
  }
  own(res, 0., 0.);                             // the ground ends here
  track(res, q);
  portals(res, q);
  train(res, q);
  village(res, q);
  crossing(res, q);
  forest(res, q);
  sheep(res, q);
  float b = p.y - 1.10;                          // balloon and clouds live above this
  if (-b > min(.15, res.x)){ if (-b < res.x) res = vec3(-b, 0., 0.); }
  else { balloon(res, q); clouds(res, p); }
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
  vec3 day = mix(vec3(.74, .77, .76), vec3(.30, .54, .74), smoothstep(-.25, .45, rd.y));
  day = mix(day, vec3(.56, .61, .66), .75*max(gRain, gSnow));
  vec3 dusk = mix(vec3(1., .48, .26), vec3(.38, .28, .46), smoothstep(-.2, .35, rd.y));
  vec3 night = mix(vec3(.045, .060, .115), vec3(.013, .020, .055), smoothstep(-.2, .4, rd.y));
  vec3 c = mix(day, dusk, smoothstep(0., .45, gNight));
  return mix(c, night, smoothstep(.45, 1., gNight));
}
vec3 skyLight(){ return mix(vec3(.40, .50, .60), vec3(.075, .10, .20), gNight); }
float lampsOn(){ return smoothstep(.25, .75, gNight); }
vec3 railPos(float a, float y, float z){ return vec3((TR + z)*cos(a), TY + y, (TR + z)*sin(a)); }

struct Surf { vec3 col, glow; float spec, gloss; };
void landColor(vec3 p, vec3 n, vec3 q, inout Surf s){
  float nz = noise(q.xz*9.)*.6 + noise(q.xz*37.)*.4, r = length(q.xz), h = ground(q.xz), a = atan(q.z, q.x);
  if (r > SEA_R - .02 && n.y < .6){                                                          // cut edge, folded layers
    float y = h - p.y, k = p.y*17. + 2.2*sin(a*3.) + .8*noise(vec2(a*6., p.y*5.)), l = h11(floor(k) + 2.); vec3 c = mix(vec3(.27, .245, .22), vec3(.46, .41, .34), l)*(.8 + .35*noise(vec2(a*24., p.y*40.)));
    s.col = mix(vec3(.17, .115, .070), c, smoothstep(.05, .10, y)); return;
  }
  if (h - p.y > .012 && abs(r - TR) < .14){ s.col = vec3(.16, .13, .11)*(.7 + .5*noise(vec2(a*60., p.y*40.))); return; }              // tunnel wall
  vec3 grass = mix(vec3(.080, .150, .038), vec3(.165, .225, .065), nz)*(.8 + .4*noise(q.xz*60.)); grass = mix(grass, vec3(.30, .25, .10)*(.8 + .4*nz), .55*pulse(gS, .58, .72, 1.00, 1.09));
  vec2 g = q.xz*21., c = floor(g); float hh = h21(c); vec3 bloom = hh < .3 ? vec3(.92, .80, .12) : hh < .6 ? vec3(.92, .90, .92) : vec3(.55, .30, .78);
  grass = mix(grass, bloom, smoothstep(.30, .18, length(fract(g) - .3 - .4*h22(c + 5.)))*step(.45, h21(c + 9.))*pulse(gS, .07, .12, .24, .32)*smoothstep(.75, .4, p.y)*smoothstep(.4, .6, noise(q.xz*2.2)));
  vec3 rock = mix(vec3(.20, .195, .20), vec3(.42, .39, .36), noise(vec2(p.y*27. + nz, q.x*3. + q.z*2.)))*(.7 + .5*nz);
  vec3 col = mix(rock, grass, smoothstep(.62, .80, n.y + .2*(nz - .5))*smoothstep(1.15, .75, p.y + .3*(nz - .5)));
  col = mix(col, vec3(.86, .90, .96), pulse(gS, .55, .72, 1.05, 1.30)*smoothstep(1.02, 1.22, p.y + .3*(n.y - .7) + .16*(nz - .5)));
  float bed = abs(r - TR); col = mix(col, vec3(.33, .31, .29)*(.5 + .9*noise(q.xz*70.)), smoothstep(.135, .105, bed + .02*nz)*smoothstep(.0, .02, gLine)*step(abs(p.y - TY + .045), .02));
  float w = min(abs(wrapA(a - GATE))*r + step(r, .95)*9., 9.); w = min(w, abs(length(q.xz - vec2(-.30, .74)) - .30)); w = min(w, max(abs(q.z - 1.52 + .12*q.x), abs(q.x) - 1.05)); w = min(w, max(abs(q.x + .28*q.z - .10), abs(q.z - 1.28) - .28));
  col = mix(col, vec3(.42, .37, .29)*(.8 + .4*nz), smoothstep(.055, .035, w + .01*nz)*smoothstep(.3, .45, gAge)*step(.2, p.y)*step(p.y, .6));
  col = mix(col, vec3(.36, .34, .31)*(.55 + .8*noise(q.xz*26.)), smoothstep(.12, .05, p.y - LEVEL));
  s.col = col*mix(.55, 1., smoothstep(.0, .035, p.y - LEVEL)); s.spec = .2*gRain; s.gloss = 30.;
}

vec3 paint(float k){ return k < .5 ? vec3(.62, .13, .08) : k < 1.5 ? vec3(.12, .28, .50) : k < 2.5 ? vec3(.85, .62, .14) : k < 3.5 ? vec3(.16, .38, .22) : k < 4.5 ? vec3(.80, .76, .66) : vec3(.55, .32, .16); }
Surf surface(vec4 hit, vec3 p, vec3 n){
  float m = hit.y, id = hit.z, snowy = 1.; vec3 q = loc(p), ln = loc(n);
  Surf s = Surf(vec3(.5), vec3(0), .03, 12.);
  if (m == M_LAND) landColor(p, n, q, s);
  else if (m == M_RAIL){ s.col = vec3(.36, .33, .31); s.spec = .9; s.gloss = 60.; snowy = .0; }
  else if (m == M_TIE){ s.col = vec3(.20, .13, .085)*(.7 + .5*h11(id*30.)); snowy = .35; }
  else if (m == M_STONE){
    vec2 g = vec2((abs(ln.y) > .6 ? q.x : atan(q.z, q.x)*TR + (id > 1.5 ? q.x : 0.))*20., q.y*24.), f; g.x += .5*mod(floor(g.y), 2.); f = abs(fract(g) - .5);
    s.col = (id < 2.5 ? vec3(.46, .41, .34) : vec3(.50, .48, .45))*(.70 + .45*h21(floor(g)))*(1. - .4*smoothstep(.38, .49, max(f.x, f.y)));
    if (id > 2.5 && ln.y > .6 && length(q.xz) > 2.185) s.col = vec3(.86, .80, .60);
  }
  else if (m == M_LOCO){ s.col = id > .5 ? vec3(.035) : vec3(.035, .16, .075); vec3 l = onLine(q, gHead); if (id < .5){ if (l.x > .092 && l.y > .045) s.col = vec3(.03); if (abs(l.x + .02) < .003 || abs(l.x - .05) < .003) s.col = vec3(.75, .50, .14); if (l.y < .045) s.col = vec3(.55, .06, .035); if (l.x < -.055 && l.x > -.118 && abs(l.z) > .036 && l.y > .095){ s.col = vec3(.05); s.glow = vec3(1., .42, .10)*1.4*(.4 + .6*lampsOn()); } } s.spec = .5; s.gloss = 40.; snowy = .0; }
  else if (m == M_BRASS){ s.col = vec3(.80, .56, .18); s.spec = .9; s.gloss = 50.; if (id > .5) s.glow = vec3(1., .86, .56)*(.6 + 5.*lampsOn()); snowy = 0.; }
  else if (m == M_WHEEL){ s.col = id > .5 ? vec3(.025) : vec3(.06, .055, .055); s.spec = .4; s.gloss = 20.; snowy = 0.; }
  else if (m == M_COACH){
    vec3 l = onLine(q, gHead - id*CAR_L/TR); s.col = l.y > .078 ? vec3(.82, .74, .56) : vec3(.42, .045, .040); if (abs(l.y - .078) < .003) s.col = vec3(.75, .50, .14); float x = abs(fract(l.x/.052) - .5)*.052; if (abs(l.z) > .036 && x < .0185 && abs(l.y - .100) < .0135 && abs(l.x) < .150){ s.col = vec3(.05, .07, .09); s.glow = vec3(1., .66, .30)*2.6*lampsOn(); s.spec = .6; }
    s.gloss = 40.; s.spec = max(s.spec, .25); snowy = 0.;
  }
  else if (m == M_WALL){
    int i = int(id); vec3 l, b; float c = 1., k = 0.;
    if (i < 6){ vec3 H = HOUSES[i]; l = q - vec3(H.x, ground(H.xy) - .02, H.y); c = cos(H.z); k = sin(H.z); b = houseSize(id); }
    else if (i == 7){ l = q - vec3(0, TY - .04, 1.80); b = vec3(.24, .15, .095); } else { l = q - vec3(CHURCH.x, ground(CHURCH) - .02, CHURCH.y); c = .92; k = .39; b = vec3(.14, .15, .075); }
    l.xz = vec2(c*l.x - k*l.z, k*l.x + c*l.z); vec3 f = vec3(c*ln.x - k*ln.z, ln.y, k*ln.x + c*ln.z); bool end = abs(f.x) > .6; float u = end ? l.z : l.x;
    s.col = i == 7 ? vec3(.74, .52, .28) : i == 8 ? vec3(.84, .82, .76) : l.y < b.y*.52 ? vec3(.80, .77, .70) : vec3(.36, .22, .12)*(.8 + .3*step(.5, fract(l.y*52.)));
    vec3 trim = vec3(.88, .86, .80), dark = vec3(.05, .07, .09); float seed = id*3., glow = 0.;
    if (i == 8){                                             // church: round-headed windows, a door and a belfry in the tower
      bool tower = l.x < -.082; vec2 w; float R = .011, H = .030;
      if (tower){ w = vec2(end ? l.z : l.x + .13, l.y - .255); if (end && l.y < .16){ w.y = l.y - .060; R = .019; H = .040; } }
      else if (end) w = vec2(l.z, l.y - .125); else { w = vec2(l.x - .05 - .070*clamp(floor((l.x - .05)/.070 + .5), -1., 1.), l.y - .085); }
      float pane = max(length(vec2(w.x, max(w.y - H*.5, 0.))) - R, -w.y - H*.5);
      if (pane < .005 && (tower || f.x > -.6)){ bool door = tower && l.y < .16; s.col = pane > 0. ? vec3(.62, .59, .52) : door ? vec3(.22, .12, .06) : dark; if (pane < 0. && !door && !tower) glow = 1.; }
    } else {                                                 // as many whole windows as the wall has room for, in two rows
      float wide = end ? b.z : b.x, n = floor((2.*wide - .024)/.066), k = clamp(floor(u/.066 + .5*n), 0., n - 1.), x = u - (k + .5 - .5*n)*.066;
      bool high = l.y > .5*(b.y + .024), door = !high && !end && f.z > 0. && k == floor(.5*n); vec2 w = abs(vec2(x, l.y - (high ? b.y - .028 : .052))); float pane = max(w.x - .013, w.y - .016);
      if (door) pane = max(w.x - .014, l.y - .070);
      if (l.y > b.y){ pane = end ? max(abs(u) - .010, abs(l.y - b.y - .020) - .011) : 1.; w.x = 1.; k = 9.; }      // one in the gable
      if (pane < .004) s.col = pane > 0. ? trim : door ? vec3(.20, .12, .07) : dark;
      else if (!door && w.x < .027 && w.y < .018) s.col = i == 7 ? vec3(.10, .20, .16) : mix(vec3(.10, .24, .13), vec3(.42, .07, .05), step(.5, h11(id + 8.)));      // shutters
      if (pane < 0. && !door) glow = step(.30, h21(vec2(k + (high ? 20. : 0.) + (end ? 40. : 0.), 3. + sign(end ? f.x : f.z)) + seed));
    }
    s.glow = vec3(1., .58, .22)*2.2*lampsOn()*glow;
  }
  else if (m == M_ROOF){ s.col = id > 8.5 ? vec3(.13, .20, .20) : id > 6.5 ? vec3(.24, .25, .27) : id < 6. ? mix(vec3(.36, .13, .075), vec3(.25, .16, .11), h11(id + 3.)) : vec3(.3); s.col *= .72 + .4*step(.35, fract(q.y*46.)); s.spec = .2*gRain; if (id == 7. && length(q.xz) > 2.24) snowy = .3; }
  else if (m == M_WOOD) s.col = (id > .5 ? vec3(.10, .20, .16) : vec3(.36, .24, .14))*(.7 + .6*noise(q.xz*36.));
  else if (m == M_PINE){ bool larch = id > .56; s.col = mix(vec3(.040, .115, .050), vec3(.11, .20, .07), noise(q.xz*40. + q.y*33.)); if (larch) s.col = mix(s.col*vec3(1.7, 1.5, 1.), mix(vec3(.62, .30, .035), vec3(.80, .50, .07), noise(q.xz*33. + q.y*20.)), gGold); }
  else if (m == M_TRUNK) s.col = vec3(.20, .13, .09);
  else if (m == M_LAMP){ s.col = vec3(.85, .78, .62); s.glow = id < .5 ? vec3(1., .68, .32)*3.*lampsOn() : vec3(1., .05, .02)*4.*gGate*step(.5, fract(gT*1.4)); snowy = 0.; }
  else if (m == M_BALLOON){ vec3 l = q - gBall.xyz; float a = atan(l.z, l.x)/TAU*12.; s.col = mod(floor(a), 3.) < 1. ? vec3(.86, .10, .06) : mod(floor(a), 3.) < 2. ? vec3(.96, .72, .10) : vec3(.92, .90, .84); s.col = mix(s.col, vec3(.08, .22, .48), step(abs(l.y - .01), .035)); s.glow = s.col*vec3(1., .6, .3)*.35*pow(max(sin(gT*.7), 0.), 8.); snowy = 0.; }
  else if (m == M_CLOUD){ s.col = mix(vec3(.94), vec3(.33, .36, .41), max(gRain, .4*gFall)); snowy = 0.; }
  else if (m == M_SHEEP){ s.col = id > .5 ? vec3(.07, .06, .055) : vec3(.84, .81, .74); snowy = 0.; }
  else if (m == M_CAR){ s.col = id > 2.5 ? (fract((q.x - q.z)*13.) < .5 ? vec3(.85, .06, .04) : vec3(.90)) : id > .5 ? vec3(.05, .07, .09) : vec3(.10, .30, .55); s.spec = .4; s.gloss = 40.; snowy = .4; }
  else if (m == M_SKIN){ s.col = vec3(.62, .42, .30); snowy = 0.; }
  else if (m == M_CLOTH){ s.col = paint(id)*.8; snowy = 0.; }
  else if (m == M_PLINTH){
    float a = atan(p.z, p.x), brass = smoothstep(.022, .018, abs(p.y + .60))*step(3.2, length(p.xz));
    s.col = mix(vec3(.040, .065, .050)*(.65 + .7*noise(vec2(a*5., p.y*60.))), vec3(.62, .40, .14), brass); s.spec = mix(.25, .9, brass); s.gloss = 40.; snowy = 0.;
  }
  float M = snowy*smoothstep(.30, .75, n.y)*smoothstep(0., .35, gSnow*1.35 - noise(q.xz*6. + 3.)*.7 - noise(q.xz*21.)*.3)*smoothstep(.01, .05, p.y - LEVEL);
  if (m == M_LAND && length(q.xz) > TR - .115 && length(q.xz) < TR + .115) M *= .35*gRun + 1. - gRun;                    // the train keeps the line clear
  s.col = mix(s.col, vec3(.86, .90, .96), M); s.glow *= 1. - M;
  return s;
}

// Headlight, carriage windows, station, church square. No shadow rays.
vec3 localLight(vec3 p, vec3 n){
  float on = lampsOn(); vec3 lit = vec3(0); if (on < .01) return lit; vec3 q = loc(p), m = loc(n);
  for (int i = 0; i < 8; i++){
    vec3 c, tone = vec3(1., .60, .27); float w;
    if (i < 3){ c = railPos(1.571 + (float(i) - 1.)*.12, .165, -.150); w = .030*built(.4, .46); }
    else if (i == 3){ c = railPos(gHead + .24, .09, 0.); w = .075*gRun; tone = vec3(1., .84, .58); }
    else if (i < 6){ c = railPos(gHead - (float(i) - 3.)*1.9*CAR_L/TR, .10, 0.); w = .016*gRun; }
    else if (i == 6){ c = vec3(-.30, .62, .74); w = .055*built(.5, .7); } else { c = vec3(.62, .55, 1.22); w = .030*built(.6, .7); }
    vec3 d = c - q; float k = dot(d, d); lit += tone*on*w*(.3 + .7*max(dot(m, d)*inversesqrt(k), 0.))/(k + .022);
  }
  return lit;
}

vec3 shadeSolid(vec3 rd, vec4 hit, vec3 p, vec3 n){
  Surf s = surface(hit, p, n); bool cloud = hit.y == M_CLOUD;
  float ndl = dot(n, gL); ndl = cloud ? .5 + .5*ndl : max(ndl, 0.);
  float sh = cloud ? 1. : ndl > 0. && dot(gLCol, vec3(1)) > .01 ? shadow(p + n*.006, gL) : 0.;
  float ao = cloud ? .75 + .25*n.y : occlusion(p, n);
  if (hit.y == M_BALLOON) ndl = max(ndl, .35);
  vec3 lit = gLCol*ndl*sh + skyLight()*(.65 + .35*n.y)*ao*.95 + gLCol*.12*max(.4 - .5*n.y, 0.)*ao + localLight(p, n)*ao;
  return s.col*lit + gLCol*s.spec*pow(max(dot(n, normalize(gL - rd)), 0.), s.gloss)*sh + s.glow;
}

// The march and normal for refracted rays. Sharing map() here cost 20 ms a frame.
vec4 marchSea(vec3 ro, vec3 rd, float far){
  float t = .002; vec3 h = vec3(1., 0., 0.);
  for (int i = 0; i < WATER_STEPS && t < far; i++){
    vec3 p = ro + rd*t; h = seaMap(p, loc(p));
    if (h.x < .0012 && h.y > 0.) return vec4(t, h.yz, 0.);
    t += max(h.x*STEP_SCALE, .0008);
  }
  return vec4(-1.);
}
vec3 seaNormal(vec3 p){
  vec3 n = vec3(0);
  for (int i = 0; i < 4; i++){
    vec3 e = vec3((i + 3 >> 1) & 1, i >> 1 & 1, i & 1)*2. - 1., x = p + e*.003;
    n += e*seaMap(x, loc(x)).x;
  }
  return normalize(n + 1e-7);
}

// The river: bed through it, sky on top, white water around the piers and over the shallows.
vec3 shadeWater(vec3 rd, vec3 p, out vec3 n){
  vec3 q0 = loc(p); float level = seaH(q0.xz), e = .008; bool top = p.y > level - .012;
  if (top){ vec2 w = q0.xz*vec2(22., 30.); n = normalize(wor(vec3(level - seaH(q0.xz + vec2(e, 0)), e, level - seaH(q0.xz + vec2(0, e)))/e + .07*vec3(sin(w.x + .6*w.y - gT*4.) + sin(w.y*1.3 - w.x*.6 - gT*2.3), 0, cos(w.y - .5*w.x + gT*2.)))); }
  else n = normalize(vec3(p.x, 0, p.z));
  if (dot(n, rd) > -.02) n = normalize(n - rd*(dot(n, rd) + .02));
  float sh = dot(gLCol, vec3(1)) > .01 ? shadow(p + vec3(0, .01, 0) + n*.01, gL) : 0.;
  vec3 sun = gLCol*sh*max(gL.y, 0.), amb = skyLight(), lamp = localLight(p, vec3(0, 1, 0)), deep = vec3(.020, .125, .130)*(sun*1.1 + amb*1.5 + .5*lamp), rf = refract(rd, n, 1./1.33), q = p - n*.010, back = deep;
  vec4 h = marchSea(q, rf, .9); float run = h.x > 0. ? h.x : .9; if (h.x > 0.){ vec3 x = q + rf*h.x, m = seaNormal(x); Surf s = surface(h, x, m); back = s.col*(sun*(.4 + .6*max(dot(m, gL), 0.)) + amb*(.60 + .3*m.y) + .5*lamp); }
  vec3 through = exp(-run*vec3(5., 1.5, 1.3)), col = back*through + deep*(1. - through);
  col = mix(col, backdrop(reflect(rd, n)), (.03 + .97*pow(1. - max(dot(n, -rd), 0.), 5.))*(top ? .9 : .5)) + gLCol*sh*pow(max(dot(n, normalize(gL - rd)), 0.), 200.);
  if (top){
    vec2 u = vec2(q0.x*7. - gT*1.1, (q0.z - river(q0.x))*26.); float nz = noise(u)*.6 + noise(u*vec2(2.3, 1.9) - vec2(gT*1.3, 0))*.4; vec3 solid = seaMap(p, q0);
    float foam = max(solid.y > 0. ? smoothstep(.040, .008, solid.x + .04*(nz - .4)) : 0., smoothstep(.62, .78, nz)*(.35 + .65*smoothstep(1.0, .2, q0.x))); col = mix(col, vec3(.88, .92, .94)*(sun + amb + lamp), min(foam, 1.)*.85);
  }
  return col;
}

vec3 table(vec3 p, vec3 rd, float t){
  float r = length(p.xz), plank = floor(p.x*.55), g = noise(vec2(p.x*9., p.z*.7 + plank*7.))*.6 + noise(vec2(p.x*34., p.z*1.6))*.4;
  vec3 c = mix(vec3(.110, .082, .058), vec3(.29, .215, .15), g)*(.85 + .3*h11(plank + 40.));   // pine boards
  c *= .55 + .45*smoothstep(0., .018, .5 - abs(fract(p.x*.55) - .5));
  float sh = r < 9. ? shadow(p + vec3(0, .002, 0), gL) : 1.;
  float ao = 1. - .7*exp(-3.2*max(r - 3.28, 0.));
  vec3 col = c*(gLCol*max(gL.y, 0.)*sh + skyLight()*ao + localLight(p, vec3(0, 1, 0))*smoothstep(3.2, 3.8, r));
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

// Smoke and steam: soft balls that stay where the engine left them, rise and thin out.
vec3 smoke(vec3 col, vec3 ro, vec3 rd, float tHit){
  if (gRun < .01) return col; vec3 tone = gLCol*.58 + skyLight()*1.05;
  for (int i = 0; i < 20; i++){
    vec4 c; float w;
    if (i < 14){ c = gPuff[13 - i]; if (c.w < 0.) continue; w = .85*(.40 + .60*gSpeed)*smoothstep(0., .05, c.w)*pow(1. - c.w, 1.6); c.w = .030 + .17*sqrt(c.w); }
    else { float f = float(i), k = fract(gT*.9 + f*.37); vec3 b = railPos(gHead + .05, .03 + .05*k, (f < 16.5 ? 1. : -1.)*(.05 + .12*k)); c = vec4(b, .02 + .05*k); w = .5*(1. - k)*smoothstep(.9, .1, gSpeed); if (b.y < 0.) continue; }
    vec3 d = wor(c.xyz) - ro; float t = dot(d, rd), s = c.w; if (t < 0. || t > tHit + s) continue;
    float e = dot(d, d) - t*t; vec3 up = d - rd*t; float lit = .72 + .30*clamp(-up.y/s, -1., 1.);
    col = mix(col, tone*lit + localLight(ro + rd*t, vec3(0, 1, 0))*.25, w*exp(-e/(s*s)*2.0)*smoothstep(-s, s, tHit - t));
  }
  return col;
}
vec3 glows(vec3 col, vec3 ro, vec3 rd, float tHit){
  float on = lampsOn(); if (on < .01) return col;
  for (int i = 0; i < 4; i++){ vec3 d = wor(i < 3 ? railPos(1.571 + (float(i) - 1.)*.1217, .172, -.150) : railPos(gHead + .070, .100, 0.)) - ro; float t = dot(d, rd); if (t < tHit + .03) col += (i < 3 ? vec3(1., .60, .26)*.0005*built(.4, .46) : vec3(1., .85, .6)*.0014*gRun)*on/(dot(d, d) - t*t + .0025); }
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
      int k = int(a.x*6.99); float f = gHead - a.y*2.*TR*.36;
      vec3 c = k < 2 ? railPos(f, .08, 0.) : k == 2 ? railPos(GATE, .05, 0.) : k == 3 ? railPos(mix(VIA_A, VIA_B, a.y), -.2, 0.) : k == 4 ? gBall.xyz : k == 5 ? vec3(HOUSES[int(a.y*5.99)].x, .45, HOUSES[int(a.y*5.99)].y) : vec3((a.y - .5)*1.6, .48, 1.95);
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
    col = glows(col, ro, rd, tHit);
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
