// Dioramarch, fourth scene: a woodland lake with a fisherman, through the year.
// One 4D signed distance field, f(x, y, z, t). Same clock, camera and views as
// village.glsl, and like it a complete file: paste it into Shadertoy's Image tab.
//
// The year starts on 1 March: s = 0 spring, 0.25 summer, 0.50 autumn, 0.75 winter.
// Units: the slab is 3.1 in radius, the tallest pine about 1. The lake is open at the
// front, so the cut face shows the life under water. Close up, the camera follows the
// fisherman.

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
#define WATER_STEPS  36
#define MIRROR_STEPS 34
#define STEP_SCALE  0.95

// ---- Material IDs ----------------------------------------------------------
#define M_LAND    1.
#define M_WATER   2.
#define M_WALL    3.
#define M_ROOF    4.
#define M_BARK    5.
#define M_LEAF    6.
#define M_PINE    7.
#define M_STONE   8.
#define M_WOOD    9.
#define M_BULB   10.
#define M_PLINTH 11.
#define M_HULL   12.
#define M_REED   13.
#define M_CATTAIL 14.
#define M_LILY   15.
#define M_FLOWER 16.
#define M_MAN    17.
#define M_ROD    18.
#define M_FISH   19.
#define M_DUCK   20.
#define M_HERON  21.
#define M_DEER   22.
#define M_BIRD   23.
#define M_CLOUD  24.
#define M_FROG   25.
#define M_DARTER 26.
#define M_BEAR   27.
#define M_CAMP   28.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_BOULDER     1.
#define O_TREE        2.
#define O_REED        3.
#define O_WATER_LILY  4.
#define O_CABIN       5.
#define O_JETTY       6.
#define O_ROWING_BOAT 7.
#define O_FISHERMAN   8.
#define O_DUCK        9.
#define O_HERON       10.
#define O_DEER        11.
#define O_BEAR        12.
#define O_TENT        13.
#define O_CAMPFIRE    14.
#define O_CAMPER      15.
#define O_FISH        16.
#define O_FROG        17.
#define O_DRAGONFLY   18.
#define O_GOOSE       19.
#define O_CLOUD       20.

// ---- Layout ----------------------------------------------------------------
// Everything is placed in local axes: x to the right and z towards the opening camera.
const vec2  D = vec2(.58104, .81388), R = vec2(.81388, -.58104);
vec3 loc(vec3 p){ return vec3(dot(p.xz, R), p.y, dot(p.xz, D)); }
vec3 wor(vec3 q){ vec2 w = q.x*R + q.z*D; return vec3(w.x, q.y, w.y); }
const float SEA_R   = 3.1;
const float BED     = -.42;
const float TABLE_Y = -0.78;
const float BOUND_R = 3.35;
const float BOUND_Y = 2.15;
const vec2  CABIN   = vec2(-1.42, -1.12);
const vec3  CAB     = vec3(.25, .27, .21);       // half width, wall height, half depth
const vec2  DOOR    = vec2(-1.36, -.80);
const vec2  JET0    = vec2(-1.02, -.52), JET1 = vec2(-.70, .40);   // the jetty, shore to end
const vec2  BERTH   = vec2(-.55, .12);
const vec2  SPOT    = vec2(-.10, 1.05);          // where the boat drifts
const vec2  HOLE    = vec2(.02, .98);            // where the ice is cut
const vec2  STAG    = vec2(1.52, -.50);
const vec2  BEARS   = vec2(2.12, .74);
const vec2  TENT    = vec2(.25, -1.25);
const vec3  FIRE    = vec3(.31, 0., .24);        // from the tent
const vec2  HERON   = vec2(-1.86, 1.42);
const vec2  FROGPAD = vec2(-.98, 1.72);
const float DECK    = .085;
const float TREE_C  = .48;
const float REED_C  = .20;
const float LILY_C  = .21;
const float SHORE_G = 1.75;                      // shore() never changes faster than this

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
float gSnow, gFall, gRain, gIce, gNight, gLevel, gSwell, gMist, gLeaf, gAutumn, gLily;
vec3  gL, gLCol;
float gSea;                                     // 1: map() includes the water
vec3  gMan; vec2 gManD;                         // the fisherman: feet, heading
float gManS, gSit, gRod, gWalk, gCold;          // size, seated, rod out, stride, on the ice
vec3  gBoat; vec2 gBoatD; float gRoll, gRow;
vec3  gTip, gBob, gCatch;                       // rod tip, end of the line, the fish on it
vec4  gDuck[5], gFish[5];                       // duck: x, z, heading. fish: x, y, z, angle
float gGrown, gNest, gNeck, gGraze, gFawn, gAntler;
float gBears, gCub, gCamp, gPaw;                // here, cub size, tent up, mother looks into the water
float gFree = 0.;                               // 1: occlusion() asks, cell walls do not count
vec3  gLook;                                    // close-ups turn to the fisherman

float cabinUp(){ return smoothstep(.26, .38, gAge); }
float jettyUp(){ return smoothstep(.34, .44, gAge); }
float treesUp(){ return .30 + .70*smoothstep(0., 1.3, gAge); }

float fireOn(){ return smoothstep(.35, .75, gNight); }

float seaH(vec2 p){                             // small constant-speed waves
  return gLevel + gSwell*(.6*sin(4.1*p.x + 2.3*p.y - 1.1*gT) + .4*sin(6.7*p.y - 2.9*p.x - 1.6*gT));
}
// Roughly the distance inland from the waterline of the full lake, negative in the lake.
float shore(vec2 q){
  return length(vec2(q.x*.82, q.y - 1.25)) - 1.85 - .14*sin(q.x*2.3 + .6) - .09*sin(q.y*3.1 - q.x*1.4)
       - .62*smoothstep(1.4, 3.0, q.y)*smoothstep(2.2, .6, abs(q.x + .1));          // open at the front
}
float ground(vec2 q){
  float f = shore(q);
  float h = BED*smoothstep(.02, -.95, f) + .15*smoothstep(-.02, .50, f) + .40*smoothstep(.55, 2.1, f);
  return h + .012*sin(5.*q.x + 1.)*sin(5.*q.y) + .035*sin(2.1*q.x)*sin(1.7*q.y + 1.)*smoothstep(.2, .8, f);
}
vec3 duckPath(float a){ return vec3(.98 + .42*cos(a), 0., 1.52 + .38*sin(a)); }
vec3 fishPath(float a){                         // one lap ends in a leap
  return vec3(.15 + 1.0*cos(a), -.20 + .05*sin(a*3.), 2.12 + .42*sin(a));
}
vec2 boatPath(float k){ return mix(BERTH, SPOT, k) + vec2(-.03, 0)*sin(PI*k); }

