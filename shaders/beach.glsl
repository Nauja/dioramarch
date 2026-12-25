// Dioramarch, fifth scene: a tropical cove with rolling waves, through the year.
// One 4D signed distance field, f(x, y, z, t). Same clock, camera and views as
// village.glsl, and like it a complete file: paste it into Shadertoy's Image tab.
//
// The year starts on 1 March: s = 0 spring, 0.25 summer, 0.50 autumn, 0.75 winter.
// Units: the slab is 3.1 in radius, the tallest palm about 1. The sea is on the left and
// the cut face shows the waves in profile, the sand slope and the reef. Close up, the
// camera follows the surfer by day and turns to the bonfire at night.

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

#define MAX_STEPS   140
#define SHADOW_STEPS 30
#define WATER_STEPS  48
#define STEP_SCALE  0.95

// ---- Material IDs ----------------------------------------------------------
#define M_LAND    1.
#define M_WATER   2.
#define M_BARK    3.
#define M_FROND   4.
#define M_NUT     5.
#define M_WALL    6.
#define M_ROOF    7.
#define M_WOOD    8.
#define M_STONE   9.
#define M_BOARD   10.
#define M_SHADE   11.
#define M_TOWEL   12.
#define M_SKIN    13.
#define M_CLOTH   14.
#define M_CASTLE  15.
#define M_TURTLE  16.
#define M_SHELL   17.
#define M_DOLPHIN 18.
#define M_CRAB    19.
#define M_CORAL   20.
#define M_FISH    21.
#define M_GULL    22.
#define M_CLOUD   23.
#define M_PLINTH  24.
#define M_TORCH   25.
#define M_BUSH    26.
#define M_CHEST   27.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_PALM           1.
#define O_BUSH           2.
#define O_CORAL          3.
#define O_BEACH_HUT      4.
#define O_SURFBOARD      5.
#define O_SUNSHADE       6.
#define O_PERSON         7.
#define O_SANDCASTLE     8.
#define O_CAMPFIRE       9.
#define O_SURFER         10.
#define O_ROCK_ARCH      11.
#define O_TURTLE         12.
#define O_DOLPHIN        13.
#define O_CRAB           14.
#define O_FISH           15.
#define O_TREASURE_CHEST 16.
#define O_GULL           17.
#define O_CLOUD          18.

// ---- Layout ----------------------------------------------------------------
// Local axes: x to the right, z towards the opening camera. Along the beach everything is
// placed by (f, c): f inland from the mean waterline, negative at sea, c along the shore.
const vec2  D = vec2(.58104, .81388), R = vec2(.81388, -.58104);
vec3 loc(vec3 p){ return vec3(dot(p.xz, R), p.y, dot(p.xz, D)); }
vec3 wor(vec3 q){ vec2 w = q.x*R + q.z*D; return vec3(w.x, q.y, w.y); }
const float SEA_R   = 3.1;
const float TABLE_Y = -0.78;
const float BOUND_R = 3.35;
const float BOUND_Y = 2.15;
const float SHORE_G = 1.6;                       // shore() never changes faster than this
const float WAVE_K  = 5.46, WAVE_W = 1.5;        // wavelength 1.15, one wave every 4.2 s
const float RIDE_T  = 3.*TAU/WAVE_W;             // the surfer takes every third wave
const float REEF_C  = .30;
const float BUSH_C  = .38;
const vec2  HUT     = vec2(1.62, -.62);          // these are (f, c)
const vec2  FIRE    = vec2(.80, 1.72);
const vec2  CASTLE  = vec2(.30, .62);
const vec2  NEST    = vec2(.98, .12);
const vec2  ARCH    = vec2(-.72, -2.02);
const vec2  CHEST   = vec2(-1.55, 2.02);

vec2 along(vec2 q){ return vec2(.8660*q.x - .5*q.y, .5*q.x + .8660*q.y); }
float bay(float c){ return .15 - .07*c*c - .10*sin(1.3*c + .7); }
float shore(vec2 q){ vec2 a = along(q); return a.x - bay(a.y); }
vec2 at(vec2 fc){ float g = fc.x + bay(fc.y); return vec2(.8660*g + .5*fc.y, -.5*g + .8660*fc.y); }   // the exact inverse
vec2 at(float f, float c){ return at(vec2(f, c)); }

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
float gStorm, gRain, gNight, gTide, gWave, gBlow;
vec3  gL, gLCol;
float gSea;                                     // 1: map() includes the water
vec4  gPalm[7]; vec4 gCrown[7];                 // foot and height, crown and size
vec4  gShade[4];                                // umbrellas: foot, how far open
vec3  gSurf; vec2 gSurfD; float gStand, gSurfS; // surfer: board, heading, upright, size
vec3  gTurt; vec2 gTurtD;
vec3  gDol[6];                                  // two dolphins, head to tail
vec4  gFish[5];
float gCastle, gDay, gEve, gGlow, gHatch, gFest;
vec3  gLook;

float hutUp(){ return smoothstep(.26, .40, gAge); }

float ground(vec2 q){
  vec2 a = along(q); float f = a.x - bay(a.y);
  float h = f < 0. ? -.58*(1. - exp(.55*f)) : .42*(1. - exp(-.60*f));
  return h + .010*sin(4.3*q.x + 1.)*sin(3.7*q.y)*smoothstep(.3, .9, abs(f)) + .05*sin(2.*a.y + 1.)*smoothstep(1.2, 2.2, f);
}
// Waves follow the shore. They swell as they come in, lean, break and run up the sand.
float phase(float f, float c){ return -WAVE_K*f + WAVE_W*gT + .5*sin(1.1*c); }
float seaAt(vec2 a){
  float f = a.x, s = max(-f, 0.), p = phase(f, a.y);
  float crest = .5 + .5*sin(p + .55*cos(p));
  float swell = smoothstep(.02, .62, s)*(1. - .40*smoothstep(1.0, 2.5, s));
  return gTide + gWave*swell*(crest*crest - .35) + (.014 + .22*gWave)*sin(p + .9)*exp(-2.4*s)*.6 + .003*sin(7.*a.y + 3.*f - 1.7*gT);
}
float seaH(vec2 q){ vec2 a = along(q); return seaAt(vec2(a.x - bay(a.y), a.y)); }

// One loop is three waves long: ride a crest in, then paddle out around the break.
vec2 rideAt(float u){
  u = fract(u);
  float k = clamp(u/.32, 0., 1.), c = mix(-.55, .80, k), s1 = 1.390 - .275*RIDE_T*.32;
  float s = (.5*PI + TAU - WAVE_W*u*RIDE_T - .5*sin(1.1*c))/WAVE_K - .05;
  if (u > .32){
    float b = (u - .32)/.68, e = b*b*(3. - 2.*b);
    float s0 = (.5*PI + TAU - WAVE_W*.32*RIDE_T - .5*sin(.88))/WAVE_K - .05, s9 = (.5*PI + TAU + .5*sin(.605))/WAVE_K - .05;
    s = mix(s0, s9, e); c = mix(.80, -.55, e) + .30*sin(PI*b);
  }
  return vec2(-s, c);
}
vec3 turtleAt(float t, float h, float season){  // swims by day, climbs the beach on summer nights
  float hh = mod(h - 12., 24.), k = clamp(min((hh - 8.5)/3., (17.5 - hh)/3.), 0., 1.)*season;
  vec2 a = mix(vec2(-1.50 + .24*cos(t*.21), .62 + .36*sin(t*.21)), vec2(mix(-1.1, NEST.x - .10, smoothstep(.2, 1., k)), NEST.y), smoothstep(0., .22, k)), q = at(a);
  return vec3(q.x, max(ground(q) + .012, gTide - .17 + .02*sin(t*.5)), q.y);
}
vec3 dolphinAt(float a){
  vec2 q = at(-2.05 + .22*cos(a), -.25 + .95*sin(a));
  return vec3(q.x, gTide - .15 + .50*pow(.5 + .5*cos(2.*a), 4.), q.y);
}

