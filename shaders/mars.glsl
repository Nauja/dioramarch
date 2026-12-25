// Dioramarch, tenth scene: twelve centuries on Mars, from one small lander to open water.
// One 4D signed distance field, f(x, y, z, t). Like the others it is a complete file:
// paste it into Shadertoy's Image tab.
//
// Here `age` counts chapters of the colony, not years; the whole part picks the chapter.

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
#define M_ROCK     3.
#define M_TREE     4.
#define M_TRUNK    5.
#define M_LANDER   6.
#define M_GOLD     7.
#define M_HAB      8.
#define M_GREEN    9.
#define M_SOLAR    10.
#define M_FRAME    11.
#define M_TOWER    12.
#define M_ROVER    13.
#define M_WHEEL    14.
#define M_SUIT     15.
#define M_PAD      16.
#define M_ROCKET   17.
#define M_CLOUD    18.
#define M_PLINTH   19.
#define M_SAIL     20.
#define M_SKIN     21.
#define M_CLOTH    22.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_ROCK         1.
#define O_TREE         2.
#define O_LANDER       3.
#define O_ROVER        4.
#define O_HABITAT      5.
#define O_GREENHOUSE   6.
#define O_SOLAR_PANEL  7.
#define O_SETTLER      8.
#define O_ASTRONAUT    9.
#define O_DOME         10.
#define O_HOUSE        11.
#define O_TOWER        12.
#define O_PARK         13.
#define O_TUNNEL       14.
#define O_LAUNCH_PAD   15.
#define O_ROCKET       16.
#define O_SAILING_BOAT 17.
#define O_CLOUD        18.

// ---- Layout ----------------------------------------------------------------
// Local axes: x to the right, z towards the opening camera.
const vec2  D = vec2(.58104, .81388), R = vec2(.81388, -.58104);
vec3 loc(vec3 p){ return vec3(dot(p.xz, R), p.y, dot(p.xz, D)); }
vec3 wor(vec3 q){ vec2 w = q.x*R + q.z*D; return vec3(w.x, q.y, w.y); }
const float SEA_R   = 3.1;
const float TABLE_Y = -0.78;
const float BOUND_R = 3.35;
const float BOUND_Y = 3.10;
const vec3  DOMES[3] = vec3[3](vec3(-.10, -.75, .60), vec3(-1.15, -.85, .40), vec3(.92, -1.02, .36));     // x, z, radius
const vec2  CRATER = vec2(-1.55, .95); const float CR = .85;
const vec2  LANDER = vec2(1.75, 1.10), HABS = vec2(.62, .22), FARM = vec2(-.26, .36), SUNNY = vec2(.50, 1.08), PAD = vec2(2.10, -.36);
const float CELL   = .29;                        // rocks, later trees
const float BASE   = .09;                        // floor of everything that is built
float gGround;                                   // ground() under the point map() works on
float gFree = 0.;                                // 1: occlusion() asks, cell walls do not count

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
float gNight, gRain, gStorm, gTide;
vec3  gL, gLCol;
float gSea;                                     // 1: map() includes the water
float gAir, gMoss, gTree;                       // thickness of the air, green ground, trees in the open
float gLandY, gJet, gHabs, gFarm, gSolar, gCrew, gPad, gShip, gLift, gFire;
float gDome0, gDome1, gDome2, gPark, gBoat, gFolk;
vec4  gRover[2];                                // place and heading
vec3  gLook;

float span(float x, float a, float b, float c, float d){ return smoothstep(a, b, x)*(1. - smoothstep(c, d, x)); }
float seaH(vec2 q){ return gTide + .003*sin(9.*q.x + 5.*q.y - 1.3*gT) + .002*sin(15.*q.y - 7.*q.x + 1.9*gT); }
float peak(vec2 q, float x, float z, float h){ return h - length(q - vec2(x, z)); }
float ground(vec2 q){
  float h = .10 + .012*sin(3.1*q.x + 1.)*sin(3.7*q.y), r = length(q - CRATER);
  h += r < CR ? -.36*(1. - r*r/(CR*CR)) : 0.; h += .10*exp(-(r - CR)*(r - CR)/.028)*(1. + .22*sin(4.*q.x + 2.)*sin(5.*q.y));
  vec2 e = q + .07*sin(q.yx*5.1 + vec2(0., 1.3));
  float m = max(max(peak(e, -.90, -2.42, 1.22), peak(e, .42, -2.62, .86)), max(peak(e, -2.28, -1.42, .86), peak(e, 1.70, -2.20, .56)));
  return max(h, m + .020*sin(28.*m));                                                          // layered cliffs
}

