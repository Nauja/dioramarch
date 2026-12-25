// Dioramarch, third scene: a saga of two kingdoms, told by one 4D distance field.
// Same clock, camera and views as the other scenes, and a complete Shadertoy file.
//
// Here `age` counts ages of history, not years. Each age lasts about a century and
// is shown as one symbolic year, so its battle comes in late summer:
//   0 landing   1 first raid   2 revenge   3 battle of the valley
//   4 siege     5 black winter 6 cannons   7 union
// West (blue) stands at +T, East (red) at -T. Everything below follows from `age`.

#define PI 3.14159265
#define TAU 6.2831853

// The host splits a frame into passes: 0 clock, 1 cone, 2 trace, 3 shade.
// Shadertoy does everything in one: 4.
#ifdef DIORAMARCH_HOST
  #define VIEW uView
#else
  #define PASS 4
  #define VIEW 0            // 0 beauty, 1 steps, 2 normals, 3 materials, 4 safety
  #define YEAR_SECONDS 45.0
  #define DAY_SECONDS  30.0
#endif

#define MAX_STEPS   170
#define SHADOW_STEPS 32
#define WATER_STEPS  36
#define STEP_SCALE  0.95

#define M_LAND    1.
#define M_WATER   2.
#define M_WOOD    3.
#define M_STONE   4.
#define M_ROOF    5.
#define M_PINE    6.
#define M_SOLDIER 7.
#define M_STEEL   8.
#define M_FLAG    9.
#define M_HULL   10.
#define M_PLINTH 11.
#define M_SAIL   12.
#define M_SHOT   13.
#define M_RAVEN  14.
#define M_HUT    15.
#define M_CLOUD  16.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_HOUSE      1.
#define O_TOWN_WALL  2.
#define O_GREAT_HALL 3.
#define O_KEEP       4.
#define O_BANNER     5.
#define O_CHURCH     6.
#define O_SOLDIER    7.
#define O_TREBUCHET  8.
#define O_CANNON     9.
#define O_ARROW      10.
#define O_SHIP       11.
#define O_TREE       12.
#define O_RAVEN      13.
#define O_CLOUD      14.

// ---- Layout ----------------------------------------------------------------
// a runs along D, from the mountains to the fjord mouth; b along T, East to West.
const vec2  D = vec2(.58104, .81388), T = vec2(-.81388, .58104);
const float SEA_R   = 3.1;
const float TABLE_Y = -0.78;
const float BOUND_R = 3.35;
const float BOUND_Y = 2.15;
const float FORT_B  = 1.75, FORT_A = .25, FORT_Y = .40;
const float FIELD_A = -.12;                      // middle of the battlefield
const float RANK    = .09;                       // spacing of soldiers
const float FOOT    = -.34;                      // no mountain reaches past this a
const float PINE    = .25;                       // spacing of trees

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
// Distance to the ring |r - c| < h, y < top. Used as a cheap lower bound.
float ringBound(float r, float y, float c, float h, float top){ return length(max(vec2(abs(r - c) - h, y - top), 0.)); }

// ---- Clock: everything below is a pure function of (t, age, day) -----------
float gT, gAge, gS, gHour;
float gSnow, gFall, gRain, gStorm, gNight, gIce, gTide, gSwell, gAurora;
vec3  gL, gLCol;
float gSea;
vec4  gK[2];                                    // West, East: people, palisade, stone wall, keep height
vec4  gM[2];                                    // timber hall, keep damage, wall damage, burning
vec4  gArmy[2];                                 // b, share standing, fighting, on the field
vec4  gShot[6], gShotV[6];                      // position, size; direction
vec4  gFire[6];                                 // position, strength (negative: smoke only)
vec4  gShip[3];                                 // a, b, height, scale
float gTreb, gGuns, gUnion, gWoods;
vec3  gLook;                                    // where the story is happening

// A window on the line of history (pulse() is its circular cousin).
float span(float x, float a, float b, float c, float d){ return smoothstep(a, b, x)*(1. - smoothstep(c, d, x)); }
// A value per age, changing while that age's battle is fought.
float era(float v[9]){
  float a = clamp(gAge, 0., 7.999); int i = int(a);
  return mix(v[i], v[i + 1], smoothstep(.42, .72, fract(a)));
}
float seaH(vec2 p){
  float a = dot(p, vec2(.83, .55)), b = dot(p, vec2(-.35, .94));
  return .010*(1. - .8*gIce)*(.6*sin(4.1*a - 1.3*gT) + .4*sin(7.3*b - 1.9*gT + 1.));
}

// A battle in age n: the armies march to the line b = c, `gap` apart, fight, go home.
void battle(float n, float c, float gap, float west, float east, float lossW, float lossE){
  float x = gAge - n;
  if (x < .18 || x > .86) return;
  float go = span(x, .24, .40, .62, .78), up = span(x, .19, .24, .80, .85), f = span(x, .38, .42, .58, .62);
  float fall = smoothstep(.41, .60, x);
  gArmy[0] = vec4(mix(1.12, c + gap, go), west*(1. - lossW*fall), f, up);
  gArmy[1] = vec4(mix(-1.12, c - gap, go), east*(1. - lossE*fall), f, up);
}

vec3 place(float a, float b, float y){ vec2 p = a*D + b*T; return vec3(p.x, y, p.y); }

