// Dioramarch: a tabletop village as one 4D signed distance field, f(x, y, z, t).
//
// Shadertoy: paste this whole file into the Image tab. Drag to orbit.
// WebGL2 host (index.html): prepends uniforms and defines DIORAMARCH_HOST.
//
// The year starts on 1 March, so season s = 0 is the first day of spring:
//   0.00 spring   0.25 summer   0.50 autumn   0.75 winter
// Units: the island is 3.1 in radius, a house is about 0.7 tall.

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

#define MAX_STEPS   110
#define SHADOW_STEPS 30
#define STEP_SCALE  0.95    // each primitive is already conservative; this is slack

// ---- Material IDs ----------------------------------------------------------
#define M_GROUND  1.
#define M_WATER   2.
#define M_WALL    3.
#define M_ROOF    4.
#define M_BARK    5.
#define M_LEAF    6.
#define M_PINE    7.
#define M_CITIZEN 8.
#define M_BULB    9.
#define M_METAL  10.
#define M_PLINTH 11.
#define M_LITTER 12.
#define M_STALL  13.
#define M_FAIRY  14.
#define M_BALLOON 15.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_HOUSE    1.
#define O_TREE     2.
#define O_OLD_TREE 3.
#define O_VILLAGER 4.
#define O_LEAF     5.
#define O_LAMP     6.
#define O_STALL    7.
#define O_BALLOON  8.

// ---- Layout ----------------------------------------------------------------
const float ISLAND_R = 3.1;
const float TABLE_Y  = -0.78;
const float BOUND_R  = 3.35;     // everything marched fits in this cylinder
const float BOUND_Y  = 1.85;
const float ROAD_R   = 1.35;
const float HOUSE_R  = 1.97;
const float TREE_R   = 2.68;
const float HOUSES   = 8.;
const float TREES    = 14.;
const float POND_ID  = 5.;       // the house sector that holds the pond
const float HOUSE_GAP = 0.12;    // least distance from any house to its sector wall
const float TREE_GAP  = 0.11;
const float LAMP_R   = 1.62;
const vec2  POND     = vec2(-0.7654, -1.8478);  // radius 2 at the middle of sector 5

// ---- Small tools -----------------------------------------------------------
float h11(float n){ n = fract(n*.1031); n *= n + 33.33; n *= n + n; return fract(n); }
float h21(vec2 p){ vec3 q = fract(vec3(p.xyx)*.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y)*q.z); }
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
float gT, gAge, gS, gHour;                      // seconds, years, season, hour
float gAutumn, gBloom, gSnow, gFall, gStorm, gShed, gNight, gWind;
vec3  gL, gLCol;                                // key light (sun or moon)
float gMarket, gFest;                           // winter market, balloon festival
float gHeroLeaf, gLeaves;                       // gLeaves: 1 on primary rays only
vec3  gBr[5], gTw[5], gTop, gFork;              // hero tree joints
vec4  gAg[8];                                   // citizens: x, z, scale, stride
vec2  gAd[8];                                   // citizens: heading

float leafEnv(float s){ return pulse(s, .03, .15, .62, .76); }
float houseStart(float id){ return .07 + .065*mod(id*3., HOUSES); }
float buildWalls(float id){ return smoothstep(0., .07, gAge - houseStart(id)); }
float buildRoof(float id){ return smoothstep(.06, .12, gAge - houseStart(id)); }
vec2  houseJit(float id){ return vec2(h11(id + 3.7) - .5, h11(id + 9.1) - .5)*vec2(.10, .10); } // tangential, radial

// Where citizen i is, in closed form. Out in the morning, one lap of the ring
// road with stops, home at night. A storm winds the same path back home.
vec2 citizenPos(float i, float hour, float t, out float stride){
  float h = h11(i*7.3 + 1.), k = h11(i*3.1 + 5.);
  float u = clamp((hour - 6.2 - 2.*h)/(10. + 2.5*k), 0., 1.);
  float x = clamp((u - .06)/.88, 0., 1.)*4.;
  float lap = min((floor(x) + smoothstep(.3, 1., fract(x)))/4., 1.);
  float road = smoothstep(0., .06, u)*(1. - smoothstep(.94, 1., u));
  float way = mod(i, 2.)*2. - 1.;
  float a = way*TAU*lap + .10*sin(t*.55 + i*2.)*smoothstep(.06, .2, u)*(1. - smoothstep(.8, .94, u));
  // Shorter way round once past halfway, so a storm never forces a whole lap.
  float back = way*TAU*smoothstep(.35, .65, lap);
  a = mix(a, back, smoothstep(0., .7, gStorm));
  road *= 1. - smoothstep(.7, 1., gStorm);
  a += (i + .5)*TAU/HOUSES + houseJit(i).x/HOUSE_R;
  float r = mix(HOUSE_R, ROAD_R + way*.07, road);
  stride = (a*ROAD_R + r)*TAU/.17;                       // gait follows distance walked: no sliding feet
  return r*vec2(cos(a), sin(a));
}

