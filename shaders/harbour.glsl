// Dioramarch, second scene: a lighthouse harbour cut out of a slab of sea.
// One 4D signed distance field, f(x, y, z, t). Same clock, camera and views as
// village.glsl, and like it a complete file: paste it into Shadertoy's Image tab.
//
// The year starts on 1 March: s = 0 spring, 0.25 summer, 0.50 autumn, 0.75 winter.
// Units: the slab is 3.1 in radius, the lighthouse about 1.2 tall.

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

#define MAX_STEPS   120
#define SHADOW_STEPS 30
#define WATER_STEPS  40
#define STEP_SCALE  0.95

// ---- Material IDs ----------------------------------------------------------
#define M_LAND    1.
#define M_WATER   2.
#define M_WALL    3.
#define M_ROOF    4.
#define M_TOWER   5.
#define M_LENS    6.
#define M_STONE   7.
#define M_WOOD    8.
#define M_BULB    9.
#define M_METAL  10.
#define M_PLINTH 11.
#define M_HULL   12.
#define M_SAIL   13.
#define M_WHALE  14.
#define M_GULL   15.
#define M_CLOUD  16.
#define M_ICE    17.
#define M_SEAL   18.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_HOUSE      1.
#define O_LIGHTHOUSE 2.
#define O_WHALE      3.
#define O_GULL       4.
#define O_CLOUD      5.
#define O_ICE_FLOE   6.
#define O_QUAY       7.
#define O_LAMP       8.
#define O_PIER       9.
#define O_BOAT       10.
#define O_SEAL       11.

// ---- Layout ----------------------------------------------------------------
// D points from the island to the open sea (and the opening camera); T is across.
const vec2  D = vec2(.58104, .81388), T = vec2(-.81388, .58104);
const vec2  ISLE   = vec2(-.60428, -.84644);     // -1.04 D
const vec2  SKERRY = vec2(1.07492, 1.50568);     //  1.85 D
const vec2  WHALE  = vec2(-1.7324, 1.3597);      //  0.10 D + 2.20 T
const float SEA_R   = 3.1;
const float BED     = -.44;
const float TABLE_Y = -0.78;
const float BOUND_R = 3.35;
const float BOUND_Y = 2.15;
const float QUAY_Y  = .095;
const float SECT    = 40.*PI/180.;               // quay sectors, 5 of 9 are built
const float HOUSE_GAP = .08;
const float ICE_CELL  = .42;
const float LAMP_R    = 1.27;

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
float gSnow, gFall, gRain, gStorm, gPort, gNight, gIce, gTide, gSwell, gAurora;
vec3  gL, gLCol;
float gSea;                                     // 1: map() includes the water
vec4  gBoat[4]; vec2 gBoatD[4];                 // x, z, height, roll; heading
vec3  gWh[5];                                   // whale spine, head to tail
float gFog; vec2 gGhost;                        // fog; ghost ship: place along T, presence
vec3  gLamp; vec2 gBeam;                        // lighthouse lens and beam heading

float houseUp(float k){ return smoothstep(0., .10, gAge - .30 - .07*(k + 2.)); }
float towerUp(){ return smoothstep(.03, .30, gAge); }
float fleetUp(){ return smoothstep(.29, .36, gAge); }
float quayUp(){ return smoothstep(.12, .28, gAge); }

// Travelling sines: speeds are constant, only the amplitude follows the weather.
float seaH(vec2 p){
  float a = dot(p, vec2(.83, .55)), b = dot(p, vec2(-.35, .94)), c = dot(p, vec2(.98, -.20));
  return gTide + gSwell*(.5*sin(3.1*a - 1.3*gT) + .3*sin(5.3*b - 1.9*gT + 1.) + .2*sin(8.7*c - 2.7*gT));
}

// Boat i: berth -> one lap around the skerry -> berth, as a function of the hour.
// From autumn to spring gPort winds the same path back. Boat 0 leaves first and enters furthest
// ahead, so equal speeds keep the fleet apart.
vec2 boatPos(float i, float hour){
  float side = i < 2. ? 1. : -1., inner = (i == 1. || i == 2.) ? -1. : 1.;
  vec2 berth = vec2(-1.04, 0.) + 1.68*vec2(cos(SECT*.5), side*sin(SECT*.5)) + .135*inner*vec2(-sin(SECT*.5), side*cos(SECT*.5));
  float u = clamp((hour - 4.6 - 1.2*i)/9.6, 0., 1.);
  float lap = clamp((u - .1)/.8, 0., 1.);
  lap = lap*lap*(3. - 2.*lap)*.3 + lap*.7;
  float a = mix(lap, smoothstep(.35, .65, lap), smoothstep(0., .7, gPort))*TAU + asin(berth.y/1.6);
  float road = smoothstep(0., .1, u)*(1. - smoothstep(.9, 1., u))*(1. - smoothstep(.7, 1., gPort));
  vec2 q = mix(berth, vec2(1.85 - .65*cos(a), 1.6*sin(a)), road);
  return q.x*D + q.y*T;
}

vec3 whalePos(float a){                         // circles offshore, leaps once per lap
  float leap = pow(.5 + .5*cos(a), 3.)*(1. - smoothstep(.05, .35, gIce));
  return vec3(WHALE.x + .55*cos(a), gTide - .21 + .44*leap, WHALE.y + .55*sin(a));
}