void setClock(float t, float age, float day){
  gT = t; gAge = age; gS = fract(age); gHour = fract(day)*24.;
  float s = gS, h = gHour, hh = mod(h - 12., 24.);
  gStorm = pulse(s, .56, .60, .66, .70);
  gRain  = max(gStorm, .5*pulse(s, .19, .20, .215, .225));
  gTide  = .040*sin(2.*TAU*day);                // low at 9 and 21, high at 3 and 15
  gWave  = .088 + .050*gStorm + .016*pulse(s, .28, .34, .42, .48);
  gBlow  = .015*sin(t*.8) + gStorm*(.22 + .030*sin(t*2.1) + .020*sin(t*3.7));

  float len = 12. + 1.6*cos(TAU*(s - .31)), rise = 12. - .5*len, set = 12. + .5*len;
  bool isDay = h > rise && h < set;
  float a = isDay ? (h - rise)/len*PI : mod(h - set, 24.)/(24. - len)*PI;
  float up = sin(a), e = isDay ? up : -up;
  gNight = 1. - smoothstep(-.2, .22, e);
  gL = normalize(vec3(-cos(a), .12 + up*1.15, .55));        // sunset over the sea
  gLCol = isDay ? mix(vec3(1., .40, .15), vec3(1., .90, .74), smoothstep(.05, .6, up))*1.75*smoothstep(0., .22, up)
                : vec3(.30, .42, .75)*.70*smoothstep(0., .25, up);
  gLCol *= 1. - .68*max(gStorm, .5*gRain);

  // Palms sprout in the first year. A gale bends the crowns downwind, towards the land.
  float grown = .22 + .78*smoothstep(.02, 1.2, age);
  vec3 spot[7] = vec3[7](vec3(1.28, -1.62, .92), vec3(1.12, -.02, 1.02), vec3(1.95, .10, .84), vec3(1.42, 1.02, .96), vec3(1.88, 1.30, .74), vec3(2.25, -1.05, .90), vec3(1.30, 2.05, .80));
  for (int i = 0; i < 7; i++){
    float f = float(i); vec2 q = at(spot[i].xy), lean = -(.20 + .14*h11(f + 2.))*vec2(.866, -.5) + .12*(h11(f + 7.) - .5)*vec2(.5, .866);
    lean += (gBlow + .010*sin(t*1.1 + f*2.))*vec2(.95, .1);
    float high = spot[i].z*grown;
    gPalm[i] = vec4(q.x, ground(q) - .02, q.y, high);
    gCrown[i] = vec4(q.x + lean.x*grown, gPalm[i].y + high*(1. - .22*dot(lean, lean)), q.y + lean.y*grown, grown);
  }

  float season = pulse(s, .10, .15, .50, .55)*smoothstep(.46, .54, age);
  gDay = season*smoothstep(8., 9., h)*(1. - smoothstep(17.8, 18.8, h));
  gEve = season*smoothstep(6.9, 7.6, hh)*(1. - smoothstep(13., 14., hh));
  vec2 um[4] = vec2[4](vec2(.72, -1.42), vec2(.86, -.78), vec2(.98, .72), vec2(.70, 1.18));
  for (int i = 0; i < 4; i++){ vec2 q = at(um[i]); gShade[i] = vec4(q.x, ground(q), q.y, gDay); }
  gCastle = season*smoothstep(8.6, 12.5, h)*(1. - smoothstep(13.6, 15.4, h));     // the afternoon tide takes it

  float u = t/RIDE_T; vec2 fc = rideAt(u), q = at(fc), n = at(rideAt(u + .03)) - at(rideAt(u - .03));
  gSurf = vec3(q.x, seaH(q) + .012, q.y); gSurfD = normalize(n + vec2(1e-3, 2e-3)); u = fract(u);
  gStand = smoothstep(0., .05, u)*(1. - smoothstep(.28, .34, u)); gSurfS = gDay;

  float laying = pulse(s, .22, .26, .38, .42)*smoothstep(.3, .4, age);
  gTurt = turtleAt(t, h, laying); vec3 v = turtleAt(t + .3, h + .04, laying) - gTurt;
  gTurtD = normalize(v.xz + vec2(-.0004, .0002));
  gHatch = pulse(s, .42, .44, .52, .54)*smoothstep(.4, .5, age);
  for (int i = 0; i < 6; i++) gDol[i] = dolphinAt(t*.42 - (i > 2 ? .62 : 0.) - .11*float(i % 3));
  for (int i = 0; i < 5; i++){
    float f = float(i), w = -t*.27 + f*1.257 + .3*sin(f*4.); vec2 b = at(-1.72 + .34*cos(w), 1.55 + .46*sin(w)), d = at(-1.72 + .34*cos(w - .02), 1.55 + .46*sin(w - .02)) - b;
    gFish[i] = vec4(b.x, -.17 + .035*sin(w*3. + f), b.y, atan(d.x, d.y));
  }
  gGlow = pulse(s, .30, .36, .48, .54)*smoothstep(.75, 1., gNight);               // plankton lights the breakers
  gFest = pulse(s, .82, .86, .93, .96)*smoothstep(6.6, 7.6, hh)*(1. - smoothstep(11.4, 12.4, hh));
  vec2 lf = at(FIRE), ls = at(-.85, .25);
  gLook = wor(mix(mix(vec3(ls.x, .10, ls.y), gSurf, .45*gDay), vec3(lf.x, .28, lf.y), smoothstep(6.6, 7.6, hh)*(1. - smoothstep(16., 18., hh))));
  vec2 ln = at(.45, NEST.y); gLook = mix(gLook, wor(vec3(ln.x, .10, ln.y)), gHatch*pulse(h, 4.6, 5.2, 9., 10.));
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
// The host runs setClock in a vertex shader, captures these rows in a buffer, and
// every pass reads them back. Add a clock global here when you add one above.
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i == 0) return vec4(gT, gAge, gS, gHour);
  if (i == 1) return vec4(gStorm, gRain, gNight, gTide);
  if (i == 2) return vec4(gL, gWave);
  if (i == 3) return vec4(gLCol, gBlow);
  if (i == 4) return vec4(gSurf, gStand);
  if (i == 5) return vec4(gSurfD, gTurtD);
  if (i == 6) return vec4(gTurt, gSurfS);
  if (i == 7) return vec4(gLook, gCastle);
  if (i == 8) return vec4(gDay, gEve, gGlow, gHatch);
  if (i == 9) return vec4(gFest, 0., 0., 0.);
  if (i == 10) return gPalm[0];
  if (i == 11) return gPalm[1];
  if (i == 12) return gPalm[2];
  if (i == 13) return gPalm[3];
  if (i == 14) return gPalm[4];
  if (i == 15) return gPalm[5];
  if (i == 16) return gPalm[6];
  if (i == 17) return gCrown[0];
  if (i == 18) return gCrown[1];
  if (i == 19) return gCrown[2];
  if (i == 20) return gCrown[3];
  if (i == 21) return gCrown[4];
  if (i == 22) return gCrown[5];
  if (i == 23) return gCrown[6];
  if (i == 24) return gShade[0];
  if (i == 25) return gShade[1];
  if (i == 26) return gShade[2];
  if (i == 27) return gShade[3];
  if (i == 28) return vec4(gDol[0], 0.);
  if (i == 29) return vec4(gDol[1], 0.);
  if (i == 30) return vec4(gDol[2], 0.);
  if (i == 31) return vec4(gDol[3], 0.);
  if (i == 32) return vec4(gDol[4], 0.);
  if (i == 33) return vec4(gDol[5], 0.);
  if (i == 34) return gFish[0];
  if (i == 35) return gFish[1];
  if (i == 36) return gFish[2];
  if (i == 37) return gFish[3];
  if (i == 38) return gFish[4];
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gT = uClockRow[0].x;
  gAge = uClockRow[0].y;
  gS = uClockRow[0].z;
  gHour = uClockRow[0].w;
  gStorm = uClockRow[1].x;
  gRain = uClockRow[1].y;
  gNight = uClockRow[1].z;
  gTide = uClockRow[1].w;
  gL = uClockRow[2].xyz;
  gWave = uClockRow[2].w;
  gLCol = uClockRow[3].xyz;
  gBlow = uClockRow[3].w;
  gSurf = uClockRow[4].xyz;
  gStand = uClockRow[4].w;
  gSurfD = uClockRow[5].xy;
  gTurtD = uClockRow[5].zw;
  gTurt = uClockRow[6].xyz;
  gSurfS = uClockRow[6].w;
  gLook = uClockRow[7].xyz;
  gCastle = uClockRow[7].w;
  gDay = uClockRow[8].x;
  gEve = uClockRow[8].y;
  gGlow = uClockRow[8].z;
  gHatch = uClockRow[8].w;
  gFest = uClockRow[9].x;
  gPalm[0] = uClockRow[10];
  gPalm[1] = uClockRow[11];
  gPalm[2] = uClockRow[12];
  gPalm[3] = uClockRow[13];
  gPalm[4] = uClockRow[14];
  gPalm[5] = uClockRow[15];
  gPalm[6] = uClockRow[16];
  gCrown[0] = uClockRow[17];
  gCrown[1] = uClockRow[18];
  gCrown[2] = uClockRow[19];
  gCrown[3] = uClockRow[20];
  gCrown[4] = uClockRow[21];
  gCrown[5] = uClockRow[22];
  gCrown[6] = uClockRow[23];
  gShade[0] = uClockRow[24];
  gShade[1] = uClockRow[25];
  gShade[2] = uClockRow[26];
  gShade[3] = uClockRow[27];
  gDol[0] = uClockRow[28].xyz;
  gDol[1] = uClockRow[29].xyz;
  gDol[2] = uClockRow[30].xyz;
  gDol[3] = uClockRow[31].xyz;
  gDol[4] = uClockRow[32].xyz;
  gDol[5] = uClockRow[33].xyz;
  gFish[0] = uClockRow[34];
  gFish[1] = uClockRow[35];
  gFish[2] = uClockRow[36];
  gFish[3] = uClockRow[37];
  gFish[4] = uClockRow[38];
}
#endif
#endif

// ---- Plants ----------------------------------------------------------------
float seg2(vec2 p, vec2 a, vec2 b){ vec2 q = p - a, d = b - a; return length(q - d*clamp(dot(q, d)/dot(d, d), 0., 1.)); }