void setClock(float t, float age, float day){
  gT = t; gAge = age; gS = fract(age); gHour = fract(day)*24.;
  float s = gS;
  gAutumn = pulse(s, .44, .60, .97, 1.04);
  gBloom  = pulse(s, .07, .15, .18, .27);
  gSnow   = pulse(s, .74, .85, .94, 1.05);
  gFall   = pulse(s, .73, .77, .90, .95);
  gStorm  = pulse(s, .790, .815, .835, .860) + pulse(s, .875, .895, .905, .930);
  gShed   = pulse(s, .53, .60, .69, .75);
  gMarket = pulse(s, .755, .785, .930, .965)*smoothstep(.68, .72, age);
  gFest   = pulse(s, .300, .345, .450, .490)*smoothstep(1., 1.1, age);
  gWind   = .7 + .5*gAutumn + 1.3*gStorm;

  // Day length follows the season: longest around 21 June (s = 0.31).
  float len = 12. + 3.5*cos(TAU*(s - .31)), rise = 12. - .5*len, set = 12. + .5*len;
  bool isDay = gHour > rise && gHour < set;
  float a = isDay ? (gHour - rise)/len*PI : mod(gHour - set, 24.)/(24. - len)*PI;
  float up = sin(a), e = isDay ? up : -up;
  gNight = 1. - smoothstep(-.2, .22, e);
  // One key light. Both sun and moon fade to zero at the hand-over, so it cannot pop.
  gL = normalize(vec3(cos(a), .12 + up*(isDay ? .95 + .25*cos(TAU*(s - .31)) : .9), .62));
  gLCol = isDay ? mix(vec3(1., .42, .16), vec3(1., .92, .78), smoothstep(.05, .6, up))*1.95*smoothstep(0., .22, up)
                : vec3(.30, .42, .75)*.62*smoothstep(0., .25, up);
  gLCol *= 1. - .55*max(gStorm, .5*gFall);

  gHeroLeaf = leafEnv(s);
  float grow = mix(.82, 1., smoothstep(0., 2., age));
  gFork = vec3(.02, .62, 0.)*grow;
  float sway = .022*gWind;
  for (int i = 0; i < 5; i++){
    float f = float(i), g = f*TAU/5. + .4, w = sin(t*1.5 + f*1.7)*sway, v = cos(t*1.1 + f*2.3)*sway;
    vec3 d = vec3(cos(g), 0., sin(g));
    gBr[i] = (gFork + d*.32 + vec3(w, .24 + .08*h11(f), v)*vec3(.5, 1., .5));
    gTw[i] = gBr[i] + (d*.18 + vec3(-d.z, 0, d.x)*.10 + vec3(w, .20 + .10*h11(f + 8.), v))*grow;
  }
  gTop = gFork + vec3(sin(t*1.3)*sway, .68*grow, cos(t*.9)*sway);

  for (int i = 0; i < 8; i++){
    float f = float(i), stride, unused;
    vec2 p = citizenPos(f, gHour, t, stride), q = citizenPos(f, gHour + .03, t + .06, unused);
    vec2 inward = -normalize(p);
    gAg[i] = vec4(p, f == POND_ID ? 0. : buildRoof(f), stride);
    gAd[i] = normalize((q - p)*40. + inward*.12 + vec2(1e-5, 0.));   // turns through "face the tree"
  }
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
// The host runs setClock in a vertex shader, captures these rows in a buffer, and
// every pass reads them back. Add a clock global here when you add one above.
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i == 0) return vec4(gT, gAge, gS, gHour);
  if (i == 1) return vec4(gAutumn, gBloom, gSnow, gFall);
  if (i == 2) return vec4(gStorm, gShed, gNight, gWind);
  if (i == 3) return vec4(gL, gHeroLeaf);
  if (i == 4) return vec4(gLCol, 0.);
  if (i == 5) return vec4(gTop, gMarket);
  if (i == 6) return vec4(gFork, gFest);
  if (i == 7) return vec4(gBr[0], 0.);
  if (i == 8) return vec4(gBr[1], 0.);
  if (i == 9) return vec4(gBr[2], 0.);
  if (i == 10) return vec4(gBr[3], 0.);
  if (i == 11) return vec4(gBr[4], 0.);
  if (i == 12) return vec4(gTw[0], 0.);
  if (i == 13) return vec4(gTw[1], 0.);
  if (i == 14) return vec4(gTw[2], 0.);
  if (i == 15) return vec4(gTw[3], 0.);
  if (i == 16) return vec4(gTw[4], 0.);
  if (i == 17) return vec4(gAg[0]);
  if (i == 18) return vec4(gAg[1]);
  if (i == 19) return vec4(gAg[2]);
  if (i == 20) return vec4(gAg[3]);
  if (i == 21) return vec4(gAg[4]);
  if (i == 22) return vec4(gAg[5]);
  if (i == 23) return vec4(gAg[6]);
  if (i == 24) return vec4(gAg[7]);
  if (i == 25) return vec4(gAd[0], gAd[1]);
  if (i == 26) return vec4(gAd[2], gAd[3]);
  if (i == 27) return vec4(gAd[4], gAd[5]);
  if (i == 28) return vec4(gAd[6], gAd[7]);
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gT = uClockRow[0].x; gAge = uClockRow[0].y; gS = uClockRow[0].z; gHour = uClockRow[0].w;
  gAutumn = uClockRow[1].x; gBloom = uClockRow[1].y; gSnow = uClockRow[1].z; gFall = uClockRow[1].w;
  gStorm = uClockRow[2].x; gShed = uClockRow[2].y; gNight = uClockRow[2].z; gWind = uClockRow[2].w;
  gL = uClockRow[3].xyz; gHeroLeaf = uClockRow[3].w;
  gLCol = uClockRow[4].xyz;
  gTop = uClockRow[5].xyz; gMarket = uClockRow[5].w;
  gFork = uClockRow[6].xyz; gFest = uClockRow[6].w;
  gBr[0] = uClockRow[7].xyz;
  gBr[1] = uClockRow[8].xyz;
  gBr[2] = uClockRow[9].xyz;
  gBr[3] = uClockRow[10].xyz;
  gBr[4] = uClockRow[11].xyz;
  gTw[0] = uClockRow[12].xyz;
  gTw[1] = uClockRow[13].xyz;
  gTw[2] = uClockRow[14].xyz;
  gTw[3] = uClockRow[15].xyz;
  gTw[4] = uClockRow[16].xyz;
  gAg[0] = uClockRow[17];
  gAg[1] = uClockRow[18];
  gAg[2] = uClockRow[19];
  gAg[3] = uClockRow[20];
  gAg[4] = uClockRow[21];
  gAg[5] = uClockRow[22];
  gAg[6] = uClockRow[23];
  gAg[7] = uClockRow[24];
  gAd[0] = uClockRow[25].xy; gAd[1] = uClockRow[25].zw;
  gAd[2] = uClockRow[26].xy; gAd[3] = uClockRow[26].zw;
  gAd[4] = uClockRow[27].xy; gAd[5] = uClockRow[27].zw;
  gAd[6] = uClockRow[28].xy; gAd[7] = uClockRow[28].zw;
}
#endif
#endif