void setClock(float t, float age, float day){
  gT = t; gAge = age; gS = fract(age); gHour = fract(day)*24.;
  float A = min(age, 7.999), a = (gHour - 6.)/12.*PI, up = sin(a), e = up;
  bool isDay = up > 0.; gNight = 1. - smoothstep(-.2, .22, e); up = abs(up); if (!isDay) a -= PI;
  gAir  = smoothstep(4.9, 7.2, A);
  gRain = span(A, 5.52, 5.57, 5.72, 5.78);
  gStorm= span(A, 2.36, 2.46, 2.66, 2.80);
  gL = normalize(vec3(-cos(a), .12 + up*1.10, .62));
  vec3 low = mix(vec3(.62, .70, .95), vec3(1., .42, .16), gAir);                               // fine dust makes the low sun blue
  gLCol = isDay ? mix(low, mix(vec3(1., .86, .70), vec3(1., .93, .80), gAir), smoothstep(.05, .6, up))*1.85*smoothstep(0., .22, up)
                : vec3(.34, .40, .66)*.52*smoothstep(0., .25, up);
  gLCol *= 1. - .62*max(gRain, .92*gStorm);
  gTide = mix(-.34, -.03, smoothstep(5.50, 6.10, A));
  gMoss = smoothstep(5.75, 7.0, A); gTree = smoothstep(6.15, 7.3, A);
  gLandY = 2.2*pow(1. - smoothstep(.02, .30, A), 1.6); gJet = 1. - smoothstep(.29, .32, A);
  gHabs = smoothstep(1.05, 1.35, A); gCrew = span(A, 1.10, 1.18, 6.6, 6.9)*(1. - .999*gStorm); gSolar = smoothstep(1.35, 1.75, A);
  gFarm = smoothstep(2.02, 2.28, A);
  gDome0 = smoothstep(3.02, 3.40, A); gDome1 = smoothstep(3.40, 3.70, A); gDome2 = smoothstep(3.60, 3.90, A); gPark = smoothstep(3.55, 4.10, A);
  gPad  = smoothstep(3.80, 4.05, A);
  float go = clamp((A - 4.42)/.22, 0., 1.); bool first = A < 4.72; gLift = first ? 2.6*go*go : 0.;
  gShip = first ? smoothstep(4.02, 4.14, A)*(1. - smoothstep(1.7, 2.45, gLift)) : span(A, 4.80, 4.95, 6.70, 6.90);
  gFire = first ? smoothstep(4.395, 4.42, A)*(1. - smoothstep(1.8, 2.4, gLift)) : 0.;
  gBoat = smoothstep(7.10, 7.25, A); gFolk = smoothstep(7.02, 7.15, A);
  float w = t*.16; vec2 c = LANDER + vec2(.44*cos(w), .36*sin(w));
  gRover[0] = vec4(c.x, ground(c), c.y, atan(-.44*sin(w), .36*cos(w)));
  w = -t*.11; c = vec2(.45 + .95*cos(w), 2.20 + .28*sin(w)); gRover[1] = vec4(c.x, ground(c), c.y, atan(.95*sin(w), -.28*cos(w)));
  vec3 L = vec3(LANDER.x, .35 + .30*gLandY, LANDER.y);
  L = mix(L, vec3(HABS.x, .2, HABS.y), smoothstep(1., 1.12, A)); L = mix(L, vec3(.1, .2, .6), smoothstep(2., 2.12, A)); L = mix(L, vec3(-.15, .3, -.6), smoothstep(2.95, 3.1, A));
  L = mix(L, vec3(1.35, .55, -.45), smoothstep(3.95, 4.1, A)); L = mix(L, vec3(-1.0, .15, .7), smoothstep(4.95, 5.1, A));
  gLook = wor(L);
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
// The host runs setClock in a vertex shader, captures these rows in a buffer, and
// every pass reads them back. Add a clock global here when you add one above.
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i == 0) return vec4(gRover[0]);
  if (i == 1) return vec4(gRover[1]);
  if (i == 2) return vec4(gL, gT);
  if (i == 3) return vec4(gLCol, gAge);
  if (i == 4) return vec4(gLook, gS);
  if (i == 5) return vec4(gHour, gNight, gRain, gStorm);
  if (i == 6) return vec4(gTide, gAir, gMoss, gTree);
  if (i == 7) return vec4(gLandY, gJet, gHabs, gFarm);
  if (i == 8) return vec4(gSolar, gCrew, gPad, gShip);
  if (i == 9) return vec4(gLift, gFire, gDome0, gDome1);
  if (i == 10) return vec4(gDome2, gPark, gBoat, gFolk);
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gRover[0] = uClockRow[0].xyzw;
  gRover[1] = uClockRow[1].xyzw;
  gL = uClockRow[2].xyz;
  gT = uClockRow[2].w;
  gLCol = uClockRow[3].xyz;
  gAge = uClockRow[3].w;
  gLook = uClockRow[4].xyz;
  gS = uClockRow[4].w;
  gHour = uClockRow[5].x;
  gNight = uClockRow[5].y;
  gRain = uClockRow[5].z;
  gStorm = uClockRow[5].w;
  gTide = uClockRow[6].x;
  gAir = uClockRow[6].y;
  gMoss = uClockRow[6].z;
  gTree = uClockRow[6].w;
  gLandY = uClockRow[7].x;
  gJet = uClockRow[7].y;
  gHabs = uClockRow[7].z;
  gFarm = uClockRow[7].w;
  gSolar = uClockRow[8].x;
  gCrew = uClockRow[8].y;
  gPad = uClockRow[8].z;
  gShip = uClockRow[8].w;
  gLift = uClockRow[9].x;
  gFire = uClockRow[9].y;
  gDome0 = uClockRow[9].z;
  gDome1 = uClockRow[9].w;
  gDome2 = uClockRow[10].x;
  gPark = uClockRow[10].y;
  gBoat = uClockRow[10].z;
  gFolk = uClockRow[10].w;
}
#endif
#endif

// ---- Rocks, then trees, one per cell ---------------------------------------
bool built_(vec2 m){
  for (int i = 0; i < 3; i++) if (length(m - DOMES[i].xy) < DOMES[i].z + .15) return true;
  return length(m - LANDER) < .62 || length(m - HABS) < .45 || max(abs(m.x - FARM.x) - .38, abs(m.y - FARM.y) - .30) < 0. || max(abs(m.x - SUNNY.x) - .48, abs(m.y - SUNNY.y) - .30) < 0. || length(m - PAD) < .55
    || abs(length((m - vec2(.45, 2.20))/vec2(.95, .28)) - 1.)*.28 < .12;
}
void scatter(inout vec3 res, vec3 q){
  float g0 = (q.y - gGround - (gTree > .01 ? .285 : .09))*.50; if (g0 > min(.07, res.x)){ if (g0 < res.x) res = vec3(g0, 0., 0.); return; }
  vec2 c = floor(q.xz/CELL), r2 = h22(c + 31.), m = (c + .5 + (r2 - .5)*.26)*CELL, e = abs(q.xz - (c + .5)*CELL); float wall = .5*CELL - max(e.x, e.y) + .008; if (wall < res.x && gFree < .5) res = vec3(wall, 0., 0.);
  float k = h21(c + 5.), r = length(m); own(res, k < .36 ? O_ROCK : O_TREE, c.x + 257.*c.y); if (r > 2.96 || k > .80 || length(q.xz - m) - (k < .36 ? .085 : .092) > res.x || built_(m)) return;     // too far to matter: skip the rest
  float lake = length(m - CRATER), h = ground(m); vec3 l = q - vec3(m.x, h, m.y);
  if (k < .36){                                                                                // rock
    if (lake < CR && h < gTide + .05) return; float s = .022 + .045*r2.x*r2.x; l /= s; l.xz = vec2(.8*l.x - .6*l.z, .6*l.x + .8*l.z);
    float d = (max(length(l*vec3(.85, 1.15, 1.)) - 1., dot(l, normalize(vec3(r2.x - .5, 1.2, r2.y - .5))) - .55) - .05)*.82*s; if (d < res.x) res = vec3(d, M_ROCK, k);
    return;
  }
  float z = clamp(gTree*1.7 - .7*r2.y, 0., 1.)*(.75 + .25*r2.x); if (z < .03 || h > .55 || h < gTide + .06) return;
  l = l/z; l.y += .01; l.x += .012*sin(gT*1.2 + k*30.)*l.y*4.;
  float d = sdCapsule(l, vec3(0), vec3(0, .12, 0), .011, .009)*z; if (d < res.x) res = vec3(d, M_TRUNK, k);
  d = k > .58 ? (length((l - vec3(0, .185, 0))*vec3(1., .82, 1.)) - .068 - .006*sin(l.x*60.)*sin(l.y*50.)*sin(l.z*60.))*.75 : max(dot(vec2(length(l.xz) - .070, l.y - .06), vec2(.94, .34)), .06 - l.y)*.95; d *= z; if (d < res.x) res = vec3(d, M_TREE, k);
}