void setClock(float t, float age, float day){
  gT = t; gAge = age; gS = fract(age); gHour = fract(day)*24.;
  float s = gS, h = gHour;
  gSnow   = pulse(s, .75, .84, .93, 1.03);
  gIce    = pulse(s, .77, .85, .93, 1.01);
  gFall   = pulse(s, .74, .78, .90, .94);
  gRain   = .8*pulse(s, .045, .06, .085, .10) + pulse(s, .655, .675, .70, .72);
  gLeaf   = pulse(s, .03, .14, .60, .74);
  gAutumn = pulse(s, .46, .60, .97, 1.03);
  gLily   = pulse(s, .12, .24, .60, .70)*smoothstep(.3, .5, age);
  gLevel  = mix(BED + .03, 0., smoothstep(.02, .26, age));     // the first spring melt fills the lake
  gSwell  = (.004 + .006*gRain)*(1. - gIce);

  float len = 12. + 3.5*cos(TAU*(s - .31)), rise = 12. - .5*len, set = 12. + .5*len;
  bool isDay = h > rise && h < set;
  float a = isDay ? (h - rise)/len*PI : mod(h - set, 24.)/(24. - len)*PI;
  float up = sin(a), e = isDay ? up : -up;
  gNight = 1. - smoothstep(-.2, .22, e);
  gL = normalize(vec3(cos(a), .12 + up*(isDay ? .95 + .25*cos(TAU*(s - .31)) : .9), .62));
  gLCol = isDay ? mix(vec3(1., .42, .16), vec3(1., .92, .78), smoothstep(.05, .6, up))*1.95*smoothstep(0., .22, up)
                : vec3(.30, .42, .75)*.62*smoothstep(0., .25, up);
  gLCol *= 1. - .6*max(gRain, .4*gFall);
  gMist = smoothstep(rise - 2.5, rise - .3, h)*(1. - smoothstep(rise + 1.6, rise + 4., h))
        *(.30 + .70*pulse(s, .38, .48, .66, .74))*(1. - gIce)*smoothstep(.2, .3, age);

  // The fisherman's day is one number: 0 at home, .36 at the jetty, 1 fishing. The season
  // scales it, so he turns back when the weather does. Boat and ice seasons never overlap.
  float boats = pulse(s, .10, .14, .64, .69)*smoothstep(.50, .54, age), icy = pulse(s, .855, .880, .915, .940);
  gCold = icy > 0. ? 1. : 0.;
  float P = clamp(min((h - 4.)/3.5, (21. - h)/3.5), 0., 1.)*max(boats, icy);
  float walk = clamp(P/.36, 0., 1.), go = smoothstep(.42, 1., P), board = smoothstep(.34, .42, P);
  vec2 jd = normalize(JET1 - JET0), stop = JET0 + jd*dot(BERTH - JET0, jd);
  vec2 b = boatPath(gCold > .5 ? 0. : go), bn = boatPath((gCold > .5 ? 0. : go) + .01);
  float turn = atan(bn.x - b.x, bn.y - b.y) + (gCold > .5 ? 0. : go*.75*sin(TAU*(h - 7.5)/10.));
  gBoatD = vec2(sin(turn), cos(turn));
  b += (gCold > .5 ? 0. : go)*.05*vec2(sin(t*.23), cos(t*.31) - 1.);
  gBoat = vec3(b.x, gLevel, b.y);
  gRoll = (.025 + 3.*gSwell)*(1. - gIce)*sin(t*1.3);
  gRow = gCold > .5 ? 0. : smoothstep(.42, .50, P)*(1. - smoothstep(.93, 1., P));

  vec2 w = walk < .4 ? mix(DOOR, JET0, walk/.4) : mix(JET0, stop, (walk - .4)/.6);
  float floorY = mix(ground(DOOR), DECK + .012, smoothstep(.25, .5, walk));
  vec2 face = normalize(mix(JET0 - DOOR, jd, smoothstep(.3, .5, walk)));
  gManS = smoothstep(0., .05, P)*1.0; gRod = smoothstep(.96, 1., P);
  gWalk = smoothstep(0., .05, P)*(1. - smoothstep(.30, .36, P));
  if (gCold > .5){
    gMan = mix(vec3(w.x, floorY, w.y), vec3(HOLE.x, gLevel + .01, HOLE.y), vec3(go, smoothstep(.42, .55, P), go));
    gManD = normalize(mix(face, vec2(.45, .89), go)); gSit = smoothstep(.93, 1., P);
    gWalk = smoothstep(0., .05, P)*(1. - smoothstep(.88, .95, P));
  } else {
    gMan = mix(vec3(w.x, floorY, w.y), gBoat + vec3(0, .012, 0) - .06*vec3(gBoatD.x, 0, gBoatD.y), board);
    gManD = normalize(mix(face, gBoatD, board)); gSit = board;
  }

  // Fifteen seconds: wait, a bite, the strike, the catch, and back it goes.
  float c = fract(t/15.), bite = smoothstep(.48, .50, c)*(1. - smoothstep(.62, .64, c));
  float lift = smoothstep(.63, .70, c)*(1. - smoothstep(.90, .96, c)), reach = gCold > .5 ? .42 : 1.;
  vec3 fw = vec3(gManD.x, 0, gManD.y);
  gTip = gMan + fw*(.10 + reach*(.44 - .10*lift)*gRod) + vec3(0, .16 + reach*(.20 + .16*lift - .05*bite*(.6 + .4*sin(t*11.)))*gRod, 0);
  gBob = gMan + fw*(.12 + (gCold > .5 ? .14 : .56)); gBob.y = gLevel + .008 - .022*bite*(.5 + .5*sin(t*9.));
  gBob = mix(gBob, gTip - vec3(0, gCold > .5 ? .10 : .20, 0) + .02*vec3(sin(t*3.1), 0, cos(t*2.7)), lift);
  gBob = mix(gTip, gBob, gRod);
  float held = smoothstep(.54, .63, c)*(1. - smoothstep(.95, 1., c));
  gCatch = gBob - vec3(0, .045 + .33*(1. - held), 0);

  gNest  = pulse(s, .05, .09, .66, .73)*smoothstep(.27, .34, age);              // water birds are here
  gGrown = smoothstep(.13, .55, s);
  for (int i = 0; i < 5; i++){
    float f = float(i), u = t*.16 - (f > 0. ? .20 + .33*f : 0.);
    vec3 p = duckPath(u), n = duckPath(u + .02);
    gDuck[i] = vec4(p.xz, normalize(n.xz - p.xz));
    u = -t*(.30) + f*1.257 + .3*sin(f*4.);
    vec3 q = fishPath(u), r = fishPath(u - .02);
    float leap = i == 0 ? pow(.5 + .5*cos(u - 1.2), 24.)*(1. - smoothstep(0., .2, gIce))*smoothstep(-.05, 0., gLevel) : 0.;
    gFish[i] = vec4(q.x, q.y*smoothstep(BED, 0., gLevel) + .52*leap + BED*.45*(1. - smoothstep(BED, 0., gLevel)), q.z, atan(r.x - q.x, r.z - q.z));
  }
  gBears = pulse(s, .070, .110, .670, .720)*smoothstep(1.02, 1.06, age);       // asleep all winter
  gCub   = mix(.40, .68, smoothstep(.08, .66, s));
  gCamp  = pulse(s, .270, .295, .500, .525)*smoothstep(1.2, 1.25, age);
  gPaw   = smoothstep(-.2, .4, sin(t*.33 + 1.));
  gNeck  = pow(.5 + .5*sin(t*.55), 10.);        // the heron strikes
  gGraze = smoothstep(-.35, .35, sin(t*.21));
  gFawn  = pulse(s, .16, .22, .70, .76)*smoothstep(.5, .6, age);
  gAntler = pulse(s, .10, .35, .86, .92);
  gLook  = mix(wor(vec3(SPOT.x, .1, SPOT.y)), wor(gMan + vec3(0, .12, 0) + .22*fw*gRod), smoothstep(.30, 1., P));
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
// The host runs setClock in a vertex shader, captures these rows in a buffer, and
// every pass reads them back. Add a clock global here when you add one above.
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i == 0) return vec4(gT, gAge, gS, gHour);
  if (i == 1) return vec4(gSnow, gFall, gRain, gIce);
  if (i == 2) return vec4(gNight, gLevel, gSwell, gMist);
  if (i == 3) return vec4(gL, gLeaf);
  if (i == 4) return vec4(gLCol, gAutumn);
  if (i == 5) return vec4(gMan, gManS);
  if (i == 6) return vec4(gManD, gSit, gRod);
  if (i == 7) return vec4(gBoat, gRoll);
  if (i == 8) return vec4(gBoatD, gRow, gWalk);
  if (i == 9) return vec4(gTip, gLily);
  if (i == 10) return vec4(gBob, gCold);
  if (i == 11) return vec4(gCatch, gGrown);
  if (i == 12) return vec4(gLook, gNest);
  if (i == 13) return vec4(gNeck, gGraze, gFawn, gAntler);
  if (i == 14) return gDuck[0];
  if (i == 19) return gFish[0];
  if (i == 15) return gDuck[1];
  if (i == 20) return gFish[1];
  if (i == 16) return gDuck[2];
  if (i == 21) return gFish[2];
  if (i == 17) return gDuck[3];
  if (i == 22) return gFish[3];
  if (i == 18) return gDuck[4];
  if (i == 23) return gFish[4];
  if (i == 24) return vec4(gBears, gCub, gCamp, gPaw);
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gT = uClockRow[0].x;
  gAge = uClockRow[0].y;
  gS = uClockRow[0].z;
  gHour = uClockRow[0].w;
  gSnow = uClockRow[1].x;
  gFall = uClockRow[1].y;
  gRain = uClockRow[1].z;
  gIce = uClockRow[1].w;
  gNight = uClockRow[2].x;
  gLevel = uClockRow[2].y;
  gSwell = uClockRow[2].z;
  gMist = uClockRow[2].w;
  gL = uClockRow[3].xyz;
  gLeaf = uClockRow[3].w;
  gLCol = uClockRow[4].xyz;
  gAutumn = uClockRow[4].w;
  gMan = uClockRow[5].xyz;
  gManS = uClockRow[5].w;
  gManD = uClockRow[6].xy;
  gSit = uClockRow[6].z;
  gRod = uClockRow[6].w;
  gBoat = uClockRow[7].xyz;
  gRoll = uClockRow[7].w;
  gBoatD = uClockRow[8].xy;
  gRow = uClockRow[8].z;
  gWalk = uClockRow[8].w;
  gTip = uClockRow[9].xyz;
  gLily = uClockRow[9].w;
  gBob = uClockRow[10].xyz;
  gCold = uClockRow[10].w;
  gCatch = uClockRow[11].xyz;
  gGrown = uClockRow[11].w;
  gLook = uClockRow[12].xyz;
  gNest = uClockRow[12].w;
  gNeck = uClockRow[13].x;
  gGraze = uClockRow[13].y;
  gFawn = uClockRow[13].z;
  gAntler = uClockRow[13].w;
  gBears = uClockRow[24].x; gCub = uClockRow[24].y; gCamp = uClockRow[24].z; gPaw = uClockRow[24].w;
  gDuck[0] = uClockRow[14]; gFish[0] = uClockRow[19];
  gDuck[1] = uClockRow[15]; gFish[1] = uClockRow[20];
  gDuck[2] = uClockRow[16]; gFish[2] = uClockRow[21];
  gDuck[3] = uClockRow[17]; gFish[3] = uClockRow[22];
  gDuck[4] = uClockRow[18]; gFish[4] = uClockRow[23];
}
#endif
#endif

// ---- Plants ----------------------------------------------------------------
float snowDepth(vec2 q){ return .035*gSnow*smoothstep(.02, .10, shore(q)); }