void setClock(float t, float age, float day){
  gT = t; gAge = min(age, 7.9999); gS = fract(gAge); gHour = fract(day)*24.;
  float s = gS;
  float grim = span(gAge, 5.02, 5.2, 5.93, 6.06);                       // the winter that did not end
  gSnow  = max(pulse(s, .76, .85, .92, 1.03), grim);
  gFall  = max(pulse(s, .75, .79, .89, .94), .9*grim);
  gRain  = .6*span(gAge, 3.30, 3.36, 3.60, 3.68);
  gStorm = 0.; gTide = 0.; gSwell = .010;
  gIce   = .9*gSnow;

  float len = 12. + 3.5*cos(TAU*(s - .31)), rise = 12. - .5*len, set = 12. + .5*len;
  bool isDay = gHour > rise && gHour < set;
  float a = isDay ? (gHour - rise)/len*PI : mod(gHour - set, 24.)/(24. - len)*PI;
  float up = sin(a), e = isDay ? up : -up;
  gNight = 1. - smoothstep(-.2, .22, e);
  gL = normalize(vec3(cos(a), .12 + up*(isDay ? .95 + .25*cos(TAU*(s - .31)) : .9), .62));
  gLCol = isDay ? mix(vec3(1., .42, .16), vec3(1., .92, .78), smoothstep(.05, .6, up))*1.95*smoothstep(0., .22, up)
                : vec3(.30, .42, .75)*.62*smoothstep(0., .25, up);
  gLCol *= 1. - .5*max(gRain, .4*gFall);
  gAurora = max(pulse(s, .78, .83, .92, .98), grim)*smoothstep(.7, 1., gNight);

  // The two kingdoms.                 0    1    2    3    4    5    6    7   end
  float west = era(float[9](0.,  .50, .90, .45, .95, 1.0, .35, .30, 1.0));
  float east = era(float[9](0.,  .50, .35, .90, 1.0, .50, .30, .25, 1.0));
  float pal = span(gAge, .75, 1.05, 2.70, 2.86), wall = smoothstep(2.80, 3.10, gAge);
  float keep = smoothstep(2.74, 3.12, gAge)*(.42 + .20*smoothstep(3.7, 4.1, gAge));
  float hall = span(gAge, 1.70, 1.95, 2.62, 2.76);
  float guns = smoothstep(6.44, 6.60, gAge);
  float siege = span(gAge, 4.43, 4.56, 5.98, 6.20);
  gK[0] = vec4(west, pal, wall, keep);
  gK[1] = vec4(east, pal, wall, keep);
  float burnE = max(span(gAge, 1.44, 1.50, 1.68, 1.80), max(span(gAge, 4.45, 4.52, 4.68, 4.80), span(gAge, 6.46, 6.52, 6.68, 6.82)));
  float burnW = max(span(gAge, 2.44, 2.50, 2.68, 2.80), span(gAge, 6.48, 6.54, 6.70, 6.84));
  gM[0] = vec4(hall, .55*guns, .6*guns, burnW);
  gM[1] = vec4(hall, max(.62*guns, .42*siege), max(.7*guns, .45*siege), burnE);

  gArmy[0] = vec4(1.12, 0, 0, 0); gArmy[1] = vec4(-1.12, 0, 0, 0);
  battle(1., -.72, .23, .45, .30, .20, .80);     // West raids East
  battle(2.,  .72, .23, .45, .75, .85, .25);     // East takes revenge
  battle(3.,   0., .23, 1.0, 1.0, .65, .65);     // nobody wins the valley
  battle(4., -.52, .30, 1.0, .55, .25, .75);     // West besieges East
  battle(6.,   0., .40, .95, .95, .75, .75);     // gunpowder ruins both
  gTreb  = span(gAge, 4.24, 4.34, 4.66, 4.78);
  gGuns  = span(gAge, 6.24, 6.34, 6.66, 6.78);
  gUnion = smoothstep(7.08, 7.50, gAge);
  gWoods = era(float[9](1., .95, .85, .72, .55, .35, .45, .30, .75));

  for (int i = 0; i < 6; i++){
    float f = float(i), side = mod(f, 2.)*2. - 1., n = floor(gAge);
    float u = fract(t*(n == 4. ? .30 : .55) + f*.37), row = FIELD_A + (f - 2.5)*.15;
    vec3 A = vec3(row, side*.32, .12), B = vec3(row + .05, -side*.35, .10);       // a, b, y
    float arc = .34, on = 0., r = .006;
    if (n == 3.) on = gArmy[0].z;
    if (n == 4.){ on = gArmy[0].z*step(f, 3.5); A = vec3(FIELD_A + side*.33, .30, .42); B = vec3(FORT_A + .1*side, -FORT_B + .25, .72); arc = .75; r = .024; }
    if (n == 6.){ on = gArmy[0].z; A = vec3(FIELD_A + (floor(f*.5) - 1.)*.33, side*.60, .14); B = vec3(FORT_A - .1, -side*(FORT_B - .2), .62); arc = .30; r = .014; }
    vec3 P = mix(A, B, u), V = B - A;
    P.z += arc*4.*u*(1. - u); V.z += arc*4.*(1. - 2.*u);
    gShot[i]  = vec4(place(P.x, P.y, P.z), r*on*smoothstep(0., .05, u)*smoothstep(1., .95, u));
    gShotV[i] = vec4(normalize(place(V.x, V.y, V.z)), n == 3. ? .06 : .004);
  }

  float camp = span(gAge, .10, .18, .80, .95), feast = span(gAge, 7.24, 7.34, 7.62, 7.72);
  gFire[0] = vec4(place(FORT_A + .10,  FORT_B - .28, FORT_Y + .06), burnW);
  gFire[1] = vec4(place(FORT_A - .18,  FORT_B + .22, FORT_Y + .06), .8*burnW);
  gFire[2] = vec4(place(FORT_A + .10, -FORT_B + .28, FORT_Y + .06), burnE);
  gFire[3] = vec4(place(FORT_A - .18, -FORT_B - .22, FORT_Y + .06), .8*burnE);
  gFire[4] = vec4(place(FORT_A,  FORT_B, FORT_Y + .01), .35*camp);
  gFire[5] = vec4(place(FORT_A, -FORT_B, FORT_Y + .01), .35*camp);
  if (feast > 0.) gFire[4] = vec4(place(FIELD_A + .62, 0., .06), .55*feast);
  if (gGuns > 0. && gFire[4].w <= 0.){           // powder smoke along both gun lines
    gFire[4] = vec4(place(FIELD_A,  .55, .10), -gArmy[0].z);
    gFire[5] = vec4(place(FIELD_A, -.55, .10), -gArmy[0].z);
  }

  // Zooming in heads here: (a, b) of the action, eased from age to age.
  vec2 look = vec2(FIELD_A + .1, 0.);
  look = mix(look, vec2(1.1, 0.), span(gAge, -.1, 0., .22, .42));
  look = mix(look, vec2(.10, -1.25), max(span(gAge, 1.20, 1.42, 1.75, 1.95), span(gAge, 4.22, 4.42, 4.75, 4.95)));
  look = mix(look, vec2(.10,  1.25), span(gAge, 2.20, 2.42, 2.75, 2.95));
  look = mix(look, vec2(.20, 1.3*cos((gAge - 5.)*PI)), span(gAge, 5.05, 5.25, 5.80, 6.0));
  gLook = place(look.x, look.y, .28);

  float ships = max(span(gAge, .005, .05, 3.85, 4.10), smoothstep(7.12, 7.30, gAge));
  float in_ = gAge < 5. ? smoothstep(0., .20, gAge) : smoothstep(7.10, 7.36, gAge);
  for (int i = 0; i < 3; i++){
    float f = float(i) - 1.;
    vec2 q = vec2(mix(2.55, 1.72 + .20*abs(f - .2), in_) , f*mix(.42, .34, in_));
    gShip[i] = vec4(q, seaH(q.x*D + q.y*T), ships);
  }
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i == 0) return vec4(gT, gAge, gS, gHour);
  if (i == 1) return vec4(gSnow, gFall, gRain, gStorm);
  if (i == 2) return vec4(gNight, gIce, gTide, gSwell);
  if (i == 3) return vec4(gL, gAurora);
  if (i == 4) return vec4(gLCol, 0.);
  if (i == 5) return vec4(gTreb, gGuns, gUnion, gWoods);
  if (i == 6) return gK[0];
  if (i == 7) return gK[1];
  if (i == 8) return gM[0];
  if (i == 9) return gM[1];
  if (i == 10) return gArmy[0];
  if (i == 11) return gArmy[1];
  if (i == 12) return gShot[0];
  if (i == 13) return gShot[1];
  if (i == 14) return gShot[2];
  if (i == 15) return gShot[3];
  if (i == 16) return gShot[4];
  if (i == 17) return gShot[5];
  if (i == 18) return gShotV[0];
  if (i == 19) return gShotV[1];
  if (i == 20) return gShotV[2];
  if (i == 21) return gShotV[3];
  if (i == 22) return gShotV[4];
  if (i == 23) return gShotV[5];
  if (i == 24) return gFire[0];
  if (i == 25) return gFire[1];
  if (i == 26) return gFire[2];
  if (i == 27) return gFire[3];
  if (i == 28) return gFire[4];
  if (i == 29) return gFire[5];
  if (i == 30) return gShip[0];
  if (i == 31) return gShip[1];
  if (i == 32) return gShip[2];
  if (i == 33) return vec4(gLook, 0.);
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gLook = uClockRow[33].xyz;
  gT = uClockRow[0].x; gAge = uClockRow[0].y; gS = uClockRow[0].z; gHour = uClockRow[0].w;
  gSnow = uClockRow[1].x; gFall = uClockRow[1].y; gRain = uClockRow[1].z; gStorm = uClockRow[1].w;
  gNight = uClockRow[2].x; gIce = uClockRow[2].y; gTide = uClockRow[2].z; gSwell = uClockRow[2].w;
  gL = uClockRow[3].xyz; gAurora = uClockRow[3].w;
  gLCol = uClockRow[4].xyz;
  gTreb = uClockRow[5].x; gGuns = uClockRow[5].y; gUnion = uClockRow[5].z; gWoods = uClockRow[5].w;
  gK[0] = uClockRow[6];
  gK[1] = uClockRow[7];
  gM[0] = uClockRow[8];
  gM[1] = uClockRow[9];
  gArmy[0] = uClockRow[10];
  gArmy[1] = uClockRow[11];
  gShot[0] = uClockRow[12];
  gShot[1] = uClockRow[13];
  gShot[2] = uClockRow[14];
  gShot[3] = uClockRow[15];
  gShot[4] = uClockRow[16];
  gShot[5] = uClockRow[17];
  gShotV[0] = uClockRow[18];
  gShotV[1] = uClockRow[19];
  gShotV[2] = uClockRow[20];
  gShotV[3] = uClockRow[21];
  gShotV[4] = uClockRow[22];
  gShotV[5] = uClockRow[23];
  gFire[0] = uClockRow[24];
  gFire[1] = uClockRow[25];
  gFire[2] = uClockRow[26];
  gFire[3] = uClockRow[27];
  gFire[4] = uClockRow[28];
  gFire[5] = uClockRow[29];
  gShip[0] = uClockRow[30];
  gShip[1] = uClockRow[31];
  gShip[2] = uClockRow[32];
}
#endif
#endif