void setClock(float t, float age, float day){
  gT = t; gAge = age; gS = fract(age); gHour = fract(day)*24.;
  float s = gS;
  gSnow  = pulse(s, .75, .84, .93, 1.03);
  gIce   = pulse(s, .77, .88, .93, 1.02);
  gFall  = pulse(s, .74, .78, .90, .94);
  gStorm = pulse(s, .555, .580, .610, .640) + pulse(s, .665, .685, .705, .730);
  gPort  = pulse(s, .49, .56, 1.02, 1.08);      // laid up from the first gale until the ice is gone
  gRain  = max(gStorm, .5*pulse(s, .06, .08, .10, .12));
  gTide  = .030*sin(2.*TAU*day);                // two tides a day, so it closes at midnight
  gSwell = (.012 + .030*gStorm)*(1. - .8*gIce);

  float len = 12. + 3.5*cos(TAU*(s - .31)), rise = 12. - .5*len, set = 12. + .5*len;
  bool isDay = gHour > rise && gHour < set;
  float a = isDay ? (gHour - rise)/len*PI : mod(gHour - set, 24.)/(24. - len)*PI;
  float up = sin(a), e = isDay ? up : -up;
  gNight = 1. - smoothstep(-.2, .22, e);
  gL = normalize(vec3(cos(a), .12 + up*(isDay ? .95 + .25*cos(TAU*(s - .31)) : .9), .62));
  gLCol = isDay ? mix(vec3(1., .42, .16), vec3(1., .92, .78), smoothstep(.05, .6, up))*1.95*smoothstep(0., .22, up)
                : vec3(.30, .42, .75)*.62*smoothstep(0., .25, up);
  gLCol *= 1. - .6*max(gStorm, .4*gFall);
  gAurora = pulse(s, .76, .82, .93, .99)*smoothstep(.7, 1., gNight);

  gFog = pulse(s, .44, .47, .550, .575)*smoothstep(.5, 1., gNight)*smoothstep(.45, .5, age);
  float w8 = mod(gHour - 21., 24.)/8.;          // she sails from nine in the evening to five
  gGhost = vec2(mix(-1.7, 1.7, w8), gFog*smoothstep(.02, .16, w8)*(1. - smoothstep(.84, .98, w8)));

  gLamp = vec3(ISLE.x, .24 + 1.01 - 1.3*(1. - towerUp()), ISLE.y);
  gBeam = vec2(cos(t*.9), sin(t*.9));
  for (int i = 0; i < 4; i++){
    float f = float(i);
    vec2 p = boatPos(f, gHour), q = boatPos(f, gHour + .04);
    gBoat[i] = vec4(p, seaH(p), (.05 + 3.*gSwell)*sin(t*1.4 + f*1.9));
    gBoatD[i] = normalize((q - p)*40. + D*.12);
  }
  float w = t*.42;
  for (int i = 0; i < 5; i++) gWh[i] = whalePos(w - .22*float(i));
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
// The host runs setClock in a vertex shader, captures these rows in a buffer, and
// every pass reads them back. Add a clock global here when you add one above.
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i == 0) return vec4(gT, gAge, gS, gHour);
  if (i == 1) return vec4(gSnow, gFall, gRain, gStorm);
  if (i == 2) return vec4(gPort, gNight, gIce, gTide);
  if (i == 3) return vec4(gL, gSwell);
  if (i == 4) return vec4(gLCol, gAurora);
  if (i == 5) return vec4(gLamp, gFog);
  if (i == 6) return vec4(gBeam, gGhost);
  if (i == 7) return vec4(gBoat[0]);
  if (i == 8) return vec4(gBoat[1]);
  if (i == 9) return vec4(gBoat[2]);
  if (i == 10) return vec4(gBoat[3]);
  if (i == 11) return vec4(gBoatD[0], gBoatD[1]);
  if (i == 12) return vec4(gBoatD[2], gBoatD[3]);
  if (i == 13) return vec4(gWh[0], 0.);
  if (i == 14) return vec4(gWh[1], 0.);
  if (i == 15) return vec4(gWh[2], 0.);
  if (i == 16) return vec4(gWh[3], 0.);
  if (i == 17) return vec4(gWh[4], 0.);
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gT = uClockRow[0].x; gAge = uClockRow[0].y; gS = uClockRow[0].z; gHour = uClockRow[0].w;
  gSnow = uClockRow[1].x; gFall = uClockRow[1].y; gRain = uClockRow[1].z; gStorm = uClockRow[1].w;
  gPort = uClockRow[2].x; gNight = uClockRow[2].y; gIce = uClockRow[2].z; gTide = uClockRow[2].w;
  gL = uClockRow[3].xyz; gSwell = uClockRow[3].w;
  gLCol = uClockRow[4].xyz; gAurora = uClockRow[4].w;
  gLamp = uClockRow[5].xyz; gFog = uClockRow[5].w;
  gBeam = uClockRow[6].xy; gGhost = uClockRow[6].zw;
  gBoat[0] = uClockRow[7];
  gBoat[1] = uClockRow[8];
  gBoat[2] = uClockRow[9];
  gBoat[3] = uClockRow[10];
  gBoatD[0] = uClockRow[11].xy; gBoatD[1] = uClockRow[11].zw;
  gBoatD[2] = uClockRow[12].xy; gBoatD[3] = uClockRow[12].zw;
  gWh[0] = uClockRow[13].xyz;
  gWh[1] = uClockRow[14].xyz;
  gWh[2] = uClockRow[15].xyz;
  gWh[3] = uClockRow[16].xyz;
  gWh[4] = uClockRow[17].xyz;
}
#endif
#endif

// ---- Land ------------------------------------------------------------------
float peak(vec2 q, float a, float b, float h){ return h - length(q - vec2(a, b)); }
// The mountain behind the island; q = (along D, along T). Its summits stay below the beam,
// and the lowest saddle is behind the tower. Below BED it is not there.
float headland(vec2 q){
  float m = max(peak(q, -2.35, .85, 1.06), peak(q, -2.35, -1.00, .74));
  m = max(m, max(peak(q, -2.75, -.10, .60), max(peak(q, -1.80, 1.75, .42), peak(q, -1.75, -1.85, .36))));
  vec2 e = q + .08*sin(q.yx*4.3 + vec2(0., 1.7));                      // creases of folded sines point up, as ridges
  return m + smoothstep(-.1, .5, m)*(.11 - .085*abs(sin(4.1*e.x + 2.6*e.y)) - .05*abs(sin(6.7*e.y - 4.4*e.x + 1.)));
}
vec2 toAB(vec2 p){ return vec2(dot(p, D), dot(p, T)); }
float terrain(vec2 p){
  float a = length(p - ISLE), b = length(p - SKERRY);
  float isle = 1. - smoothstep(.35, 1.45, a), rock = 1. - smoothstep(0., .62, b);
  float rough = sin(5.*p.x + 1.)*sin(5.*p.y);
  float h = BED + max(.72*isle + .05*rough*isle*smoothstep(.3, .6, a), .58*rock) + .012*rough;
  vec2 q = toAB(p);
  return q.x < -.6 ? max(h, headland(q)) : h;
}
float snowDepth(vec2 p){ return .035*gSnow*smoothstep(.02, .12, terrain(p)); }