// One tier of fronds: a sector fold, then a drooping ribbon along x.
float fronds(float y0, float r, float g, float n, vec2 a, vec2 b, vec2 c, float wide){
  float sec = TAU/n; g -= sec*floor(g/sec + .5);
  float x = r*cos(g), w = abs(r*sin(g));
  float half_ = wide*smoothstep(-.02, .10, x)*smoothstep(c.x + .02, c.x*.45, x);
  float y = y0 + .45*w, d = min(seg2(vec2(x, y), vec2(0), a), min(seg2(vec2(x, y), a, b), seg2(vec2(x, y), b, c)));
  return (length(vec2(max(w - half_, 0.), d)) - .0045)*.80;
}
void palms(inout vec3 res, vec3 q){
  float far = max(max((.45 - shore(q.xz))/SHORE_G, q.y - 1.60), 0.);        // most rays never come near a palm
  if (far > min(.10, res.x)){ if (far < res.x) res = vec3(far, 0., 0.); return; }
  // Fronds are the costly part. No point is inside more than two crowns, so find the two
  // nearest and use the third as a bound. Keep that in mind when you plant another palm.
  vec3 near = vec3(1e3); ivec2 id = ivec2(0);
  for (int i = 0; i < 7; i++){ own(res, O_PALM, float(i));
    vec3 foot = gPalm[i].xyz, top = gCrown[i].xyz; float z = gCrown[i].w, c = length(q - top) - .42*z;
    if (c < near.x){ near = vec3(c, near.xy); id = ivec2(i, id.x); }
    else if (c < near.y){ near = vec3(near.x, c, near.y); id.y = i; }
    else near.z = min(near.z, c);
    float b = sdCapsule(q, foot, top, .13, .13);
    if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    vec3 p1 = foot + (top - foot)*vec3(.16, .38, .16), p2 = foot + (top - foot)*vec3(.52, .74, .52);     // the trunk curves up
    b = min(sdCapsule(q, foot, p1, .036*z, .025*z), min(sdCapsule(q, p1, p2, .025*z, .021*z), sdCapsule(q, p2, top, .021*z, .019*z)));
    if (b < res.x) res = vec3(b, M_BARK, float(i));
  }
  if (near.z < res.x) res = vec3(near.z, 0., 0.);
  for (int k = 0; k < 2; k++){ own(res, O_PALM, float(id[k]));
    float cr = near[k];
    if (cr > min(.05, res.x)){ if (cr < res.x) res = vec3(cr, 0., 0.); return; }
    float f = float(id[k]), z = gCrown[id[k]].w; vec3 l = (q - gCrown[id[k]].xyz)/z; l.y += .55*gBlow*l.x*1.6;       // the crown tips with the wind
    float d = min(length(l - vec3(.030, -.028, .012)), min(length(l - vec3(-.020, -.032, .026)), length(l - vec3(-.006, -.030, -.032)))) - .021;
    d *= .84*z; if (d < res.x) res = vec3(d, M_NUT, f);
    float t = atan(l.z, l.x) + f*1.7, r = length(l.xz);
    d = fronds(l.y, r, t, 8., vec2(.14, .035), vec2(.26, -.030), vec2(.345, -.150), .040);
    d = min(d, fronds(l.y, r, t + .4, 6., vec2(.10, .090), vec2(.20, .100), vec2(.290, .030), .036))*.84*z;
    if (d < res.x) res = vec3(d, M_FROND, f);
  }
}

// Shrubs behind the beach, one per cell.
void bushes(inout vec3 res, vec3 q){
  float f = shore(q.xz), b = max(max((1.45 - f)/SHORE_G, q.y - .80), 0.);
  if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  vec2 c = floor(q.xz/BUSH_C), r2 = h22(c + 17.), m = (c + .5 + (r2 - .5)*.14)*BUSH_C, e = abs(q.xz - (c + .5)*BUSH_C); own(res, O_BUSH, c.x + 257.*c.y);
  float wall = .5*BUSH_C - max(e.x, e.y) + .022;
  if (wall < res.x) res = vec3(wall, 0., 0.);
  float k = h21(c + 5.);
  if (k > .80 || length(m) > 2.84 || shore(m) < 1.62 || length(m - at(HUT)) < .60) return;
  float z = (.62 + .38*r2.x)*(.35 + .65*smoothstep(0., .9, gAge)), a = k*40.; vec3 t = q - vec3(m.x, ground(m), m.y);
  float d = length(t - vec3(0, .06*z, 0)) - .098*z;
  d = smin(d, length(t - z*vec3(.055*cos(a), .115, .055*sin(a))) - .070*z, .03);
  d = smin(d, length(t - z*vec3(-.055*cos(a), .070, -.055*sin(a))) - .070*z, .03);
  d = (d + .010*z*sin(42.*t.x)*sin(42.*t.y + a)*sin(42.*t.z))/1.35;
  if (d < res.x) res = vec3(d, M_BUSH, k);
}