// One tree per grid cell. No tree reaches within .012 of its cell wall, so the distance
// to the wall plus .012 bounds every neighbour.
void forest(inout vec3 res, vec3 q){
  float f = shore(q.xz), b = max(max((.30 - f)/SHORE_G, q.y - 1.50), 0.);
  if (b > min(.10, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  vec2 c = floor(q.xz/TREE_C), r2 = h22(c + 11.), m = (c + .5 + (r2 - .5)*.2)*TREE_C, e = abs(q.xz - (c + .5)*TREE_C); own(res, O_TREE, c.x + 257.*c.y);
  float wall = .5*TREE_C - max(e.x, e.y) + .012;
  if (wall < res.x && gFree < .5) res = vec3(wall, 0., 0.);
  float k = h21(c + 4.), l = length(q.xz - m);
  if (k > .95 || l - .176 > res.x || length(m) > 2.86 || shore(m) < .36 || length(m - CABIN - vec2(.03, .18)) < .62 || length(m - STAG) < .50 || length(m - TENT - vec2(.12, .10)) < .56 || length(m - BEARS - vec2(.08, .02)) < .58) return;
  float up = treesUp(), h = (.62 + .36*r2.x)*up, d; vec3 t = q - vec3(m.x, ground(m) - .02, m.y);
  if (r2.y < .58){                               // pine: a scalloped cone
    float y = t.y/h, w = .164*up*(1.02 - y)*(1. - .30*abs(sin(y*PI*3.4 + .5)));
    d = max((l - w)*.72, .13*h - t.y);
    if (d < res.x) res = vec3(d, M_PINE, k);
    d = sdCapsule(t, vec3(0), vec3(0, .2*h, 0), .022*up, .020*up);
    if (d < res.x) res = vec3(d, M_BARK, 1.);
    return;
  }
  float sway = .010*sin(gT*.9 + k*40.);          // birch
  d = sdCapsule(t, vec3(0), vec3(sway, .86*h, 0), .021*up, .007*up);
  d = min(d, sdCapsule(t, vec3(0, .42*h, 0), vec3(.085*up, .68*h, .03*up), .009*up, .004*up));
  d = min(d, sdCapsule(t, vec3(0, .52*h, 0), vec3(-.075*up, .78*h, -.04*up), .008*up, .004*up));
  if (d < res.x) res = vec3(d, M_BARK, 0.);
  if (gLeaf > .02){
    vec3 v = vec3(t.x - sway, t.y, t.z); float g = gLeaf*up;
    d = length(v - vec3(0, .66*h, 0)) - .118*g;
    d = smin(d, length(v - vec3(.048*up, .82*h, .012*up)) - .092*g, .04);
    d = smin(d, length(v - vec3(-.046*up, .54*h, -.026*up)) - .090*g, .04);
    d = smin(d, length(v - vec3(0, .97*h, 0)) - .068*g, .04);
    d = (d + .009*g*sin(38.*v.x)*sin(38.*v.y + k*9.)*sin(38.*v.z))/1.3;
    if (d < res.x) res = vec3(d, M_LEAF, k);
  }
}

// Reeds and cattails, a clump per cell, in patches along the waterline.
void reeds(inout vec3 res, vec3 q){
  float f = shore(q.xz), b = max(max((abs(f + .11) - .22)/SHORE_G, q.y - .38), 0.);
  if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  vec2 c = floor(q.xz/REED_C), r2 = h22(c + 31.), m = (c + .5 + (r2 - .5)*.2)*REED_C, e = abs(q.xz - (c + .5)*REED_C); own(res, O_REED, c.x + 257.*c.y);
  float wall = .5*REED_C - max(e.x, e.y) + .012;
  if (wall < res.x && gFree < .5) res = vec3(wall, 0., 0.);
  float fm = shore(m);
  if (noise(m*1.7 + 5.) < .47 || abs(fm + .11) > .17 || length(m) > 2.98 || (m.x > -1.5 && m.x < -.2 && m.y < .7) || length(m - STAG) < .55) return;
  float up = smoothstep(.12, .34, gAge), h = (.24 + .10*r2.x)*up;
  if (up <= 0.) return;
  vec3 t = q - vec3(m.x, ground(m) - .01, m.y); h += max(-ground(m), 0.)*.8*up;
  float sw = .010*sin(gT*1.2 + m.x*5. + m.y*3.), d;
  vec3 top = vec3(.012 + sw, h, .006);
  d = sdCapsule(t, vec3(.004, 0, 0), top, .0055, .003);
  d = min(d, sdCapsule(t, vec3(-.016, 0, .012), vec3(-.050 + sw, h*.80, .026), .007, .002));
  d = min(d, sdCapsule(t, vec3(.014, 0, -.014), vec3(.046 + sw, h*.70, -.040), .007, .002));
  if (d < res.x) res = vec3(d, M_REED, r2.y);
  if (r2.y > .35){
    d = sdCapsule(t, top*vec3(1, .80, 1), top*vec3(1, .95, 1), .0125*up, .0125*up);
    if (d < res.x) res = vec3(d, M_CATTAIL, 0.);
  }
}

float lilyHere(vec2 m){ return max(step(length(m - vec2(1.42, .62)), .52), step(length(m - vec2(-1.10, 1.92)), .50)); }
void lilies(inout vec3 res, vec3 q){
  if (gLily < .02) return;
  float b = max(max(abs(q.y - gLevel - .012) - .045, max(abs(q.x) - 2.1, 0.)), .0);
  if (b > min(.03, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  vec2 c = floor(q.xz/LILY_C), r2 = h22(c + 57.), m = (c + .5 + (r2 - .5)*.16)*LILY_C, e = abs(q.xz - (c + .5)*LILY_C); own(res, O_WATER_LILY, c.x + 257.*c.y);
  float wall = .5*LILY_C - max(e.x, e.y) + .010;
  if (wall < res.x && gFree < .5) res = vec3(wall, 0., 0.);
  if (h21(c + 3.) > .74 || lilyHere(m) < .5 || shore(m) > -.16) return;
  vec3 t = q - vec3(m.x, seaH(m) + .004, m.y);
  float d = sdCyl(t, (.054 + .022*r2.x)*gLily, .0035, .002);
  if (d < res.x) res = vec3(d, M_LILY, r2.y);
  if (r2.y > .52){                               // a cup of petals, open by day
    float o = pulse(gS, .22, .28, .50, .56)*(.55 + .45*(1. - gNight));
    if (o > .02){
      t -= vec3(.012, .016, 0); float a = atan(t.z, t.x);
      d = (length(t*vec3(1, 1.25, 1)) - .026*o*(1. - .16*cos(a*7.)))*.62;
      if (d < res.x) res = vec3(d, M_FLOWER, r2.y);
    }
  }
}

// ---- What people made ------------------------------------------------------
void cabin(inout vec3 res, vec3 q){
  own(res, O_CABIN, 0.);
  float up = cabinUp(); if (up <= 0.) return;
  q -= vec3(CABIN.x, ground(CABIN) - .03 - .9*(1. - up), CABIN.y);
  float b = length(max(abs(q - vec3(0, .27, 0)) - vec3(.33, .36, .33), 0.));
  if (b > min(.12, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float d = sdBox(q - vec3(0, .5*CAB.y, 0), vec3(CAB.x, .5*CAB.y, CAB.z) - .006) - .006;
  float gab = max(dot(vec2(abs(q.x), q.y - CAB.y - .20), vec2(.6247, .7809)), max(abs(q.z) - CAB.z, CAB.y - .02 - q.y));
  d = min(d, gab);
  if (d < res.x) res = vec3(d, M_WALL, 0.);
  float y = q.y - CAB.y - .225 - .03*gSnow;      // two boards leaning together
  d = max(abs(dot(vec2(abs(q.x), y), vec2(.6247, .7809))) - .014, max(abs(q.z) - CAB.z - .055, abs(q.x) - .33));
  if (d < res.x) res = vec3(d, M_ROOF, 0.);
  d = sdBox(q - vec3(.15, .42, -.09), vec3(.038, .13, .038)) - .004;
  if (d < res.x) res = vec3(d, M_STONE, 1.);
  d = sdBox(q - vec3(-.06, .035, CAB.z + .06), vec3(.10, .018, .055)) - .004;       // doorstep
  if (d < res.x) res = vec3(d, M_WOOD, 2.);
}

void jetty(inout vec3 res, vec3 q){
  own(res, O_JETTY, 0.);
  float up = jettyUp(); if (up <= 0.) return;
  vec2 d2 = normalize(JET1 - JET0), a = q.xz - JET0; float L = length(JET1 - JET0);
  vec3 l = vec3(dot(a, vec2(d2.y, -d2.x)), q.y + .6*(1. - up), dot(a, d2) - .5*L);
  float b = sdBox(l - vec3(0, .10, 0), vec3(.10, .36, .5*L + .04));
  if (b > min(.10, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float d = sdBox(l - vec3(0, DECK, 0), vec3(.080, .008, .5*L)) - .003;
  vec3 k = vec3(abs(l.x) - .078, l.y, abs(abs(l.z) - .27) - .18);
  d = min(d, sdCapsule(k, vec3(0, -.44, 0), vec3(0, .125, 0), .012, .011));
  k = l - vec3(-.078, 0, .45*L);                                                  // lantern post
  d = min(d, sdCapsule(k, vec3(0, 0, 0), vec3(0, .40, 0), .010, .008));
  d = min(d, sdCapsule(k, vec3(0, .40, 0), vec3(.05, .405, 0), .006, .005));
  if (d < res.x) res = vec3(d, M_WOOD, 1.);
  d = sdCapsule(k, vec3(.05, .350, 0), vec3(.05, .372, 0), .017, .013);
  if (d < res.x) res = vec3(d, M_BULB, 0.);
}

void rowboat(inout vec3 res, vec3 q){
  own(res, O_ROWING_BOAT, 0.);
  float up = jettyUp(); if (up <= 0.) return;
  q -= gBoat - vec3(0, .5*(1. - up), 0);
  float b = length(q - vec3(0, .03, 0)) - .45;
  if (b > min(.10, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  q = vec3(dot(q.xz, vec2(gBoatD.y, -gBoatD.x)), q.y, dot(q.xz, gBoatD));
  float c = cos(gRoll), s = sin(gRoll); q.xy = vec2(c*q.x + s*q.y, c*q.y - s*q.x);
  const float L = .34, W = .115, A = (L*L + W*W)/(2.*W);
  float o = length(vec2(abs(q.x) + A - W, q.z)) - A;                              // two arcs make the outline
  float d = max(max(o, abs(q.y - .018) - .058), -max(o + .016, .006 - q.y)) - .004;
  if (d < res.x) res = vec3(d, M_HULL, 0.);
  d = sdBox(vec3(q.x, q.y - .046, abs(q.z + .02) - .115), vec3(.088, .005, .026)) - .002;
  if (d < res.x) res = vec3(d, M_WOOD, 0.);
  float ph = gT*2.6, sw = gRow*.45*sin(ph), dip = mix(.10, .02 - .06*cos(ph), gRow);   // oars
  vec3 k = vec3(abs(q.x), q.y, q.z), t = vec3(.30, dip, .06 + sw*.5 + .12*(1. - gRow));
  d = sdCapsule(k, vec3(.045, .10, .05 - sw*.12), t, .006, .006);
  d = min(d, sdCapsule(k, mix(vec3(.045, .10, .05), t, .72), t, .007, .015));
  if (d < res.x) res = vec3(d, M_WOOD, 0.);
}

// ---- The fisherman ---------------------------------------------------------
void fisherman(inout vec3 res, vec3 q){
  own(res, O_FISHERMAN, 0.);
  if (gManS < .02) return;
  float b = length(q - gMan - vec3(0, .15, 0)) - .23, d;
  if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
  else {
    vec3 l = q - gMan; l = vec3(dot(l.xz, vec2(gManD.y, -gManD.x)), l.y, dot(l.xz, gManD))/gManS;
    float hip = mix(.105, .062, gSit), st = gWalk*.045*sin(gT*8.), sd = sign(l.x);
    vec3 m = vec3(abs(l.x), l.y, l.z);
    float cut = max(res.x/gManS, 0.);
    d = smin(sdCapsule(l, vec3(0, hip + .012, 0), vec3(0, hip + .105, .004), .046, .036), length(l - vec3(0, hip + .03, .018)) - .042, .02);
    if (d < cut){ cut = d; res = vec3(d*gManS, M_MAN, 0.); }                        // coat
    vec3 sh = vec3(.040, hip + .100, .004), hand = mix(vec3(.054, hip + .012, .010 + st*sd), vec3(.016, hip + .062, .095), gSit), el = .5*(sh + hand) + vec3(.022, -.018, -.004);
    d = min(sdCapsule(m, sh, el, .018, .015), sdCapsule(m, el, hand, .015, .012));
    if (abs(l.x) < .06 && gWalk > .01) d *= .8;
    if (d < cut){ cut = d; res = vec3(d*gManS, M_MAN, 0.); }
    d = length(m - hand) - .014;
    d = min(d, length(l - vec3(0, hip + .163, .008)) - .034);
    if (d < cut){ cut = d; res = vec3(d*gManS, M_MAN, 1.); }                        // hands, head
    vec3 kn = mix(vec3(.024, .056, .012), vec3(.034, .076, .080), gSit), ft = mix(vec3(.024, .012, 0), vec3(.034, .012, .092), gSit);
    float off = st*sd*(1. - gSit);
    d = sdCapsule(m, vec3(.022, hip, 0), kn + vec3(0, 0, off*.5), .021, .017);
    d = min(d, sdCapsule(m, kn + vec3(0, 0, off*.5), ft + vec3(0, 0, off), .017, .014));
    d = min(d, sdCapsule(m, ft + vec3(0, 0, off), ft + vec3(0, 0, off + .022), .015, .012))*(gWalk > .01 ? .6 : 1.);
    if (d < cut){ cut = d; res = vec3(d*gManS, M_MAN, 2.); }                        // trousers
    d = length((l - vec3(0, hip + .143, .026))*vec3(1, .8, 1)) - .024;
    if (d < cut){ cut = d; res = vec3(d*gManS, M_MAN, 3.); }                        // beard
    vec3 c = l - vec3(0, hip + .182, .004);                                        // straw hat, wool in winter
    d = min(sdCyl(c, mix(.068, .037, gCold), .005, .003), max(length(c*vec3(1, .9, 1)) - .036, -c.y));
    if (d < cut) res = vec3(d*gManS, M_MAN, 4.);
    if (gCold > .5 && gSit > .01){
      d = sdCyl(l - vec3(0, .026, -.012), .040*gSit, .024, .004)*gManS;              // stool
      if (d < res.x) res = vec3(d, M_WOOD, 0.);
    }
  }
  if (gRod < .01) return;
  vec3 mid = .5*(gMan + gBob) + vec3(0, .15, 0);
  b = length(q - mid) - .62;
  if (b > min(.10, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  vec3 grip = gMan + vec3(gManD.x, 0, gManD.y)*.075 + vec3(0, .118, 0);
  d = sdCapsule(q, grip, gTip, .0055, .0025);
  if (d < res.x) res = vec3(d, M_ROD, 0.);
  d = sdCapsule(q, gTip, gBob, .0016, .0016);
  if (d < res.x) res = vec3(d, M_ROD, 1.);
  d = sdCapsule(q, gBob, gBob + vec3(0, .012, 0), .010, .005);
  if (d < res.x) res = vec3(d, M_ROD, 2.);
  vec3 f = q - gCatch; f.x += .010*sin(gT*16. + f.y*40.);                          // held by the mouth, wriggling
  d = smin(sdCapsule(f, vec3(0, .030, 0), vec3(0, -.025, 0), .010, .015), sdCapsule(f, vec3(0, -.03, 0), vec3(0, -.062, 0), .010, .004), .01);
  d = min(d, sdCapsule(vec3(f.x, f.y, abs(f.z)), vec3(0, -.058, 0), vec3(0, -.082, .018), .005, .003))*.85;
  if (d < res.x) res = vec3(d, M_FISH, 7.);
}

// ---- Animals ---------------------------------------------------------------
void ducks(inout vec3 res, vec3 q){
  if (gNest < .02) return;
  float b = length(vec3(q.x - .98, (q.y - gLevel - .05)*1.2, q.z - 1.52)) - .66;
  b /= 1.2;
  if (b > min(.10, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  for (int i = 0; i < 5; i++){ own(res, O_DUCK, float(i));
    float id = float(i), z = gNest*(i == 0 ? 1. : mix(.46, .92, gGrown));
    vec3 l = q - vec3(gDuck[i].x, seaH(gDuck[i].xy) + .004*sin(gT*2. + id), gDuck[i].y);
    b = length(l) - .14*z;
    if (b > min(.03, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    l = vec3(dot(l.xz, vec2(gDuck[i].w, -gDuck[i].z)), l.y, dot(l.xz, gDuck[i].zw))/z;
    float d = smin(sdCapsule(l, vec3(0, .018, -.040), vec3(0, .016, .035), .026, .032), sdCapsule(l, vec3(0, .030, -.055), vec3(0, .050, -.092), .016, .004), .02)*z;
    if (d < res.x) res = vec3(d, M_DUCK, id*10.);
    d = min(sdCapsule(l, vec3(0, .030, .046), vec3(0, .072, .058), .015, .013), length(l - vec3(0, .084, .062)) - .021)*z;
    if (d < res.x) res = vec3(d, M_DUCK, id*10. + 1.);
    d = sdCapsule(l, vec3(0, .080, .078), vec3(0, .076, .102), .008, .006)*z;
    if (d < res.x) res = vec3(d, M_DUCK, id*10. + 2.);
  }
}

void heron(inout vec3 res, vec3 q){
  own(res, O_HERON, 0.);
  if (gNest < .02) return;
  float base = ground(HERON);
  vec3 l = q - vec3(HERON.x, base, HERON.y);
  float b = length(l - vec3(.05, .25, .03)) - .36;
  if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  l = vec3(l.x*.45 - l.z*.893, l.y, l.x*.893 + l.z*.45)/gNest;                      // looks out over the water
  vec3 m = vec3(abs(l.x), l.yz);
  float d = sdCapsule(m, vec3(.016, 0, 0), vec3(.014, .22, -.004), .0045, .006)*gNest;
  if (d < res.x) res = vec3(d, M_HERON, 1.);
  d = smin(sdCapsule(l, vec3(0, .255, .030), vec3(0, .235, -.045), .032, .030), sdCapsule(l, vec3(0, .23, -.06), vec3(0, .195, -.125), .020, .005), .02);
  vec3 hd = mix(vec3(0, .420, .060), vec3(0, .235, .190), gNeck), n1 = mix(vec3(0, .325, .085), vec3(0, .290, .110), gNeck);
  d = smin(d, min(sdCapsule(l, vec3(0, .262, .045), n1, .017, .011), sdCapsule(l, n1, hd, .011, .012)), .015)*gNest;
  if (d < res.x) res = vec3(d, M_HERON, 0.);
  vec3 bk = normalize(mix(vec3(0, -.10, 1), vec3(0, -.9, .6), gNeck));
  d = sdCapsule(l, hd, hd + bk*.085, .012, .003)*gNest;
  if (d < res.x) res = vec3(d, M_HERON, 2.);
}

// l: x across, y up from the feet, z forward. down: 0 looks up, 1 drinks.
void deer(inout vec3 res, vec3 l, float z, float down, float horn, float id){
  own(res, O_DEER, id);
  l /= z;
  vec3 m = vec3(abs(l.x), l.yz);
  float d = smin(sdCapsule(l, vec3(0, .215, -.085), vec3(0, .220, .075), .050, .046), length(l - vec3(0, .205, .085)) - .044, .03);
  vec3 neck = vec3(0, .235, .100), hd = mix(vec3(0, .375, .165), vec3(0, .070, .235), down), no = mix(vec3(0, .355, .230), vec3(0, .015, .270), down);
  d = smin(d, sdCapsule(l, neck, hd, .032, .021), .03);
  d = smin(d, sdCapsule(l, hd, no, .023, .012), .012);
  vec3 er = hd + mix(vec3(0, .022, -.012), vec3(0, .012, -.026), down);
  d = min(d, sdCapsule(m, er + vec3(.012, 0, 0), er + vec3(.042, .020, -.012), .008, .004));
  d = min(d, sdCapsule(m, vec3(.026, .20, .080), vec3(.027, .0, .085), .015, .008));
  d = min(d, sdCapsule(m, vec3(.028, .20, -.095), vec3(.028, .10, -.118), .022, .010));
  d = min(d, sdCapsule(m, vec3(.028, .10, -.118), vec3(.028, .0, -.105), .010, .008))*z;
  if (d < res.x) res = vec3(d, M_DEER, id);
  d = sdCapsule(l, vec3(0, .245, -.128), vec3(0, .215, -.150), .014, .009)*z;
  if (d < res.x) res = vec3(d, M_DEER, id + 10.);
  if (horn > .02){
    vec3 a = er + vec3(.008, 0, 0), k = a + horn*mix(vec3(.055, .085, -.03), vec3(.055, .010, -.09), down);
    vec3 e = k + horn*mix(vec3(.010, .075, .035), vec3(.010, .040, -.07), down), y = k + horn*mix(vec3(.050, .040, -.02), vec3(.050, -.01, -.045), down);
    d = min(sdCapsule(m, a, k, .006, .005), min(sdCapsule(m, k, e, .005, .003), sdCapsule(m, k, y, .005, .003)))*z;
    if (d < res.x) res = vec3(d, M_DEER, 20.);
  }
}

void herd(inout vec3 res, vec3 q){
  vec3 l = q - vec3(STAG.x, ground(STAG) - .004, STAG.y);
  float b = length(l - vec3(.03, .20, .02)) - .50;
  if (b > min(.12, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float up = smoothstep(.40, .55, gAge); if (up < .02) return;
  deer(res, vec3(l.x*.90 + l.z*.436, l.y, l.z*.90 - l.x*.436), .92*up, gGraze, gAntler, 0.);
  if (gFawn > .02) deer(res, vec3((l.x - .27)*.70 + (l.z + .06)*.714, l.y, (l.z + .06)*.70 - (l.x - .27)*.714), .52*gFawn, 1. - gGraze, 0., 1.);
}

void bear(inout vec3 res, vec3 l, float z, float down, float id){
  own(res, O_BEAR, id);
  l /= z;
  vec3 m = vec3(abs(l.x), l.yz), hd = mix(vec3(0, .200, .185), vec3(0, .070, .210), down);
  float d = smin(sdCapsule(l, vec3(0, .135, -.100), vec3(0, .150, .070), .080, .070), length(l - vec3(0, .185, .050)) - .052, .04);
  d = smin(d, sdCapsule(l, vec3(0, .160, .090), hd, .054, .042), .03);
  d = smin(d, sdCapsule(l, hd, hd + mix(vec3(0, -.014, .062), vec3(0, -.040, .046), down), .027, .016), .012);
  d = min(d, length(m - hd - mix(vec3(.028, .036, -.008), vec3(.028, .024, -.030), down)) - .013);
  d = smin(d, sdCapsule(m, vec3(.042, .110, .070), vec3(.046, .012, .086), .032, .022), .012);
  d = smin(d, sdCapsule(m, vec3(.044, .110, -.105), vec3(.048, .012, -.096), .038, .022), .012);
  d *= .95*z;
  if (d < res.x) res = vec3(d, M_BEAR, id);
}
vec3 turned(vec3 l, float a){ float c = cos(a), s = sin(a); return vec3(c*l.x - s*l.z, l.y, s*l.x + c*l.z); }   // z looks along (sin a, cos a)
void bears(inout vec3 res, vec3 q){
  if (gBears < .02) return;
  vec3 l = q - vec3(BEARS.x + .10, ground(BEARS) + .10, BEARS.y);
  float b = length(l) - .52;
  if (b > min(.12, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  vec2 c = BEARS + vec2(.27, -.15), k = BEARS + vec2(.12, .24);
  bear(res, turned(q - vec3(BEARS.x, ground(BEARS) - .006, BEARS.y), -1.35), gBears, gPaw, 0.);
  bear(res, turned(q - vec3(c.x, ground(c) - .004, c.y), -.9 + .25*sin(gT*.4)), gCub*gBears, .5 + .5*sin(gT*.6), 1.);
  bear(res, turned(q - vec3(k.x, ground(k) - .004 + .010*abs(sin(gT*2.4))*smoothstep(.2, .6, sin(gT*.5)), k.y), -2. + .3*sin(gT*.5)), gCub*gBears, .2, 2.);
}

// A small ridge tent, a fire in a ring of stones, and somebody on a log beside it.
void camp(inout vec3 res, vec3 q){
  own(res, O_TENT, 0.);
  if (gCamp < .02) return;
  vec3 l = q - vec3(TENT.x, ground(TENT), TENT.y);
  float b = length(l - vec3(.12, .08, .08)) - .50;
  if (b > min(.12, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  l /= gCamp;
  float d = max(max(dot(vec2(abs(l.x), l.y - .21), vec2(.8137, .5812)), abs(l.z) - .17), -l.y - .04)*gCamp;
  if (d < res.x) res = vec3(d, M_CAMP, 0.);
  vec3 f = l - FIRE; own(res, O_CAMPFIRE, 0.); f.y += ground(TENT) - ground(TENT + FIRE.xz);
  d = sdCapsule(vec3(f.x, f.y, abs(f.z)), vec3(-.035, .008, .012), vec3(.035, .014, .012), .009, .009);
  vec3 s = f - vec3(.120, 0, .02);                // the log, across the line to the fire
  d = min(d, sdCapsule(s, vec3(0, .022, -.075), vec3(0, .022, .075), .024, .024))*gCamp;
  if (d < res.x) res = vec3(d, M_CAMP, 1.);
  float a = atan(f.z, f.x), w = TAU/8.; a -= w*floor(a/w + .5);
  d = (length(vec3(length(f.xz)*cos(a) - .058, f.y - .004, length(f.xz)*sin(a))) - .017)*gCamp;
  if (d < res.x) res = vec3(d, M_CAMP, 5.);
  s.y -= .040; own(res, O_CAMPER, 0.);
  d = sdCapsule(s, vec3(0, .020, 0), vec3(-.008, .085, 0), .030, .021);
  vec3 m = vec3(s.xy, abs(s.z));
  d = min(d, sdCapsule(m, vec3(-.008, .078, .020), vec3(-.050, .040, .012), .010, .008))*gCamp;
  if (d < res.x) res = vec3(d, M_CAMP, 3.);
  d = min(sdCapsule(m, vec3(0, .008, .014), vec3(-.050, .004, .016), .014, .011), sdCapsule(m, vec3(-.050, .004, .016), vec3(-.052, -.040, .016), .011, .010))*gCamp;
  if (d < res.x) res = vec3(d, M_CAMP, 6.);
  d = (length(s - vec3(-.010, .128, 0)) - .023)*gCamp;
  if (d < res.x) res = vec3(d, M_CAMP, 4.);
  float on = gCamp*fireOn(); own(res, O_CAMPFIRE, 0.);
  if (on > .05){
    vec3 lick = vec3(.012*sin(gT*7.), .055 + .014*sin(gT*11.) , .010*cos(gT*8.3));
    d = sdCapsule(f/on, vec3(0, .012, 0), lick, .024, .005)/1.1*on*gCamp;
    if (d < res.x) res = vec3(d, M_CAMP, 2.);
  }
}

void shoal(inout vec3 res, vec3 q){
  float b = length(max(abs(q - vec3(.15, -.06, 2.12)) - vec3(1.10, .42, .52), 0.));
  if (b > min(.10, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  for (int i = 0; i < 5; i++){ own(res, O_FISH, float(i));
    vec3 l = q - gFish[i].xyz;
    b = length(l) - .13;
    if (b > min(.04, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    float c = cos(gFish[i].w), s = sin(gFish[i].w), f = float(i);
    l = vec3(c*l.x - s*l.z, l.y, s*l.x + c*l.z);
    l.x += .010*sin(gT*7. + f*2. + l.z*30.);
    float d = smin(sdCapsule(l*vec3(1.25, 1, 1), vec3(0, 0, .045), vec3(0, 0, -.015), .016, .024), sdCapsule(l, vec3(0, 0, -.02), vec3(0, 0, -.075), .018, .005), .015);
    d = min(d, sdCapsule(vec3(l.x, abs(l.y), l.z), vec3(0, 0, -.070), vec3(0, .026, -.102), .006, .003));
    d = min(d, sdCapsule(l, vec3(0, .018, .01), vec3(0, .040, -.018), .006, .003))*.72;
    if (d < res.x) res = vec3(d, M_FISH, f);
  }
}

void smallThings(inout vec3 res, vec3 q){
  own(res, O_FROG, 0.);
  if (gLily > .3){                               // a frog on its own pad
    vec3 l = q - vec3(FROGPAD.x, seaH(FROGPAD) + .004, FROGPAD.y);
    float b = length(l) - .13, d;
    if (b > min(.03, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
    else {
      d = sdCyl(l, .085*gLily, .0035, .002);
      if (d < res.x) res = vec3(d, M_LILY, .9);
      vec3 m = vec3(abs(l.x), l.yz); float on = smoothstep(.3, .6, gLily);
      d = smin(sdCapsule(l, vec3(0, .020, -.018), vec3(0, .030, .016), .018*on, .015*on), length(m - vec3(.009, .046, .020)) - .007*on, .008);
      d = smin(d, sdCapsule(m, vec3(.018, .014, -.020), vec3(.030, .010, .006), .010*on, .006*on), .006);
      d = smin(d, length(l - vec3(0, .022, .030)) - (.004 + .009*pow(.5 + .5*sin(gT*2.3), 6.))*on, .006);
      if (d < res.x) res = vec3(d, M_FROG, 0.);
    }
  }
  float warm = pulse(gS, .22, .28, .46, .52)*(1. - gNight);
  if (warm > .02) for (int i = 0; i < 3; i++){ own(res, O_DRAGONFLY, float(i));   // dragonflies
    float f = float(i), t = gT*(.5 + .1*f) + f*2.1;
    vec3 c = vec3(-1.05 + 1.25*f + .32*sin(t) + .10*sin(t*3.1), gLevel + .20 + .05*sin(t*2.3), 1.55 - .55*f*(2. - f) + .26*cos(t*1.3)), l = q - c;
    float b = length(l) - .075;
    if (b > min(.03, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    vec2 v = normalize(vec2(cos(t) + .31*cos(t*3.1), -sin(t*1.3)*1.05) + .001);
    l = vec3(dot(l.xz, vec2(v.y, -v.x)), l.y, dot(l.xz, v))/(warm*.62);
    float d = sdCapsule(l, vec3(0, 0, .016), vec3(0, .002, -.045), .006, .0025)*warm*.62;
    if (d < res.x) res = vec3(d, M_DARTER, f);
    vec3 m = vec3(abs(l.x), l.yz); float fl = .010*sin(gT*31. + f);
    d = min(sdCapsule(m, vec3(.003, .004, .010), vec3(.044, .007 + fl, .017), .003, .005), sdCapsule(m, vec3(.003, .004, .002), vec3(.040, .007 - fl, -.010), .002, .004))*warm*.62;
    if (d < res.x) res = vec3(d, M_DARTER, 10.);
  }
}

// Geese in a V, crossing in spring and autumn. The V is mirrored, so four birds make seven.
void geese(inout vec3 res, vec3 q){
  float on = max(pulse(gS, .02, .04, .09, .11), pulse(gS, .54, .57, .63, .66));
  if (on < .02) return;
  float x = fract(gT/13.)*7.2 - 3.6; on *= smoothstep(3.0, 2.2, abs(x));
  if (on < .02) return;
  vec3 l = q - vec3(x, 1.50, -.55 + .25*x);
  l = vec3(l.x*-.2425 + l.z*.9701, l.y, l.x*.9701 + l.z*.2425); float side = l.x < 0. ? -1. : 1.; l.x = abs(l.x);
  float b = length(max(l - vec3(.60, .05, .08), 0.) + max(-l - vec3(.12, .05, .62), 0.));
  if (b > min(.10, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  for (int i = 0; i < 4; i++){ own(res, O_GOOSE, float(i)*side);
    float f = float(i), fl = .034*sin(gT*6. - f*.8);
    vec3 m = l - vec3(.16*f, .012*sin(gT + f), -.17*f);
    if (i == 0) m.x = l.x;
    m /= on; vec3 w = vec3(abs(m.x), m.yz);
    float d = sdCapsule(m, vec3(0, 0, -.040), vec3(0, .002, .020), .011, .013);
    d = min(d, sdCapsule(m, vec3(0, .004, .02), vec3(0, .010, .075), .006, .006));
    d = min(d, sdCapsule(w, vec3(0), vec3(.045, .010 + fl*.5, .004), .008, .006));
    d = min(d, sdCapsule(w, vec3(.045, .010 + fl*.5, .004), vec3(.095, fl, -.018), .006, .003))*on;
    if (d < res.x) res = vec3(d, M_BIRD, f);
  }
}

void clouds(inout vec3 res, vec3 p){
  for (int i = 0; i < 2; i++){ own(res, O_CLOUD, float(i));
    float f = float(i), a = gT*.045 + f*2.7 + 1.9, z = .62 + .38*gRain - .12*f;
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
vec3 map(vec3 p){
  vec3 res = vec3(sdCyl(p - vec3(0, -.64, 0), 3.28, .14, .035), M_PLINTH, 0.);
  vec3 q = loc(p);
  float h = ground(q.xz) + snowDepth(q.xz);
  // Steepest slope of ground() is about 1.2, hence 1/sqrt(1 + 1.2^2).
  float d = sdCyl(p - vec3(0, h - .62, 0), SEA_R, .62, .01)*.60;
  if (d < res.x) res = vec3(d, M_LAND, 0.);
  if (gSea > .5){
    d = sdCyl(p - vec3(0, seaH(q.xz) - .30, 0), SEA_R - .004, .30, .012)*.98;
    if (d < res.x) res = vec3(d, M_WATER, 0.);
  }
  // Three boulders at the water's edge. 
  own(res, O_BOULDER, q.x > 0. ? 2. : step(-.877, q.x + q.z));
  d = min(length((q - vec3(-1.62, .0, .52))*vec3(1, 1.3, 1)) - .13, min(length((q - vec3(-1.44, -.02, .70))*vec3(1, 1.2, 1)) - .08, length((q - vec3(2.02, .0, 1.32))*vec3(1, 1.4, 1)) - .14))/1.4;
  if (d < res.x) res = vec3(d, M_STONE, 0.);

  forest(res, q);
  reeds(res, q);
  lilies(res, q);
  cabin(res, q);
  jetty(res, q);
  rowboat(res, q);
  fisherman(res, q);
  ducks(res, q);
  heron(res, q);
  herd(res, q);
  bears(res, q);
  camp(res, q);
  shoal(res, q);
  smallThings(res, q);

  float b = p.y - 1.05;                          // geese and clouds live above this
  if (-b > min(.15, res.x)){ if (-b < res.x) res = vec3(-b, 0., 0.); }
  else { geese(res, q); clouds(res, p); }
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
    t += clamp(h, .015, .4);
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
  vec3 day = mix(vec3(.74, .75, .68), vec3(.28, .50, .66), smoothstep(-.25, .45, rd.y));
  day = mix(day, vec3(.64, .69, .73), .6*max(gSnow, gRain));
  vec3 dusk = mix(vec3(.98, .50, .28), vec3(.34, .30, .46), smoothstep(-.2, .35, rd.y));
  vec3 night = mix(vec3(.045, .064, .110), vec3(.014, .022, .055), smoothstep(-.2, .4, rd.y));
  vec3 c = mix(day, dusk, smoothstep(0., .45, gNight));
  return mix(c, night, smoothstep(.45, 1., gNight));
}

float lampsOn(){ return gNight*smoothstep(.44, .48, gAge); }
vec3 lampPos(){                                 // under the arm of the jetty post
  vec2 d = normalize(JET1 - JET0), x = vec2(d.y, -d.x), m = .5*(JET0 + JET1) + d*.45*length(JET1 - JET0) - x*.028;
  return wor(vec3(m.x, .36, m.y));
}
float windowOn(){
  float hh = mod(gHour - 12., 24.);
  return (1. - smoothstep(11.2, 11.6, hh) + smoothstep(15.2, 15.6, hh))*smoothstep(.30, .70, gNight)*step(.98, cabinUp());
}

vec3 landColor(vec3 p, vec3 n){
  vec3 q = loc(p);
  float nz = noise(q.xz*9.)*.6 + noise(q.xz*31.)*.4, r = length(p.xz), f = shore(q.xz);
  if (r > SEA_R - .02 && n.y < .6){              // the cut edge: turf, soil, clay
    float top = ground(q.xz), y = top - p.y + .02*noise(vec2(atan(p.z, p.x)*12., 2.));
    vec3 c = mix(vec3(.16, .105, .062), vec3(.33, .235, .14), smoothstep(.05, .30, y));
    c = mix(f > .03 ? vec3(.20, .27, .09) : vec3(.50, .41, .27), c, smoothstep(.022, .034, y));
    return mix(c, vec3(.27, .235, .19), smoothstep(.66, .74, noise(vec2(atan(p.z, p.x)*21., p.y*13.)))*smoothstep(.08, .2, y)*.6)*(.8 + .4*nz);
  }
  vec3 grass = mix(vec3(.205, .335, .085), vec3(.36, .30, .115), gAutumn)*(.72 + .56*nz);
  vec3 floorC = mix(vec3(.20, .16, .085), vec3(.34, .17, .055), .6*gAutumn)*(.7 + .6*nz);   // needles and leaves
  vec3 col = mix(grass, floorC, smoothstep(.50, 1.05, f + .3*(nz - .5)));
  vec2 g = q.xz*15., c = floor(g); float h = h21(c);
  float dot_ = smoothstep(.30, .16, length(fract(g) - .3 - .4*vec2(h21(c + 5.), h21(c + 9.)))), open_ = smoothstep(1.3, .5, f);
  col = mix(col, h < .72 ? vec3(.92, .88, .78) : vec3(.92, .72, .10), dot_*open_*step(.60, h)*pulse(gS, .06, .13, .24, .32));   // daisies, buttercups
  col = mix(col, h < .28 ? vec3(.42, .22, .62) : vec3(.86, .22, .30), dot_*open_*step(h, .42)*step(.12, h)*pulse(gS, .22, .30, .46, .54));  // lupins, poppies
  col = mix(col, vec3(.66, .10, .05), dot_*step(.88, h)*smoothstep(.45, .8, f)*pulse(gS, .50, .56, .70, .75));       // toadstools
  vec2 pa = q.xz - DOOR, ba = JET0 - DOOR; float way = length(pa - ba*clamp(dot(pa, ba)/dot(ba, ba), 0., 1.));
  col = mix(col, vec3(.40, .31, .19)*(.8 + .4*nz), smoothstep(.085, .05, way + .03*(nz - .5))*jettyUp());            // the worn path
  vec3 sand = vec3(.56, .47, .31)*(.75 + .4*nz), mud = vec3(.20, .19, .115)*(.7 + .6*nz);
  col = mix(col, sand, smoothstep(.10, .02, f + .05*(nz - .5)));
  col = mix(col, mud, smoothstep(-.10, -.42, f));
  return col*mix(.58, 1., smoothstep(.0, .03, p.y - gLevel));                                                         // wet at the waterline
}

struct Surf { vec3 col, glow; float spec, gloss; };

Surf surface(vec4 hit, vec3 p, vec3 n){
  float m = hit.y, id = hit.z;
  vec3 q = loc(p);
  Surf s = Surf(vec3(.5), vec3(0), .03, 12.);
  float snowy = 1.;
  if (m == M_LAND) s.col = landColor(p, n);
  else if (m == M_PINE) s.col = mix(vec3(.050, .145, .070), vec3(.095, .200, .080), id)*(.65 + .7*noise(q.xz*40. + q.y*30.));
  else if (m == M_LEAF){
    vec3 g = mix(vec3(.30, .44, .10), vec3(.22, .36, .08), smoothstep(.1, .3, gS));
    s.col = mix(g, mix(vec3(.86, .56, .07), vec3(.80, .33, .06), id*id), smoothstep(0., .6, gAutumn*1.5 - .5*id));
    s.col *= .72 + .5*noise(q.xz*46. + q.y*39.);
  }
  else if (m == M_BARK){
    s.col = id > .5 ? vec3(.19, .13, .085) : mix(vec3(.78, .76, .71), vec3(.09, .08, .075), smoothstep(.62, .74, noise(vec2(q.y*70., (q.x + q.z)*18.))));
  }
  else if (m == M_WALL){
    vec3 l = q - vec3(CABIN.x, ground(CABIN) - .03, CABIN.y);
    float lg = abs(fract(l.y*21.) - .5);
    s.col = vec3(.42, .255, .135)*(.72 + .42*noise(vec2((l.x + l.z)*8., floor(l.y*21.)*3.)))*(1. - .55*smoothstep(.36, .5, lg));
    bool front = l.z > CAB.z - .012;
    vec2 w = front ? vec2(l.x - .125, l.y - .150) : vec2(l.z, l.y - .150);
    float pane = max(abs(w.x) - .044, abs(w.y) - .044);
    bool side = !front && abs(l.x) > CAB.x - .012;
    if (pane < .011 && (front || side)){
      bool bar = pane > 0. || min(abs(w.x), abs(w.y)) < .004;
      s.col = bar ? vec3(.80, .77, .68) : vec3(.05, .07, .09);
      if (!bar){ s.glow = vec3(1., .56, .20)*2.8*windowOn(); s.spec = .5; s.gloss = 60.; }
    }
    if (front && abs(l.x + .06) < .055 && l.y < .205) s.col = vec3(.10, .24, .20)*(.8 + .3*step(.5, fract(l.x*30.)));
  }
  else if (m == M_ROOF) s.col = mix(vec3(.21, .155, .11), vec3(.16, .23, .08), smoothstep(.45, .75, noise(q.xz*11.)))*(.70 + .5*noise(vec2(q.z*42., q.y*60.)));
  else if (m == M_STONE){ s.col = vec3(.36, .35, .33)*(.62 + .7*noise(q.xz*17. + q.y*23.)); if (id < .5) s.col = mix(s.col, vec3(.18, .24, .08), smoothstep(.55, .9, n.y)*smoothstep(.4, .7, noise(q.xz*13.))); }
  else if (m == M_WOOD) s.col = (id > .5 ? vec3(.36, .28, .20) : vec3(.44, .29, .16))*(.68 + .6*noise(q.xz*vec2(24., 34.)));
  else if (m == M_BULB){ s.col = vec3(.85, .78, .62); s.glow = vec3(1., .62, .26)*3.4*lampsOn(); }
  else if (m == M_PLINTH){
    float a = atan(p.z, p.x), brass = smoothstep(.022, .018, abs(p.y + .60))*step(3.2, length(p.xz));
    s.col = mix(vec3(.105, .066, .040)*(.65 + .7*noise(vec2(a*5., p.y*60.))), vec3(.62, .40, .14), brass);
    s.spec = mix(.25, .9, brass); s.gloss = 40.; snowy = 0.;
  }
  else if (m == M_HULL){ float y = p.y - gBoat.y; s.col = y > .055 ? vec3(.86, .82, .72) : n.y > .5 ? vec3(.38, .25, .14) : vec3(.60, .095, .055); s.spec = .15; s.gloss = 30.; }
  else if (m == M_REED){ s.col = mix(mix(vec3(.17, .33, .07), vec3(.30, .42, .12), id), vec3(.52, .41, .20), max(gAutumn, 1. - gLeaf))*(.7 + 1.1*clamp(p.y, 0., .3)); snowy = .4; }
  else if (m == M_CATTAIL) s.col = vec3(.20, .095, .04);
  else if (m == M_LILY){ s.col = mix(vec3(.10, .30, .09), vec3(.22, .38, .10), id)*(.85 + .3*noise(q.xz*60.)); s.col = mix(s.col, vec3(.45, .20, .08), .7*gAutumn*id); s.spec = .25; s.gloss = 40.; snowy = 0.; }
  else if (m == M_FLOWER){ s.col = mix(vec3(.95, .90, .90), vec3(.92, .42, .60), step(.76, id)); if (n.y > .93) s.col = vec3(.98, .74, .16); snowy = 0.; }
  else if (m == M_MAN){
    s.col = id < .5 ? mix(vec3(.74, .47, .07), vec3(.52, .07, .05), gCold) : id < 1.5 ? vec3(.66, .40, .27) : id < 2.5 ? vec3(.085, .125, .20) : id < 3.5 ? vec3(.74, .72, .68) : mix(vec3(.80, .62, .30), vec3(.09, .24, .36), gCold);
    snowy = 0.;
  }
  else if (m == M_ROD){ s.col = id < .5 ? vec3(.30, .17, .07) : id < 1.5 ? vec3(.72) : vec3(.88, .08, .04); if (id > 1.5) s.glow = vec3(.10, .01, .0); snowy = 0.; }
  else if (m == M_FISH){
    s.col = id > 6.5 ? mix(vec3(.55, .62, .60), vec3(.24, .32, .22), .5 + .5*sin(q.y*90.)) : mod(id, 2.) < .5 ? vec3(.92, .36, .06) : vec3(.62, .66, .60);
    s.col = mix(s.col, vec3(.88, .86, .78), smoothstep(-.2, -.7, n.y)); s.spec = .7; s.gloss = 40.; snowy = 0.;
  }
  else if (m == M_DUCK){
    float part = mod(id, 10.); bool young = id > 9.5;
    vec3 down = mix(vec3(.88, .68, .16), vec3(.40, .29, .18), gGrown);
    s.col = part > 1.5 ? vec3(.86, .50, .08) : young ? down : part > .5 ? vec3(.03, .23, .12) : mix(vec3(.52, .49, .44), vec3(.27, .15, .08), smoothstep(.2, .7, noise(q.xz*50.)));
    s.spec = part > .5 && !young ? .4 : .05; snowy = 0.;
  }
  else if (m == M_HERON){ s.col = id > 1.5 ? vec3(.80, .52, .12) : id > .5 ? vec3(.28, .23, .14) : mix(vec3(.40, .47, .54), vec3(.80, .81, .80), smoothstep(.27, .33, p.y - ground(HERON))); snowy = 0.; }
  else if (m == M_DEER){
    s.col = id > 15. ? vec3(.62, .52, .38) : id > 5. ? vec3(.88, .85, .78) : mix(vec3(.44, .235, .105), vec3(.30, .20, .13), gSnow);
    if (id == 1.) s.col = mix(s.col, vec3(.86, .78, .66), smoothstep(.74, .80, noise(q.xz*95. + q.y*70.)));       // the fawn is spotted
    if (id < 5.) s.col = mix(s.col, vec3(.70, .60, .46), smoothstep(-.35, -.8, n.y));
    snowy = 0.;
  }
  else if (m == M_BEAR){
    s.col = mix(id < .5 ? vec3(.135, .078, .044) : vec3(.190, .115, .064), vec3(.33, .23, .13), .4*smoothstep(.3, .9, n.y))*(.75 + .5*noise(q.xz*70. + q.y*50.));
    snowy = 0.;
  }
  else if (m == M_CAMP){
    vec3 l = (q - vec3(TENT.x, ground(TENT), TENT.y))/max(gCamp, .02);
    s.col = id < .5 ? vec3(.80, .36, .07) : id < 1.5 ? vec3(.26, .155, .085) : id < 2.5 ? vec3(1., .5, .1) : id < 3.5 ? vec3(.10, .30, .42) : id < 4.5 ? vec3(.74, .47, .32) : id < 5.5 ? vec3(.36, .35, .33) : vec3(.10, .11, .15);
    if (id < .5){
      s.glow = vec3(1., .42, .10)*.34*fireOn()*smoothstep(.25, .0, l.y);                 // a lantern inside
      if (l.z > .165){ float open = .050*(1. - l.y/.17); if (abs(l.x) < open){ s.col = vec3(.09, .06, .04); s.glow *= 2.4; } }
      else s.col *= .9 + .1*step(.012, abs(abs(l.z) - .08));
    }
    if (id == 2.) s.glow = mix(vec3(1., .62, .18), vec3(1., .24, .04), smoothstep(.02, .07, l.y))*4.5;
    if (id == 4. && l.y > ground(TENT + FIRE.xz) - ground(TENT) + .176) s.col = vec3(.16, .09, .05);
    snowy = 0.;
  }
  else if (m == M_BIRD){ s.col = vec3(.27, .23, .19); snowy = 0.; }
  else if (m == M_CLOUD){ s.col = mix(vec3(.92), vec3(.32, .35, .40), gRain); snowy = 0.; }
  else if (m == M_FROG){ s.col = mix(vec3(.26, .50, .08), vec3(.12, .27, .05), noise(q.xz*90.)); s.spec = .5; s.gloss = 30.; snowy = 0.; }
  else if (m == M_DARTER){ s.col = id > 5. ? vec3(.30, .46, .52) : vec3(.02, .30, .60); s.spec = .6; s.gloss = 30.; snowy = 0.; }

  float patchy = noise(p.xz*6. + 3.)*.7 + noise(p.xz*21.)*.3, tilt = m == M_PINE ? .05 : .35;
  float M = snowy*smoothstep(tilt, tilt + .45, n.y)*smoothstep(0., .35, gSnow*1.35 - patchy)*smoothstep(.005, .03, p.y - gLevel);
  s.col = mix(s.col, vec3(.74, .79, .87), M);
  return s;
}

vec3 skyLight(){ return mix(vec3(.40, .50, .60), vec3(.075, .10, .20), gNight); }

// The lantern and the cabin window. No shadow rays.
vec3 localLight(vec3 p, vec3 n){
  vec3 lit = vec3(0); float on = lampsOn();
  if (on > 0.){
    vec3 d = lampPos() - p; float r = dot(d, d);
    lit += vec3(1., .54, .22)*on*.12*(.25 + .75*max(dot(n, d)*inversesqrt(r), 0.))/(r + .03);
  }
  on = windowOn();
  if (on > 0.){
    vec3 d = wor(vec3(CABIN.x + .10, ground(CABIN) + .16, CABIN.y + CAB.z + .14)) - p; float r = dot(d, d);
    lit += vec3(1., .52, .20)*on*.05*(.3 + .7*max(dot(n, d)*inversesqrt(r), 0.))/(r + .05);
  }
  on = gCamp*fireOn();
  if (on > .01){
    vec2 c = TENT + FIRE.xz;
    vec3 d = wor(vec3(c.x, ground(c) + .09, c.y)) - p; float r = dot(d, d);
    lit += vec3(1., .46, .14)*on*(.050 + .008*sin(gT*9.) + .006*sin(gT*14.3))*(.35 + .65*max(dot(n, d)*inversesqrt(r), 0.))/(r + .03);
  }
  return lit;
}

vec3 shadeSolid(vec3 rd, vec4 hit, vec3 p, vec3 n){
  Surf s = surface(hit, p, n);
  bool cloud = hit.y == M_CLOUD;
  float ndl = dot(n, gL); ndl = cloud ? .5 + .5*ndl : max(ndl, 0.);
  float sh = cloud ? 1. : ndl > 0. && dot(gLCol, vec3(1)) > .01 ? shadow(p + n*.006, gL) : 0.;
  float ao = cloud ? .75 + .25*n.y : occlusion(p, n);
  if (hit.y == M_LEAF) ndl = max(ndl, .35);                               // cloth lets light through
  vec3 lit = gLCol*ndl*sh + skyLight()*(.65 + .35*n.y)*ao*.95 + gLCol*.10*max(.4 - .5*n.y, 0.)*ao + localLight(p, n)*ao;
  return s.col*lit + gLCol*s.spec*pow(max(dot(n, normalize(gL - rd)), 0.), s.gloss)*sh + s.glow;
}

// Water: a mirror ray that sees the real scene, and a refracted ray to the bed. Ice hides both.
vec3 shadeWater(vec3 rd, vec3 p, out vec3 n){
  vec3 q0 = loc(p);
  float level = seaH(q0.xz), e = .012;
  bool top = p.y > level - .02;
  float hole = gCold*smoothstep(.0, .05, gRod)*smoothstep(.052, .044, length(q0.xz - gBob.xz));
  float nz = noise(q0.xz*2.3 + 9.)*.6 + noise(q0.xz*7.)*.4;
  float ice = top ? smoothstep(0., .22, gIce*1.5 - .30 - .5*nz + .35*smoothstep(-.6, 0., shore(q0.xz)))*(1. - hole) : 0.;
  if (top){
    vec2 w = p.xz*17.;
    float rip = (.010 + .03*gRain)*(1. - ice);
    vec3 g = vec3(level - seaH(q0.xz + vec2(e, 0)), e, level - seaH(q0.xz + vec2(0, e)))/e;
    g += rip*vec3(sin(w.x + .6*w.y + gT*1.5) + sin(w.y*1.7 - gT*1.1), 0, cos(w.y - .5*w.x + gT*1.3));
    // Rings: rain, the float, and the ducks' wake.
    if (gRain > .02) for (int i = 0; i < 2; i++){
      vec2 u = q0.xz*(5. + 2.*float(i)) + 7.*float(i), c = floor(u), v = fract(u) - .5; float k = h21(c), t = fract(gT*.9 + k*7.);
      float r = length(v);
      if (k < gRain && r > .001) g.xz += v/r*.35*(1. - t)*sin(42.*(r - .45*t))*smoothstep(.09, 0., abs(r - .45*t));
    }
    if (gRod > .5 && gCold < .5){ vec2 v = q0.xz - gBob.xz; float r = length(v) + 1e-4; g.xz += v/r*.10*sin(75.*r - gT*9.)*exp(-13.*r)*smoothstep(.12, .02, gBob.y - gLevel); }
    if (gNest > .5){ vec2 v = q0.xz - gDuck[0].xy, h = gDuck[0].zw; float r = length(v) + 1e-4, back_ = -dot(v, h)/r; g.xz += v/r*.10*sin(60.*r - gT*6.)*exp(-4.*r)*smoothstep(.55, .95, back_); }
    n = normalize(wor(g));
  } else n = normalize(vec3(p.x, 0, p.z));
  if (dot(n, rd) > -.02) n = normalize(n - rd*(dot(n, rd) + .02));

  float sh = dot(gLCol, vec3(1)) > .01 ? shadow(p + vec3(0, .01, 0) + n*.01, gL) : 0.;
  vec3 sun = gLCol*sh*max(gL.y, 0.), amb = skyLight();
  vec3 lamp = localLight(p, vec3(0, 1, 0));
  vec3 col = vec3(0);
  if (ice < .97){
    vec3 deep = vec3(.018, .105, .085)*(sun*1.0 + amb*1.4 + .5*lamp);
    vec3 rf = refract(rd, n, 1./1.33), q = p - n*.012, back = (sun*.5 + amb)*vec3(.16, .24, .20);
    float B = dot(q.xz, rf.xz), A = dot(rf.xz, rf.xz), C = dot(q.xz, q.xz) - (SEA_R - .01)*(SEA_R - .01);
    float far = (-B + sqrt(max(B*B - A*C, 0.)))/max(A, 1e-5), steps;
    vec4 h = march(q, rf, vec2(.002, far), WATER_STEPS, steps);
    float run = h.x > 0. ? h.x : far;
    if (h.x > 0.){
      vec3 x = q + rf*h.x, m = normalAt(x, .003);
      Surf s = surface(h, x, m);
      vec2 c = x.xz*10. + .8*sin(x.zx*6. + gT*.8);
      float caustic = pow(1. - abs(sin(c.x + gT*.6)*cos(c.y - gT*.5)), 5.)*exp(-2.*max(level - x.y, 0.));
      back = s.col*(sun*(.55 + .7*caustic)*(.4 + .6*max(dot(m, gL), 0.)) + amb*(.55 + .3*m.y) + .5*lamp);
    }
    vec3 through = exp(-run*vec3(2.7, .95, 1.35));
    col = back*through + deep*(1. - through);

    // More mirror than real water: at this camera height a true lake would hardly reflect.
    float fr = .05 + .95*pow(1. - max(dot(n, -rd), 0.), top ? 3.4 : 5.);
    vec3 rl = reflect(rd, n), mir = backdrop(rl);
    if (top){
      rl.y = max(rl.y, .02); rl = normalize(rl);
      vec2 lim = clipBound(p, rl, 0.);
      vec4 g = march(p + vec3(0, .004, 0), rl, vec2(.01, lim.y), MIRROR_STEPS, steps);
      if (g.x > 0. && g.y > 0.){
        vec3 x = p + rl*g.x, m = normalAt(x, .003); Surf s = surface(g, x, m);
        mir = s.col*(gLCol*max(dot(m, gL), 0.)*.8 + skyLight()*(.60 + .3*m.y) + localLight(x, m)) + s.glow;
      }
    }
    col = mix(col, mir, fr*(top ? .95 : .5));
    vec3 hv = normalize(gL - rd);
    col += gLCol*sh*(1.3*pow(max(dot(n, hv), 0.), 380.) + .05*pow(max(dot(n, hv), 0.), 30.));
  }
  if (top){
    vec3 lit = sun + amb + lamp;
    vec3 solid = map(p);                         // a thin bright line where water meets things
    float edge = solid.y > M_WATER && solid.y != M_LILY ? smoothstep(.016, .004, solid.x)*.40*(1. - ice) : 0.;
    col = mix(col, vec3(.75, .84, .84)*lit, edge);
    vec2 g = q0.xz*8., c = floor(g); float h = h21(c + 71.);   // fallen birch leaves drift near the shore
    float lf = step(h, .5)*smoothstep(.17, .11, length((fract(g) - .3 - .4*h22(c))*vec2(1, 1.5)))*smoothstep(-.9, -.2, shore(q0.xz))*pulse(gS, .58, .66, .76, .80)*(1. - ice);
    col = mix(col, mix(vec3(.84, .55, .08), vec3(.70, .28, .06), fract(h*7.))*lit, lf*.9);
    if (ice > 0.){
      float crack = smoothstep(.020, .004, abs(noise(q0.xz*1.9 + 3.) - .5)) + .6*smoothstep(.022, .006, abs(noise(q0.xz*3.7 + 13.) - .52));
      float drift = smoothstep(.50, .66, noise(q0.xz*1.4 + 21.)*.7 + noise(q0.xz*6.)*.3 + .12*gSnow - .08);
      vec3 ic = mix(vec3(.20, .40, .47), vec3(.62, .77, .82), .30*nz + .6*min(crack, 1.));
      ic = mix(ic, vec3(.74, .79, .87), drift);
      ic = mix(ic, vec3(.90, .93, .97), gCold*gRod*smoothstep(.10, .05, length(q0.xz - gBob.xz)));      // slush by the hole
      vec3 sky = backdrop(reflect(rd, vec3(0, 1, 0)));
      ic = ic*lit + sky*(1. - drift)*.10 + gLCol*sh*.25*(1. - drift)*pow(max(dot(vec3(0, 1, 0), normalize(gL - rd)), 0.), 60.);
      col = mix(col, ic, ice);
    }
    col = mix(col, vec3(.010, .030, .040)*(amb*2. + .4), hole);
  }
  return col;
}

vec3 table(vec3 p, vec3 rd, float t){
  float r = length(p.xz), plank = floor(p.x*.55), g = noise(vec2(p.x*9., p.z*.7 + plank*7.))*.6 + noise(vec2(p.x*34., p.z*1.6))*.4;
  vec3 c = mix(vec3(.150, .100, .062), vec3(.36, .25, .155), g)*(.85 + .3*h11(plank + 40.));   // old oak
  c *= .55 + .45*smoothstep(0., .018, .5 - abs(fract(p.x*.55) - .5));
  float sh = r < 9. ? shadow(p + vec3(0, .002, 0), gL) : 1.;
  float ao = 1. - .7*exp(-3.2*max(r - 3.28, 0.));
  vec3 col = c*(gLCol*max(gL.y, 0.)*sh + skyLight()*ao + localLight(p, vec3(0, 1, 0))*smoothstep(3.2, 3.8, r));
  return mix(backdrop(normalize(vec3(rd.x, -.10, rd.z))), col, exp(-.0009*t*t)*smoothstep(26., 9., r));
}

// ---- Air: snow, rain, mist, smoke, fireflies -------------------------------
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

// Dawn mist: a few samples through a thin layer over the lake.
vec3 mist(vec3 col, vec3 ro, vec3 rd, float tHit, float jitter){
  if (gMist < .01) return col;
  float y0 = (gLevel - ro.y)/rd.y, y1 = (gLevel + .34 - ro.y)/rd.y, t0 = max(min(y0, y1), 0.), t1 = min(max(y0, y1), tHit), a = 0.;
  if (t1 <= t0) return col;
  float dt = (t1 - t0)/6.;
  for (int i = 0; i < 6; i++){
    vec3 p = ro + rd*(t0 + dt*(float(i) + jitter)), q = loc(p);
    float n = noise(q.xz*vec2(.8, 1.7) + vec2(gT*.05, p.y*2.))*.65 + noise(q.xz*vec2(2.2, 4.6) - vec2(gT*.09, p.y*4.))*.35;
    a += smoothstep(.20, .85, n)*smoothstep(.34, .02, p.y - gLevel)*smoothstep(.25, -.35, shore(q.xz))*smoothstep(3.08, 2.75, length(p.xz));
  }
  a = 1. - exp(-a*dt*1.5*gMist);
  return mix(col, (skyLight()*1.25 + gLCol*.42 + .10*vec3(1., .75, .5)*(1. - gNight))*vec3(.93, .96, 1.), a*.85);
}

vec3 smoke(vec3 col, vec3 ro, vec3 rd, vec3 right, float tHit){
  float on = cabinUp()*max(max(gSnow, .8*gAutumn), .75*gNight);
  if (on < .02 || gAge < .39) return col;
  vec3 nh = normalize(vec3(rd.x, 0, rd.z)), c = wor(vec3(CABIN.x + .15, ground(CABIN) + .53, CABIN.y - .09));
  float t = dot(c - ro, nh)/dot(rd, nh);
  if (t < 0. || t > tHit) return col;
  vec3 p = ro + rd*t - c; float u = dot(p, right), v = p.y;
  if (v < -.02 || v > .95 || abs(u) > .5) return col;
  float w = .022 + .13*v, x = (u - .22*v*v - .035*sin(v*7. - gT*.6))/w;
  float n = noise(vec2(u*13., v*9. - gT*.8))*.65 + noise(vec2(u*29., v*21. - gT*1.5))*.35;
  float a = smoothstep(.22, .75, n + .28 - .45*x*x)*smoothstep(-.02, .06, v)*smoothstep(.95, .15, v)*on;
  return mix(col, vec3(.72, .73, .76)*(skyLight() + gLCol*.4), a*.62);
}

vec3 fireflies(vec3 col, vec3 ro, vec3 rd, float tHit){
  float on = pulse(gS, .22, .30, .44, .52)*smoothstep(.75, 1., gNight)*smoothstep(.4, .5, gAge);
  if (on < .01) return col;
  for (int i = 0; i < 16; i++){
    float f = float(i), h = h11(f + 3.), a = f*.55 + 2.0, t = gT*(.16 + .1*h) + f*3.7;
    vec2 c = vec2(0, 1.25) + (2.0 + .35*h)*vec2(cos(a)*1.12, -abs(sin(a))) + vec2(.26*sin(t) + .1*sin(t*2.7), .22*cos(t*1.3));
    vec3 d = wor(vec3(c.x, max(ground(c), gLevel) + .16 + .18*h11(f + 9.) + .05*sin(t*2.1), c.y)) - ro;
    float s = dot(d, rd);
    if (s < tHit) col += vec3(.75, 1., .22)*on*pow(.5 + .5*sin(gT*(1.1 + h) + f*2.4), 3.)*.00065/(dot(d, d) - s*s + .0007);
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
    vec3 q = vec3(r*cos(g), wet ? mix(-.1, .1, a.z) + gLevel : mix(-.4, 2.0, a.z), r*sin(g));
    if (!wet && h11(px.y + seed) > .5){          // half of these aim at the small, moving things
      int k = int(a.x*7.99); vec3 c = k == 0 ? gMan + vec3(0, .15, 0) : k == 1 ? gBoat : k == 2 ? vec3(gDuck[1].x, gLevel + .04, gDuck[1].y)
        : k == 3 ? vec3(HERON.x, ground(HERON) + .22, HERON.y) : k == 4 ? vec3(STAG.x, ground(STAG) + .2, STAG.y) : k == 5 ? vec3(BEARS.x + .1, ground(BEARS) + .1, BEARS.y + .05) : k == 6 ? vec3(TENT.x + .12, ground(TENT) + .08, TENT.y + .08) : gFish[int(a.y*4.99)].xyz;
      q = wor(c + (h33(vec3(px + 7., seed + float(i)*5.)) - .5)*vec3(.5, .4, .5));
    }
    if ((!wet && q.y < ground(loc(q).xz) + snowDepth(loc(q).xz) + .02) || map(q).x > 0.) continue;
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
vec3 cameraTarget(float dist){ return mix(gLook, vec3(0, .12, 0), smoothstep(4.6, 7.6, dist)); }   // closer means closer to the fisherman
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
    col = smoke(col, ro, rd, right, tHit);
    col = mist(col, ro, rd, tHit, h21(frag));
  }
  float on = lampsOn();
  if (on > 0.){
    vec3 d = lampPos() - ro; float t = dot(d, rd);
    if (t < tHit + .05) col += vec3(1., .54, .20)*on*.0010/(dot(d, d) - t*t + .003);
  }
  if (lim.y > lim.x) col = fireflies(col, ro, rd, tHit);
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
  setClock(iTime, .06 + iTime/YEAR_SECONDS, .36 + iTime/DAY_SECONDS);
  o = vec4(render(frag, iResolution.xy, vec3((m.x - .5)*TAU + .5, mix(.12, 1.2, m.y), 8.2)).rgb, 1.);
  o.rgb += (h21(frag) - .5)/255.;
}
#endif