// ---- Land ------------------------------------------------------------------
float peak(vec2 q, float a, float b, float h){ return h - 1.30*length(q - vec2(a, b)); }
float mountains(vec2 q){
  float m = peak(q, -1.95, .15, 1.72);
  m = max(m, peak(q, -1.75, -1.05, 1.42)); m = max(m, peak(q, -1.85, 1.20, 1.36));
  m = max(m, peak(q, -2.60, -.55, 1.40)); m = max(m, peak(q, -2.45, .85, 1.30));
  m = max(m, peak(q, -1.25, -2.25, 1.02)); m = max(m, peak(q, -1.30, 2.30, .98));
  return m;
}
float terrainAB(vec2 q){                         // q = (a, b)
  float f = length(vec2(q.x - FORT_A, abs(q.y) - FORT_B));
  float h = .05 + .012*sin(4.*q.x)*sin(5.*q.y) + (FORT_Y - .05)*(1. - smoothstep(.58, 1.08, f));
  if (q.x < FOOT){
    float m = mountains(q);
    // Folded sines point their creases up, which reads as ridges; the inner sines bend them.
    vec2 e = q + .10*sin(q.yx*4.3 + vec2(0., 1.7));
    m += smoothstep(-.1, .5, m)*(.16 - .105*abs(sin(4.1*e.x + 2.6*e.y)) - .075*abs(sin(6.7*e.y - 4.4*e.x + 1.)) - .014*abs(sin(17.*e.x + 9.*e.y)));
    h = max(h, m);
  }
  float w = mix(-.30, .66, smoothstep(.45, 1.75, q.x)), c = q.y - .10*sin(2.3*q.x);
  return mix(-.42, h, smoothstep(-.40, .20, sqrt(c*c + .05) - w));
}
vec2 toAB(vec2 p){ return vec2(dot(p, D), dot(p, T)); }
float terrain(vec2 p){ return terrainAB(toAB(p)); }
float snowDepth(vec2 p){ return .022*gSnow; }

// ---- Buildings -------------------------------------------------------------
void put(inout vec3 res, float d, float m, float id){ if (d < res.x) res = vec3(d, m, id); }

// Steep-roofed hut, gable along z. Rises out of the ground with `up`.
void hut(inout vec3 res, vec3 q, vec3 b, float up, float id){
  if (up <= 0.) return;
  q.y += (1. - up)*(b.y*2.6 + .08);
  put(res, sdBox(q - vec3(0, .5*b.y - .03, 0), vec3(b.x, .5*b.y + .03, b.z)), M_HUT, id);
  float A = b.x + .018, H = b.y*1.25, y = q.y - b.y + .008;
  put(res, max(dot(vec2(abs(q.x), y - H - .02*gSnow), normalize(vec2(H, A))), max(abs(q.z) - b.z - .014, -y)), M_ROOF, id);
}

// n huts in a ring; `people` decides how many stand. sc = sector frame.
void hutRing(inout vec3 res, vec3 sc, float y, float half_, float R, float n, float people, float id){
  own(res, O_HOUSE, id*100. + sc.z);
  float gap = R*sin(half_) - .088;
  float wall = length(sc.xy)*sin(half_ - abs(atan(sc.y, sc.x))) + gap;
  put(res, wall, 0., 0.);
  float h = h11(sc.z*3.7 + id*11. + 2.), k = mod(sc.z*2. + floor(sc.z*2./n), n)/n*.86;
  float modern = smoothstep(2.6, 4.2, gAge);
  hut(res, vec3(sc.y, y, sc.x - R), vec3(.046, mix(.050, .070 + .035*h, modern), .062 + .010*h), smoothstep(k, k + .13, people), id*20. + sc.z);
}

// l: x towards the enemy, y above the plateau, z towards the fjord.
void fort(inout vec3 res, vec3 l, int k){
  float id = float(k), r = length(l.xz), d;
  vec4 K = gK[k], M = gM[k];
  float ang = atan(l.z, l.x), w6 = TAU/6., c6 = floor(ang/w6), a6 = ang - (c6 + .5)*w6;
  vec3 sc = vec3(r*cos(a6), r*sin(a6), mod(c6, 6.));

  hutRing(res, sc, l.y, .5*w6, .315, 6., K.x, id);
  own(res, O_TOWN_WALL, id); float gate = max(abs(l.z) - .055, max(l.y - .095, .3 - l.x));
  if (K.y > 0.){                                 // palisade with pointed stakes
    d = max(abs(r - .505) - .011, (l.y - mix(-.06, .125, K.y) - .008*sin(ang*70.))/1.6);
    put(res, max(d, -gate), M_WOOD, 1.);
  }
  if (K.z > 0.){                                 // curtain wall, battlements, towers
    float top = mix(-.08, .165, K.z);
    float rag = M.z*(.10 + .09*sin(ang*3. + id*2.) + .04*sin(ang*11.));
    d = max(abs(r - .505) - .026, (l.y - top + rag)/1.7);
    float wn = TAU/44., an = ang - (floor(ang/wn) + .5)*wn;
    d = max(d, -max(abs(r*sin(an)) - .017, top - .032 - l.y));
    put(res, max(d, -gate), M_STONE, id);
    float broken = M.z*step(.5, h11(sc.z + id*7. + 3.));
    float th = top + .085 - .20*broken;
    vec2 q = vec2(length(vec2(sc.x - .505, sc.y)), l.y);
    put(res, max(q.x - .056, q.y - th), M_STONE, id);
    float cone = max(dot(vec2(q.x, q.y - th - .13 - .015*gSnow), normalize(vec2(.13, .070))), th - q.y) + .3*broken;
    put(res, cone, M_ROOF, 100. + id);
  }
  if (M.x > 0.){                                 // timber great hall
    vec3 q = l; q.y += (1. - M.x)*.62; own(res, O_GREAT_HALL, id);
    hut(res, q.zyx, vec3(.085, .16, .13), 1., 41. + id);
  }
  if (K.w > 0.){                                 // stone keep; cannon and siege cut its top off
    own(res, O_KEEP, id); float H = K.w, cutY = mix(2., H*(1. - M.y), smoothstep(0., .1, M.y));
    float cut = (l.y - cutY - .05*sin(17.*l.x + id)*sin(15.*l.z + 1.))/1.45;
    d = sdBox(l - vec3(0, .5*H - .05, 0), vec3(.095, .5*H + .05, .095));
    vec2 t2 = abs(l.xz) - .095;
    d = min(d, max(length(t2) - .032, l.y - H - .055));
    put(res, max(d, cut), M_STONE, id);
    float cap = max(dot(vec2(length(t2), l.y - H - .145), normalize(vec2(.09, .042))), H + .055 - l.y);
    cap = min(cap, max(dot(vec2(max(abs(l.x), abs(l.z)), l.y - H - .15), normalize(vec2(.15, .10)))*.95, H - l.y));
    put(res, max(cap, cut), M_ROOF, 100. + id);
  }
  // Banner: on the ground, then the hall, then the keep.
  own(res, O_BANNER, id); float base = max(.10*K.y, max(.30*M.x, K.w*(1. - M.y) + .10*smoothstep(0., .1, K.w))), raise = smoothstep(.06, .16, gAge);
  vec3 q = l - vec3(0, base - .5*(1. - raise), 0);
  put(res, sdCapsule(q, vec3(0, -.10, 0), vec3(0, .24, 0), .006, .004), M_WOOD, 0.);
  q -= vec3(.068, .195, 0);
  q.z += (.008 + .10*(q.x + .068))*sin(q.x*26. - gT*5.);
  put(res, (sdBox(q, vec3(.064, .038, .001)) - .002)/1.32, M_FLAG, id);
}

// Stave church of the union, three stacked roofs, and its town.
void unionTown(inout vec3 res, vec3 l){
  float r = length(l.xz), n = 9., w = TAU/n, a = atan(l.z, l.x), c = floor(a/w), x = a - (c + .5)*w;
  hutRing(res, vec3(r*cos(x), r*sin(x), mod(c, n)), l.y, .5*w, .43, n, gUnion, 2.);
  vec3 q = l; q.y += (1. - gUnion)*1.0; own(res, O_CHURCH, 0.);
  for (int i = 0; i < 3; i++){
    float f = float(i), s = .115 - .034*f, y = q.y - .15*f;
    put(res, sdBox(vec3(q.x, y - .04, q.z), vec3(s*.78, .06, s*.78)), M_WOOD, 2.);
    put(res, max(dot(vec2(max(abs(q.x), abs(q.z)), y - .10 - s*1.25), normalize(vec2(s*1.25, s)))*.95, .09 - y), M_ROOF, 102.);
  }
  put(res, sdCapsule(q, vec3(0, .45, 0), vec3(0, .62, 0), .008, .004), M_STEEL, 1.);
}