// ---- Terrain ---------------------------------------------------------------
float pondDist(vec2 p){ return length(p - POND) - .40; }
float terrain(vec2 p){
  float pd = pondDist(p);
  float h = .040*sin(1.7*p.x + .6)*cos(1.9*p.y)*smoothstep(-.1, .7, pd);
  return h - .075*(1. - smoothstep(-.18, .12, pd));
}
float snowDepth(vec2 p){
  float road = 1. - smoothstep(.10, .26, abs(length(p) - ROAD_R));
  return gSnow*(.045 + .012*sin(p.x*4.1)*sin(p.y*3.7))*(1. - .6*road);
}

// ---- The village -----------------------------------------------------------
// Polar domain repetition. Only this sector's own occupant is evaluated, and the
// result is clamped by (distance to the sector wall + the gap every occupant
// keeps from its wall). That is a true lower bound on the neighbour's distance,
// so the ray never skips into the next house.
vec3 sector(vec2 p, float r, float n, float off){   // -> radial, tangential, id
  float w = TAU/n, a = atan(p.y, p.x) + off, k = floor(a/w), l = a - (k + .5)*w;
  return vec3(r*cos(l), r*sin(l), mod(k, n));
}

// House-local frame: x along the street, y up, z away from the plaza.
vec3 houseFrame(vec3 p, vec3 sc){ vec2 j = houseJit(sc.z); return vec3(sc.y - j.x, p.y, sc.x - HOUSE_R - j.y); }
vec3 houseSize(float id){ return vec3(.27 + .05*h11(id + 1.3), .36 + .10*h11(id + 5.9), .22); }

void house(inout vec3 res, vec3 q, float id){
  own(res, O_HOUSE, id);
  float bw = buildWalls(id), br = buildRoof(id);
  vec3 b = houseSize(id);
  float top = mix(-.12, b.y, bw);                        // walls rise out of the soil
  float d = sdBox(q - vec3(0, .5*(top - .14), 0), vec3(b.x, .5*(top + .14), b.z) - .006) - .006;
  if (d < res.x) res = vec3(d, M_WALL, id);
  if (br <= 0.) return;
  bool gable = h11(id + 2.2) > .5;                       // gable end faces the plaza
  vec2 c = gable ? q.xz : q.zx, hb = gable ? b.xz : b.zx;
  float A = hb.x + mix(-.01, .055, br), H = mix(.002, .27, br), snow = .042*gSnow*br;
  vec2 n = normalize(vec2(H, A));
  float y = q.y - top + .012;
  d = max(dot(vec2(abs(c.x), y - H - snow), n), max(abs(c.y) - hb.y - mix(-.01, .05, br), -y)) - .006;
  if (d < res.x) res = vec3(d, M_ROOF, id);
  d = sdBox(q - vec3(b.x*.45, top + .20*br, .07), vec3(.035, .13*br, .035));
  if (d < res.x) res = vec3(d, M_WALL, id + 20.);
}

float leafBump(vec3 p){ return sin(20.*p.x)*sin(20.*p.y)*sin(20.*p.z); }   // |gradient| <= 20

void ringTree(inout vec3 res, vec3 q, float id){
  own(res, O_TREE, id);
  float h = h11(id + 11.3), k = h11(id + 4.9);
  float size = mix(.38, 1., smoothstep(-.3*h, 2.3, gAge));
  float sway = .020*gWind*sin(gT*1.7 + id*1.9);
  if (k > .55){                                          // evergreen
    float H = (.70 + .2*h)*size, R = .235*size, y = q.y - .10*size;
    float d = sdCapsule(q, vec3(0, -.05, 0), vec3(0, .16*size, 0), .032*size, .032*size);
    if (d < res.x) res = vec3(d, M_BARK, id);
    vec2 n = normalize(vec2(H, R));
    float l = length(q.xz - vec2(sway, 0.)*clamp(y/H, 0., 1.));
    d = max(dot(vec2(l, y - H), n) + .014*sin(q.y*30./size), -y)/1.55 - .004;
    if (d < res.x) res = vec3(d, M_PINE, id);
    return;
  }
  vec3 tip = vec3(sway, .44*size, sway*.6);
  float d = sdCapsule(q, vec3(0, -.05, 0), tip, .036*size, .022*size);
  d = smin(d, sdCapsule(q, tip*.6, tip + vec3(.13, .10, .05)*size, .018*size, .009*size), .02);
  d = smin(d, sdCapsule(q, tip*.75, tip + vec3(-.10, .14, -.07)*size, .016*size, .008*size), .02);
  if (d < res.x) res = vec3(d, M_BARK, id);
  float leaf = leafEnv(gS + .03*(h - .5));
  if (leaf <= 0.) return;
  vec3 c = q - tip - vec3(0, .10*size, 0);
  // Radius starts negative, so a bud grows from nothing instead of popping in.
  float R = mix(-.05, .20*size, leaf);
  d = smin(length(c) - R, length(c - vec3(.07, .09, -.03)*size) - R*.75, .06);
  d = (d + .018*leaf*leafBump(c))/1.37;
  if (d < res.x) res = vec3(d, M_LEAF, id + 1.);
}

void heroTree(inout vec3 res, vec3 p){
  own(res, O_OLD_TREE, 0.);
  float d = sdCapsule(p, vec3(0, -.06, 0), gFork, .125, .075);
  d = smin(d, sdCapsule(p, gFork, gTop, .06, .018), .05);
  float leaf = gHeroLeaf, R = mix(-.10, .33, sqrt(leaf));
  float c = length(p - gTop) - R;
  for (int i = 0; i < 5; i++){
    d = smin(d, sdCapsule(p, gFork*.92, gBr[i], .048, .028), .05);
    d = smin(d, sdCapsule(p, gBr[i], gTw[i], .026, .010), .03);
    c = smin(c, length(p - gTw[i]) - R, .17);
  }
  if (d < res.x) res = vec3(d, M_BARK, 50.);
  if (leaf <= 0.) return;
  float amp = mix(.055, .022, leaf);                     // a thinning crown turns ragged
  c = (c + amp*leafBump(p - .3*gTop))/(1. + 20.*amp);
  if (c < res.x) res = vec3(c, M_LEAF, 0.);
}