// Quay frame: across the house, up, outward from the island; w = sector number.
vec4 quayFrame(vec3 p){
  vec2 q = p.xz - ISLE; q = vec2(dot(q, D), dot(q, T));
  float r = length(q), a = atan(q.y, q.x), k = floor(a/SECT + .5), l = a - k*SECT;
  return vec4(r*sin(l), p.y, r*cos(l), k);
}
vec3 houseSize(float k){ return vec3(.125 + .025*h11(k + 13.3), .25 + .13*h11(k + 25.9), .125); }

// Gable to the sea. q: x across, y up from the ground, z outward.
void house(inout vec3 res, vec3 q, vec3 b, float up, float id){
  own(res, O_HOUSE, id);
  if (up <= 0.) return;
  q.y += (1. - up)*(b.y + .75);                 // rises whole out of its footing
  float d = sdBox(q - vec3(0, .5*b.y - .06, 0), vec3(b.x, .5*b.y + .06, b.z) - .005) - .005;
  if (d < res.x) res = vec3(d, M_WALL, id);
  float A = b.x + .025, H = .17, snow = .03*gSnow;
  float y = q.y - b.y + .012;
  d = max(dot(vec2(abs(q.x), y - H - snow), normalize(vec2(H, A))), max(abs(q.z) - b.z - .025, -y)) - .004;
  if (d < res.x) res = vec3(d, M_ROOF, id);
  d = sdBox(q - vec3(b.x*.5, b.y + .13, -.05), vec3(.018, .08, .022));
  if (d < res.x) res = vec3(d, M_STONE, 1.);
}

void lighthouse(inout vec3 res, vec3 p){
  own(res, O_LIGHTHOUSE, 0.);
  vec3 q = p - vec3(ISLE.x, gLamp.y - 1.01, ISLE.y);
  float l = length(q.xz);
  const float H = .92;
  float d = max(dot(vec2(l - .155, q.y), normalize(vec2(H, .06))), max(q.y - H, -q.y - .3));
  if (d < res.x) res = vec3(d, M_TOWER, 0.);
  d = sdCyl(q - vec3(0, H, 0), .148, .014, .004);
  d = min(d, length(vec2(l - .138, q.y - H - .065)) - .005);
  d = min(d, max(length(q - vec3(0, H + .150, 0)) - .082, H + .150 - q.y));
  d = min(d, sdCapsule(q, vec3(0, H + .2, 0), vec3(0, H + .29, 0), .007, .004));
  if (d < res.x) res = vec3(d, M_METAL, 1.);
  d = sdCyl(q - vec3(0, H + .08, 0), .062, .07, .004);
  if (d < res.x) res = vec3(d, M_LENS, 0.);
}

void boat(inout vec3 res, vec3 q, float id){    // q: x across, y up, z forward
  const float L = .17, W = .056, R = (L*L + W*W)/(2.*W);
  float d = max(length(vec2(abs(q.x) + R - W, q.z)) - R, abs(q.y - .012) - .040) - .005;
  if (d < res.x) res = vec3(d, M_HULL, id);
  bool sail = id == 0. || id == 3.;
  d = sdCapsule(q, vec3(0, .04, .02), vec3(0, sail ? .37 : .23, .02), .006, .004);
  if (d < res.x) res = vec3(d, M_WOOD, 0.);
  if (sail){                                    // two flat triangles, each a max of planes
    vec2 s = vec2(q.z - .010, q.y - .085);
    d = max(max(s.x, -s.y), dot(s - vec2(0, .27), normalize(vec2(-.27, .13))));
    s = vec2(q.z - .030, q.y - .085);
    d = min(d, max(max(-s.x, -s.y), dot(s - vec2(0, .22), normalize(vec2(.22, .11)))));
    d = max(d, abs(q.x) - .003) - .002;
    if (d < res.x) res = vec3(d, M_SAIL, id);
  } else {
    d = sdBox(q - vec3(0, .085, -.045), vec3(.030, .040, .040)) - .004;
    if (d < res.x) res = vec3(d, M_HULL, id + 10.);
  }
}

void whale(inout vec3 res, vec3 p){
  own(res, O_WHALE, 0.);
  float d = sdCapsule(p, gWh[0], gWh[1], .072, .098);
  d = smin(d, sdCapsule(p, gWh[1], gWh[2], .098, .080), .03);
  d = smin(d, sdCapsule(p, gWh[2], gWh[3], .080, .042), .03);
  d = smin(d, sdCapsule(p, gWh[3], gWh[4], .042, .018), .02);
  vec3 f = normalize(gWh[3] - gWh[4]), s = normalize(cross(f, vec3(0, 1, 0)));
  for (int i = -1; i <= 1; i += 2){
    vec3 v = s*float(i);
    d = smin(d, sdCapsule(p, gWh[4], gWh[4] + v*.10 - f*.055, .017, .007), .02);        // flukes
    d = smin(d, sdCapsule(p, gWh[1] + v*.07, gWh[1] + v*.18 - f*.07 - vec3(0, .05, 0), .020, .008), .02);
  }
  if (d < res.x) res = vec3(d, M_WHALE, 0.);
}