// ---- Armies ----------------------------------------------------------------
// One soldier per grid cell, 12 files by 5 ranks, clamped by wall + gap. The whole
// army costs one soldier. q: x forward, y up, z along the line.
void army(inout vec3 res, vec3 p, vec2 ab, int k){
  vec4 A = gArmy[k];
  if (A.w <= 0.) return;
  float s = k == 0 ? -1. : 1.;                   // forward along b
  vec3 q = vec3((ab.y - A.x)*s, p.y, ab.x - FIELD_A);
  float b = length(max(vec3(abs(q.x) - 2.5*RANK, 0., abs(q.z) - 6.*RANK), 0.));
  if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  vec2 c = floor(vec2(q.x/RANK + .5, q.z/RANK)); // x cells centred, z cells on halves
  c.x = clamp(c.x, -2., 2.); c.y = clamp(c.y, -6., 5.);
  vec2 m = vec2(c.x, c.y + .5)*RANK, l = q.xz - m, w = .5*RANK - abs(l);
  // Outside the block, the next soldier along that axis is a whole rank further on.
  w = mix(w, RANK - w, lessThan(w, vec2(0)));
  float wall = min(w.x, w.y) + .006; own(res, O_SOLDIER, c.x + 10.*c.y + 1000.*float(k));
  put(res, wall, 0., 0.);
  float h = h21(c + 13. + float(k)*31.), up = smoothstep(h, h + .06, A.y*1.06)*A.w;
  if (up < .02) return;
  float ground = terrainAB(vec2(FIELD_A + m.y, A.x + s*m.x)) + snowDepth(p.xz);
  float fight = A.z*smoothstep(-3., 2., c.x);
  l -= vec2(.010*fight*sin(gT*(5. + 3.*h) + h*40.), (h - .5)*.010);
  float step_ = (1. - A.z)*.004*abs(sin(gT*6. + h*9.));
  vec3 o = vec3(l.x, p.y - ground - step_, l.y)/up;
  float d = sdCapsule(o, vec3(0, .012, 0), vec3(0, .048, 0), .0125, .0105);
  put(res, d*up, M_SOLDIER, float(k));
  put(res, (length(o - vec3(0, .067, 0)) - .0095)*up, M_STEEL, 0.);
  bool powder = gAge > 6.;
  if (!powder) put(res, (max(length(o.yz - vec2(.038, .004)) - .0150, abs(o.x - .0155) - .0015))*up, M_SOLDIER, 10. + float(k));
  float tilt = powder ? .7 : mix(.10, .55 + .35*sin(gT*6. + h*30.), fight);
  vec2 dir = vec2(sin(tilt), cos(tilt));
  float len = powder ? .035 : .062;
  put(res, sdCapsule(o, vec3(-.006*dir.x, .038 - .022*dir.y, -.0135), vec3(min(len*dir.x, .030), .038 + len*dir.y, -.0135), .0022, .0016)*up, M_STEEL, 2.);
}

void trebuchet(inout vec3 res, vec3 q, float phase){   // q: x forward
  float u = fract(phase), fire = smoothstep(0., .10, u)*(1. - smoothstep(.35, .95, u));
  float a = mix(-.55, 1.95, fire);
  vec3 f = vec3(q.x, q.y, abs(q.z));
  float d = sdBox(f - vec3(0, .015, .05), vec3(.11, .010, .009));
  d = min(d, sdCapsule(f, vec3(-.08, .02, .05), vec3(0, .20, .035), .008, .007));
  d = min(d, sdCapsule(f, vec3(.08, .02, .05), vec3(0, .20, .035), .008, .007));
  vec3 v = vec3(-cos(a), sin(a), 0);
  d = min(d, sdCapsule(q, vec3(0, .20, 0) - v*.07, vec3(0, .20, 0) + v*.22, .010, .005));
  put(res, d, M_WOOD, 0.);
  put(res, sdBox(q - vec3(0, .20, 0) + v*.075 + vec3(0, .025, 0), vec3(.024)) - .004, M_STONE, 0.);
}

void ship(inout vec3 res, vec3 q, float id){     // q: x across, z forward
  const float L = .23, W = .052, R = (L*L + W*W)/(2.*W);
  float lift = .9*q.z*q.z;                       // sheer: both ends sweep up
  float d = (max(length(vec2(abs(q.x) + R - W, q.z)) - R, abs(q.y - .010 - lift) - .030) - .004)/1.12;
  put(res, d, M_HULL, id);
  put(res, sdCapsule(q, vec3(0, .06, .215), vec3(0, .135, .235), .009, .007), M_WOOD, 0.);
  put(res, sdCapsule(q, vec3(0, .135, .235), vec3(0, .13, .262), .010, .005), M_WOOD, 0.);
  put(res, sdCapsule(q, vec3(0, .02, 0), vec3(0, .30, 0), .006, .005), M_WOOD, 0.);
  float belly = .035*(1. - q.x*q.x/.0121)*(1. - pow((q.y - .19)/.085, 2.));
  vec3 s = vec3(q.x, q.y - .19, q.z - .012 - max(belly, 0.));
  put(res, (sdBox(s, vec3(.105, .080, .001)) - .002)/1.75, M_SAIL, id);
}

void ravens(inout vec3 res, vec3 p){
  float on = max(max(span(gS, .40, .46, .74, .82)*step(gAge, 7.)*step(1., gAge), 0.), 0.);
  if (on < .02) return;
  for (int i = 0; i < 4; i++){ own(res, O_RAVEN, float(i));
    float f = float(i), a = -gT*(.45 + .06*f) + f*1.7, r = .35 + .16*f;
    vec3 c = place(FIELD_A + r*cos(a), r*sin(a), .72 + .09*f + .04*sin(gT*.8 + f));
    float b = length(p - c) - .10;
    if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    vec3 q = (p - c)/on, s = place(cos(a), sin(a), 0.), v = place(sin(a), -cos(a), 0.);
    q = vec3(abs(dot(q, s)), q.y, dot(q, v));
    float flap = .032*sin(gT*8. + f*2.);
    float d = sdCapsule(q, vec3(0, 0, -.026), vec3(0, 0, .024), .006, .010);
    d = min(d, sdCapsule(q, vec3(0), vec3(.040, .010 + flap*.5, .004), .007, .006));
    d = min(d, sdCapsule(q, vec3(.040, .010 + flap*.5, .004), vec3(.076, flap, -.012), .006, .003))*on;
    put(res, d, M_RAVEN, 0.);
  }
}

// Forest on a grid. A tree is at most .24 tall and stands on the ground, so
// (distance to ground - .24) bounds every tree and most rays never get here.
void forest(inout vec3 res, vec3 p, vec2 q, float land){
  float b = land - .24;
  if (b > min(.03, res.x)){ if (b < res.x) res = vec3(max(b, .001), 0., 0.); return; }
  vec2 c = floor(q/PINE), m = (c + .5)*PINE, w = .5*PINE - abs(q - m); own(res, O_TREE, c.x + 257.*c.y);
  put(res, min(w.x, w.y) + .022, 0., 0.);
  float h = h21(c + 51.), k = h21(c + 87.);
  m += (vec2(h21(c + 3.), h21(c + 8.)) - .5)*.07;
  // Cheap rejections first: the ground height below costs as much as the rest together.
  float up = smoothstep(h*.9, h*.9 + .1, gWoods), l = length(q - m);
  if (k > .86 || up < .02 || l - .063 > res.x || length(m) > 2.92 || (abs(m.x - FIELD_A) < .78 && abs(m.y) < 1.35)
      || length(vec2(m.x - FORT_A, abs(m.y) - FORT_B)) < .66) return;
  float g = terrainAB(m);
  if (g < .035 || g > .86) return;
  float H = (.15 + .075*h)*up, R = (.048 + .014*h)*up, y = p.y - g;
  float d = max(dot(vec2(l, y - H), normalize(vec2(H, R))) + .004*sin(y*110./up)*up, .015*up - y)/1.5;
  put(res, d, M_PINE, h);
  put(res, max(l - .009*up, abs(y) - .03*up), M_WOOD, 0.);
}