void citizens(inout vec3 res, vec3 p){
  for (int i = 0; i < 8; i++){ own(res, O_VILLAGER, float(i));
    vec4 a = gAg[i];
    float s = a.z;
    if (s < .01) continue;
    vec3 q = p - vec3(a.x, 0., a.y);
    float b = length(q - vec3(0, .10, 0)) - .19;         // bounding sphere first
    if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    q.y -= terrain(a.xy) + .5*snowDepth(a.xy);
    q /= s;
    q = vec3(dot(q.xz, vec2(-gAd[i].y, gAd[i].x)), q.y, dot(q.xz, gAd[i]));   // z = forward
    float st = sin(a.w), id = float(i);
    q.y -= .006*abs(cos(a.w));
    float d = sdCapsule(q, vec3(0, .085, 0), vec3(0, .125, 0), .030, .022);
    float legs = min(sdCapsule(q, vec3(.013, .07, 0), vec3(.013, .010, .030*st), .011, .010),
                     sdCapsule(q, vec3(-.013, .07, 0), vec3(-.013, .010, -.030*st), .011, .010));
    d = min(d, legs)*s;
    if (d < res.x) res = vec3(d, M_CITIZEN, id);
    d = (length(q - vec3(0, .172, .003)) - .023)*s;
    if (d < res.x) res = vec3(d, M_CITIZEN, id + 10.);
  }
}