// The reef, one coral per cell on the deeper sea bed.
void reef(inout vec3 res, vec3 q){
  float f = shore(q.xz), b = max(max((f + 1.10)/SHORE_G, q.y + .02), 0.);
  b = max(b, length(q.xz) - 3.03);                 // no coral outside the slab
  if (b > min(.05, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  vec2 c = floor(q.xz/REEF_C), r2 = h22(c + 23.), m = (c + .5 + (r2 - .5)*.2)*REEF_C, e = abs(q.xz - (c + .5)*REEF_C); own(res, O_CORAL, c.x + 257.*c.y);
  float wall = .5*REEF_C - max(e.x, e.y) + .026;     // corals stay this far inside their cell
  if (wall < res.x) res = vec3(wall, 0., 0.);
  float k = h21(c + 9.), d;
  if (k > .74 || shore(m) > -1.25 || length(m) > 2.93 || length(m - at(CHEST)) < .22) return;
  vec3 t = q - vec3(m.x, ground(m) - .008, m.y); float id = floor(r2.x*4.) + .5*r2.y, z = .75 + .25*r2.y;
  if (r2.x < .25){ d = (length(t - vec3(0, .012, 0)) - .072*z + .004*sin(70.*t.x + 6.*sin(30.*t.z)))*.72; }                // brain
  else if (r2.x < .55){                                                                                                 // antlers
    vec3 v = vec3(abs(t.x), t.y, t.z);
    d = min(sdCapsule(t, vec3(0), vec3(0, .10, .012)*z, .014, .008), sdCapsule(v, vec3(0, .02, 0), vec3(.062, .085, -.016)*z, .012, .007));
    d = min(d, min(sdCapsule(v, vec3(.036, .058, -.009)*z, vec3(.040, .115, .024)*z, .008, .005), sdCapsule(t, vec3(0, .02, 0), vec3(-.008, .075, .064)*z, .011, .007)));
  }
  else if (r2.x < .75) d = max(abs(length(t - vec3(0, .115, 0)*z) - .085*z) - .006, t.y - .085*z);                         // cup
  else {                                                                                                                // weed
    float sw = .018*sin(gT*1.1 + k*30.);
    d = min(sdCapsule(t, vec3(0), vec3(sw, .17*z, 0), .010, .004), min(sdCapsule(t, vec3(.02, 0, .01), vec3(.034 + sw, .13*z, .02), .009, .004), sdCapsule(t, vec3(-.02, 0, -.01), vec3(-.030 + sw, .11*z, -.02), .009, .004)));
  }
  if (d < res.x) res = vec3(d, M_CORAL, id);
}

// ---- Things people brought -------------------------------------------------
void hut(inout vec3 res, vec3 q){
  own(res, O_BEACH_HUT, 0.);
  float up = hutUp(); if (up <= 0.) return;
  vec2 h = at(HUT); q -= vec3(h.x, ground(h) + .03 - 1.1*(1. - up), h.y);
  float b = length(max(vec2(length(q.xz) - .46, abs(q.y - .30) - .42), 0.));
  if (b > min(.12, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float r = length(q.xz), d = sdCyl(q - vec3(0, .015, 0), .36, .018, .004);
  if (d < res.x) res = vec3(d, M_WOOD, 0.);
  d = sdCyl(q - vec3(0, .15, 0), .225, .15, .006);
  if (d < res.x) res = vec3(d, M_WALL, 0.);
  float a = q.y - .26; vec2 n = vec2(.6402, .7682);                                                      // two layers of thatch
  d = min(max(dot(vec2(r, a - .30), n), -a), max(dot(vec2(r, a - .355), n), .13 - a));
  d = max(d - .006, -a - .02);
  if (d < res.x) res = vec3(d, M_ROOF, 0.);
  for (int i = 0; i < 3; i++){ own(res, O_SURFBOARD, float(i));                                                                           // boards against the wall
    float w = 2.62 + .30*float(i), cs = cos(w), sn = sin(w);
    vec3 l = vec3(-sn*q.x + cs*q.z, q.y - .185, cs*q.x + sn*q.z - .262);
    l.yz = vec2(.978*l.y + .208*l.z, .978*l.z - .208*l.y);
    const float LL = .165, WW = .036, A = (LL*LL + WW*WW)/(2.*WW);
    d = max(length(vec2(abs(l.x) + A - WW, l.y)) - A, abs(l.z) - .005) - .002;
    if (d < res.x) res = vec3(d, M_BOARD, float(i) + 1.);
  }
  vec3 k = vec3(q.x*.0 + dot(q.xz, vec2(-.5, -.866)), q.y, dot(q.xz, vec2(-.866, .5)));                  // two torches at the steps, seaward
  k.x = abs(k.x) - .17; own(res, O_BEACH_HUT, 0.); k.z -= .37;
  d = sdCapsule(k, vec3(0, -.10, 0), vec3(0, .24, 0), .008, .010);
  if (d < res.x) res = vec3(d, M_WOOD, 1.);
  d = sdCapsule(k, vec3(0, .25, 0), vec3(0, .275, 0), .015, .011);
  if (d < res.x) res = vec3(d, M_TORCH, 0.);
}

// l: x across, y up, z forward, feet near 0. Limbs are mirrored.
void person(inout vec3 res, vec3 l, float z, float hip, vec3 kn, vec3 ft, vec3 hand, float id){
  l /= z; vec3 m = vec3(abs(l.x), l.yz);
  vec3 sh = vec3(.030, hip + .094, 0), el = .5*(sh + hand) + vec3(.012, -.010, -.006);
  float d = smin(sdCapsule(l, vec3(0, hip + .035, 0), vec3(0, hip + .092, .002), .029, .030), sdCapsule(m, vec3(.014, hip, .0), kn, .019, .014), .01);
  d = min(d, sdCapsule(m, kn, ft, .014, .010));
  d = min(d, min(sdCapsule(m, sh, el, .013, .011), sdCapsule(m, el, hand, .011, .009)));
  d = min(d, length(l - vec3(0, hip + .150, .004)) - .029)*z;
  if (d < res.x) res = vec3(d, M_SKIN, id);
  d = min(sdCapsule(l, vec3(0, hip + .002, 0), vec3(0, hip + .030, 0), .0325, .0315), sdCapsule(m, vec3(.014, hip, 0), mix(vec3(.014, hip, 0), kn, .55), .0225, .0195));
  if (mod(id, 2.) > .5) d = min(d, sdCapsule(l, vec3(0, hip + .068, .003), vec3(0, hip + .080, .003), .0325, .0325));
  d *= z; if (d < res.x) res = vec3(d, M_CLOTH, id);
  d = (length(l - vec3(0, hip + .159, -.006)) - .030)*z;
  if (d < res.x) res = vec3(d, M_CLOTH, id + 10.);
}

void sunshades(inout vec3 res, vec3 q){
  if (gDay < .01) return;
  for (int i = 0; i < 4; i++){ own(res, O_SUNSHADE, float(i));
    vec3 l = q - gShade[i].xyz; float f = float(i), b = length(l - vec3(.06, .13, .03)) - .36;
    if (b > min(.10, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    float o = gDay, r = mix(.022, .185, o), h = mix(.17, .075, o), sink = .5*(1. - o);
    vec3 k = l + vec3(0, sink, 0);
    float d = sdCapsule(k, vec3(0, -.03, 0), vec3(0, .325, 0), .006, .006);
    if (d < res.x) res = vec3(d, M_WOOD, 1.);
    float y = k.y - .34;
    d = max(dot(vec2(length(k.xz), y), normalize(vec2(h, r))), -h - y);
    d -= .002;                                   // solid: a thin shell leaves rings in its shadow
    if (d < res.x) res = vec3(d, M_SHADE, f);
    vec3 t = vec3(.866*l.x - .5*l.z - .02, l.y - .005 + .03*(1. - o), .5*l.x + .866*l.z - .165);          // towel, down the slope
    t.y += .20*(-t.x);
    d = sdBox(t, vec3(.150, .004, .055))*.95;
    if (d < res.x) res = vec3(d, M_TOWEL, f);
    own(res, O_PERSON, float(i)); if (i != 1) person(res, vec3(t.z, t.x + .125, t.y - .026), .95*o, .115, vec3(.018, .060, .006), vec3(.020, .008, 0), vec3(.048, .125 - .03*f*.3, .004), f + 1.);
  }
}

void castle(inout vec3 res, vec3 q){
  own(res, O_SANDCASTLE, 0.);
  vec2 c = at(CASTLE); vec3 l = q - vec3(c.x, ground(c) - .012, c.y);
  float b = length(l - vec3(.05, .07, .05)) - .28;
  if (gCastle < .01 && gDay < .01) return;
  if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  if (gCastle > .01){
    float z = gCastle, d; vec3 v = vec3(abs(l.x), l.y, abs(l.z));
    d = sdBox(l - vec3(0, .022*z, 0), vec3(.062, .026*z, .062)) - .003;
    vec2 n = normalize(vec2(.060, .024));
    d = min(d, max(length(v.xz - .062) - .021, abs(v.y - .036*z) - .042*z));
    d = min(d, max(dot(vec2(length(v.xz - .062), v.y - .130*z), n), .074*z - v.y));
    d = min(d, max(length(l.xz) - .029, abs(l.y - .055*z) - .062*z));
    d = min(d, max(dot(vec2(length(l.xz), l.y - .190*z), n), .115*z - l.y));
    if (d < res.x) res = vec3(d, M_CASTLE, 0.);
    d = min(sdCapsule(l, vec3(0, .17*z, 0), vec3(0, .235*z, 0), .003, .002), sdBox(l - vec3(.020, .222*z, 0), vec3(.018, .010*z, .001)) - .001);
    if (d < res.x) res = vec3(d, M_CLOTH, 5.);
  }
  if (gDay > .01){ own(res, O_PERSON, 10.);                               // the builder kneels on the dry side
    vec3 k = l - vec3(.155, .012, .02); float dig = .012*sin(gT*5.);
    k = vec3(k.z, k.y, -k.x);
    person(res, k, .72*gDay, .050, vec3(.030, .016, .050), vec3(.030, .012, -.030), vec3(.022, .060 + dig, .085), 0.);
  }
}

void campfire(inout vec3 res, vec3 q){
  own(res, O_CAMPFIRE, 0.);
  float up = smoothstep(.44, .50, gAge); if (up < .01) return;
  vec2 c = at(FIRE); vec3 l = q - vec3(c.x, ground(c), c.y);
  float b = length(l - vec3(0, .06, 0)) - .44;
  if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float a = atan(l.z, l.x), s6 = TAU/6., g = a - s6*floor(a/s6 + .5), r = length(l.xz), d;
  vec3 v = vec3(r*cos(g), l.y, r*sin(g));
  d = sdCapsule(v, vec3(.060, .0, 0), vec3(.006, .070, 0), .010, .007)*up;
  if (d < res.x) res = vec3(d, M_WOOD, 2.);
  d = (length(vec3(r*cos(g) - .095, l.y - .004, r*sin(g))) - .020*up);
  if (d < res.x) res = vec3(d, M_STONE, 1.);
  if (gEve > .01) for (int i = 0; i < 3; i++){   // friends around it
    float w = 2.9 + 1.45*float(i), sw = .05*sin(gT*1.6 + 2.*float(i)); vec2 e = vec2(cos(w), sin(w));
    vec3 k = l - vec3(.27*e.x, -.010 + .27*.17*dot(e, vec2(.866, -.5)), .27*e.y);
    b = length(k - vec3(0, .1, 0)) - .16; if (b > min(.05, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    k = vec3(k.x*e.y - k.z*e.x, k.y, -(k.x*e.x + k.z*e.y)); k.x += sw*k.y;
    own(res, O_PERSON, 20. + float(i)); person(res, k, .95*gEve, .034, vec3(.030, .078, .066), vec3(.030, .010, .108), i == 1 ? vec3(.034, .150, .058) : vec3(.022, .080, .074), float(i) + 2.);
  }
}

void surfer(inout vec3 res, vec3 q){
  own(res, O_SURFER, 0.);
  if (gSurfS < .02) return;
  vec3 l = q - gSurf; float b = length(l - vec3(0, .08, 0)) - .27;
  if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  l = vec3(dot(l.xz, vec2(gSurfD.y, -gSurfD.x)), l.y, dot(l.xz, gSurfD));
  float tilt = .16*gStand; l.yz = vec2(l.y*cos(tilt) + l.z*sin(tilt), l.z*cos(tilt) - l.y*sin(tilt));      // nose down the face
  l /= gSurfS;
  const float LL = .175, WW = .040, A = (LL*LL + WW*WW)/(2.*WW);
  float d = (max(length(vec2(abs(l.x) + A - WW, l.z)) - A, abs(l.y) - .006) - .003)*gSurfS;
  if (d < res.x) res = vec3(d, M_BOARD, 0.);
  float a = gStand*.5*PI, c = cos(a), s = sin(a), pd = (1. - gStand)*.05*sin(gT*4.);
  vec3 o = l - vec3(0, .012 + .024*c, -.10*c - .01), k = vec3(o.x, s*o.y + c*o.z, s*o.z - c*o.y);
  person(res, k, gSurfS, mix(.095, .075, gStand), mix(vec3(.018, .050, 0), vec3(.042, .046, .022), gStand), mix(vec3(.018, .006, 0), vec3(.040, .004, -.004), gStand),
         mix(vec3(.062, .165 + pd, .020 + abs(pd)*.4), vec3(.108, .176 + .012*sin(gT*3.), .020), gStand), 4.);
}

// ---- Rock and animals ------------------------------------------------------
void arch(inout vec3 res, vec3 q){
  own(res, O_ROCK_ARCH, 0.);
  vec2 c = at(ARCH); vec3 l = q - vec3(c.x, 0, c.y);
  l = vec3(.94*l.x - .34*l.z, l.y, .34*l.x + .94*l.z);
  float b = length(max(abs(l - vec3(.03, .12, 0)) - vec3(.56, .62, .26), 0.));
  if (b > min(.12, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float d = sdCapsule(l, vec3(-.36, -.46, 0), vec3(-.27, .36, .01), .175, .125);
  d = smin(d, sdCapsule(l, vec3(.33, -.46, .02), vec3(.29, .28, 0), .155, .105), .06);
  d = smin(d, sdCapsule(l, vec3(-.27, .40, .01), vec3(.27, .34, 0), .125, .105), .10);
  d = (d + .020*sin(9.*l.x + 2.)*sin(11.*l.y)*sin(10.*l.z + 1.) + .007*sin(27.*l.y + 3.*l.x))/1.45;
  if (d < res.x) res = vec3(d, M_STONE, 0.);
}

void turtle(inout vec3 res, vec3 l, float z, float id){                            // l: x across, z forward
  own(res, O_TURTLE, id);
  l /= z; vec3 m = vec3(abs(l.x), l.yz); float st = sin(gT*(id > 0. ? 9. : 2.2) + id);
  float d = max(length(l*vec3(1.12, 1.9, 1.) + vec3(0, .030, 0)) - .105, -l.y - .008)*.52*z;
  if (d < res.x) res = vec3(d, M_SHELL, id);
  d = min(sdCapsule(l, vec3(0, .006, .08), vec3(0, .020, .125), .017, .021), sdCapsule(m, vec3(.055, .0, .062), vec3(.150, -.004 + .012*st, .040 + .030*st), .017, .008));
  d = min(d, sdCapsule(m, vec3(.050, .0, -.070), vec3(.090, -.004, -.115 - .012*st), .014, .008))*z;
  if (d < res.x) res = vec3(d, M_TURTLE, id);
}
void turtles(inout vec3 res, vec3 q){
  vec3 l = q - gTurt; float b = length(l) - .20;
  if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
  else {
    l = vec3(dot(l.xz, vec2(gTurtD.y, -gTurtD.x)), l.y, dot(l.xz, gTurtD));
    turtle(res, l, 1.05, 0.);
  }
  if (gHatch < .02) return;                      // seven hatchlings race to the sea at dawn
  vec2 n = at(NEST), w = at(-.15, NEST.y); 
  b = sdCapsule(q, vec3(n.x, ground(n), n.y), vec3(w.x, ground(w), w.y), .22, .22);
  if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  for (int i = 0; i < 7; i++){
    float f = float(i), k = clamp((gHour - 5.2 - .28*f)/2.6, 0., 1.); if (k <= 0. || k >= 1.) continue;
    vec2 a = vec2(mix(NEST.x, -.22, k), NEST.y + .16*sin(f*2.4)*smoothstep(0., .4, k)), g = at(a);
    vec3 v = q - vec3(g.x, max(ground(g), seaH(g) - .01) + .004, g.y);
    v = vec3(dot(v.xz, vec2(-.5, -.866)), v.y, dot(v.xz, vec2(-.866, .5)));
    turtle(res, v, .36*gHatch*smoothstep(0., .06, k)*smoothstep(1., .94, k) + .001, f + 1.);
  }
}

void dolphins(inout vec3 res, vec3 q){
  if (gAge < .1) return;
  for (int i = 0; i < 2; i++){ own(res, O_DOLPHIN, float(i));
    vec3 a = gDol[i*3], m = gDol[i*3 + 1], c = gDol[i*3 + 2];
    float b = length(q - m) - .30;
    if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    vec3 f = normalize(a - m), g = normalize(m - c), s = normalize(cross(f, vec3(0, 1, 0))), u = cross(s, f);
    float d = smin(sdCapsule(q, a, m, .032, .048), sdCapsule(q, m, c, .048, .014), .03);
    d = smin(d, sdCapsule(q, a, a + f*.055 - u*.006, .016, .009), .012);
    d = smin(d, sdCapsule(q, m + u*.035, m + u*.090 - f*.040, .014, .004), .012);
    for (int j = -1; j <= 1; j += 2){
      vec3 v = s*float(j);
      d = smin(d, sdCapsule(q, c, c + v*.060 - g*.035, .011, .004), .010);
      d = smin(d, sdCapsule(q, mix(a, m, .45) + v*.03 - u*.02, mix(a, m, .45) + v*.075 - u*.05 - f*.035, .012, .005), .010);
    }
    if (d < res.x) res = vec3(d, M_DOLPHIN, float(i));
  }
}

void crabs(inout vec3 res, vec3 q){
  if (gAge < .1) return;
  for (int i = 0; i < 3; i++){ own(res, O_CRAB, float(i));
    float f = float(i), w = gT*(.21 + .05*f) + f*2.; vec2 c = at(.26 + .12*f + .04*sin(w*1.7), -.62 + .92*f + .22*sin(w));
    vec3 l = q - vec3(c.x, ground(c) + .016, c.y); float b = length(l) - .085;
    if (b > min(.03, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    l = vec3(dot(l.xz, vec2(.5, .866)), l.y, dot(l.xz, vec2(-.866, .5)));          // walks sideways along the shore
    vec3 m = vec3(abs(l.x), l.yz); float wave = .010*sin(gT*3. + f);
    float d = (length(l*vec3(.8, 1.5, 1.)) - .021)*.62;
    d = min(d, sdCapsule(m, vec3(.018, 0, .012), vec3(.036, .016, .028), .005, .005));
    d = min(d, length(m - vec3(.034, .028 + wave, .036)) - .0095);
    d = min(d, sdCapsule(m, vec3(.018, 0, 0), vec3(.042, -.014, .004), .005, .003));
    d = min(d, sdCapsule(m, vec3(.016, 0, -.010), vec3(.038, -.014, -.018), .005, .003));
    d = min(d, sdCapsule(m, vec3(.008, .010, .014), vec3(.009, .027, .018), .003, .0045));
    if (d < res.x) res = vec3(d, M_CRAB, f);
  }
}

void shoal(inout vec3 res, vec3 q){
  for (int i = 0; i < 5; i++){ own(res, O_FISH, float(i));
    vec3 l = q - gFish[i].xyz; float b = length(l) - .10;
    if (b > min(.04, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    float c = cos(gFish[i].w), s = sin(gFish[i].w), f = float(i);
    l = vec3(c*l.x - s*l.z, l.y, s*l.x + c*l.z); l.x += .008*sin(gT*7. + f*2. + l.z*36.);
    float d = sdCapsule(l*vec3(1.6, 1., 1.), vec3(0, 0, .022), vec3(0, 0, -.016), .022, .028)*.62;
    d = min(d, sdCapsule(vec3(l.x, abs(l.y), l.z), vec3(0, .004, -.034), vec3(0, .026, -.066), .007, .004)*.72);
    if (d < res.x) res = vec3(d, M_FISH, f);
  }
  vec2 c = at(CHEST); vec3 l = q - vec3(c.x, ground(c) + .028, c.y);                 // somebody lost this
  l = vec3(.8*l.x - .6*l.z, l.y, .6*l.x + .8*l.z); 
  own(res, O_TREASURE_CHEST, 0.); float d = min(sdBox(l, vec3(.062, .032, .040)) - .003, max(length(vec2(l.y - .050, l.z + .012)) - .040, max(abs(l.x) - .064, .050 - l.y)));
  if (d < res.x) res = vec3(d, M_CHEST, 0.);
  d = (length(l*vec3(.75, 1.3, 1.) - vec3(0, .040, .006)) - .034)*.75;
  if (d < res.x) res = vec3(d, M_CHEST, 1.);
}

void gulls(inout vec3 res, vec3 q){                  // they circle the arch
  vec2 h = at(ARCH); vec3 p = q - vec3(h.x, 0, h.y);
  float day = 1. - gNight;
  if (day < .02) return;
  for (int i = 0; i < 3; i++){ own(res, O_GULL, float(i));
    float f = float(i), a = gT*(.5 + .07*f) + f*2.1;
    vec3 c = vec3(.03 + (.45 + .13*f)*cos(a), .92 + .13*f + .04*sin(gT*.7 + f), .0 + (.45 + .13*f)*sin(a));
    float b = length(p - c) - .10;
    if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    vec3 q = (p - c)/day, s = vec3(cos(a), 0, sin(a)), v = vec3(-s.z, 0, s.x);
    q = vec3(abs(dot(q, s)), q.y, dot(q, v));   // wings mirror exactly
    float flap = .030*sin(gT*7. + f*2.);
    float d = sdCapsule(q, vec3(0, 0, -.020), vec3(0, 0, .024), .008, .010);
    d = min(d, sdCapsule(q, vec3(0), vec3(.040, .012 + flap*.5, .004), .006, .005));
    d = min(d, sdCapsule(q, vec3(.040, .012 + flap*.5, .004), vec3(.078, flap, -.014), .005, .003))*day;
    if (d < res.x) res = vec3(d, M_GULL, f);
  }
}

void clouds(inout vec3 res, vec3 p){
  for (int i = 0; i < 2; i++){ own(res, O_CLOUD, float(i));
    float f = float(i), a = gT*.045 + f*2.7 + 1.9, z = .62 + .38*gStorm - .12*f;
    vec3 q = p - vec3(1.78*cos(a), 1.74, 1.78*sin(a));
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
  // ground() is never steeper than .55, hence 1/sqrt(1 + .55^2).
  float d = sdCyl(p - vec3(0, ground(q.xz) - .62, 0), SEA_R, .62, .01)*.86;
  if (d < res.x) res = vec3(d, M_LAND, 0.);
  own(res, 0., 0.);
  reef(res, q);
  arch(res, q);
  surfer(res, q);
  turtles(res, q);
  dolphins(res, q);
  shoal(res, q);
  own(res, 0., 0.);                             // the water comes next
  return res;
}
vec3 map(vec3 p){
  vec3 q = loc(p), res = seaMap(p, q);
  if (gSea > .5){                                // a storm wave reaches a slope of about 1.1
    float d = sdCyl(p - vec3(0, seaH(q.xz) - .30, 0), SEA_R - .004, .30, .010)*.66;
    if (d < res.x) res = vec3(d, M_WATER, 0.);
  }
  own(res, 0., 0.);                             // the ground ends here
  palms(res, q);
  bushes(res, q);
  hut(res, q);
  sunshades(res, q);
  castle(res, q);
  campfire(res, q);
  crabs(res, q);
  float b = p.y - .78;                           // gulls and clouds live above this
  if (-b > min(.15, res.x)){ if (-b < res.x) res = vec3(-b, 0., 0.); }
  else { gulls(res, q); clouds(res, p); }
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
  float o = 0., w = 1.;
  for (int i = 1; i <= 4; i++){ float h = .04*float(i); o += w*(h - map(p + n*h).x); w *= .7; }
  return clamp(1. - 2.6*o, 0., 1.);
}

// ---- Shading ---------------------------------------------------------------
vec3 backdrop(vec3 rd){
  vec3 day = mix(vec3(.78, .80, .76), vec3(.20, .50, .72), smoothstep(-.25, .45, rd.y));
  day = mix(day, vec3(.44, .50, .55), .8*gRain);
  vec3 dusk = mix(vec3(1., .48, .27), vec3(.38, .25, .46), smoothstep(-.2, .35, rd.y));
  vec3 night = mix(vec3(.040, .064, .120), vec3(.012, .022, .060), smoothstep(-.2, .4, rd.y));
  vec3 c = mix(day, dusk, smoothstep(0., .45, gNight));
  return mix(c, night, smoothstep(.45, 1., gNight));
}
vec3 skyLight(){ return mix(vec3(.42, .52, .60), vec3(.075, .105, .21), gNight); }

float flicker(){ return .86 + .09*sin(gT*7.3) + .05*sin(gT*12.7 + 1.); }
float torchOn(){ return gNight*smoothstep(.40, .44, gAge)*(1. - .8*gStorm); }
vec3 firePos(){ vec2 c = at(FIRE); return vec3(c.x, ground(c) + .10, c.y); }
vec3 torchPos(float side){
  vec2 h = at(HUT); vec2 a = h + .37*vec2(-.866, .5) + .17*side*vec2(-.5, -.866);
  return vec3(a.x, ground(h) + .03 + .275, a.y);
}

// Broken water: the lip of the wave, lace left behind it, and the edge of the swash.
float foamAt(vec2 q, float depth){
  vec2 a = along(q); a.x -= bay(a.y);
  float s = -a.x, p = phase(a.x, a.y), x = .5 + .5*sin(p + .55*cos(p)), u = fract((p - .5*PI)/TAU);        // u grows seaward from the crest
  float rough = noise(q*17. + vec2(gT*.4, -gT*.3)), n1 = noise(q*7. + .15*gT), n2 = noise(q*15. - .1*gT);
  float lace = smoothstep(.62, .95, 1. - abs(2.*n1 - 1.))*.6 + smoothstep(.60, .95, 1. - abs(2.*n2 - 1.))*.5;
  float zone = smoothstep(-.05, .12, s)*smoothstep(1.02 + .8*gStorm, .55 + .6*gStorm, s + .25*(n1 - .5));
  float f = smoothstep(.80, .97, x + .10*(rough - .5))*zone;
  f = max(f, exp(-4.2*u)*zone*lace*1.3);
  f = max(f, smoothstep(.030, .004, depth)*(.30 + .70*rough)*smoothstep(.45, -.30, s));
  return clamp(f, 0., 1.);
}

vec3 landColor(vec3 p, vec3 n, out float wet){
  vec3 q = loc(p); wet = 0.;
  float nz = noise(q.xz*9.)*.6 + noise(q.xz*37.)*.4, r = length(p.xz), f = shore(q.xz);
  if (r > SEA_R - .02 && n.y < .6){              // the cut edge: sand over old coral
    float y = ground(q.xz) - p.y + .025*noise(vec2(atan(p.z, p.x)*9., 2.));
    vec3 c = mix(vec3(.70, .57, .38), vec3(.52, .39, .25), smoothstep(.05, .45, y));
    c *= .90 + .16*smoothstep(.3, .7, noise(vec2(atan(p.z, p.x)*3., y*38.)));
    return mix(c, vec3(.74, .68, .58), smoothstep(.68, .76, noise(vec2(atan(p.z, p.x)*24., p.y*15.)))*smoothstep(.12, .25, y)*.6);
  }
  vec3 sand = mix(vec3(.60, .45, .27), vec3(.70, .56, .36), nz);
  sand *= .95 + .05*sin(46.*(f + .05*noise(q.xz*4.)) + 3.*nz)*smoothstep(1.1, .5, f);                         // wind ripples
  vec2 g = q.xz*13., c = floor(g); float h = h21(c + 3.), e; vec2 v = fract(g) - .3 - .4*h22(c + 8.);
  if (h < .10 && f > .02 && f < .75){                                                                       // starfish and shells
    e = length(v) - (.10 + .055*cos(5.*atan(v.y, v.x) + h*60.));
    sand = mix(sand, h < .05 ? vec3(.86, .30, .12) : vec3(.93, .80, .74), smoothstep(.02, -.02, h < .05 ? e : length(v*vec2(1., 1.5)) - .10));
  }
  vec2 tr = q.xz - at(clamp(f, -.2, NEST.x), NEST.y); float lay = pulse(gS, .24, .27, .40, .43)*smoothstep(.3, .4, gAge);
  sand *= 1. - .16*lay*smoothstep(.13, .09, length(tr))*(.5 + .5*sin(f*70.))*step(f, NEST.x);                 // the turtle's track
  vec3 grass = mix(vec3(.23, .36, .09), vec3(.36, .42, .13), nz)*(.8 + .4*noise(q.xz*60.));
  vec3 col = mix(sand, grass, smoothstep(1.28, 1.75, f + .5*(nz - .5)));
  float line = gTide + .016 + .30*gWave;         // where the last waves reached
  wet = smoothstep(.022, -.004, p.y - line - .008*(nz - .5))*smoothstep(1.2, .6, f);
  return col*mix(1., .60, wet);
}

struct Surf { vec3 col, glow; float spec, gloss; };
vec3 bright(float k){ return k < .5 ? vec3(.90, .16, .10) : k < 1.5 ? vec3(.05, .48, .62) : k < 2.5 ? vec3(.96, .62, .06) : k < 3.5 ? vec3(.88, .22, .46) : k < 4.5 ? vec3(.10, .30, .66) : vec3(.92, .30, .06); }

Surf surface(vec4 hit, vec3 p, vec3 n){
  float m = hit.y, id = hit.z; vec3 q = loc(p);
  Surf s = Surf(vec3(.5), vec3(0), .03, 12.);
  if (m == M_LAND){ float wet; s.col = landColor(p, n, wet); s.spec = .35*wet; s.gloss = 60.; }
  else if (m == M_BARK){ float y = q.y - gPalm[int(id)].y; s.col = mix(vec3(.46, .36, .25), vec3(.28, .20, .13), smoothstep(.25, .5, abs(fract(y*22.) - .5)))*(.8 + .4*noise(q.xz*50.)); }
  else if (m == M_FROND){
    vec3 l = q - gCrown[int(id)].xyz; float r = length(l.xz);
    s.col = mix(vec3(.14, .33, .055), vec3(.36, .50, .10), smoothstep(.05, .36, r) + .2*(noise(q.xz*30.) - .5))*(.72 + .40*smoothstep(-.4, .4, sin(r*150.)));
    s.spec = .10; s.gloss = 24.;
  }
  else if (m == M_NUT) s.col = vec3(.36, .22, .08);
  else if (m == M_BUSH){ s.col = mix(vec3(.10, .27, .07), vec3(.24, .38, .09), id)*(.70 + .6*noise(q.xz*48. + q.y*40.)); vec3 g = q*17.; s.col = mix(s.col, id < .4 ? vec3(.92, .12, .26) : vec3(.95, .55, .08), step(.80, h21(floor(g.xz) + floor(g.y)*7.))*smoothstep(.34, .22, length(fract(g) - .5))); }
  else if (m == M_WALL){
    vec2 h = at(HUT); vec3 l = q - vec3(h.x, ground(h) + .03, h.y); float a = atan(l.z, l.x), w = abs(mod(a - 2.618 + PI, TAU) - PI)*.225;     // door faces the sea
    s.col = vec3(.68, .50, .28)*(.70 + .40*smoothstep(.1, .5, abs(fract(a*14.) - .5)))*(.85 + .3*noise(vec2(a*9., l.y*20.)));
    if (w < .052 && l.y < .215) s.col = vec3(.05, .34, .36);
    w = abs(abs(mod(a - 2.618 + PI, TAU) - PI) - 1.0)*.225; float pane = max(w - .042, abs(l.y - .165) - .038);
    if (pane < .010){ s.col = pane > 0. ? vec3(.86, .80, .66) : vec3(.05, .07, .09); if (pane < 0.) s.glow = vec3(1., .56, .20)*2.6*gNight*step(.98, hutUp()); }
  }
  else if (m == M_ROOF){ vec2 h = at(HUT); float a = atan(q.z - h.y, q.x - h.x); s.col = mix(vec3(.46, .34, .17), vec3(.66, .52, .28), noise(vec2(a*26., q.y*9.)))*(.72 + .4*noise(vec2(a*60., q.y*20.))); }
  else if (m == M_WOOD) s.col = (id > 1.5 ? vec3(.20, .13, .08) : vec3(.50, .36, .22))*(.7 + .6*noise(q.xz*vec2(30., 36.)));
  else if (m == M_STONE){
    s.col = mix(vec3(.30, .27, .24), vec3(.50, .43, .35), noise(vec2(q.y*24., q.x*5. + q.z*4.)))*(.7 + .5*noise(q.xz*19. + q.y*23.));
    if (id < .5){ s.col = mix(s.col, vec3(.20, .34, .08), smoothstep(.45, .8, n.y)*smoothstep(.22, .34, q.y)); s.col *= mix(.50, 1., smoothstep(.0, .09, p.y - gTide)); }
  }
  else if (m == M_BOARD){ s.col = id < .5 ? vec3(.94, .90, .80) : bright(id - .8); if (id < .5){ vec3 l = q - gSurf; if (abs(dot(l.xz, vec2(gSurfD.y, -gSurfD.x))) < .008) s.col = vec3(.90, .16, .10); } s.spec = .5; s.gloss = 50.; }
  else if (m == M_SHADE){ vec3 l = q - gShade[int(id)].xyz; s.col = fract(atan(l.z, l.x)/TAU*5.) < .5 ? bright(id) : vec3(.92, .88, .78); }
  else if (m == M_TOWEL){ vec3 l = q - gShade[int(id)].xyz; s.col = fract((.866*l.x - .5*l.z)*13.) < .5 ? bright(mod(id + 2., 4.)) : vec3(.92, .90, .84); }
  else if (m == M_SKIN) s.col = h11(id + 2.) < .4 ? vec3(.36, .20, .12) : h11(id + 2.) < .7 ? vec3(.58, .35, .21) : vec3(.74, .47, .32);
  else if (m == M_CLOTH) s.col = id > 9.5 ? (mod(id, 3.) < 1. ? vec3(.07, .045, .03) : mod(id, 3.) < 2. ? vec3(.30, .16, .06) : vec3(.55, .36, .12)) : bright(mod(id + 1., 6.));
  else if (m == M_CASTLE) s.col = vec3(.66, .50, .31)*(.86 + .25*noise(q.xz*70. + q.y*60.));
  else if (m == M_TURTLE) s.col = vec3(.24, .33, .18)*(.7 + .7*noise(q.xz*70.));
  else if (m == M_SHELL){ vec2 g = q.xz*(id > .5 ? 80. : 24.); s.col = mix(vec3(.33, .21, .09), vec3(.22, .29, .11), noise(g))*(.7 + .6*smoothstep(.1, .25, abs(noise(g*.8 + 7.) - .5))); s.spec = .3; s.gloss = 30.; }
  else if (m == M_DOLPHIN){ s.col = mix(vec3(.72, .77, .80), vec3(.19, .27, .35), smoothstep(-.5, .05, n.y)); s.spec = .7; s.gloss = 50.; }
  else if (m == M_CRAB){ s.col = vec3(.86, .20, .06); s.spec = .3; s.gloss = 30.; }
  else if (m == M_CORAL){ float k = floor(id*7.); s.col = mod(k, 5.) < 1. ? vec3(.95, .30, .26) : mod(k, 5.) < 2. ? vec3(.96, .62, .14) : mod(k, 5.) < 3. ? vec3(.70, .28, .72) : mod(k, 5.) < 4. ? vec3(.95, .50, .62) : vec3(.36, .72, .42); if (id > 3.) s.col = vec3(.26, .46, .10); s.col *= .75 + .5*noise(q.xz*60. + q.y*50.); }
  else if (m == M_FISH){ vec3 l = q - gFish[int(id)].xyz; float z = l.x*sin(gFish[int(id)].w) + l.z*cos(gFish[int(id)].w); s.col = mod(id, 2.) < .5 ? vec3(1., .42, .04) : vec3(.98, .80, .08); s.col = mix(s.col, mod(id, 2.) < .5 ? vec3(.95) : vec3(.04, .08, .20), smoothstep(.008, .005, abs(abs(z + .002) - .016))); }
  else if (m == M_GULL) s.col = vec3(.86);
  else if (m == M_CLOUD) s.col = mix(vec3(.94), vec3(.24, .27, .32), max(gStorm, .6*gRain));
  else if (m == M_TORCH){ s.col = vec3(.30, .16, .07); s.glow = vec3(1., .45, .12)*4.*torchOn()*flicker(); }
  else if (m == M_CHEST){ s.col = id > .5 ? vec3(1., .72, .16) : vec3(.34, .19, .09)*(abs(fract(q.y*30.) - .5) > .4 ? .5 : 1.); s.spec = id; s.gloss = 30.; }
  else if (m == M_PLINTH){
    float a = atan(p.z, p.x), brass = smoothstep(.022, .018, abs(p.y + .60))*step(3.2, length(p.xz));
    s.col = mix(vec3(.165, .105, .062)*(.65 + .7*noise(vec2(a*5., p.y*60.))), vec3(.62, .40, .14), brass);
    s.spec = mix(.25, .9, brass); s.gloss = 40.;
  }
  return s;
}

// Bonfire and torches. No shadow rays.
vec3 localLight(vec3 p, vec3 n){
  vec3 lit = vec3(0);
  if (gEve > .01){
    vec3 d = wor(firePos()) - p; float r = dot(d, d);
    lit += vec3(1., .42, .12)*gEve*flicker()*.17*(.25 + .75*max(dot(n, d)*inversesqrt(r), 0.))/(r + .03);
  }
  float on = torchOn();
  if (on > 0.) for (int i = -1; i <= 1; i += 2){
    vec3 d = wor(torchPos(float(i))) - p; float r = dot(d, d);
    lit += vec3(1., .48, .16)*on*flicker()*.045*(.25 + .75*max(dot(n, d)*inversesqrt(r), 0.))/(r + .02);
  }
  return lit;
}

// Paper lanterns rising over the bay, for a winter festival. Also seen in the water.
vec3 lanterns(vec3 ro, vec3 rd, float tHit){
  vec3 sum = vec3(0); if (gFest < .01) return sum;
  for (int i = 0; i < 20; i++){
    float f = float(i), k = fract(gT/34. + h11(f + 5.)), y = .10 + 1.85*k;
    vec2 a = at(mix(.25, -2.1, h11(f*2. + 1.)) - .35*k + .06*sin(gT*.4 + f), mix(-1.5, 1.7, h11(f*3. + 2.)) + .08*sin(gT*.3 + 2.*f));
    vec3 d = wor(vec3(a.x, y, a.y)) - ro; float t = dot(d, rd); if (t < 0. || t > tHit) continue;
    vec3 e = rd*t - d; float side = length(e.xz), on = gFest*smoothstep(0., .08, k)*smoothstep(1., .86, k);
    float body = smoothstep(.036, .029, max(side*(1. + 4.*max(-e.y, 0.)), abs(e.y)*.80));
    sum += on*(vec3(1.5, .62, .16)*body*(1.1 - 14.*max(e.y, -.02)) + vec3(1., .45, .12)*.0011/(dot(e, e) + .004));
  }
  return sum;
}

vec3 shadeSolid(vec3 rd, vec4 hit, vec3 p, vec3 n){
  Surf s = surface(hit, p, n);
  bool cloud = hit.y == M_CLOUD;
  float ndl = dot(n, gL); ndl = cloud ? .5 + .5*ndl : max(ndl, 0.);
  float sh = cloud ? 1. : ndl > 0. && dot(gLCol, vec3(1)) > .01 ? shadow(p + n*.006, gL) : 0.;
  float ao = cloud ? .75 + .25*n.y : occlusion(p, n);
  if (hit.y == M_FROND || hit.y == M_SHADE) ndl = max(ndl, .35);          // light comes through leaves and cloth
  vec3 lit = gLCol*ndl*sh + skyLight()*(.65 + .35*n.y)*ao*.95 + gLCol*.12*max(.4 - .5*n.y, 0.)*ao + localLight(p, n)*ao;
  vec3 col = s.col*lit + gLCol*s.spec*pow(max(dot(n, normalize(gL - rd)), 0.), s.gloss)*sh + s.glow;
  if (hit.y == M_LAND && s.spec > .01 && n.y > .6){                       // wet sand mirrors the sky
    vec3 rl = reflect(rd, n); float fr = .06 + .60*pow(1. - max(dot(n, -rd), 0.), 3.);
    col = mix(col, backdrop(rl) + lanterns(p, rl, 1e3), fr*s.spec*2.*ao);
  }
  return col;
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

// Water: a refracted ray to the bed, the sky mirrored on top, and foam where waves break.
vec3 shadeWater(vec3 rd, vec3 p, out vec3 n){
  vec3 q0 = loc(p); vec2 a0 = along(q0.xz); a0.x -= bay(a0.y);
  float level = seaH(q0.xz), e = .010; bool top = p.y > level - .02;
  if (top){
    vec2 w = p.xz*19.; float rip = .030 + .05*gStorm;
    vec3 g = vec3(level - seaH(q0.xz + vec2(e, 0)), e, level - seaH(q0.xz + vec2(0, e)))/e;
    g += rip*vec3(sin(w.x + .6*w.y + gT*1.9) + sin(w.y*1.7 - gT*1.3), 0, cos(w.y - .5*w.x + gT*1.6));
    n = normalize(wor(g));
  } else n = normalize(vec3(p.x, 0, p.z));
  vec3 n0 = n; if (dot(n, rd) > -.02) n = normalize(n - rd*(dot(n, rd) + .02));

  float sh = dot(gLCol, vec3(1)) > .01 ? shadow(p + vec3(0, .01, 0) + n*.01, gL) : 0.;
  vec3 sun = gLCol*sh*max(gL.y, 0.), amb = skyLight(), lamp = localLight(p, vec3(0, 1, 0));
  vec3 deep = mix(vec3(.010, .200, .235), vec3(.030, .095, .105), gStorm)*(sun*1.1 + amb*1.4 + .5*lamp);
  vec3 rf = refract(rd, n, 1./1.33), q = p - n*.010, back = (sun*.5 + amb)*vec3(.16, .34, .36);
  float B = dot(q.xz, rf.xz), A = dot(rf.xz, rf.xz), C = dot(q.xz, q.xz) - (SEA_R - .01)*(SEA_R - .01);
  float far = (-B + sqrt(max(B*B - A*C, 0.)))/max(A, 1e-5);
  vec4 h = marchSea(q, rf, far);
  float run = h.x > 0. ? h.x : far;
  if (h.x > 0.){
    vec3 x = q + rf*h.x, m = seaNormal(x); Surf s = surface(h, x, m);
    vec2 c = x.xz*17. + .9*sin(x.zx*11. + gT);
    float caustic = pow(1. - abs(sin(c.x + gT*.7)*cos(c.y - gT*.6)), 5.)*exp(-2.*max(level - x.y, 0.));
    back = s.col*(sun*(.72 + .42*caustic)*(.4 + .6*max(dot(m, gL), 0.)) + amb*(.60 + .3*m.y) + .5*lamp);
  }
  vec3 through = exp(-run*vec3(3.6, .80, .52)*(1. + 1.4*gStorm));
  vec3 col = back*through + deep*(1. - through);
  if (top) col += gLCol*sh*vec3(.02, .22, .18)*smoothstep(.02, .10, level - gTide)*(1. - .6*gStorm)*.6;     // light through the crests

  float fr = .02 + .98*pow(1. - max(dot(n, -rd), 0.), 5.);
  vec3 rl = reflect(rd, n);
  col = mix(col, backdrop(rl), fr*(top ? .9 : .5));
  if (top) col += .45*lanterns(p, vec3(rl.x, max(rl.y, .02), rl.z), 1e3);
  vec3 hv = normalize(gL - rd);
  col += gLCol*sh*(1.2*pow(max(dot(n, hv), 0.), 240.) + .06*pow(max(dot(n, hv), 0.), 24.));
  if (top){
    float foam = foamAt(q0.xz, level - ground(q0.xz));
    vec3 solid = seaMap(p, q0);                        // a bright line around anything standing in the water
    if (solid.y > M_WATER && solid.y != M_CORAL) foam = max(foam, smoothstep(.030, .006, solid.x + .02*noise(q0.xz*30. + gT))*.8);
    if (gSurfS > .5){                            // and the surfer's wake
      vec2 v = q0.xz - gSurf.xz; float b = -dot(v, gSurfD), w = abs(dot(v, vec2(gSurfD.y, -gSurfD.x)));
      foam = max(foam, gStand*smoothstep(.02, .08, b)*exp(-3.5*b)*smoothstep(.05 + .10*b, .01, w)*(.5 + .6*noise(q0.xz*28.)));
    }
    col = mix(col, vec3(.92, .95, .95)*(sun*.95 + amb + lamp), foam*.92);
    float spark = smoothstep(.72, .92, noise(q0.xz*42. + gT*.6));
    col += gGlow*vec3(.02, .55, 1.)*(foam*foam*1.15 + .5*spark*smoothstep(.35, .9, foam + .35*smoothstep(1.4, .2, -a0.x)));
  }
  return col;
}

vec3 table(vec3 p, vec3 rd, float t){
  float r = length(p.xz), plank = floor(p.x*.55), g = noise(vec2(p.x*9., p.z*.7 + plank*7.))*.6 + noise(vec2(p.x*34., p.z*1.6))*.4;
  vec3 c = mix(vec3(.120, .105, .088), vec3(.27, .235, .19), g)*(.85 + .3*h11(plank + 40.));   // sun-bleached boards
  c *= .55 + .45*smoothstep(0., .018, .5 - abs(fract(p.x*.55) - .5));
  float sh = r < 9. ? shadow(p + vec3(0, .002, 0), gL) : 1.;
  float ao = 1. - .7*exp(-3.2*max(r - 3.28, 0.));
  vec3 col = c*(gLCol*max(gL.y, 0.)*sh + skyLight()*ao + localLight(p, vec3(0, 1, 0))*smoothstep(3.2, 3.8, r));
  return mix(backdrop(normalize(vec3(rd.x, -.10, rd.z))), col, exp(-.0009*t*t)*smoothstep(26., 9., r));
}

// ---- Air: rain and fire ----------------------------------------------------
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
    a += .5*sqrt(.055/w)*smoothstep(h, h + .1, gRain*.85)*smoothstep(1.64*w, .36*w, abs(q.x))*smoothstep(.42, .1, abs(q.y))*smoothstep(BOUND_R, 2.6, length(p.xz))*smoothstep(BOUND_Y, 1.5, p.y);
  }
  gFlake = a;
  return mix(col, mix(vec3(.80, .86, .90), vec3(.36, .42, .60), gNight), min(a, 1.)*.8);
}

// Flames on an upright card, with sparks.
vec3 bonfire(vec3 col, vec3 ro, vec3 rd, vec3 right, float tHit){
  if (gEve < .01) return col;
  vec3 c = wor(firePos()) - vec3(0, .08, 0), nh = normalize(vec3(rd.x, 0, rd.z)); float t = dot(c - ro, nh)/dot(rd, nh);
  if (t < 0. || t > tHit + .12) return col;
  vec3 p = ro + rd*t - c; float u = dot(p, right), v = p.y;
  if (v < -.04 || v > .9 || abs(u) > .5) return col;
  float y = v/(.24*gEve), lick = noise(vec2(u*24., v*13. - gT*3.));
  float fl = smoothstep(0., .5, (1. - y)*(.55 + .9*lick) - abs(u)/.085*(.5 + y))*smoothstep(-.03, .02, v);
  col = mix(col, mix(vec3(2.2, .45, .05), vec3(3., 1.9, .6), fl*fl), fl*.92);
  col += vec3(1., .38, .09)*gEve*flicker()*.0085/(u*u + (v - .08)*(v - .08) + .03)*smoothstep(.5, .2, abs(u))*smoothstep(.9, .4, v);
  for (int i = 0; i < 7; i++){
    float f = float(i), k = fract(gT*.33 + h11(f + 4.)); vec2 e = vec2(u - .05*sin(f*2.4) - .09*k*sin(gT*.9 + f*3.), v - .10 - .65*k);
    col += vec3(1., .50, .14)*gEve*(1. - k)*.00011/(dot(e, e) + .00006);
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
    if (!wet && h11(px.y + seed) > .5){          // half of these aim at the small, moving things
      int k = int(a.x*8.99); vec2 u = at(k == 3 ? CASTLE : k == 4 ? FIRE : k == 5 ? HUT : k == 6 ? CHEST : vec2(.26 + .12*floor(a.y*2.99), -.62 + .92*floor(a.y*2.99)));
      vec3 c = k == 0 ? gSurf + vec3(0, .08, 0) : k == 1 ? gTurt : k == 2 ? gDol[int(a.y*5.99)] : k == 7 ? gCrown[int(a.y*6.99)].xyz : vec3(u.x, ground(u) + (k == 5 ? .25 : .06), u.y);
      if (a.x > .97) c = gShade[int(a.y*3.99)].xyz + vec3(.05, .15, .1);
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
vec3 cameraTarget(float dist){ return mix(gLook, vec3(0, .12, 0), smoothstep(4.6, 7.6, dist)); }   // closer means closer to the people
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
    col = bonfire(col, ro, rd, right, tHit);
    col += lanterns(ro, rd, tHit);
  }
  float on = torchOn();
  if (on > 0.) for (int i = -1; i <= 1; i += 2){
    vec3 d = wor(torchPos(float(i))) - ro; float t = dot(d, rd);
    if (t < tHit + .04) col += vec3(1., .46, .14)*on*flicker()*.0007/(dot(d, d) - t*t + .003);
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