void clouds(inout vec3 res, vec3 p){
  for (int i = 0; i < 2; i++){ own(res, O_CLOUD, float(i));
    float f = float(i), a = gT*.045 + f*2.7 + 1.9, z = .62 + .38*gStorm - .12*f;
    vec3 q = p - vec3(1.78*cos(a), 1.62, 1.78*sin(a));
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
  vec3 res = vec3(sdCyl(p - vec3(0, -.64, 0), 3.28, .14, .035), M_PLINTH, 0.);
  vec2 q = toAB(p.xz);
  // Steepest ground, found numerically, is 2.6: hence 1/sqrt(1 + 2.6^2).
  float h = terrainAB(q) + snowDepth(p.xz);
  float land = sdCyl(p - vec3(0, h - 1.3, 0), SEA_R, 1.3, .01);
  // In the valley the slope is at most 1.7, so steps can be longer there, as long as
  // they do not cross into the mountains.
  land = max(land*.36, min(land*.51, q.x - FOOT));
  put(res, land, M_LAND, 0.);
  float d, b;
  if (gSea > .5) put(res, sdCyl(p - vec3(0, seaH(p.xz) - .30, 0), SEA_R - .004, .30, .012)*.97, M_WATER, 0.);

  own(res, 0., 0.);                             // the ground ends here
  // The kingdoms mirror each other across b = 0, but each has its own history.
  for (int k = 0; k < 2; k++){
    vec3 l = vec3(FORT_B - (k == 0 ? q.y : -q.y), p.y - FORT_Y, q.x - FORT_A);
    b = ringBound(length(l.xz), l.y, 0., .57, 1.02);
    if (b > min(.12, res.x)){ put(res, b, 0., 0.); continue; }
    fort(res, l, k);
  }
  if (gUnion > 0.){
    vec3 l = vec3(q.y, p.y - .05, q.x - FIELD_A);
    b = ringBound(length(l.xz), l.y, 0., .53, .68);
    if (b > min(.12, res.x)) put(res, b, 0., 0.); else unionTown(res, l);
  }
  if (gArmy[0].w + gArmy[1].w > 0.){
    b = land - .13;                              // soldiers stand on the ground too
    if (b > min(.03, res.x)) put(res, max(b, .001), 0., 0.);
    else { army(res, p, q, 0); army(res, p, q, 1); }
  }
  if (gTreb > 0.){
    own(res, O_TREBUCHET, sign(q.x - FIELD_A)); vec3 l = vec3(.30 - q.y, p.y - .045 + .5*(1. - gTreb), abs(q.x - FIELD_A) - .33);
    b = length(l - vec3(0, .18, 0)) - .30;       // two engines, folded
    if (b > min(.1, res.x)) put(res, b, 0., 0.); else trebuchet(res, l, gT*.30 + .5);
  }
  if (gGuns > 0.){                               // three guns a side, folded and repeated
    vec3 l = vec3(.66 - abs(q.y), p.y - .05 + .3*(1. - gGuns), q.x - FIELD_A);
    l.z -= .33*clamp(floor(l.z/.33 + .5), -1., 1.); own(res, O_CANNON, sign(q.y)*(3. + clamp(floor((q.x - FIELD_A)/.33 + .5), -1., 1.)));
    d = sdCapsule(l, vec3(-.045, .045, 0), vec3(.055, .070, 0), .018, .013);
    put(res, d, M_STEEL, 3.);
    vec2 wv = vec2(length(l.xy - vec2(-.01, .032)), abs(l.z) - .028);
    put(res, max(wv.x - .034, abs(wv.y) - .005), M_WOOD, 0.);
  }
  own(res, O_ARROW, 0.); for (int i = 0; i < 6; i++) if (gShot[i].w > .0004)
    put(res, sdCapsule(p, gShot[i].xyz, gShot[i].xyz - gShotV[i].xyz*gShotV[i].w, gShot[i].w, gShot[i].w*.7), M_SHOT, 0.);
  for (int i = 0; i < 3; i++){
    vec4 o = gShip[i]; own(res, O_SHIP, float(i));
    if (o.w < .02) continue;
    vec3 l = vec3(q.y - o.y, p.y - o.z, o.x - q.x);
    b = length(l - vec3(0, .13, 0)) - .31;
    if (b > min(.1, res.x)){ put(res, b, 0., 0.); continue; }
    float sway = .05*sin(gT*1.2 + float(i)*2.), c = cos(sway), s = sin(sway);
    l.xy = vec2(c*l.x + s*l.y, -s*l.x + c*l.y);
    vec3 r3 = vec3(res.x/o.w, res.yz);
    ship(r3, l/o.w, float(i));
    res = vec3(r3.x*o.w, r3.yz);
  }
  if (gWoods > 0.) forest(res, p, q, land);
  ravens(res, p);
  b = 1.30 - p.y;
  if (b > min(.15, res.x)) put(res, b, 0., 0.); else clouds(res, p);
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
  return last.x < .004*t && last.y > 0. ? vec4(t, last.yz, last.x) : vec4(-1.);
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
    float h = map(ro + rd*t).x;
    k = min(k, .5 + .5*h/(.045*t + .002));
    if (k < 0.) break;
    // small steps near an edge: a longer one can jump over a thin roof, and that draws stripes
    float w = .045*t + .002; t += clamp(h, abs(h) < w ? max(.4*w, .0035) : .015, .4);
    if (t > lim.y) break;
  }
  k = max(k, 0.);
  return k*k*(3. - 2.*k);
}

float occlusion(vec3 p, vec3 n){
  float o = 0., w = 1.;
  for (int i = 1; i <= 4; i++){ float h = .04*float(i); o += w*(h - map(p + n*h).x); w *= .7; }
  return clamp(1. - 2.6*o, 0., 1.);
}

// ---- Shading ---------------------------------------------------------------
vec3 backdrop(vec3 rd){
  vec3 day = mix(vec3(.72, .74, .72), vec3(.30, .52, .68), smoothstep(-.25, .45, rd.y));
  day = mix(day, vec3(.62, .68, .73), .6*max(gSnow, gStorm));
  vec3 dusk = mix(vec3(.95, .46, .26), vec3(.34, .28, .42), smoothstep(-.2, .35, rd.y));
  vec3 night = mix(vec3(.050, .062, .115), vec3(.016, .022, .055), smoothstep(-.2, .4, rd.y));
  float g = gNight;
  vec3 c = mix(day, dusk, smoothstep(0., .45, g));
  c = mix(c, night, smoothstep(.45, 1., g));
  // The aurora is overhead, so the opening view sees it mirrored in the water.
  float w = rd.x*3. + sin(rd.z*4. + gT*.25)*.8;
  float band = pow(.5 + .5*sin(w*2.2 + gT*.15), 4.)*smoothstep(.15, .7, rd.y);
  return c + gAurora*band*mix(vec3(.05, .75, .40), vec3(.35, .20, .70), smoothstep(.5, .95, rd.y))*.8;
}


vec3 skyLight(){ return mix(vec3(.40, .50, .62), vec3(.075, .10, .20), gNight) + gAurora*vec3(.01, .10, .06); }
vec3 heraldry(float k){                          // West blue, East red, white and gold in union
  return mix(k < .5 ? vec3(.05, .16, .42) : vec3(.55, .05, .035), vec3(.80, .58, .16), smoothstep(7.15, 7.45, gAge));
}