void fallingLeaves(inout vec3 res, vec3 p, float r){
  float b = length(max(vec2(r - 1.05, p.y - 1.25), 0.));
  if (b > min(.12, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  const float C = .40;
  vec2 c = floor(p.xz/C);
  float h = h21(c + 7.), Y = p.y + gT*(.16 + .10*h) + h*9.;
  vec3 id = vec3(c, floor(Y/C)), q = vec3(p.xz - (c + .5)*C, Y - (id.z + .5)*C).xzy; own(res, O_LEAF, id.x + 57.*id.y + 3249.*id.z);
  vec3 w = .5*C - abs(q);
  float wall = min(w.x, min(w.y, w.z)) + .09;            // same trick, on a grid
  vec3 rnd = h33(id + 3.);
  float on = smoothstep(rnd.x*.7, rnd.x*.7 + .3, gShed)*step(length((c + .5)*C), .85);
  if (on > 0.){
    q -= (rnd - .5)*.08 + .02*vec3(sin(gT*2. + rnd.x*TAU), 0, cos(gT*1.7 + rnd.y*TAU));
    float a = gT*2.2 + rnd.z*TAU, k = a*.7;
    q.xy = mat2(cos(a), -sin(a), sin(a), cos(a))*q.xy;
    q.yz = mat2(cos(k), -sin(k), sin(k), cos(k))*q.yz;
    float d = sdBox(q, vec3(.018, .001, .012)*on) - .003*on;
    if (d < res.x) res = vec3(d, M_LITTER, rnd.y);
  }
  if (wall < res.x) res = vec3(wall, 0., 0.);
}

// Winter market: six stalls between the old tree and the ring road, open to the road.
const float STALL_R = .82;
vec3 stallSector(vec2 p, float r){ return sector(p, r, 6., .3); }
void market(inout vec3 res, vec3 p, float r){
  if (gMarket < .02) return;
  float b = ringBound(r, p.y, STALL_R, .16, .40);
  if (b > min(.12, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  vec3 sc = stallSector(p.xz, r);
  float wall = r*sin(PI/6. - abs(atan(sc.y, sc.x))) + .20;
  if (wall < res.x) res = vec3(wall, 0., 0.);
  own(res, O_STALL, sc.z); float g = gMarket; vec3 q = vec3(sc.y, p.y, sc.x - STALL_R)/g;             // z faces the road
  float d = sdBox(q - vec3(0, .040, 0), vec3(.120, .070, .045));
  d = min(d, sdCapsule(vec3(abs(q.x), q.y, abs(q.z)), vec3(.118, -.03, .065), vec3(.118, .25, .065), .006, .006))*g;
  if (d < res.x) res = vec3(d, M_STALL, sc.z + 10.);
  d = sdBox(vec3(q.x, q.y - .27 + .35*q.z, q.z), vec3(.140, .004, .100))*.93*g - .002*g;
  if (d < res.x) res = vec3(d, M_STALL, sc.z);
  float k = clamp(floor(q.x/.040 + .5), -2., 2.);
  d = (length(q - vec3(.040*k, .122, .015)) - .016)*g;
  if (d < res.x) res = vec3(d, M_STALL, sc.z + 20. + .1*(k + 2.));
  k = clamp(floor(q.x/.054 + .5), -2., 2.);
  d = (length(q - vec3(.054*k, .222, .106)) - .0085)*g;
  if (d < res.x) res = vec3(d, M_FAIRY, 0.);
}

// Balloon festival: five balloons drift round the island, above every roof and tree.
vec3 balloonFrame(vec3 p, float r, out vec3 sc){
  sc = sector(p.xz, r, 5., gT*.045);
  float h = h11(sc.z + 17.3);
  return vec3(sc.y, p.y - mix(1.25, 1.47 + .11*h, gFest) - .025*sin(gT*.5 + sc.z*2.), sc.x - 2.30 - .10*(h - .5));
}
void balloons(inout vec3 res, vec3 p, float r){
  if (gFest < .02) return;
  float b = length(max(vec2(abs(r - 2.30) - .24, 1.10 - p.y), 0.));
  if (b > min(.12, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  vec3 sc, q = balloonFrame(p, r, sc)/gFest;
  float wall = r*sin(PI/5. - abs(atan(sc.y, sc.x))) + .85;
  if (wall < res.x) res = vec3(wall, 0., 0.);
  own(res, O_BALLOON, sc.z); float d = sdCapsule(q, vec3(0), vec3(0, -.185, 0), .165, .045)/1.2*gFest;   // tapered, so steeper than 1
  if (d < res.x) res = vec3(d, M_BALLOON, sc.z);
  vec3 m = vec3(abs(q.x), q.y, abs(q.z));
  d = min(sdBox(q - vec3(0, -.290, 0), vec3(.024, .020, .024)) - .004, sdCapsule(m, vec3(.024, -.27, .024), vec3(.030, -.21, .030), .0025, .0025))*gFest;
  if (d < res.x) res = vec3(d, M_BALLOON, sc.z + 10.);
}

// ---- f(x, y, z, t) -> distance, material, instance -------------------------
vec3 map(vec3 p){
  float r = length(p.xz);
  vec3 res = vec3(sdCyl(p - vec3(0, -.64, 0), 3.28, .14, .035), M_PLINTH, 0.);

  float h = terrain(p.xz) + snowDepth(p.xz);
  // A height field shifts the domain by h(x,z), so divide by sqrt(1 + |grad h|^2).
  float d = sdCyl(p - vec3(0, h - .32, 0), ISLAND_R, .32, .05)*.88;
  if (d < res.x) res = vec3(d, M_GROUND, 0.);
  d = sdCyl(p - vec3(POND.x, -.085, POND.y), .50, .050, .004);
  if (d < res.x) res = vec3(d, M_WATER, 0.);

  own(res, 0., 0.);                             // the ground ends here
  // Ring of houses and street lamps.
  float b = ringBound(r, p.y, 1.96, .46, .92);
  if (b > min(.2, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
  else {
    vec3 sc = sector(p.xz, r, HOUSES, 0.);
    float half_ = PI/HOUSES, la = half_ - abs(atan(sc.y, sc.x)), wall = r*sin(la);
    if (wall + HOUSE_GAP < res.x) res = vec3(wall + HOUSE_GAP, 0., 0.);
    if (sc.z != POND_ID && buildWalls(sc.z) > 0.) house(res, houseFrame(p, sc), sc.z);
    // A lamp stands on every sector wall; |angle| mirrors to the nearest one.
    float up = smoothstep(.25, .40, gAge);
    if (up > 0.){
      own(res, O_LAMP, mod(sc.z + (sc.y > 0. ? 1. : 0.), HOUSES)); vec3 q = vec3(r*cos(la) - LAMP_R, p.y - .46*(up - 1.), wall);
      d = sdCapsule(q, vec3(0, -.05, 0), vec3(0, .40, 0), .013, .009);
      if (d < res.x) res = vec3(d, M_METAL, 0.);
      d = length(q - vec3(0, .425, 0)) - .034;
      if (d < res.x) res = vec3(d, M_BULB, 0.);
    }
  }

  // Outer ring of trees.
  b = ringBound(r, p.y, TREE_R, .46, 1.12);
  if (b > min(.2, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
  else {
    vec3 sc = sector(p.xz, r, TREES, .13);
    float wall = r*sin(PI/TREES - abs(atan(sc.y, sc.x))) + TREE_GAP;
    if (wall < res.x) res = vec3(wall, 0., 0.);
    vec3 q = vec3(sc.x - TREE_R - .10*(h11(sc.z + .7) - .5), p.y, sc.y - .16*(h11(sc.z + 6.1) - .5));
    ringTree(res, q, sc.z);
  }

  // Old tree on the plaza.
  b = length(p - vec3(0, 1., 0)) - 1.08;
  if (b > min(.2, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
  else heroTree(res, p);

  b = ringBound(r, p.y, 1.64, .46, .32);
  if (b > min(.15, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
  else citizens(res, p);

  market(res, p, r);
  balloons(res, p, r);
  if (gLeaves > .5 && gShed > 0.) fallingLeaves(res, p, r);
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

vec4 march(vec3 ro, vec3 rd, vec2 lim, out float steps){
  float t = lim.x; steps = 0.; vec3 last = vec3(1e3);
  for (int i = 0; i < MAX_STEPS; i++){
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
  for (int i = 1; i <= 4; i++){ float h = .045*float(i); o += w*(h - map(p + n*h).x); w *= .7; }
  return clamp(1. - 3.2*o, 0., 1.);
}

// ---- Shading ---------------------------------------------------------------
vec3 backdrop(vec3 rd){
  vec3 day = mix(vec3(.80, .74, .62), vec3(.36, .55, .66), smoothstep(-.25, .45, rd.y));
  day = mix(day, vec3(.62, .68, .73), .6*max(gSnow, gStorm));
  vec3 dusk = mix(vec3(.95, .46, .26), vec3(.34, .28, .42), smoothstep(-.2, .35, rd.y));
  vec3 night = mix(vec3(.050, .062, .115), vec3(.016, .022, .055), smoothstep(-.2, .4, rd.y));
  float g = gNight;
  vec3 c = mix(day, dusk, smoothstep(0., .45, g));
  return mix(c, night, smoothstep(.45, 1., g));
}

vec3 lampPos(float i){ float a = i*TAU/HOUSES; return vec3(LAMP_R*cos(a), .425, LAMP_R*sin(a)); }
float lampsOn(){ return gNight*smoothstep(.38, .42, gAge); }

float windowOn(float id, float k){                      // each room keeps its own hours
  float hh = mod(gHour - 12., 24.), bed = 9.2 + 4.5*h11(id*5.1 + k*2.7);
  float on = 1. - smoothstep(bed, bed + .25, hh) + smoothstep(17. + h11(id + k), 17.6 + h11(id + k), hh);
  return on*smoothstep(.35, .75, gNight)*smoothstep(.9, 1., buildRoof(id));
}

vec3 leafColor(float id){
  float h = h11(id*3.3 + .4);
  vec3 spring = vec3(.30, .50, .10), summer = vec3(.10, .29, .07);
  vec3 fall = mix(vec3(.62, .13, .03), vec3(.80, .40, .04), h);
  vec3 c = mix(spring, summer, smoothstep(.15, .33, gS));
  c = mix(c, fall, gAutumn);
  vec3 petal = id == 0. ? vec3(.95, .55, .62) : (h > .5 ? vec3(.95, .82, .80) : spring);
  return mix(c, petal, gBloom);
}

vec3 groundColor(vec3 p, vec3 n){
  float r = length(p.xz), nz = noise(p.xz*9.)*.6 + noise(p.xz*27.)*.4;
  if (n.y < .45 || p.y < -.16){                          // the cut edge shows the soil
    float y = p.y + .025*noise(vec2(atan(p.z, p.x)*9., 1.));
    vec3 c = mix(vec3(.20, .115, .065), vec3(.36, .22, .12), smoothstep(.0, -.40, y));
    c = mix(c, vec3(.45, .36, .25), smoothstep(.025, .0, abs(y + .27)));
    c = mix(c, vec3(.12, .07, .045), smoothstep(-.07, -.03, y));
    return c*(.75 + .5*noise(vec2(atan(p.z, p.x)*40., p.y*40.)));
  }
  vec3 grass = mix(vec3(.20, .34, .08), vec3(.17, .29, .07), smoothstep(.1, .35, gS));
  grass = mix(grass, vec3(.38, .30, .10), gAutumn*.8);
  grass *= .65 + .7*nz;
  // Spring flowers and autumn litter: one dot per small cell.
  vec2 g = p.xz*13., c = floor(g); float h = h21(c);
  float dotR = length(fract(g) - .3 - .4*vec2(h21(c + 5.), h21(c + 9.)));
  float fl = smoothstep(.17, .10, dotR)*step(.72, h);
  grass = mix(grass, h > .86 ? vec3(.95, .80, .20) : vec3(.92, .88, .90), fl*pulse(gS, .06, .14, .28, .40));
  float near = 1. - smoothstep(.5, 1.25, r + .3*h);
  float litter = smoothstep(.36, .28, dotR)*near*pulse(gS, .55, .68, .82, .95);
  // Trodden ring road, and a path to every finished door.
  float road = 1. - smoothstep(.15, .20, abs(r - ROAD_R) + .05*(nz - .5));
  vec3 sc = sector(p.xz, r, HOUSES, 0.);
  float path = (1. - smoothstep(.045, .075, abs(sc.y - houseJit(sc.z).x) + .03*(nz - .5)))*step(ROAD_R, r)*step(r, HOUSE_R);
  if (sc.z != POND_ID) road = max(road, path*buildRoof(sc.z));
  grass = mix(grass, vec3(.47, .37, .25)*(.75 + .5*nz), road);
  grass = mix(grass, mix(vec3(.75, .22, .04), vec3(.80, .48, .06), h), litter*.9);
  float pd = pondDist(p.xz);
  return mix(vec3(.30, .24, .15)*(.8 + .4*nz), grass, smoothstep(.02, .12, pd + .05*nz));
}

// Colour of a surface before any light falls on it. The page's FBX export reads it too.
struct Surf { vec3 col, glow; float spec, gloss; };
Surf surface(vec4 hit, vec3 p, vec3 n){
  float m = hit.y, id = hit.z, spec = .04, glossy = 12.;
  vec3 col = vec3(.5), glow = vec3(0);
  bool leafy = m == M_LEAF || m == M_PINE;

  if (m == M_GROUND) col = groundColor(p, n);
  else if (m == M_WATER){                                // shade() adds the reflection
    col = mix(vec3(.035, .10, .11), vec3(.50, .64, .70)*(.8 + .3*noise(p.xz*14.)), gSnow);
    spec = .6; glossy = 90.;
  }
  else if (m == M_WALL){
    if (id >= 20.) col = vec3(.36, .17, .12);
    else {
      float h = h11(id + 8.8);
      col = h < .33 ? vec3(.80, .72, .58) : h < .66 ? vec3(.74, .46, .30) : vec3(.62, .68, .66);
      vec3 q = houseFrame(p, sector(p.xz, length(p.xz), HOUSES, 0.)), b = houseSize(id);
      bool front = abs(q.z) > b.z - .01;
      float u = front ? q.x : q.z, wide = front ? b.x : b.z;
      col = mix(col, vec3(.22, .13, .08), smoothstep(.030, .024, min(wide - abs(u), abs(q.y - b.y + .02))));  // timber
      vec2 w = vec2(abs(u) - (front ? wide*.56 : 0.), q.y - .23);
      float pane = max(abs(w.x) - .045, abs(w.y) - .055);
      float side = (u > 0. ? 1. : 2.) + (front ? (q.z > 0. ? 0. : 2.) : 5.);
      if (pane < .012 && b.y*buildWalls(id) > .30){
        bool bar = pane > 0. || min(abs(w.x), abs(w.y)) < .005;
        col = bar ? vec3(.75, .70, .62) : vec3(.05, .07, .09);
        if (!bar) glow = vec3(1., .56, .20)*2.6*windowOn(id, side);
        if (!bar){ spec = .5; glossy = 60.; }
      }
      if (front && q.z < 0. && abs(q.x) < .048 && q.y < .20) col = h > .5 ? vec3(.12, .25, .24) : vec3(.42, .09, .06);
    }
  }
  else if (m == M_ROOF){
    float h = h11(id + 14.2);
    col = h < .5 ? vec3(.42, .13, .075) : vec3(.20, .21, .24);
    col *= .78 + .3*smoothstep(.2, .5, abs(fract(p.y*26.) - .5)) + .14*noise(p.xz*50.);
  }
  else if (m == M_BARK)  col = vec3(.21, .135, .085)*(.7 + .6*noise(vec2(atan(p.z, p.x)*6., p.y*9.)));
  else if (m == M_LEAF){ col = leafColor(id)*(.70 + .55*noise(p.xz*24. + p.y*17.)); }
  else if (m == M_PINE)  col = vec3(.050, .140, .070)*(.55 + .4*h11(id) + .7*noise(vec2(atan(n.z, n.x)*7., p.y*38.)));
  else if (m == M_CITIZEN){
    float h = h11(mod(id, 10.) + 21.);
    col = id >= 10. ? mix(vec3(.80, .56, .40), vec3(.32, .19, .12), h11(id)) :
          h < .25 ? vec3(.70, .10, .07) : h < .5 ? vec3(.09, .22, .46) : h < .75 ? vec3(.80, .56, .10) : vec3(.12, .38, .26);
    if (id < 10. && p.y - terrain(p.xz) < .065) col = vec3(.10, .09, .10);
  }
  else if (m == M_BULB){ col = vec3(.85, .80, .70); glow = vec3(1., .66, .30)*3.2*lampsOn(); }
  else if (m == M_METAL) col = vec3(.07, .08, .08);
  else if (m == M_PLINTH){
    float a = atan(p.z, p.x);
    col = vec3(.20, .085, .040)*(.65 + .7*noise(vec2(a*5., p.y*60.)));
    spec = .25; glossy = 40.;
  }
  else if (m == M_STALL){
    if (id >= 20.){ float h = fract(id)*10.; col = h < .5 ? vec3(.75, .10, .06) : h < 1.5 ? vec3(.85, .55, .12) : h < 2.5 ? vec3(.80, .74, .62) : h < 3.5 ? vec3(.16, .38, .16) : vec3(.55, .26, .10); }
    else if (id >= 10.) col = vec3(.30, .18, .10)*(.7 + .6*noise(p.xz*vec2(60., 12.)));
    else {
      vec3 sc = stallSector(p.xz, length(p.xz));
      vec3 dye = mod(id, 3.) < .5 ? vec3(.62, .07, .05) : mod(id, 3.) < 1.5 ? vec3(.07, .30, .16) : vec3(.70, .42, .08);
      col = mix(dye, vec3(.84, .80, .72), step(0., sin(sc.y/gMarket*112.)));
    }
  }
  else if (m == M_FAIRY){ col = vec3(.85, .78, .62); glow = vec3(1., .62, .26)*3.6*gNight; }
  else if (m == M_BALLOON){
    vec3 sc, q = balloonFrame(p, length(p.xz), sc)/max(gFest, .02);
    if (id >= 10.) col = vec3(.34, .20, .10)*(.7 + .5*step(0., sin(q.y*500.)));
    else {
      vec3 dye = id < .5 ? vec3(.78, .09, .06) : id < 1.5 ? vec3(.08, .26, .58) : id < 2.5 ? vec3(.86, .50, .06) : id < 3.5 ? vec3(.10, .42, .28) : vec3(.48, .13, .42);
      col = mix(dye, vec3(.90, .84, .70), step(.0, sin(atan(q.z, q.x)*6.)));
      col = mix(col, dye*.55, smoothstep(.012, .008, abs(q.y + .035)));
      float burn = .30 + .70*smoothstep(.2, .9, sin(gT*1.3 + id*2.1));                    // the burner lights the cloth
      glow = col*vec3(1., .62, .34)*1.5*burn*gNight*smoothstep(.17, -.20, q.y);
    }
  }
  else if (m == M_LITTER) col = mix(vec3(.80, .25, .04), vec3(.85, .52, .07), id);

  // Snow settles where the normal points up. The noise threshold makes it melt in patches.
  if (m != M_WATER && m != M_PLINTH && m != M_BULB && m != M_LITTER && m != M_CITIZEN && m != M_FAIRY && m != M_BALLOON){
    float patchy = noise(p.xz*6. + 3.)*.7 + noise(p.xz*21.)*.3;
    float M = smoothstep(.35, .80, n.y + (leafy ? .25 : 0.))*smoothstep(0., .35, gSnow*1.35 - patchy);
    if (m == M_GROUND){
      M *= 1. - .45*(1. - smoothstep(.06, .2, abs(length(p.xz) - ROAD_R)));
      M *= smoothstep(-.15, -.05, p.y);
    }
    if (m == M_STALL) M *= .45;                          // swept every morning
    col = mix(col, vec3(.86, .90, .96), M); spec = mix(spec, .10, M);
  }
  return Surf(col, glow, spec, glossy);
}

vec3 shade(vec3 ro, vec3 rd, vec4 hit, vec3 p, vec3 n){
  Surf s = surface(hit, p, n);
  float m = hit.y, spec = s.spec, glossy = s.gloss;
  vec3 col = s.col, glow = s.glow;
  bool leafy = m == M_LEAF || m == M_PINE;
  if (m == M_WATER){
    vec2 w = p.xz*16.;
    n = normalize(n + (1. - gSnow)*.06*vec3(sin(w.x + gT*1.7) + sin(w.y*.8 - gT), 0, cos(w.y + gT*1.4)));
    float fr = pow(1. - max(dot(n, -rd), 0.), 4.);
    glow = backdrop(reflect(rd, n))*(.12 + .7*fr)*mix(1., .4, gSnow);
  }

  float ndl = max(dot(n, gL), 0.);
  float sh = ndl > 0. && dot(gLCol, vec3(1)) > .01 ? shadow(p + n*.006, gL) : 0.;
  float ao = occlusion(p, n);
  vec3 sky = mix(vec3(.40, .50, .62), vec3(.075, .10, .20), gNight);
  vec3 lit = gLCol*ndl*sh + sky*(.65 + .35*n.y)*ao*.95 + gLCol*.10*max(-n.y*.5 + .4, 0.)*ao;
  if (leafy) lit += gLCol*.16*pow(max(dot(rd, gL), 0.), 2.)*ao;       // light through leaves
  float on = lampsOn();
  if (on > 0.) for (int i = 0; i < 8; i++){
    vec3 d = lampPos(float(i)) - p; float q = dot(d, d);
    lit += vec3(1., .54, .22)*on*.11*(.25 + .75*max(dot(n, d)*inversesqrt(q), 0.))/(q + .035)*ao;
  }
  if (gMarket*gNight > .01){
    vec3 sc = stallSector(p.xz, length(p.xz)), d = vec3(sc.x - STALL_R - .10, p.y - .20, sc.y);
    lit += vec3(1., .58, .25)*gMarket*gNight*.045/(dot(d, d) + .025)*ao;
  }
  vec3 h = normalize(gL - rd);
  return col*lit + gLCol*spec*pow(max(dot(n, h), 0.), glossy)*sh + glow;
}

vec3 table(vec3 p, vec3 rd, float t){
  float r = length(p.xz), plank = floor(p.x*.55), g = noise(vec2(p.x*9., p.z*.7 + plank*7.))*.6 + noise(vec2(p.x*34., p.z*1.6))*.4;
  vec3 c = mix(vec3(.25, .125, .060), vec3(.43, .245, .125), g)*(.85 + .3*h11(plank + 40.));
  c *= .55 + .45*smoothstep(0., .018, abs(fract(p.x*.55) - .5)*-1. + .5);
  float sh = r < 9. ? shadow(p + vec3(0, .002, 0), gL) : 1.;
  float ao = 1. - .7*exp(-3.2*max(r - 3.28, 0.));
  vec3 sky = mix(vec3(.40, .50, .62), vec3(.075, .10, .20), gNight);
  vec3 col = c*(gLCol*max(gL.y, 0.)*sh + sky*ao);
  col += c*vec3(1., .54, .22)*lampsOn()*.10*exp(-.9*max(r - 3.2, 0.));
  return mix(backdrop(normalize(vec3(rd.x, -.10, rd.z))), col, exp(-.0009*t*t)*smoothstep(26., 9., r));
}

// Snow in the air, drawn as sprites on a few slices through the diorama.
float gFlake = 0.;                                      // snow or rain in front of this pixel
vec3 snowfall(vec3 col, vec3 ro, vec3 rd, vec3 right, vec3 up, vec2 lim, float tHit){
  if (gFall <= 0. || lim.y < lim.x) return col;
  float a = 0.;
  for (int i = 0; i < 7; i++){
    float f = float(i), t = mix(lim.x, lim.y, (f + .5)/7.);
    if (t > tHit) break;
    vec3 p = ro + rd*t;
    // Calm and storm slices each keep a constant speed and only cross-fade. Scaling
    // gT by a changing storm strength would make every flake race (d/dt = t * storm').
    bool gale = (i & 1) == 1;
    float wind = gT*(gale ? .75 : .05);
    vec2 g = vec2(dot(p, right) + .06*sin(gT*.8 + f + p.y*3.) + wind, dot(p, up) + gT*(.32 + .05*f))*5.2 + f*17.3;
    vec2 c = floor(g); float h = h21(c + f*31.);
    vec2 q = fract(g) - .25 - .5*vec2(h21(c + 3.), h21(c + 8.));
    float keep = smoothstep(h, h + .1, gale ? gStorm : gFall*.6);
    a += keep*smoothstep(.075, .03, length(q))*smoothstep(BOUND_R, 2.6, length(p.xz))*smoothstep(BOUND_Y, 1.4, p.y);
  }
  gFlake = a;
  return mix(col, mix(vec3(.95), vec3(.38, .44, .62), gNight), min(a, 1.)*.85);
}

// ---- Safety view -----------------------------------------------------------
// f(p) claims a ball of radius f(p) around p is empty. So for any solid point q,
// f(p) <= |p - q| must hold. Starting from q aims every sample at real geometry.
// Returns the size of the violation, 0 if safe, or -1 if no solid point was found.
float safetyTest(vec2 px, float seed){
  for (int i = 0; i < 8; i++){
    vec3 a = h33(vec3(px, seed + float(i)*13.));
    float r = 3.2*sqrt(a.x), g = a.y*TAU;
    vec3 q = vec3(r*cos(g), mix(.0, 1.75, a.z*a.z), r*sin(g));
    if (q.y < terrain(q.xz) + snowDepth(q.xz) + .02 || map(q).x > 0.) continue;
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
  gLeaves = 1.;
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
  return march(ro, rd, lim, steps);
#endif
}

#if PASS == 2
vec4 trace(vec2 frag, vec2 res, vec3 cam){               // distance, material, instance, steps
  gLeaves = 1.;
  vec3 ro, f, right, up, rd = cameraRay(frag, res, cam, ro, f, right, up);
  vec2 lim = clipBound(ro, rd, 0.);
  if (lim.y < lim.x) return vec4(-1., 0., 0., 0.);
  float steps;
  vec4 h = primary(frag, ro, rd, lim, steps);
  return vec4(h.xyz, steps);
}
#endif

vec4 render(vec2 frag, vec2 res, vec3 cam){              // cam = yaw, pitch, distance
  gLeaves = 1.;
  if (VIEW == 4){
    float bad = safetyTest(floor(frag), floor(gT*10.));   // red unsafe, green tested, black no sample
    return vec4(bad > .0008 ? vec3(1., 0., 0.) : bad < 0. ? vec3(0.) : vec3(0., .4, .25), 0.);
  }
  vec3 ro, f, right, up, rd = cameraRay(frag, res, cam, ro, f, right, up);

  vec2 lim = clipBound(ro, rd, 0.);
  float steps = 0., tHit = 1e5;
  vec3 col = backdrop(rd);
  vec4 hit = vec4(-1.);
  if (lim.y > lim.x) hit = primary(frag, ro, rd, lim, steps);
  gLeaves = hit.y == M_LITTER ? 1. : 0.;                 // litter is skipped by shadow and AO rays

  if (hit.x > 0.){
    tHit = hit.x;
    vec3 p = ro + rd*tHit, n = normalAt(p, max(.0008, .00035*tHit));
    if (VIEW == 2) return vec4(n*.5 + .5, 0.);
    if (VIEW == 3) return vec4(.5 + .5*cos(hit.y*2.4 + hit.z*.35 + vec3(0, 2.1, 4.2)), 0.);
    n = normalize(n - rd*max(dot(n, rd), 0.));           // a visible surface cannot face away
    col = shade(ro, rd, hit, p, n);
  } else if (rd.y < 0.){
    tHit = (TABLE_Y - ro.y)/rd.y;
    if (VIEW == 0) col = table(ro + rd*tHit, rd, tHit);
  }
  if (VIEW == 1){
    float x = steps/float(MAX_STEPS);
    return vec4(clamp(vec3(3.*x - 1., 1.6*x*(2.2 - 2.*x), .25 + .9*x - 2.*x*x), 0., 1.), 0.);
  }
  if (VIEW > 1) return vec4(.05, .05, .06, 0.);

  col = snowfall(col, ro, rd, right, up, lim, tHit);
  float on = lampsOn();                                  // halo: closest approach of ray to lamp
  if (on > 0.) for (int i = 0; i < 8; i++){
    vec3 d = lampPos(float(i)) - ro; float t = dot(d, rd);
    if (t < tHit + .06) col += vec3(1., .50, .18)*on*.0011/(dot(d, d) - t*t + .004);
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
  return vec4(col, blur);                                // alpha: blur radius for the host
}

#ifndef DIORAMARCH_HOST
void mainImage(out vec4 o, in vec2 frag){
  vec2 m = iMouse.z > 0. ? iMouse.xy/iResolution.xy : vec2(.5 + .04*sin(iTime*.1), .45);
  setClock(iTime, .06 + iTime/YEAR_SECONDS, .36 + iTime/DAY_SECONDS);
  o = vec4(render(frag, iResolution.xy, vec3((m.x - .5)*TAU + .5, mix(.12, 1.2, m.y), 8.2)).rgb, 1.);
  o.rgb += (h21(frag) - .5)/255.;
}
#endif