// ---- Arrival ---------------------------------------------------------------
void lander(inout vec3 res, vec3 q){
  own(res, O_LANDER, 0.);
  vec3 l = q - vec3(LANDER.x, .10 + gLandY, LANDER.y); float b = length(l - vec3(0, .15, 0)) - .30; if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  vec3 v = l; v.xz = abs(v.xz); if (v.z > v.x) v.xz = v.zx; float o = max(v.x, dot(v.xz, vec2(.7071)));
  float d = max(o - .095, abs(l.y - .115) - .035) - .003; if (d < res.x) res = vec3(d, M_GOLD, 0.);
  d = max(o - .070 + .25*max(l.y - .19, 0.), abs(l.y - .195) - .042) - .003; d = min(d, sdCyl(l - vec3(0, .070, 0), .035, .018, .003)); if (d < res.x) res = vec3(d, M_LANDER, 0.);
  v = vec3(abs(l.x), l.y, abs(l.z)); d = min(sdCapsule(v, vec3(.062, .115, .062), vec3(.125, .012, .125), .006, .005), sdCapsule(v, vec3(.062, .085, .062), vec3(.105, .045, .105), .005, .004)); d = min(d, sdCyl(v - vec3(.127, .006, .127), .022, .005, .002)); if (d < res.x) res = vec3(d, M_LANDER, 1.);
  d = sdCapsule(l, vec3(.03, .24, 0), vec3(.03, .30, 0), .004, .003); vec3 c = l - vec3(.03, .315, 0); d = min(d, max(abs(length(c - vec3(0, .035, .012)) - .042) - .003, c.y - .012)); if (d < res.x) res = vec3(d, M_LANDER, 2.);
}
void rover(inout vec3 res, vec3 q){
  for (int i = 0; i < 2; i++){ own(res, O_ROVER, float(i));
    float on = i == 0 ? smoothstep(.34, .42, gAge)*(1. - smoothstep(6.3, 6.6, gAge)) : gHabs*(1. - .999*gStorm); if (on < .03) continue;
    vec3 l = q - gRover[i].xyz; float b = length(l - vec3(0, .06, 0)) - .15; if (b > min(.05, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    float c = cos(gRover[i].w), s = sin(gRover[i].w); l = vec3(c*l.x - s*l.z, l.y, s*l.x + c*l.z)/on; vec3 m = vec3(abs(l.x), l.yz);
    float d = i == 0 ? sdBox(l - vec3(0, .052, 0), vec3(.030, .012, .048)) - .003 : sdBox(l - vec3(0, .062, 0), vec3(.030, .020, .056)) - .010; d = min(d, sdCapsule(l, vec3(.015, .06, .035), vec3(.015, i == 0 ? .115 : .085, .035), .004, .003)); if (i == 0) d = min(d, sdBox(l - vec3(.015, .118, .037), vec3(.014, .007, .008))); d *= on; if (d < res.x) res = vec3(d, M_ROVER, float(i));
    vec3 w = m - vec3(.044, .016, 0); w.z -= .040*clamp(floor(w.z/.040 + .5), -1., 1.); d = max(length(w.yz) - .0165, abs(w.x) - .007)*on; if (d < res.x) res = vec3(d, M_WHEEL, 0.);
  }
}
// ---- The settlement --------------------------------------------------------
void base_(inout vec3 res, vec3 q){
  own(res, O_HABITAT, 0.);
  if (gHabs < .02) return;
  float b = length(max(vec3(abs(q.x - .24) - .92, abs(q.y - .14) - .20, abs(q.z - .62) - .74), 0.)); if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  vec3 l = q - vec3(HABS.x, BASE, HABS.y); float d; b = length(max(vec2(length(l.xz) - .36, l.y - .20), 0.));
  if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
  else {
    l /= gHabs; float a = atan(l.z, l.x) + .5, s = a - TAU/3.*floor(a/(TAU/3.) + .5), r = length(l.xz); vec3 v = vec3(r*cos(s), l.y, r*sin(s));
    d = length((l - vec3(0, .03, 0))*vec3(1., 1.05, 1.)) - .105; d = min(d*.95, sdCapsule(v, vec3(.05, .055, 0), vec3(.265, .055, 0), .066, .066)); d = min(d, max(length(v.xy - vec2(.345, .035)) - .0, .02))*gHabs; if (d < res.x) res = vec3(d, M_HAB, 0.);
    d = abs(v.x - .19) - .008; d = max(d, length(v.yz - vec2(.055, 0)) - .071)*gHabs; if (d < res.x) res = vec3(d, M_HAB, 1.);
    d = sdCapsule(l, vec3(0, .12, 0), vec3(0, .185, 0), .004, .002)*gHabs; if (d < res.x) res = vec3(d, M_HAB, 2.);
  }
  if (gFarm > .02){
    own(res, O_GREENHOUSE, 0.); l = q - vec3(FARM.x, BASE - .13*(1. - gFarm), FARM.y); l.z = abs(l.z) - .125; d = max(length(l.yz) - .105, abs(l.x) - .27); if (d < res.x) res = vec3(d, M_GREEN, 0.);
    vec3 v = l; v.x -= .09*clamp(floor(v.x/.09 + .5), -3., 3.); d = max(length(l.yz) - .110, abs(v.x) - .005); if (d < res.x) res = vec3(d, M_FRAME, 9.);
  }
  if (gSolar > .02){
    l = q - vec3(SUNNY.x, BASE + .062, SUNNY.y); vec2 k = vec2(clamp(floor(l.x/.21 + .5), -1., 1.), clamp(floor(l.z/.19 + .5), -1., 1.)); l.xz -= k*vec2(.21, .19); own(res, O_SOLAR_PANEL, k.x + 3.*k.y);
    float s = clamp(gSolar*3. - .22*(k.x + 1. + 3.*(k.y + 1.)), .001, 1.); vec3 v = vec3(l.x, .88*l.y - .47*l.z, .47*l.y + .88*l.z);
    d = sdBox(v, vec3(.082, .004, .062)*s) - .001; if (d < res.x) res = vec3(d, M_SOLAR, 0.); d = sdCapsule(l, vec3(0, -.09, 0), vec3(0, -.09 + .085*s, 0), .005, .005); if (d < res.x) res = vec3(d, M_FRAME, 9.);
    b = min(.105 + (abs(l.x) > .105 ? 1. : -1.)*abs(l.x), .095 + (abs(l.z) > .095 ? 1. : -1.)*abs(l.z)) + .012; if (b < res.x) res = vec3(b, 0., 0.);            // unfinished neighbours
  }
}
void crew(inout vec3 res, vec3 q){
  float on = max(gCrew, gFolk); if (on < .03) return; bool late = gFolk > .02;
  for (int i = 0; i < 4; i++){ own(res, late ? O_SETTLER : O_ASTRONAUT, float(i));
    float f = float(i), w = .16*sin(gT*.21 + f*2.); vec2 c = late ? CRATER + vec2(.98 + .02*f, .10 + .13*f + (f > 2.5 ? .1 : 0.)) : i < 2 ? vec2(1.22 + .10*f, .72 + .13*f) + .2*w : vec2(.95 + w, .62 + .2*(f - 2.));
    vec3 l = q - vec3(c.x, ground(c), c.y); float b = length(l - vec3(0, .06, 0)) - .10; if (b > min(.04, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    float z = on*(late && i == 1 ? .62 : 1.); l /= z; float d = min(sdCapsule(l, vec3(0, .040, 0), vec3(0, .070, 0), late ? .014 : .017, late ? .011 : .016), sdCapsule(vec3(abs(l.x), l.yz), vec3(.008, .035, 0), vec3(.010, .004, 0), .008, .008))*z; if (d < res.x) res = vec3(d, late ? M_CLOTH : M_SUIT, f);
    d = (length(l - vec3(0, .100, 0)) - (late ? .013 : .018))*z; if (d < res.x) res = vec3(d, late ? M_SKIN : M_SUIT, late ? f : 9.); if (!late){ d = (sdBox(l - vec3(0, .066, -.018), vec3(.011, .016, .006)) - .002)*z; if (d < res.x) res = vec3(d, M_SUIT, f); }
  }
}
// The glass is not here: glass() draws it straight from the formula of a sphere.
void domes(inout vec3 res, vec3 q){
  for (int i = 0; i < 3; i++){ own(res, O_DOME, float(i));
    float up = i == 0 ? gDome0 : i == 1 ? gDome1 : gDome2, R = DOMES[i].z; if (up < .01) continue;
    vec3 l = q - vec3(DOMES[i].x, BASE, DOMES[i].y); float r = length(l), b = r - R - .03; if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    float rr = length(l.xz), a = atan(l.z, l.x), d = max(length(vec2(max(abs(rr - R) - .018, 0.), max(abs(l.y) - .030, 0.))) - .004, -1.); if (d < res.x) res = vec3(d, M_FRAME, 0.);
    float N = i == 0 ? 14. : 10., s = a - TAU/N*floor(a/(TAU/N) + .5), th = atan(l.y, rr), ring = abs(th - .42*clamp(floor(th/.42 + .5), 1., 3.));
    float line = min(rr*abs(sin(s)), min(r, R)*ring*.9); d = max(length(vec2(r - R, line)) - .0065, l.y - R*up*1.02)*.95; if (d < res.x) res = vec3(d, M_FRAME, 1.);
    if (r > R){ continue; }
    float in_ = R - .10 - r; if (gPark < .02) continue;
    if (i == 0){                                                     // town: six houses, a ring of trees, one tower
      s = a - TAU/6.*floor(a/(TAU/6.) + .5); float id = mod(floor(a/(TAU/6.) + .5), 6.), hh = (.10 + .15*h11(id + 3.))*gPark; vec3 v = vec3(rr*cos(s) - .25, l.y, rr*sin(s));
      own(res, O_HOUSE, id); d = sdBox(v - vec3(0, hh*.5, 0), vec3(.045, hh*.5, .055)) - .006; if (d < res.x) res = vec3(d, M_TOWER, id); b = rr*sin(max(PI/6. - abs(s), 0.)) + .06; if (b < res.x) res = vec3(b, 0., 0.);
      own(res, O_TOWER, 0.); d = sdCyl(l - vec3(0, .19*gPark, 0), .050 - .022*smoothstep(.0, .4, l.y), .19*gPark, .006)*.95; d = min(d, sdCyl(l - vec3(0, .33*gPark, 0), .062, .016, .004)); if (d < res.x) res = vec3(d, M_TOWER, 8.);
    }
    own(res, O_PARK, float(i)); N = i == 0 ? 14. : 8.; s = a - TAU/N*floor(a/(TAU/N) + .5); float at = i == 0 ? .42 : R*.62; vec3 v = vec3(rr*cos(s) - at, l.y, rr*sin(s)); d = min((length(v - vec3(0, .085*gPark, 0)) - .048*gPark + .004*sin(v.x*70.)*sin(v.y*60.))*.8, sdCapsule(v, vec3(0), vec3(0, .07*gPark, 0), .007, .006)); if (d < res.x) res = vec3(d, v.y < .045*gPark ? M_TRUNK : M_TREE, 1. + float(i));
    if (i > 0){ d = (length(l*vec3(1., .9, 1.) - vec3(0, .12*gPark, 0)) - .085*gPark + .006*sin(l.x*50.)*sin(l.y*45.)*sin(l.z*50.))*.75; if (d < res.x) res = vec3(d, M_TREE, .7); d = sdCapsule(l, vec3(0), vec3(0, .10*gPark, 0), .012, .01); if (d < res.x) res = vec3(d, M_TRUNK, 0.); }
  }
  // Tubes between the domes and the first base.
  own(res, O_TUNNEL, 0.); float up = gDome2; if (up > .02){
    vec3 l = q - vec3(0, BASE + .012, 0); float d = sdCapsule(l, vec3(-.72, 0, -.80), vec3(-.76, 0, -.81), .045, .045); d = min(d, sdCapsule(l, vec3(.49, 0, -.87), vec3(.58, 0, -.92), .045, .045)); d = min(d, sdCapsule(l, vec3(.24, 0, -.24), vec3(.42, 0, .06), .045, .045)); d += .06*(1. - up); if (d < res.x) res = vec3(d, M_HAB, 0.);
  }
}
void port(inout vec3 res, vec3 q){
  own(res, O_LAUNCH_PAD, 0.);
  if (gPad < .02) return;
  float top = max(.75, 1.25*step(.01, gShip)*0. + .75), b = length(max(vec2(length(q.xz - PAD) - .40, abs(q.y - .35) - .5), 0.)); vec3 l = q - vec3(PAD.x, BASE, PAD.y); float d;
  if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
  else {
    d = sdCyl(l - vec3(0, .008 - .06*(1. - gPad), 0), .36, .022, .005); if (d < res.x) res = vec3(d, M_PAD, 0.);
    vec3 v = l - vec3(.19, 0, -.05); float H = .56*gPad, y = v.y - .08*clamp(floor(v.y/.08 + .5), 0., floor(H/.08)); vec3 u = vec3(abs(v.x) - .028, v.y - .5*H, abs(v.z) - .028); d = min(sdBox(u, vec3(.004, .5*H, .004)), sdBox(vec3(v.x, y, v.z), vec3(.030, .003, .030))); d = min(d, sdBox(v - vec3(-.06, H - .05, 0), vec3(.05, .006, .012))); if (d < res.x) res = vec3(d, M_FRAME, 2.);
  }
  if (gShip < .02) return;
  own(res, O_ROCKET, 0.); l.y -= .045 + gLift; b = length(max(vec2(length(l.xz) - .13, abs(l.y - .26) - .32), 0.)); if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  l /= gShip; float r = length(l.xz); d = max(r - .058 + 1.6*pow(max(l.y - .36, 0.), 1.6), max(-l.y, l.y - .56))*.72;
  float a = atan(l.z, l.x), s = a - TAU/3.*floor(a/(TAU/3.) + .5); vec3 v = vec3(r*cos(s), l.y, r*sin(s)); d = min(d, max(sdBox(v - vec3(.07, .055, 0), vec3(.045, .075, .004)), dot(v.xy - vec2(.105, .02), vec2(.86, .51)))); d *= gShip; if (d < res.x) res = vec3(d, M_ROCKET, 0.);
}
void boat(inout vec3 res, vec3 q){
  own(res, O_SAILING_BOAT, 0.);
  if (gBoat < .03) return; float w = gT*.07; vec2 c = CRATER + vec2(.34*cos(w), .30*sin(w)); vec3 l = q - vec3(c.x, gTide, c.y); float b = length(l - vec3(0, .10, 0)) - .19; if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  l.y -= .004*sin(gT*1.3); l = vec3(cos(w)*l.x + sin(w)*l.z, l.y, -sin(w)*l.x + cos(w)*l.z)/gBoat; float d = max(length(vec2(length(l.xz*vec2(1., .42)) - .0, l.y - .018)) - .034, l.y - .020)*.42*gBoat; if (d < res.x) res = vec3(d, M_SAIL, 1.);
  d = sdCapsule(l, vec3(0, .01, .01), vec3(0, .23, .01), .0035, .0025); d = min(d, max(max(abs(l.x - .25*(l.z + .04)*.3) - .0025, dot(vec2(-l.z - .0, l.y - .22), vec2(.88, .47))), max(l.z - .004, .045 - l.y))*.9)*gBoat; if (d < res.x) res = vec3(d, M_SAIL, 0.);
}
void clouds(inout vec3 res, vec3 p){
  if (gAir < .05) return;
  for (int i = 0; i < 2; i++){ own(res, O_CLOUD, float(i));
    float f = float(i), a = gT*.045 + f*2.7 + 1.9, z = (.62 + .38*gRain - .12*f)*smoothstep(.03, .5, gAir);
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
  // ground() is never steeper than 1.75, hence 1/sqrt(1 + 1.75^2).
  gGround = ground(q.xz); float d = sdCyl(p - vec3(0, gGround - .80, 0), SEA_R, .80, .01)*.49;
  if (d < res.x) res = vec3(d, M_LAND, 0.);
  return res;
}
vec3 map(vec3 p){
  vec3 q = loc(p), res = seaMap(p, q);
  if (gSea > .5){
    float d = max(sdCyl(p - vec3(0, seaH(q.xz) - .20, 0), SEA_R - .004, .20, .010)*.95, length(q.xz - CRATER) - CR);
    if (d < res.x) res = vec3(d, M_WATER, 0.);
  }
  own(res, 0., 0.);                             // the ground ends here
  domes(res, q);
  base_(res, q);
  lander(res, q);
  rover(res, q);
  crew(res, q);
  port(res, q);
  scatter(res, q);
  boat(res, q);
  float b = p.y - 1.30;                          // clouds live above this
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
  float y = rd.y;
  vec3 day = mix(mix(vec3(.66, .44, .29), vec3(.44, .28, .20), smoothstep(-.25, .5, y)), mix(vec3(.74, .77, .74), vec3(.26, .52, .74), smoothstep(-.25, .45, y)), gAir);
  day = mix(day, vec3(.48, .52, .56), .75*gRain); day = mix(day, vec3(.40, .20, .11), .9*gStorm);
  vec3 dusk = mix(mix(vec3(.34, .48, .66), vec3(.20, .16, .19), smoothstep(-.2, .35, y)), mix(vec3(1., .46, .24), vec3(.36, .26, .46), smoothstep(-.2, .35, y)), gAir);      // sunsets are blue here
  vec3 night = mix(vec3(.050, .045, .075), vec3(.012, .013, .035), smoothstep(-.2, .4, y));
  vec3 c = mix(day, dusk, smoothstep(0., .45, gNight));
  return mix(c, night, smoothstep(.45, 1., gNight));
}
vec3 skyLight(){ return mix(mix(mix(vec3(.46, .36, .29), vec3(.40, .50, .60), gAir), vec3(.40, .22, .12), gStorm), vec3(.080, .085, .17), gNight); }
float lampsOn(){ return max(smoothstep(.25, .75, gNight), .8*gStorm); }

struct Surf { vec3 col, glow; float spec, gloss; };
void landColor(vec3 p, vec3 n, vec3 q, inout Surf s){
  float nz = noise(q.xz*9.)*.6 + noise(q.xz*37.)*.4, r = length(p.xz), h = ground(q.xz);
  if (r > SEA_R - .02 && n.y < .6){                                                          // cut edge: dust, lava beds, buried ice
    float a = atan(p.z, p.x), y = h - p.y, k = p.y*15. + 1.2*sin(a*3.) + .7*noise(vec2(a*6., p.y*5.)); vec3 c = mix(vec3(.24, .085, .045), vec3(.44, .19, .095), h11(floor(k) + 2.))*(.8 + .35*noise(vec2(a*24., p.y*40.)));
    float ice = p.y + .24 + .05*sin(a*4. + 1.) + .02*sin(a*11.); c = mix(c, vec3(.62, .74, .80)*(.8 + .3*noise(vec2(a*30., p.y*20.))), smoothstep(.058, .045, abs(ice)));
    s.col = mix(mix(vec3(.50, .23, .11), vec3(.12, .075, .045), gMoss), c, smoothstep(.04, .08, y)); return;
  }
  vec3 dust_ = mix(vec3(.30, .095, .042), vec3(.43, .160, .075), nz), rock = mix(vec3(.19, .062, .038), vec3(.36, .145, .085), noise(vec2(p.y*31. + nz, q.x*2. + q.z*2.)))*(.75 + .45*nz);
  vec3 col = mix(rock, dust_, smoothstep(.62, .82, n.y + .15*(nz - .5)));
  vec3 grass = mix(vec3(.080, .150, .040), vec3(.20, .245, .070), nz)*(.8 + .4*noise(q.xz*60.)); float near_ = length(q.xz - CRATER);
  float green = smoothstep(.0, .35, gMoss*1.45 - noise(q.xz*2.3 + 5.)*.62 - .30*smoothstep(1., 3.2, near_) - .25*nz)*smoothstep(.60, .78, n.y)*smoothstep(.95, .55, p.y); col = mix(col, grass, green);
  col = mix(col, vec3(.88, .91, .95), smoothstep(4.9, 6.2, gAge)*smoothstep(.80, .98, p.y + .25*(n.y - .7) + .16*(nz - .5)));
  float w = 9.; for (int i = 0; i < 2; i++){ vec2 c = i == 0 ? LANDER : vec2(.45, 2.20), e = i == 0 ? vec2(.44, .36) : vec2(.95, .28); vec2 v = q.xz - c; float k = length(v/e), g = length(v/(e*e)); w = min(w, abs(abs(k*(k - 1.)/g) - .042) + (i == 0 ? step(gAge, .42) : step(gAge, 1.3))*9.); }
  col *= 1. - .30*smoothstep(.013, .006, w)*(.7 + .3*step(.5, fract((q.x + q.z)*40.)))*(1. - .9*gMoss);                                                            // wheel tracks
  float road = min(abs(q.z - (-.02 - .16*q.x)) + 9.*step(q.x, .75) + 9.*step(1.80, q.x), 9.); col = mix(col, vec3(.33, .25, .21)*(.8 + .4*nz), smoothstep(.055, .040, road + .01*nz)*gPad);
  col = mix(col, vec3(.10, .055, .04), .55*smoothstep(.34, .05, length(q.xz - LANDER) + .08*nz)*smoothstep(.10, .30, gAge)*(1. - gMoss));                                 // scorched by the landing
  for (int i = 0; i < 3; i++){ float d = length(q.xz - DOMES[i].xy), up = i == 0 ? gDome0 : i == 1 ? gDome1 : gDome2; if (d < DOMES[i].z){ vec3 in_ = i == 2 ? mix(vec3(.10, .22, .04), vec3(.34, .36, .08), step(.5, fract(d*18.))) : mix(grass*1.1, vec3(.42, .39, .35), smoothstep(.025, .015, i == 0 ? abs(d - .335) : abs(d - .16))); col = mix(col, in_*(.85 + .3*nz), up*gPark); } }
  if (gStorm > 0.) col = mix(col, vec3(.56, .27, .13), .5*gStorm);
  float wet = smoothstep(.04, .0, p.y - gTide)*step(near_, CR)*smoothstep(5.5, 5.6, gAge); s.col = col*(1. - .4*max(wet, .7*gRain)); s.spec = .2*gRain; s.gloss = 30.;
}

Surf surface(vec4 hit, vec3 p, vec3 n){
  float m = hit.y, id = hit.z; vec3 q = loc(p), ln = loc(n); Surf s = Surf(vec3(.5), vec3(0), .03, 12.); float on = lampsOn(), dusty = 0.;
  if (m == M_LAND) landColor(p, n, q, s);
  else if (m == M_ROCK) s.col = mix(mix(vec3(.24, .10, .065), vec3(.42, .21, .13), id*2.5)*(.7 + .6*noise(q.xz*40. + q.y*50.)), vec3(.12, .17, .06), .55*gMoss*smoothstep(.3, .8, n.y));
  else if (m == M_TREE){ s.col = mix(vec3(.060, .155, .045), vec3(.19, .30, .07), noise(q.xz*36. + q.y*30.)); if (id > .72 && id < .77) s.col = mix(s.col, vec3(.80, .42, .50), .8); }
  else if (m == M_TRUNK) s.col = vec3(.24, .16, .10);
  else if (m == M_GOLD){ s.col = vec3(.78, .47, .12)*(.6 + .8*h21(floor(vec2(atan(q.z - LANDER.y, q.x - LANDER.x)*14., q.y*60.)))); s.spec = 1.; s.gloss = 26.; dusty = .3; }
  else if (m == M_LANDER){ s.col = id > 1.5 ? vec3(.86) : id > .5 ? vec3(.30) : vec3(.70, .70, .72); s.spec = .4; s.gloss = 30.; dusty = .35; }
  else if (m == M_HAB){ s.col = id > 1.5 ? vec3(.3) : id > .5 ? vec3(.80, .32, .07) : vec3(.80, .79, .77); s.spec = .2; dusty = .5;
    vec2 l = q.xz - HABS; float r = length(l), a = atan(l.y, l.x) + .5, k = a - TAU/3.*floor(a/(TAU/3.) + .5); if (id < .5 && r < .36){ vec2 w = vec2(r*cos(k), q.y - BASE - .066); float pane = length(vec2(abs(abs(w.x - .19) - .050), w.y)) - .014; if (pane < 0. && r > .1){ s.col = vec3(.05, .06, .08); s.glow = vec3(1., .72, .40)*2.6*on; dusty = 0.; } } }
  else if (m == M_GREEN){ float g = noise(q.xz*vec2(22., 40.)); s.col = mix(vec3(.10, .26, .06), vec3(.34, .46, .14), g)*(.7 + .3*step(.4, fract(q.z*26.))); s.glow = vec3(1., .22, .72)*(.06 + .50*on)*(.5 + .7*g); s.spec = .8; s.gloss = 70.; dusty = .4*(1. - on); }
  else if (m == M_SOLAR){ vec2 g = abs(fract(vec2((q.x - SUNNY.x + .105)/.21*6., (q.z - SUNNY.y + .095)/.19*4.)) - .5); s.col = mix(vec3(.020, .045, .16), vec3(.38, .42, .50), smoothstep(.45, .49, max(g.x, g.y))); s.spec = .9; s.gloss = 80.; dusty = .55; }
  else if (m == M_FRAME){ s.col = id > 5. ? vec3(.62) : id > 1.5 ? vec3(.62, .16, .06) : vec3(.74, .75, .77); s.spec = .5; s.gloss = 40.; if (id < .5) s.glow = vec3(.55, .80, 1.)*.35*on; }
  else if (m == M_TOWER){
    s.col = id > 7.5 ? vec3(.78, .80, .82) : mix(vec3(.80, .74, .66), vec3(.62, .40, .28), h11(id + 7.)); vec3 l = q - vec3(DOMES[0].x, BASE, DOMES[0].y); float a = atan(l.z, l.x);
    vec2 g = vec2(a*length(l.xz)*34., l.y*34.), f = fract(g); if (abs(ln.y) < .5 && f.x > .25 && f.x < .8 && f.y > .3 && f.y < .8){ s.col = vec3(.06, .09, .12); s.glow = vec3(1., .68, .34)*2.2*on*step(.35, h21(floor(g) + id)); s.spec = .6; } else if (ln.y > .7 && id < 7.) s.col = vec3(.14, .24, .07);
  }
  else if (m == M_ROVER){ s.col = id > .5 ? (q.y - gRover[1].y > .062 ? vec3(.08, .10, .13) : vec3(.86, .85, .82)) : vec3(.80, .78, .74); s.spec = .4; dusty = .4; if (id > .5 && q.y - gRover[1].y > .062) s.glow = vec3(1., .75, .4)*.7*on; }
  else if (m == M_WHEEL) s.col = vec3(.07, .06, .055);
  else if (m == M_SUIT){ s.col = id > 8.5 ? vec3(.86) : vec3(.88, .86, .82); if (id > 8.5 && n.y < .6 && ln.z > .1){ s.col = vec3(.75, .42, .08); s.spec = 1.; s.gloss = 50.; } else if (id < 8.5 && abs(fract(q.y*22.) - .5) < .12) s.col = vec3(.85, .30, .06); }
  else if (m == M_PAD){ float r = length(q.xz - PAD); s.col = vec3(.34, .32, .31)*(.85 + .3*noise(q.xz*30.)); if (ln.y > .7){ if (abs(r - .29) < .012) s.col = vec3(.85, .62, .10); s.col *= mix(1., .35 + .5*smoothstep(.02, .2, r), smoothstep(4.41, 4.46, gAge)); } }
  else if (m == M_ROCKET){ float y = q.y - BASE - .045 - gLift; s.col = y > .44 ? vec3(.74, .12, .05) : y < .13 && length(q.xz - PAD) > .062*gShip ? vec3(.74, .12, .05) : vec3(.86, .87, .88); if (abs(y - .20) < .012) s.col = vec3(.06); if (length(vec2(q.x - PAD.x, y - .33)) < .017 && q.z > PAD.y) { s.col = vec3(.05); s.glow = vec3(1., .75, .45)*(.5 + 2.*on); } s.spec = .6; s.gloss = 40.; }
  else if (m == M_CLOUD) s.col = mix(vec3(.95, .94, .93), vec3(.33, .36, .41), gRain);
  else if (m == M_SAIL) s.col = id > .5 ? vec3(.62, .18, .07) : vec3(.93, .90, .84);
  else if (m == M_SKIN) s.col = mix(vec3(.62, .42, .30), vec3(.30, .18, .12), h11(id + 4.));
  else if (m == M_CLOTH) s.col = id < .5 ? vec3(.14, .30, .55) : id < 1.5 ? vec3(.88, .66, .12) : id < 2.5 ? vec3(.70, .14, .10) : vec3(.88);
  else if (m == M_PLINTH){
    float a = atan(p.z, p.x), brass = smoothstep(.022, .018, abs(p.y + .60))*step(3.2, length(p.xz));
    s.col = mix(vec3(.050, .052, .060)*(.7 + .6*noise(vec2(a*5., p.y*60.))), vec3(.56, .58, .60), brass); s.spec = mix(.35, .9, brass); s.gloss = 50.;
  }
  s.col = mix(s.col, vec3(.50, .23, .11), dusty*smoothstep(.2, .9, n.y + .4*noise(q.xz*20.) - .2)*(.45 + .55*span(gAge, 2.4, 2.6, 2.95, 3.3))*(1. - gMoss)*.8);
  return s;
}

// Domes, base, greenhouses, and whatever is burning. No shadow rays.
vec3 localLight(vec3 p, vec3 n){
  float on = lampsOn(); vec3 lit = vec3(0), q = loc(p), m = loc(n);
  for (int i = 0; i < 7; i++){
    vec3 c, tone = vec3(1., .66, .34); float w;
    if (i < 3){ c = vec3(DOMES[i].x, BASE + .30*DOMES[i].z + .12, DOMES[i].y); w = on*gPark*(i == 0 ? .085 : .030); if (i == 2) tone = vec3(1., .35, .75); }
    else if (i == 3){ c = vec3(HABS.x, .32, HABS.y + .05); w = .030*on*gHabs; }
    else if (i == 4){ c = vec3(FARM.x, .27, FARM.y); w = .024*on*gFarm; tone = vec3(1., .22, .72); }
    else if (i == 5){ c = vec3(LANDER.x, .13 + gLandY, LANDER.y); w = .16*gJet; tone = vec3(1., .62, .30); }
    else { c = vec3(PAD.x, .10 + gLift, PAD.y); w = .85*gFire; tone = vec3(1., .60, .26); }
    if (w < .0005) continue; vec3 d = c - q; float k = dot(d, d); lit += tone*w*(.3 + .7*max(dot(m, d)*inversesqrt(k), 0.))/(k + .025);
  }
  return lit;
}

vec3 shadeSolid(vec3 rd, vec4 hit, vec3 p, vec3 n){
  Surf s = surface(hit, p, n); bool cloud = hit.y == M_CLOUD;
  float ndl = dot(n, gL); ndl = cloud ? .5 + .5*ndl : max(ndl, 0.);
  float sh = cloud ? 1. : ndl > 0. && dot(gLCol, vec3(1)) > .01 ? shadow(p + n*.006, gL) : 0.;
  float ao = cloud ? .75 + .25*n.y : occlusion(p, n);
  if (hit.y == M_SAIL) ndl = max(ndl, .35);
  vec3 lit = gLCol*ndl*sh + skyLight()*(.65 + .35*n.y)*ao*.95 + gLCol*mix(vec3(1., .60, .38), vec3(1.), gAir)*.14*max(.4 - .5*n.y, 0.)*ao + localLight(p, n)*ao;
  return s.col*lit + gLCol*s.spec*pow(max(dot(n, normalize(gL - rd)), 0.), s.gloss)*sh + s.glow;
}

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

// Water: the bed through it and one short march along the mirrored ray.
vec3 shadeWater(vec3 rd, vec3 p, out vec3 n){
  vec3 q0 = loc(p); float level = seaH(q0.xz), e = .008; vec2 w = p.xz*26.;
  n = normalize(wor(vec3(level - seaH(q0.xz + vec2(e, 0)), e, level - seaH(q0.xz + vec2(0, e)))/e) + (.012 + .06*max(gRain, gStorm))*vec3(sin(w.x + .6*w.y + gT*1.4) + sin(w.y*1.7 - gT*1.1), 0, cos(w.y - .5*w.x + gT*1.2)));
  if (dot(n, rd) > -.02) n = normalize(n - rd*(dot(n, rd) + .02));
  float sh = dot(gLCol, vec3(1)) > .01 ? shadow(p + vec3(0, .01, 0) + n*.01, gL) : 0.;
  vec3 sun = gLCol*sh*max(gL.y, 0.), amb = skyLight(), lamp = localLight(p, vec3(0, 1, 0)), deep = vec3(.015, .110, .115)*(sun*1.1 + amb*1.5 + .5*lamp);
  vec3 rf = refract(rd, n, 1./1.33), q = p - n*.010, back = deep; vec4 h = marchSea(q, rf, 1.6); float run = h.x > 0. ? h.x : 1.6;
  if (h.x > 0.){ vec3 x = q + rf*h.x, m = seaNormal(x); Surf s = surface(h, x, m); back = s.col*(sun*(.4 + .6*max(dot(m, gL), 0.)) + amb*(.60 + .3*m.y) + .5*lamp); }
  vec3 through = exp(-run*vec3(5.5, 1.6, 1.5)); vec3 col = back*through + deep*(1. - through);
  vec3 rl = reflect(rd, n), sky = backdrop(rl); rl.y = max(rl.y, .02); float steps; vec4 g = march(p + vec3(0, .012, 0), rl, vec2(.01, 3.), 44, steps);
  if (g.x > 0.){ vec3 x = p + rl*g.x, m = normalAt(x, .003); Surf s = surface(g, x, m); sky = s.col*(gLCol*max(dot(m, gL), 0.)*.8 + amb*(.65 + .35*m.y) + localLight(x, m)) + s.glow; }
  col = mix(col, sky, min((.05 + .95*pow(1. - max(dot(n, -rd), 0.), 4.))*1.7 + .06, 1.)*.92);
  col += gLCol*sh*pow(max(dot(n, normalize(gL - rd)), 0.), 260.);
  return mix(col, vec3(.80, .78, .74)*(sun + amb + lamp), .35*smoothstep(.020, .004, level - ground(q0.xz)));
}



vec3 table(vec3 p, vec3 rd, float t){
  float r = length(p.xz), plank = floor(p.x*.55), g = noise(vec2(p.x*9., p.z*.7 + plank*7.))*.6 + noise(vec2(p.x*34., p.z*1.6))*.4;
  vec3 c = mix(vec3(.060, .058, .062), vec3(.155, .145, .145), g)*(.85 + .3*h11(plank + 40.));   // dark workshop bench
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
    a += .5*sqrt(.055/w)*smoothstep(h, h + .1, gRain*.85)*smoothstep(1.64*w, .36*w, abs(q.x))*smoothstep(.42, .1, abs(q.y))*smoothstep(BOUND_R, 2.6, length(p.xz))*smoothstep(BOUND_Y, 1.5, p.y);
  }
  gFlake = a;
  return mix(col, mix(vec3(.80, .86, .90), vec3(.36, .42, .60), gNight), min(a, 1.)*.8);
}


// Glass: the exact sphere, two sides, a reflection of the sky and a glint of the sun.
vec3 glass(vec3 col, vec3 ro, vec3 rd, float tHit){
  for (int i = 0; i < 3; i++){
    float up = i == 0 ? gDome0 : i == 1 ? gDome1 : gDome2; if (up < .6) continue; float R = DOMES[i].z, k = smoothstep(.6, 1., up); vec3 o = ro - wor(vec3(DOMES[i].x, BASE, DOMES[i].y));
    float b = dot(o, rd), h = b*b - dot(o, o) + R*R; if (h < 0.) continue; h = sqrt(h);
    for (int j = 1; j >= 0; j--){
      float t = -b + (j == 0 ? -h : h); vec3 x = o + rd*t; if (t < 0. || t > tHit || x.y < 0.) continue;
      vec3 n = x/R; if (dot(n, rd) > 0.) n = -n; float fr = .04 + .80*pow(1. - max(dot(n, -rd), 0.), 4.);
      col = mix(col, backdrop(reflect(rd, n))*1.05 + .02, fr*k*(j == 0 ? .9 : .4)); col += gLCol*(1. - gStorm)*pow(max(dot(n, normalize(gL - rd)), 0.), 420.)*k*(j == 0 ? 2.2 : .8);
    }
  }
  return col;
}
// Exhaust: a row of soft lights, and dust or steam thrown out along the ground.
vec3 exhaust(vec3 col, vec3 ro, vec3 rd, float tHit, vec2 at, float y, float on, float size){
  if (on < .01) return col;
  for (int i = 0; i < 12; i++){
    float f = float(i), k = fract(gT*.55 + f/12.), a = f*2.4; vec3 c = wor(vec3(at.x + (.10 + .55*k)*size*cos(a), BASE + .04 + .10*k*size, at.y + (.10 + .55*k)*size*sin(a))), d = c - ro; float t = dot(d, rd), s = (.05 + .16*k)*size; if (t > tHit + s) continue;
    float e = dot(d, d) - t*t; col = mix(col, mix(vec3(.62, .36, .22), vec3(.80, .76, .72), .5*step(1., size))*(gLCol*.5 + skyLight()) + vec3(1., .5, .2)*.5*(1. - k)*on, .55*on*smoothstep(1.3, .2, y/size)*(1. - k)*smoothstep(0., .15, k)*exp(-2.*e/(s*s))*smoothstep(-s, s, tHit - t));
  }
  for (int i = 0; i < 8; i++){
    float f = float(i); vec3 d = wor(vec3(at.x, y - .035*size*f, at.y)) - ro; float t = dot(d, rd); if (t > tHit + .03 || y - .035*size*f < .05) continue; float e = dot(d, d) - t*t, w = .00042*size*size*(1. - f/9.)*(.85 + .15*sin(gT*31. + f*2.));
    col += mix(vec3(1., .92, .75), vec3(1., .38, .10), f/7.)*on*w/(e + .00022*size);
  }
  return col;
}
// The storm: a march through streaks of sand, thickest near the ground.
vec3 dust(vec3 col, vec3 ro, vec3 rd, vec2 lim, float tHit, float jitter){
  if (gStorm < .01) return col; float t1 = min(lim.y, tHit), t0 = lim.x; if (t1 <= t0) return col;
  float dt = (t1 - t0)/16., clear = 1.; vec3 sum = vec3(0);
  for (int i = 0; i < 16; i++){
    vec3 p = loc(ro + rd*(t0 + dt*(float(i) + jitter))); float y = max(p.y, 0.);
    float n = noise(vec2(p.x*1.3 - gT*1.1, p.z*2.6 + y*2.))*.55 + noise(vec2(p.x*3.1 - gT*2.2, y*5. + p.z*4.))*.45;
    float d = gStorm*smoothstep(.30, .80, n + .25*(1. - y))*exp(-1.5*y)*smoothstep(3.3, 2.7, length(p.xz)), al = 1. - exp(-d*dt*2.6);
    sum += clear*al*vec3(.42, .170, .075)*(gLCol*(.5 + .5*n) + skyLight()*1.1); clear *= 1. - al;
  }
  return col*clear + sum;
}
// Cold clear nights: stars hang over the desert, and now and then one falls.
vec3 stars(vec3 col, vec3 ro, vec3 rd, float tHit){
  float on = smoothstep(.80, 1., gNight)*(1. - gRain)*(1. - gStorm)*(1. - .5*gAir); if (on < .01) return col;
  for (int i = 0; i < 44; i++){
    float f = float(i), a = TAU*h11(f*3. + 1.), r = 2.9*sqrt(h11(f + 20.)); vec3 c = vec3(r*cos(a), 1.10 + .95*h11(f*7. + 3.), r*sin(a)), d = c - ro; float t = dot(d, rd); if (t > tHit) continue;
    float big = .4 + 1.6*pow(h11(f + 50.), 4.); col += on*mix(vec3(.75, .85, 1.), vec3(1., .85, .65), h11(f + 9.))*big*(.7 + .3*sin(gT*(1. + h11(f)) + f*4.))*.000045/(dot(d, d) - t*t + .000022);
  }
  float k = fract(gT/9.), id = floor(gT/9.); if (k < .13){                               // shooting star
    float u = k/.13; vec3 c = wor(vec3(mix(-1.8, 1.4, h11(id)) + 1.1*u, 1.95 - .55*u, -.9 + 1.2*h11(id + 5.))), v = normalize(wor(vec3(1.1, -.55, 0)));
    vec3 w = ro - c; float b = dot(rd, v), d1 = dot(rd, w), e1 = dot(v, w), q = max(1. - b*b, .02), s1 = clamp((e1 - b*d1)/q, -.45, 0.), t = b*s1 - d1; vec3 e = w + rd*t - v*s1; if (t < tHit) col += on*vec3(.8, .9, 1.)*sin(PI*u)*(1. + s1/.45)*.00016/(dot(e, e) + .00005);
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
      int k = int(a.x*11.99); vec3 u = DOMES[int(a.y*2.99)];
      vec3 c = k < 3 ? vec3(u.x, .15 + .3*a.z*u.z, u.y) : k == 3 ? vec3(LANDER.x, .25 + gLandY, LANDER.y) : k == 4 ? vec3(HABS.x, .15, HABS.y) : k == 5 ? gRover[int(a.y*1.99)].xyz + vec3(0, .05, 0) : k == 6 ? vec3(PAD.x, .3 + gLift, PAD.y) : k == 7 ? vec3(mix(FARM.x, SUNNY.x, a.y), .15, mix(FARM.y, SUNNY.y, a.y)) : k == 8 ? vec3(CRATER.x + a.y - .5, gTide + .1, CRATER.y) : k == 9 ? vec3(CRATER.x + .8*cos(TAU*a.y), .10, CRATER.y + .8*sin(TAU*a.y)) : vec3(-1.9 + 2.6*a.y, .15 + .8*a.z, -2.0);     // slopes test the ground itself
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
vec3 cameraTarget(float dist){ return mix(gLook, vec3(0, .18, 0), smoothstep(4.6, 7.6, dist)); }   // closer means closer to the story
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
    col = glass(col, ro, rd, tHit);
    col = exhaust(col, ro, rd, tHit, LANDER, .13 + gLandY, gJet, .8);
    col = exhaust(col, ro, rd, tHit, PAD, .13 + gLift, gFire, 1.7);
    col = stars(col, ro, rd, tHit);
    col = dust(col, ro, rd, lim, tHit, h21(frag));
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