vec3 landColor(vec3 p, vec3 n){
  vec2 q = toAB(p.xz);
  float nz = noise(p.xz*9.)*.6 + noise(p.xz*31.)*.4, r = length(p.xz);
  if (r > SEA_R - .02 && n.y < .5){              // cut edge: strata, folded under the peaks
    float y = p.y - .45*max(terrain(p.xz*.985), 0.) + .03*noise(vec2(atan(p.z, p.x)*14., 2.));
    vec3 c = mix(vec3(.20, .19, .20), vec3(.34, .30, .27), smoothstep(-.2, .2, sin(y*34.)));
    return c*(.7 + .5*noise(vec2(atan(p.z, p.x)*9., p.y*42.)));
  }
  vec3 rock = mix(vec3(.15, .155, .17), vec3(.31, .30, .30), noise(vec2(p.y*30., q.x*6. + q.y*5.)))*(.65 + .6*nz);
  vec3 grass = mix(vec3(.095, .155, .052), vec3(.20, .16, .060), pulse(gS, .45, .62, .97, 1.05))*(.65 + .7*nz);
  float f = length(vec2(q.x - FORT_A, abs(q.y) - FORT_B)), k = q.y > 0. ? 0. : 1.;
  int side = q.y > 0. ? 0 : 1;
  // Paths from both gates to the valley, wider with every age.
  float way = smoothstep(.07 + .05*smoothstep(1., 5., gAge), .03, abs(q.x - mix(FIELD_A, FORT_A, smoothstep(.6, 1.2, abs(q.y)))) + .04*(nz - .5))*step(abs(q.y), 1.4)*smoothstep(.5, 1.0, gAge);
  grass = mix(grass, vec3(.36, .28, .18)*(.75 + .5*nz), max(way*.85, smoothstep(.56, .46, f)*.7*smoothstep(.3, .9, gAge)));
  // Fields around each fort follow its people.
  float plot = step(.3, h21(floor(q*7.)))*smoothstep(1.35, 1.1, f)*smoothstep(.62, .72, f)*step(.4, q.x)*gK[side].x;
  vec3 crop = mix(vec3(.20, .27, .08), vec3(.42, .32, .11), smoothstep(.25, .45, gS))*(.75 + .35*sin(q.x*120.));
  grass = mix(grass, crop, plot*.8);
  // A battlefield stays churned and scorched for a while.
  vec2 e = (q - vec2(FIELD_A, .5*(gArmy[0].x + gArmy[1].x)))/vec2(.62, .50);
  float scar = smoothstep(1.1, .3, length(e) + .5*(nz - .5))*smoothstep(.42, .56, gS)*(1. - smoothstep(.72, .86, gS))*gArmy[0].w;
  grass = mix(grass, vec3(.13, .085, .055)*(.6 + .8*nz), scar*.8);
  grass = mix(grass, vec3(.035, .03, .028), smoothstep(.75, .2, f)*gM[side].w*.7);
  vec3 col = mix(rock, grass, smoothstep(.62, .82, n.y + .15*(nz - .5))*smoothstep(1.0, .7, p.y)*smoothstep(.0, .05, p.y));
  col = mix(col, vec3(.40, .36, .28)*(.7 + .4*nz), smoothstep(.04, -.02, p.y));
  return col*mix(.6, 1., smoothstep(.0, .03, p.y));
}

struct Surf { vec3 col, glow; float spec, gloss; };

Surf surface(vec4 hit, vec3 p, vec3 n){
  float m = hit.y, id = hit.z, snowy = 1.;
  Surf s = Surf(vec3(.5), vec3(0), .04, 12.);
  vec2 q = toAB(p.xz);
  int side = q.y > 0. ? 0 : 1;
  float burn = abs(q.y) > 1. ? gM[side].w : 0.;
  float flick = .6 + .4*sin(gT*9. + p.x*20.)*sin(gT*7.3 + p.z*17.);
  if (m == M_LAND) s.col = landColor(p, n);
  else if (m == M_HUT){
    bool hall = id > 40.9 && id < 43.;
    float modern = hall ? 0. : smoothstep(2.6, 4.2, gAge), h = h11(id + 5.);
    vec3 wood = vec3(.25, .155, .09)*(.7 + .5*noise(vec2(p.y*60., (q.x + q.y)*14.)));
    s.col = mix(wood, h < .4 ? vec3(.62, .57, .47) : h < .7 ? vec3(.50, .16, .09) : vec3(.55, .42, .22), modern);
    vec2 w = vec2(fract((q.x + q.y*1.3)*17.) - .5, p.y - terrain(p.xz) - .040);
    if (abs(n.y) < .3 && max(abs(w.x)*.06, abs(w.y)) < .011){
      s.col = vec3(.05, .05, .05);
      s.glow = vec3(1., .55, .18)*2.2*smoothstep(.4, .8, gNight)*step(h11(id + 1.7), .85)*(1. - burn);
    }
  }
  else if (m == M_ROOF){
    float modern = smoothstep(2.6, 4.2, gAge);
    if (id >= 100.) s.col = id > 101.5 ? vec3(.13, .085, .06) : mix(vec3(.17, .19, .23), id < 100.5 ? vec3(.10, .17, .30) : vec3(.36, .10, .07), .7);
    else s.col = mix(vec3(.38, .31, .15), h11(id + 3.) < .5 ? vec3(.33, .12, .08) : vec3(.17, .17, .19), modern);
    s.col *= .72 + .35*smoothstep(.15, .5, abs(fract(p.y*55.) - .5)) + .2*noise(p.xz*70.);
    s.col = mix(s.col, vec3(.04, .03, .03), burn*.8);
    s.glow = vec3(1., .28, .04)*1.6*burn*flick*smoothstep(.45, .75, noise(p.xz*28. + gT*.6));
  }
  else if (m == M_WOOD) s.col = vec3(.24, .15, .085)*(.65 + .6*noise(vec2((q.x - q.y)*70., p.y*12.)));
  else if (m == M_STONE){
    vec2 g = vec2(p.y*26., (abs(n.x) > abs(n.z) ? p.z : p.x)*17.); g.y += .5*mod(floor(g.x), 2.);
    vec2 f = abs(fract(g) - .5);
    s.col = vec3(.37, .36, .35)*(.72 + .42*h21(floor(g)))*(1. - .4*smoothstep(.38, .48, max(f.x, f.y)));
    float ivy = smoothstep(7.0, 7.6, gAge)*smoothstep(.42, .62, noise(p.xz*13. + p.y*9.));
    s.col = mix(s.col, vec3(.10, .20, .06), ivy*.85);
    s.col = mix(s.col, vec3(.05), burn*.5*smoothstep(.4, .7, noise(p.xz*11. + p.y*5.)));
    vec2 w = vec2(fract((q.x + q.y)*9.) - .5, fract(p.y*7.) - .5);        // arrow slits
    if (abs(n.y) < .3 && p.y > FORT_Y + .20 && max(abs(w.x)*2.2, abs(w.y)) < .17){
      s.col = vec3(.03); s.glow = vec3(1., .55, .18)*1.8*smoothstep(.4, .8, gNight)*gK[side].x*(1. - gM[side].y);
    }
  }
  else if (m == M_PINE) s.col = mix(vec3(.040, .115, .060), vec3(.075, .150, .060), id)*(.6 + .8*noise(p.xz*60. + p.y*40.));
  else if (m == M_SOLDIER){
    s.col = heraldry(mod(id, 10.));
    if (id >= 10.) s.col = mix(s.col*1.5, vec3(.80, .74, .60), step(.5, fract(atan(p.y*40., (q.x)*40.)*1.27)));
  }
  else if (m == M_STEEL){
    s.col = id > 2.5 ? vec3(.14, .13, .12) : id > 1.5 ? vec3(.34, .25, .16) : id > .5 ? vec3(.70, .50, .16) : vec3(.42, .43, .45);
    s.spec = .8; s.gloss = 40.;
  }
  else if (m == M_FLAG){ s.col = heraldry(id)*1.5; if (abs(fract(p.y*13.) - .5) < .13) s.col = vec3(.85, .78, .60); snowy = 0.; }
  else if (m == M_HULL){ s.col = vec3(.24, .145, .08)*(.7 + .5*noise(vec2(p.y*110., q.x*8.))); if (abs(n.y) < .5 && fract(q.x*21.) < .62 && p.y > .028 + seaH(p.xz)) s.col = id < .5 ? vec3(.50, .07, .04) : id < 1.5 ? vec3(.70, .52, .18) : vec3(.07, .18, .40); }
  else if (m == M_SAIL){ s.col = mix(vec3(.55, .50, .40), id < .5 ? vec3(.42, .07, .05) : id < 1.5 ? vec3(.60, .38, .12) : vec3(.08, .18, .40), step(.5, fract(q.y*23.))); snowy = 0.; }
  else if (m == M_SHOT){ s.col = vec3(.12, .10, .09); if (gAge > 4. && gAge < 5.) s.glow = vec3(1., .38, .08)*2.5; snowy = 0.; }
  else if (m == M_RAVEN){ s.col = vec3(.025, .025, .035); s.spec = .3; snowy = 0.; }
  else if (m == M_CLOUD){ s.col = mix(vec3(.92), vec3(.42, .45, .50), max(gRain, .5*gFall)); snowy = 0.; }
  else if (m == M_PLINTH){                       // runes around the rim light up as history passes
    float a = atan(dot(p.xz, T), dot(p.xz, D)), x = (a/TAU + .5)*72., c = floor(x), h = h11(c + 2.);
    s.col = vec3(.085, .055, .042)*(.65 + .7*noise(vec2(a*5., p.y*60.)));
    vec2 g = vec2((fract(x) - .5)*.28, p.y + .625);
    float stem = max(abs(g.x + .03) - .008, abs(g.y) - .055);
    float arm = max(abs(g.y - (h - .5)*.05 - (h > .5 ? .7 : -.7)*g.x) - .008, abs(g.x) - .035);
    float rune = smoothstep(.004, -.002, min(stem, arm))*step(3.2, length(p.xz))*step(abs(p.y + .64), .10);
    float lit = smoothstep(0., .5, gAge/8.*72. - c);
    s.col = mix(s.col, mix(vec3(.04, .028, .022), vec3(.75, .48, .15), lit), rune);
    s.glow = vec3(1., .50, .12)*.35*rune*lit*(.4 + gNight);
    s.spec = .3; s.gloss = 40.; snowy = 0.;
  }

  float patchy = noise(p.xz*6. + 3.)*.7 + noise(p.xz*21.)*.3;
  float cover = max(smoothstep(0., .35, gSnow*1.35 - patchy), smoothstep(-.12, .12, p.y - mix(1.0, .55, gSnow) - .35*(patchy - .5))*(m == M_LAND ? 1. : 0.));
  float M = snowy*smoothstep(m == M_LAND ? .42 : .30, .72, n.y + (m == M_PINE ? .25 : 0.))*cover*smoothstep(.01, .05, p.y)*(1. - .8*burn);
  if (m == M_SOLDIER || m == M_STEEL) M *= .3;
  s.col = mix(s.col, vec3(.86, .90, .96), M);
  return s;
}