void gulls(inout vec3 res, vec3 p){
  float day = 1. - gNight;
  if (day < .02) return;
  for (int i = 0; i < 3; i++){ own(res, O_GULL, float(i));
    float f = float(i), a = gT*(.5 + .07*f) + f*2.1;
    vec3 c = vec3(ISLE.x + (.45 + .13*f)*cos(a), 1.12 + .13*f + .04*sin(gT*.7 + f), ISLE.y + (.45 + .13*f)*sin(a));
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

// Pack ice: Voronoi plates that widen until only thin leads stay open.
// `edge` is the distance to the nearest plate boundary. A neighbour starts at least
// GAP beyond it, so edge + GAP bounds every plate that is not evaluated.
void floes(inout vec3 res, vec3 p){
  const float GAP = .010;
  float b = abs(p.y - gTide) - .07;
  b = max(b, 1.62 - length(p.xz - ISLE));       // no plate reaches the island
  if (b > min(.035, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  // Seeds stay within .25 of their cell centre, so 4 cells hold the nearest seed and
  // its 8 neighbours hold every edge. Freer jitter would need 9 + 24.
  vec2 g = p.xz/ICE_CELL, c = floor(g - .5), near = vec2(0), to = vec2(0);
  float best = 1e3, edge = 1e3;
  for (int i = 0; i < 4; i++){
    vec2 k = c + vec2(i & 1, i >> 1), v = k + .25 + .5*h22(k + 3.) - g;
    if (dot(v, v) < best){ best = dot(v, v); near = k; to = v; }
  }
  for (int i = 0; i < 9; i++){
    if (i == 4) continue;
    vec2 k = near + vec2(i % 3 - 1, i/3 - 1), v = k + .25 + .5*h22(k + 3.) - g;
    edge = min(edge, dot(.5*(to + v), normalize(v - to)));
  }
  edge *= ICE_CELL;
  vec2 m = p.xz + to*ICE_CELL;
  float h = h21(near + 41.), grow = smoothstep(.25 + .35*h, .70 + .3*h, gIce);
  if (grow > 0. && length(m) < 2.72 && length(m - ISLE) > 1.98 && length(m - SKERRY) > .42 && headland(toAB(m)) < -.25){
    own(res, O_ICE_FLOE, near.x + 257.*near.y); float gap = mix(.24, .014 + .030*h, grow), y = p.y - seaH(m) - .006;
    float d = length(max(vec2(gap + .008 - edge, abs(y) - .012), 0.)) + min(max(gap + .008 - edge, abs(y) - .012), 0.) - .008;
    if (d < res.x) res = vec3(d, M_ICE, h);
  }
  if (edge + GAP < res.x) res = vec3(edge + GAP, 0., 0.);
}

// ---- f(x, y, z, t) -> distance, material, instance -------------------------
vec3 map(vec3 p){
  vec3 res = vec3(sdCyl(p - vec3(0, -.64, 0), 3.28, .14, .035), M_PLINTH, 0.);
  // Steepest slope of terrain() is about 1.82, on the mountain, hence 1/sqrt(1 + 1.82^2).
  float h = terrain(p.xz) + snowDepth(p.xz);
  float d = sdCyl(p - vec3(0, h - .85, 0), SEA_R, .85, .01)*.48;
  if (d < res.x) res = vec3(d, M_LAND, 0.);
  if (gSea > .5){
    d = sdCyl(p - vec3(0, seaH(p.xz) - .30, 0), SEA_R - .004, .30, .012)*.95;
    if (d < res.x) res = vec3(d, M_WATER, 0.);
  }

  own(res, 0., 0.);                             // the ground ends here
  vec2 i2 = p.xz - ISLE; float r = length(i2);
  float b = ringBound(r, p.y, 0., .17, 1.56);
  if (b > min(.15, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
  else lighthouse(res, p);
  b = length(p - vec3(ISLE.x + .33*T.x, .42, ISLE.y + .33*T.y)) - .36;       // keeper's cottage
  if (b > min(.15, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
  else house(res, vec3(dot(i2, T) - .33, p.y - .25, dot(i2, D) - .02), vec3(.09, .13, .12), smoothstep(.22, .34, gAge), 6.);

  // Quay with houses and lamps.
  b = ringBound(r, p.y, 1.07, .28, .72);
  if (b > min(.15, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
  else {
    own(res, O_QUAY, 0.); float top = mix(-.6, QUAY_Y, quayUp());
    d = max(max(abs(r - 1.07) - .27, p.y - top), .10 - dot(i2, D));
    if (d < res.x) res = vec3(d, M_STONE, 0.);
    vec4 q = quayFrame(p);
    float la = SECT*.5 - abs(atan(q.x, q.z)), wall = r*sin(la);
    if (wall + HOUSE_GAP < res.x) res = vec3(wall + HOUSE_GAP, 0., 0.);
    if (abs(q.w) < 2.5) house(res, vec3(q.x, p.y - QUAY_Y, q.z - 1.0), houseSize(q.w), houseUp(q.w), q.w);
    if (dot(i2, D) > .3){                        // lamps stand on the sector walls
      own(res, O_LAMP, q.w + (q.x > 0. ? .5 : -.5)); vec3 l = vec3(r*cos(la) - LAMP_R, p.y - QUAY_Y + .85*(1. - smoothstep(.3, .45, gAge)), wall);
      d = sdCapsule(l, vec3(0, -.05, 0), vec3(0, .23, 0), .008, .006);
      if (d < res.x) res = vec3(d, M_METAL, 0.);
      d = length(l - vec3(0, .245, 0)) - .021;
      if (d < res.x) res = vec3(d, M_BULB, 0.);
    }
    else {                                       // bound for the lamps this side cannot see
      d = max(.3 - dot(i2, D), 0.) + .20;
      if (d < res.x) res = vec3(d, 0., 0.);
    }
  }

  // Two piers, folded across the harbour axis.
  vec2 a = vec2(dot(i2, D), abs(dot(i2, T)));
  float cs = cos(SECT*.5), sn = sin(SECT*.5), sink = .7*(1. - quayUp());
  vec3 q = vec3(a.x*cs + a.y*sn - 1.62, p.y + sink, a.y*cs - a.x*sn);
  b = sdBox(q - vec3(0, -.18, 0), vec3(.36, .27, .07));
  if (b > min(.1, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
  else {
    own(res, O_PIER, sign(dot(i2, T))); d = sdBox(q - vec3(0, .076, 0), vec3(.34, .008, .048)) - .003;
    vec3 k = vec3(abs(abs(q.x) - .20) - .10, q.y, abs(q.z) - .046);
    d = min(d, sdCapsule(k, vec3(0, -.45, 0), vec3(0, .105, 0), .010, .010));
    if (d < res.x) res = vec3(d, M_WOOD, 1.);
  }

  float fleet = fleetUp();
  if (fleet > .01) for (int i = 0; i < 4; i++){
    vec4 o = gBoat[i]; own(res, O_BOAT, float(i));
    vec3 l = p - vec3(o.x, o.z, o.y);
    b = length(l - vec3(0, .15, 0)) - .26;
    if (b > min(.1, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    l = vec3(dot(l.xz, vec2(-gBoatD[i].y, gBoatD[i].x)), l.y, dot(l.xz, gBoatD[i]));
    float c = cos(o.w), s = sin(o.w);
    l.xy = vec2(c*l.x + s*l.y, -s*l.x + c*l.y);
    vec3 v = vec3(res.x/fleet, res.yz);          // evaluate in boat space, scale the distance back
    boat(v, l/fleet, float(i));
    res = vec3(v.x*fleet, v.yz);
  }

  b = length(p - gWh[2]) - .42;
  if (b > min(.12, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
  else whale(res, p);

  // Two seals on the skerry.
  vec3 e = p - vec3(SKERRY.x, .125, SKERRY.y);
  b = length(e) - .17;
  if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
  else {
    float nod = .008*sin(gT*1.1); own(res, O_SEAL, step(-.010, e.z));
    d = smin(sdCapsule(e, vec3(-.07, .012, .02), vec3(.02, .022, .03), .010, .026), sdCapsule(e, vec3(.02, .02, .03), vec3(.055, .062 + nod, .035), .022, .016), .02);
    d = min(d, smin(sdCapsule(e, vec3(.05, .002, -.07), vec3(-.02, .016, -.045), .009, .022), sdCapsule(e, vec3(-.02, .016, -.045), vec3(-.05, .052 - nod, -.035), .019, .014), .02));
    if (d < res.x) res = vec3(d, M_SEAL, 0.);
  }

  b = p.y - .85;                                 // gulls and clouds live above this
  if (-b > min(.15, res.x)){ if (-b < res.x) res = vec3(-b, 0., 0.); }
  else { gulls(res, p); clouds(res, p); }
  if (gIce > .25) floes(res, p);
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

float lampsOn(){ return gNight*smoothstep(.43, .47, gAge); }
float beamOn(){ return smoothstep(.35, .85, max(gNight, .75*gStorm))*smoothstep(.29, .33, gAge); }
vec3 lampPos(int i){
  float a = SECT*(float(i) - 1.5);
  vec2 q = ISLE + LAMP_R*(cos(a)*D + sin(a)*T);
  return vec3(q.x, QUAY_Y + .245, q.y);
}
float windowOn(float id, float k){
  float hh = mod(gHour - 12., 24.), bed = 9.2 + 4.5*h11(id*5.1 + k*2.7 + 30.);
  float on = 1. - smoothstep(bed, bed + .25, hh) + smoothstep(17. + h11(id + k + 9.), 17.6 + h11(id + k + 9.), hh);
  return on*smoothstep(.35, .75, gNight);
}

vec3 landColor(vec3 p, vec3 n){
  float nz = noise(p.xz*9.)*.6 + noise(p.xz*31.)*.4, r = length(p.xz);
  if (r > SEA_R - .02 && n.y < .6){               // cut edge of the sea bed
    float y = p.y + .02*noise(vec2(atan(p.z, p.x)*12., 2.));
    float m = headland(toAB(p.xz)), k = p.y + .10*sin(atan(p.z, p.x)*5.);
    if (m > -.40) return mix(vec3(.17, .165, .17), vec3(.36, .33, .30), smoothstep(.3, .7, noise(vec2(k*21., k*3.))))*(.75 + .4*nz);   // the mountain, sliced
    return mix(vec3(.62, .50, .32), vec3(.34, .25, .17), smoothstep(-.455, -.475, y))*(.8 + .4*nz);
  }
  vec3 sand = vec3(.66, .56, .38)*(.8 + .35*nz);
  vec3 rock = mix(vec3(.20, .20, .21), vec3(.36, .34, .32), noise(vec2(p.y*38., p.x*7. + p.z*5.)))*(.7 + .5*nz);
  vec3 grass = mix(vec3(.22, .36, .10), vec3(.33, .30, .12), pulse(gS, .45, .62, .97, 1.05))*(.7 + .6*nz);
  vec2 g = p.xz*17., c = floor(g); float h = h21(c);
  float tuft = smoothstep(.36, .2, length(fract(g) - .3 - .4*vec2(h21(c + 5.), h21(c + 9.))));
  grass = mix(grass, vec3(.90, .68, .06), tuft*step(.55, h)*pulse(gS, .04, .12, .22, .32));   // gorse
  grass = mix(grass, vec3(.50, .20, .45), tuft*step(.25, h)*pulse(gS, .34, .44, .54, .64));   // heather
  vec3 col = mix(rock, grass, smoothstep(.66, .84, n.y + .15*(nz - .5))*smoothstep(.04, .11, p.y));
  float m = headland(toAB(p.xz));
  if (m > -.35 && m > terrain(p.xz) - .02){       // cliffs, then moor on the gentler shoulders, bare rock on top
    float lay = p.y + .05*sin(p.x*4. - p.z*3.);
    rock = mix(vec3(.19, .19, .21), vec3(.41, .38, .35), noise(vec2(lay*27., p.x*3. + p.z*2.)))*(.65 + .55*nz);
    col = mix(rock, grass*.85, smoothstep(.60, .76, n.y + .22*(nz - .5))*smoothstep(.07, .16, p.y)*smoothstep(.72, .42, p.y + .3*(nz - .5)));
    float cap = pulse(gS, .60, .78, 1.05, 1.28);  // the summit whitens first and clears last
    col = mix(col, vec3(.86, .90, .96), cap*smoothstep(.62, .80, p.y + .35*(n.y - .7) + .16*(nz - .5)));
  }
  col = mix(col, sand, smoothstep(-.12, -.30, p.y));
  return col*mix(.55, 1., smoothstep(.0, .035, p.y - gTide));   // the tide leaves a wet band
}

struct Surf { vec3 col, glow; float spec, gloss; };

Surf surface(vec4 hit, vec3 p, vec3 n){
  float m = hit.y, id = hit.z;
  Surf s = Surf(vec3(.5), vec3(0), .04, 12.);
  float snowy = 1.;
  if (m == M_LAND) s.col = landColor(p, n);
  else if (m == M_WALL){
    float h = mod(id + 2., 5.);
    s.col = id > 5. ? vec3(.80, .78, .72) : h < 1. ? vec3(.62, .10, .06) : h < 2. ? vec3(.80, .50, .09) : h < 3. ? vec3(.78, .76, .70) : h < 4. ? vec3(.10, .30, .40) : vec3(.58, .20, .08);
    vec2 i2 = p.xz - ISLE;
    vec4 f = quayFrame(p);
    vec3 b = id > 5. ? vec3(.09, .13, .12) : houseSize(id);
    vec3 q = id > 5. ? vec3(dot(i2, T) - .33, p.y - .25, dot(i2, D) - .02) : vec3(f.x, p.y - QUAY_Y, f.z - 1.);
    s.col *= .86 + .14*smoothstep(.1, .2, abs(fract(q.y*34.) - .5));                          // clapboard
    bool front = abs(q.z) > b.z - .008;
    float u = front ? q.x : q.z, wide = front ? b.x : b.z;
    s.col = mix(s.col, vec3(.85, .83, .77), smoothstep(.012, .008, wide - abs(u)));           // white corner boards
    float row = q.y > .19 ? 1. : 0.;
    vec2 w = vec2(abs(u) - wide*.52, q.y - (id > 5. ? .075 : row > .5 ? .245 : .105));
    float pane = max(abs(w.x) - .022, abs(w.y) - .030);
    bool up = id > 5. || houseUp(id) > .98;
    if (pane < .007 && up && b.y > (row > .5 ? .29 : .1)){
      bool bar = pane > 0. || min(abs(w.x), abs(w.y)) < .003;
      s.col = bar ? vec3(.85, .83, .77) : vec3(.05, .07, .09);
      if (!bar){ s.glow = vec3(1., .56, .20)*2.6*windowOn(id, sign(u) + 3.*row + (front ? 0. : 7.)); s.spec = .5; s.gloss = 60.; }
    }
    if (front && q.z > 0. && abs(q.x) < .024 && q.y < .095) s.col = vec3(.08, .13, .15);
  }
  else if (m == M_ROOF){
    s.col = h11(id + 31.) < .5 ? vec3(.40, .13, .08) : vec3(.15, .17, .20);
    s.col *= .78 + .3*smoothstep(.2, .5, abs(fract(p.y*40.) - .5)) + .14*noise(p.xz*60.);
  }
  else if (m == M_TOWER){
    float y = p.y - gLamp.y + 1.01, a = atan(p.z - ISLE.y, p.x - ISLE.x);
    s.col = mix(vec3(.82, .80, .75), vec3(.66, .07, .045), smoothstep(-.006, .006, .115 - abs(mod(y + .02, .46) - .23)));
    s.col *= .88 + .16*noise(vec2(a*6., p.y*22.));
    float c = cos(a - atan(D.y, D.x));
    if (c > .985 && abs(fract(y/.27) - .5) < .10) { s.col = vec3(.04, .05, .06); s.glow = vec3(1., .56, .2)*1.8*gNight; }
  }
  else if (m == M_LENS){ s.col = vec3(.55, .66, .66); s.glow = vec3(1., .82, .50)*3.5*beamOn(); s.spec = .8; s.gloss = 80.; }
  else if (m == M_STONE){
    if (id > .5) s.col = vec3(.34, .18, .13);
    else {
      vec2 i2 = p.xz - ISLE; float r = length(i2), a = atan(i2.y, i2.x);
      vec2 g = n.y > .5 ? vec2(r*17., a*18. + .5*mod(floor(r*17.), 2.)) : vec2(p.y*22., a*13. + .5*mod(floor(p.y*22.), 2.));
      vec2 f = abs(fract(g) - .5);
      s.col = vec3(.40, .38, .35)*(.72 + .45*h21(floor(g)))*(1. - .45*smoothstep(.40, .49, max(f.x, f.y)));
      s.col *= mix(.5, 1., smoothstep(-.01, .035, p.y - gTide));
    }
  }
  else if (m == M_WOOD) s.col = vec3(.30, .20, .125)*(.7 + .6*noise(p.xz*vec2(40., 38.)));
  else if (m == M_BULB){ s.col = vec3(.85, .80, .70); s.glow = vec3(1., .66, .30)*3.2*lampsOn(); }
  else if (m == M_METAL) s.col = id > .5 ? vec3(.50, .055, .04) : vec3(.07, .08, .08);
  else if (m == M_PLINTH){
    float a = atan(p.z, p.x), brass = smoothstep(.022, .018, abs(p.y + .60))*step(3.2, length(p.xz));
    s.col = mix(vec3(.075, .050, .040)*(.65 + .7*noise(vec2(a*5., p.y*60.))), vec3(.62, .40, .14), brass);
    s.spec = mix(.25, .9, brass); s.gloss = 40.; snowy = 0.;
  }
  else if (m == M_HULL){
    int i = int(mod(id, 10.));
    float y = p.y - gBoat[i].z;
    s.col = id >= 10. ? vec3(.82, .80, .74) : i == 0 ? vec3(.07, .16, .30) : i == 1 ? vec3(.62, .10, .06) : i == 2 ? vec3(.10, .34, .30) : vec3(.72, .69, .60);
    if (id < 10.){ if (n.y > .7) s.col = vec3(.46, .30, .17); else if (y > .036) s.col = vec3(.85, .82, .74); }
    else if (y > .080 && y < .115 && n.y < .5) s.col = vec3(.05, .07, .09);
    s.spec = .2; s.gloss = 30.;
  }
  else if (m == M_SAIL) s.col = id < 1. ? vec3(.86, .82, .72) : vec3(.70, .20, .09);
  else if (m == M_WHALE){
    s.col = mix(vec3(.62, .64, .64), vec3(.075, .11, .15), smoothstep(-.45, .0, n.y + .2*noise(p.xz*30.)));
    s.spec = .6; s.gloss = 50.; snowy = 0.;
  }
  else if (m == M_GULL){ s.col = vec3(.86); snowy = 0.; }
  else if (m == M_CLOUD){ s.col = mix(vec3(.92), vec3(.27, .30, .35), max(gStorm, .5*gRain)); snowy = 0.; }
  else if (m == M_ICE){ s.col = mix(vec3(.42, .68, .76), vec3(.88, .93, .96), smoothstep(.3, .9, n.y)); s.spec = .25; s.gloss = 40.; snowy = 0.; }
  else if (m == M_SEAL){ s.col = vec3(.20, .17, .15)*(.7 + .6*noise(p.xz*70.)); s.spec = .4; s.gloss = 25.; snowy = 0.; }

  float patchy = noise(p.xz*6. + 3.)*.7 + noise(p.xz*21.)*.3;
  float M = snowy*smoothstep(.35, .80, n.y)*smoothstep(0., .35, gSnow*1.35 - patchy)*smoothstep(.02, .07, p.y - gTide);
  s.col = mix(s.col, vec3(.86, .90, .96), M);
  return s;
}

vec3 skyLight(){ return mix(vec3(.40, .50, .62), vec3(.075, .10, .20), gNight) + gAurora*vec3(.01, .10, .06); }

const float GHOST_X = 1.24;                      // her course, between the piers and the skerry
vec3 ghostAt(){ vec2 w = GHOST_X*D + gGhost.x*T; return vec3(w.x, gTide + .006*sin(gT*.8), w.y); }

// Local lights: quay lamps and the sweeping beam. No shadow rays.
vec3 localLight(vec3 p, vec3 n){
  vec3 lit = vec3(0);
  float on = lampsOn();
  if (on > 0.) for (int i = 0; i < 4; i++){
    vec3 d = lampPos(i) - p; float q = dot(d, d);
    lit += vec3(1., .54, .22)*on*.065*(.25 + .75*max(dot(n, d)*inversesqrt(q), 0.))/(q + .025);
  }
  on = beamOn();
  if (on > 0.){
    vec3 d = p - gLamp; float r = length(d.xz);
    float off = abs(dot(d.xz, vec2(-gBeam.y, gBeam.x)))/(r + .05);        // both arms of the beam
    lit += vec3(1., .86, .58)*on*1.1*exp(-off*off*130.)*smoothstep(.35, .9, r)*exp(-.28*r)*(.4 + .6*max(dot(n, normalize(-d)), 0.));
  }
  if (gGhost.y > .01){
    vec3 d = ghostAt() + vec3(0, .15, 0) - p;
    lit += vec3(.22, .90, .62)*gGhost.y*.030/(dot(d, d) + .05);
  }
  return lit;
}

// The ghost ship is not in map(): she is marched on her own and blended over the finished
// picture, so she casts no shadow, stops no ray, and the sea shows through her.
float ghostShip(vec3 q){                         // z along the hull, y up from the water
  const float L = .36, W = .085, R = (L*L + W*W)/(2.*W);
  float sheer = .15*q.z*q.z;
  float d = max(length(vec2(abs(q.x) + R - W, q.z)) - R, abs(q.y - .045 - sheer) - .060 - sheer);
  d = min(d, sdBox(q - vec3(0, .150, -.24), vec3(.048, .045, .065)));
  d = min(d, sdCapsule(q, vec3(0, .11, .28), vec3(0, .20, .46), .007, .004));
  for (int i = 0; i < 3; i++){
    float f = float(i), z = .185*(f - 1.) + .02, tall = i == 1 ? 1. : .84;
    d = min(d, sdCapsule(q, vec3(0, .08, z), vec3(0, .08 + .43*tall, z), .007, .004));
    for (int j = 0; j < 2; j++){
      vec2 y = mat2(.60, .80, -.80, .60)*vec2(q.x, q.z - z);               // yards braced round to the wind
      float hw = (.105 - .028*float(j))*tall, u = clamp(y.x/hw, -1., 1.);
      vec3 c = vec3(y.x, q.y - (.215 + .155*float(j))*tall - .008*sin(y.x*70. + f*2. + float(j)), y.y - .035*(1. - u*u));
      d = min(d, sdBox(c, vec3(hw, .062*tall, .002)) - .002);
    }
  }
  return d*.72;
}
vec4 ghost(vec3 ro, vec3 rd, float tHit, out float t){                  // light, cover
  vec3 o = ro - ghostAt(), c = o - vec3(0, .24, 0);
  float b = dot(c, rd), D2 = b*b - dot(c, c) + .30;
  t = 1e5;
  if (D2 < 0.) return vec4(0);
  D2 = sqrt(D2);
  float s = max(-b - D2, 0.), end = min(-b + D2, tHit), near = 1.;
  // Into her own frame: x across, z along her course.
  o = vec3(dot(o.xz, D), o.y, dot(o.xz, T)); vec3 v = vec3(dot(rd.xz, D), rd.y, dot(rd.xz, T));
  bool found = false;
  for (int i = 0; i < 48 && s < end; i++){
    float d = ghostShip(o + v*s); near = min(near, d);
    if (d < .0012){ found = true; break; }
    s += max(d, .0025);
  }
  vec3 pale = vec3(.26, .86, .60);
  vec4 g = vec4(pale*.16*exp(-near*38.), 0.);
  if (found){
    t = s;
    vec3 q = o + v*s, n = vec3(0); vec2 e = vec2(.0025, 0);
    n = normalize(vec3(ghostShip(q + e.xyy) - ghostShip(q - e.xyy), ghostShip(q + e.yxy) - ghostShip(q - e.yxy), ghostShip(q + e.yyx) - ghostShip(q - e.yyx)) + 1e-6);
    float rim = pow(1. - abs(dot(n, v)), 1.5), worn = noise(q.xy*vec2(34., 26.) + q.z*9.);
    g.rgb += pale*(.13 + .55*rim)*(.55 + .7*worn);
    g.a = (.30 + .45*rim + .25*smoothstep(.35, .7, worn))*smoothstep(-.01, .06, q.y);
  }
  vec3 l = vec3(0, .235, -.31) - o; float k = dot(l, v);                  // the lantern at her stern
  if (k > 0. && k < tHit) g.rgb += vec3(.45, 1., .62)*.0011/(dot(l, l) - k*k + .0012);
  return g;
}

vec3 fog(vec3 col, vec3 ro, vec3 rd, float tHit, float jitter){
  float y0 = (gTide - ro.y)/rd.y, y1 = (gTide + .42 - ro.y)/rd.y, t0 = max(min(y0, y1), 0.), t1 = min(max(y0, y1), tHit), a = 0.;
  if (t1 <= t0) return col;
  float dt = (t1 - t0)/6.; vec3 glow = vec3(0);
  for (int i = 0; i < 6; i++){
    vec3 p = ro + rd*(t0 + dt*(float(i) + jitter)); vec2 q = toAB(p.xz);
    float n = noise(q*vec2(1.7, .8) + vec2(p.y*2., gT*.05))*.65 + noise(q*vec2(4.6, 2.2) - vec2(p.y*4., gT*.09))*.35;
    float k = smoothstep(.18, .80, n)*smoothstep(.42, .02, p.y - gTide)*smoothstep(3.08, 2.75, length(p.xz));
    a += k; glow += k*localLight(p, vec3(0, 1, 0));
  }
  glow /= max(a, 1e-4);
  a = 1. - exp(-a*dt*1.3*gFog);
  return mix(col, (skyLight()*1.25 + gLCol*.42 + glow*.45)*vec3(.93, .97, 1.), a*.80);
}

vec3 shadeSolid(vec3 rd, vec4 hit, vec3 p, vec3 n){
  Surf s = surface(hit, p, n);
  bool cloud = hit.y == M_CLOUD;
  float ndl = dot(n, gL); ndl = cloud ? .5 + .5*ndl : max(ndl, 0.);
  float sh = cloud ? 1. : ndl > 0. && dot(gLCol, vec3(1)) > .01 ? shadow(p + n*.006, gL) : 0.;
  float ao = cloud ? .75 + .25*n.y : occlusion(p, n);
  if (hit.y == M_SAIL) ndl = max(ndl, .35);                               // cloth lets light through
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
  if (top && gGhost.y > .01){ float far2; col += ghost(p, reflect(rd, n), 1e3, far2).rgb*gGhost.y*(.22 + fr); }
  if (top && gAurora > 0.) col += .10*backdrop(reflect(rd, n))*gAurora;
  vec3 hv = normalize(gL - rd);
  col += gLCol*sh*(1.1*pow(max(dot(n, hv), 0.), 220.) + .06*pow(max(dot(n, hv), 0.), 24.));

  if (top){
    // Foam is just "solid geometry is close": shore, piers, hulls and whale all get it.
    float nz = noise(p.xz*13. + vec2(gT*.35, -gT*.2))*.6 + noise(p.xz*31. - gT*.3)*.4;
    vec3 solid = map(p);                         // material 0 is a bound, not a surface
    float foam = solid.y > 0. ? smoothstep(.055, .012, solid.x + .05*(nz - .35))*.75 : 0.;
    foam += gStorm*smoothstep(.45, .95, (level - gTide)/max(gSwell, 1e-4))*smoothstep(.45, .65, nz);
    foam += .55*gIce*smoothstep(.50, .62, nz);                            // slush between the floes
    col = mix(col, vec3(.85, .90, .92)*(sun + amb + localLight(p, vec3(0, 1, 0))), min(foam, 1.)*.85);
  }
  return col;
}

vec3 table(vec3 p, vec3 rd, float t){
  float r = length(p.xz), plank = floor(p.x*.55), g = noise(vec2(p.x*9., p.z*.7 + plank*7.))*.6 + noise(vec2(p.x*34., p.z*1.6))*.4;
  vec3 c = mix(vec3(.115, .125, .130), vec3(.27, .28, .275), g)*(.85 + .3*h11(plank + 40.));   // driftwood
  c *= .55 + .45*smoothstep(0., .018, .5 - abs(fract(p.x*.55) - .5));
  float sh = r < 9. ? shadow(p + vec3(0, .002, 0), gL) : 1.;
  float ao = 1. - .7*exp(-3.2*max(r - 3.28, 0.));
  vec3 col = c*(gLCol*max(gL.y, 0.)*sh + skyLight()*ao + localLight(p, vec3(0, 1, 0))*smoothstep(3.2, 3.8, r));
  return mix(backdrop(normalize(vec3(rd.x, -.10, rd.z))), col, exp(-.0009*t*t)*smoothstep(26., 9., r));
}

// ---- Air: snow, rain, beam, aurora -----------------------------------------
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

// Light scattered out of the beam, from the closest approach of two lines.
float beamGlow(vec3 ro, vec3 rd, float tHit){
  vec3 b = vec3(gBeam.x, 0., gBeam.y), w = ro - gLamp;
  float k = dot(rd, b), den = max(1. - k*k, .02), e = dot(rd, w), f = dot(b, w);
  float t = (k*f - e)/den, u = f + t*k;
  if (t < 0. || t > tHit) return 0.;
  float x = abs(u), wd = .022 + .075*x, d = length(w + rd*t - b*u);
  return exp(-d*d/(wd*wd))*exp(-.42*x)*.028/wd/sqrt(den)*smoothstep(0., .07, x);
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
    vec3 q = vec3(r*cos(g), wet ? mix(-.1, .1, a.z) : mix(-.4, 2.0, a.z), r*sin(g));
    if ((!wet && q.y < terrain(q.xz) + snowDepth(q.xz) + .02 && headland(toAB(q.xz)) < 0.) || map(q).x > 0.) continue;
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
vec3 cameraTarget(float dist){ return vec3(0, .12, 0); }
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

  if (gGhost.y > .01 && lim.y > lim.x){
    float tg; vec4 g = ghost(ro, rd, tHit, tg);
    col = mix(col, vec3(0), g.a*gGhost.y*.75) + g.rgb*gGhost.y;
    if (g.a*gGhost.y > .3) tHit = tg;
  }
  if (gAurora > 0. && lim.y > lim.x) col += aurora(ro, rd, lim, tHit, h21(frag))*gAurora;
  float on = beamOn();
  if (on > 0.){
    col += vec3(1., .84, .55)*on*beamGlow(ro, rd, tHit)*(1. + .8*max(gRain, gFall));
    vec3 d = gLamp - ro; float t = dot(d, rd);
    if (t < tHit + .1) col += vec3(1., .80, .48)*on*.004/(dot(d, d) - t*t + .006);
  }
  if (gFog > .01 && lim.y > lim.x) col = fog(col, ro, rd, tHit, h21(frag));
  col = weather(col, ro, rd, right, up, f, REACH(ro, cam.z), lim, tHit);
  on = lampsOn();
  if (on > 0.) for (int i = 0; i < 4; i++){
    vec3 d = lampPos(i) - ro; float t = dot(d, rd);
    if (t < tHit + .04) col += vec3(1., .50, .18)*on*.0006/(dot(d, d) - t*t + .003);
  }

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