vec3 localLight(vec3 p, vec3 n){                 // fires only
  vec3 lit = vec3(0);
  for (int i = 0; i < 6; i++) if (gFire[i].w > .01){
    vec3 d = gFire[i].xyz + vec3(0, .12, 0) - p; float q = dot(d, d);
    lit += vec3(1., .40, .10)*gFire[i].w*(.8 + .2*sin(gT*11. + float(i)*2.))*.16*(.35 + .65*max(dot(n, d)*inversesqrt(q), 0.))/(q + .04);
  }
  return lit*(.35 + .65*gNight);
}

vec3 shadeSolid(vec3 rd, vec4 hit, vec3 p, vec3 n){
  Surf s = surface(hit, p, n);
  bool cloud = hit.y == M_CLOUD;
  float ndl = dot(n, gL); ndl = cloud ? .5 + .5*ndl : max(ndl, 0.);
  if (hit.y == M_SAIL || hit.y == M_FLAG) ndl = max(ndl, .35);
  float sh = cloud ? 1. : ndl > 0. && dot(gLCol, vec3(1)) > .01 ? shadow(p + n*.006, gL) : 0.;
  float ao = cloud ? .75 + .25*n.y : occlusion(p, n);
  vec3 lit = gLCol*ndl*sh + skyLight()*(.65 + .35*n.y)*ao*.95 + gLCol*.10*max(.4 - .5*n.y, 0.)*ao + localLight(p, n)*ao;
  return s.col*lit + gLCol*s.spec*pow(max(dot(n, normalize(gL - rd)), 0.), s.gloss)*sh + s.glow;
}

// Water: one mirror lookup, plus a second short march along the refracted ray.
vec3 shadeWater(vec3 rd, vec3 p, out vec3 n){
  float level = seaH(p.xz), e = .012;
  bool top = p.y > level - .02;
  if (top){
    vec2 w = p.xz*21.;
    float rip = (.045 + .05*gStorm)*(1. - .8*gIce);
    n = normalize(vec3(level - seaH(p.xz + vec2(e, 0)), e, level - seaH(p.xz + vec2(0, e)))/e
        + rip*vec3(sin(w.x + .6*w.y + gT*1.9) + sin(w.y*1.7 - gT*1.3), 0, cos(w.y - .5*w.x + gT*1.6)));
  } else n = normalize(vec3(p.x, 0, p.z));
  if (dot(n, rd) > -.02) n = normalize(n - rd*(dot(n, rd) + .02));

  float sh = dot(gLCol, vec3(1)) > .01 ? shadow(p + vec3(0, .01, 0) + n*.01, gL) : 0.;
  vec3 sun = gLCol*sh*max(gL.y, 0.), amb = skyLight();
  vec3 deep = mix(vec3(.010, .125, .150), vec3(.020, .080, .095), max(gStorm, gIce))*(sun*1.1 + amb*1.5 + .7*localLight(p, vec3(0, 1, 0)));

  // Follow the refracted ray to the bed, a rock, the whale, or out of the far side.
  vec3 rf = refract(rd, n, 1./1.33), q = p - n*.012, back = (sun*.5 + amb)*vec3(.20, .24, .25);
  float B = dot(q.xz, rf.xz), A = dot(rf.xz, rf.xz), C = dot(q.xz, q.xz) - (SEA_R - .01)*(SEA_R - .01);
  float far = (-B + sqrt(max(B*B - A*C, 0.)))/max(A, 1e-5), steps;
  vec4 h = march(q, rf, vec2(.002, far), WATER_STEPS, steps);
  float run = h.x > 0. ? h.x : far;
  if (h.x > 0.){
    vec3 x = q + rf*h.x, m = normalAt(x, .004);
    Surf s = surface(h, x, m);
    vec2 c = x.xz*11. + .8*sin(x.zx*7. + gT);
    float caustic = pow(1. - abs(sin(c.x + gT*.7)*cos(c.y - gT*.6)), 5.)*exp(-2.*max(level - x.y, 0.));
    back = s.col*(sun*(.55 + .8*caustic)*(.4 + .6*max(dot(m, gL), 0.)) + amb*(.55 + .3*m.y));
  }
  vec3 through = exp(-run*vec3(3.6, 1.05, .80)*(1. + 1.*gStorm));
  vec3 col = back*through + deep*(1. - through);

  float fr = .02 + .98*pow(1. - max(dot(n, -rd), 0.), 5.);
  col = mix(col, backdrop(reflect(rd, n))*mix(1., .7, gStorm), fr*(top ? .9 : .5));
  if (top && gAurora > 0.) col += .10*backdrop(reflect(rd, n))*gAurora;
  vec3 hv = normalize(gL - rd);
  col += gLCol*sh*(1.1*pow(max(dot(n, hv), 0.), 220.) + .06*pow(max(dot(n, hv), 0.), 24.));

  if (top){
    // Foam is just "solid geometry is close": shore, piers, hulls and whale all get it.
    float nz = noise(p.xz*13. + vec2(gT*.35, -gT*.2))*.6 + noise(p.xz*31. - gT*.3)*.4;
    vec3 solid = map(p);                         // material 0 is a bound, not a surface
    float foam = solid.y > 0. ? smoothstep(.030, .006, solid.x + .04*(nz - .35))*.6 : 0.;
    foam += gStorm*smoothstep(.45, .95, (level - gTide)/max(gSwell, 1e-4))*smoothstep(.45, .65, nz);
    foam += .55*gIce*smoothstep(.50, .62, nz);                            // slush between the floes
    col = mix(col, vec3(.85, .90, .92)*(sun + amb + localLight(p, vec3(0, 1, 0))), min(foam, 1.)*.85);
  }
  return col;
}

vec3 table(vec3 p, vec3 rd, float t){
  float r = length(p.xz), plank = floor(p.x*.55), g = noise(vec2(p.x*9., p.z*.7 + plank*7.))*.6 + noise(vec2(p.x*34., p.z*1.6))*.4;
  vec3 c = mix(vec3(.105, .080, .062), vec3(.25, .20, .155), g)*(.85 + .3*h11(plank + 40.));   // smoked oak
  c *= .55 + .45*smoothstep(0., .018, .5 - abs(fract(p.x*.55) - .5));
  float sh = r < 9. ? shadow(p + vec3(0, .002, 0), gL) : 1.;
  float ao = 1. - .7*exp(-3.2*max(r - 3.28, 0.));
  vec3 col = c*(gLCol*max(gL.y, 0.)*sh + skyLight()*ao + localLight(p, vec3(0, 1, 0))*smoothstep(3.2, 3.8, r));
  return mix(backdrop(normalize(vec3(rd.x, -.10, rd.z))), col, exp(-.0009*t*t)*smoothstep(26., 9., r));
}

// ---- Air: snow, rain, aurora, fire and smoke -------------------------------
float gFlake = 0.;                                      // snow or rain in front of this pixel
vec3 weather(vec3 col, vec3 ro, vec3 rd, vec3 right, vec3 up, vec3 fwd, float dist, vec2 lim, float tHit){
  if (max(gFall, gRain) <= 0. || lim.y < lim.x) return col;
  float a = 0.;
  for (int i = 0; i < 8; i++){
    float f = float(i), t = (dist + (f - 4.2)*.85)/dot(rd, fwd);   // flat slices
    if (t > tHit) break;
    vec3 p = ro + rd*t;
    bool rain = (i & 1) == 1;                    // each slice keeps one constant speed
    vec2 g = vec2(dot(p, right), dot(p, up)), q; float drop;
    if (rain){
      g = vec2(g.x + .22*g.y + gT*.2, g.y + gT*(2.6 + .1*f))*vec2(15., 2.6) + f*17.3;
      g.y += 7.*h11(floor(g.x) + f*5.);            // stagger the columns
      vec2 c = floor(g); float h = h21(c + f*31.);
      q = fract(g) - vec2(.2 + .6*h21(c + 3.), .5);
      drop = .5*smoothstep(h, h + .1, gRain*.75)*smoothstep(.09, .02, abs(q.x))*smoothstep(.42, .1, abs(q.y));
    } else {
      g = vec2(g.x + .06*sin(gT*.8 + f + p.y*3.) + gT*.12, g.y + gT*(.32 + .05*f))*5.2 + f*17.3;
      vec2 c = floor(g); float h = h21(c + f*31.);
      q = fract(g) - .25 - .5*vec2(h21(c + 3.), h21(c + 8.));
      drop = smoothstep(h, h + .1, gFall*.7)*smoothstep(.075, .03, length(q));
    }
    a += drop*smoothstep(BOUND_R, 2.6, length(p.xz))*smoothstep(BOUND_Y, 1.5, p.y);
  }
  gFlake = a;
  return mix(col, mix(vec3(.88, .92, .95), vec3(.38, .44, .62), gNight), min(a, 1.)*.8);
}

vec3 aurora(vec3 ro, vec3 rd, vec2 lim, float tHit, float jitter){
  vec3 sum = vec3(0);
  float y0 = (1.05 - ro.y)/rd.y, y1 = (2.10 - ro.y)/rd.y;
  float t0 = max(lim.x, min(y0, y1)), t1 = min(min(lim.y, max(y0, y1)), tHit);
  if (t1 <= t0) return sum;
  const int N = 20;
  float dt = (t1 - t0)/float(N);
  for (int i = 0; i < N; i++){
    vec3 p = ro + rd*(t0 + dt*(float(i) + jitter));
    vec2 q = vec2(dot(p.xz, D), dot(p.xz, T));
    float path = -.35 + .38*sin(q.y*1.5 + gT*.22) + .13*sin(q.y*3.7 - gT*.31);
    float d = (q.x - path)/.12, h = (p.y - 1.05)/1.05;
    float ray = .45 + .55*pow(.5 + .5*sin(q.y*19. + 2.*sin(q.y*5. + gT*.5)), 2.);
    float dens = exp(-d*d)*ray*smoothstep(0., .10, h)*pow(1. - clamp(h, 0., 1.), 1.4)*smoothstep(3., 1.9, length(p.xz));
    sum += dens*mix(vec3(.08, 1., .50), vec3(.50, .18, .95), smoothstep(.15, .75, h));
  }
  return sum*dt*2.4;
}


// Flames and smoke on an upright card through each fire.
vec3 fires(vec3 col, vec3 ro, vec3 rd, vec3 right, float tHit){
  vec3 nh = normalize(vec3(rd.x, 0, rd.z));
  for (int i = 0; i < 6; i++){
    vec4 F = gFire[i]; float w = abs(F.w);
    if (w < .01) continue;
    float t = dot(F.xyz - ro, nh)/dot(rd, nh);
    if (t < 0. || t > tHit + .16) continue;
    vec3 p = ro + rd*t - F.xyz;
    float u = dot(p, right), v = p.y, f = float(i)*7.;
    if (v > 1.3 || v < -.05 || abs(u) > .75) continue;
    float wide = .035 + .20*v, x = (u - .26*v*v - .03*sin(v*5. - gT*.7 + f))/wide;   // smoke leans with the wind
    float n = noise(vec2(u*9. + f, v*7. - gT*.9))*.65 + noise(vec2(u*21. - f, v*17. - gT*1.7))*.35;
    if (F.w < 0.) x = u/.42;                      // powder smoke lies low along the line
    float smoke = smoothstep(.25, .75, n + .25 - .45*x*x)*smoothstep(-.02, .10, v)*smoothstep(F.w < 0. ? .45 : 1.25*sqrt(w), .1, v)*min(w*1.6, 1.);
    vec3 tone = mix(F.w < 0. ? vec3(.62, .62, .60) : vec3(.17, .16, .165), vec3(.05, .055, .08), gNight*.75);
    tone += vec3(.75, .24, .05)*max(F.w, 0.)*exp(-6.*max(v, 0.))*.6;
    col = mix(col, tone, smoke*.72);
    if (F.w > 0.){
      float h = .30*sqrt(w), y = v/h;
      float lick = noise(vec2(u*26. + f, v*13. - gT*3.2));
      float fl = smoothstep(.0, .5, (1. - y)*(.55 + .9*lick) - abs(u)/(.11*sqrt(w) + .01)*(.5 + y))*smoothstep(-.03, .02, v);
      col = mix(col, mix(vec3(2.2, .45, .05), vec3(3., 1.9, .6), fl*fl), fl*.9);
      col += vec3(1., .35, .08)*w*.012/(dot(p, p) + .03)*smoothstep(.75, .3, abs(u))*smoothstep(1.3, .5, v);
    } else {
      float flash = pow(max(sin(gT*5.3 + f), 0.), 24.) + pow(max(sin(gT*3.7 + f*1.7), 0.), 24.);
      col += vec3(1., .65, .25)*flash*w*.010/(pow(u - .25*sin(gT*1.9 + f), 2.) + v*v*3. + .008);
    }
  }
  return col;
}

// ---- Safety view -----------------------------------------------------------
// For any solid point q, f(p) <= |p - q| must hold. Half the samples test objects
// with the water removed, half the water. Violation, 0 if safe, -1 if no sample.
float safetyTest(vec2 px, float seed){
  bool wet = mod(px.x, 2.) > .5;
  gSea = wet ? 1. : 0.;
  for (int i = 0; i < 8; i++){
    vec3 a = h33(vec3(px, seed + float(i)*13.));
    float r = 3.05*sqrt(a.x), g = a.y*TAU;
    vec3 q = vec3(r*cos(g), 0., r*sin(g));
    // Sample a thin layer above the ground, plus some of the open air.
    q.y = wet ? mix(-.1, .1, a.z) : a.z < .7 ? terrain(q.xz) - .01 + .35*a.z : mix(.3, 2., (a.z - .7)/.3);
    if (map(q).x > 0.) continue;
    vec3 b = h33(vec3(px.yx, seed + 57.));
    float z = 2.*b.x - 1., w = b.y*TAU, len = .01 + .9*b.z*b.z;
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
    gSea = 0.;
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

  if (gAurora > 0. && lim.y > lim.x) col += aurora(ro, rd, lim, tHit, h21(frag))*gAurora;
  if (lim.y > lim.x) col = fires(col, ro, rd, right, tHit);
  col = weather(col, ro, rd, right, up, f, REACH(ro, cam.z), lim, tHit);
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
  setClock(iTime, mod(iTime/YEAR_SECONDS, 8.), .36 + iTime/DAY_SECONDS);
  o = vec4(render(frag, iResolution.xy, vec3((m.x - .5)*TAU + .5, mix(.12, 1.2, m.y), 8.2)).rgb, 1.);
  o.rgb += (h21(frag) - .5)/255.;
}
#endif
