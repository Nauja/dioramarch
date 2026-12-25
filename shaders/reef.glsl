// Dioramarch, eleventh scene: a coral reef on the edge of a deep trench, through the year.
// One 4D signed distance field, f(x, y, z, t). Like the others it is a complete file:
// paste it into Shadertoy's Image tab.
//
// The year starts on 1 March: s = 0 spring, 0.25 summer, 0.50 autumn, 0.75 winter.
// The slab is a cylinder of sea. Its water is not in map(): sea() works it out exactly.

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

#define MAX_STEPS   190
#define SHADOW_STEPS 27
#define WATER_STEPS  8
#define STEP_SCALE  0.95

// ---- Material IDs ----------------------------------------------------------
#define M_LAND     1.
#define M_WATER    2.
#define M_BRAIN    3.
#define M_STAG     4.
#define M_PLATE    5.
#define M_TUBE     6.
#define M_FAN      7.
#define M_ANEMONE  8.
#define M_WOOD     9.
#define M_GOLD     10.
#define M_FISH     11.
#define M_MANTA    12.
#define M_TURTLE   13.
#define M_JELLY    14.
#define M_SHARK    15.
#define M_DIVER    16.
#define M_BOAT     17.
#define M_PLINTH   18.
#define M_PILLAR   19.
#define M_BARREL   20.
#define M_LETTUCE  21.
#define M_WHIP     22.
#define M_SOFT     23.
#define M_WORM     24.
#define M_GLASS    25.
#define M_TURF     26.
#define M_GRASS    27.
#define M_EEL      28.
#define M_VENT     29.
#define M_OCTO     30.
#define M_MORAY    31.
#define M_ANGLER   32.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_ROCK_ARCH      1.
#define O_CORAL          2.
#define O_SEAWEED        3.
#define O_HOT_VENT       4.
#define O_TUBE_WORMS     5.
#define O_MORAY_EEL      6.
#define O_OCTOPUS        7.
#define O_SHIPWRECK      8.
#define O_TREASURE_CHEST 9.
#define O_FISH           10.
#define O_MANTA_RAY      11.
#define O_TURTLE         12.
#define O_SHARK          13.
#define O_JELLYFISH      14.
#define O_DIVER          15.
#define O_BOAT           16.
#define O_ANGLERFISH     17.

// ---- Layout ----------------------------------------------------------------
// Local axes: x to the right, z towards the opening camera.
const vec2  D = vec2(.58104, .81388), R = vec2(.81388, -.58104);
vec3 loc(vec3 p){ return vec3(dot(p.xz, R), p.y, dot(p.xz, D)); }
vec3 wor(vec3 q){ vec2 w = q.x*R + q.z*D; return vec3(w.x, q.y, w.y); }
const float SEA_R   = 3.1;
const float TABLE_Y = -0.78;
const float BOUND_R = 3.35;
const float BOUND_Y = 2.25;
const float TOP    = 1.95;                       // surface of the sea
const float gTide  = 0.;
const vec2  WRECK  = vec2(1.75, 1.05);
const float WRECK_Y = .70;
const vec2  VENT   = vec2(.37, 1.75);            // black smokers on the trench floor
const vec3  CAVE   = vec3(-.60, .22, 1.15);
const vec2  OCTO   = vec2(1.42, 2.02);
const float ARCH_Z = .51;                        // the middle of a row of coral cells
const float CELL   = .34;                        // corals of middle size
const float TURF   = .125;                       // small ones
const float STEEP  = .312;                       // ground() is never steeper than 3.04: 1/sqrt(1 + 3.04^2)
float gGround;                                   // ground() under the point map() works on
float gFree = 0.;                                // 1: occlusion() asks, cell walls do not count
float gSteep = STEEP;                            // shadow rays may be less careful
float gCoarse = 0.;                              // 1: shadow() or occlusion() asks, the smallest life is left out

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
float gNight, gWarm, gBleach, gSpawn, gGrow, gJelly;
vec3  gL, gLCol;
float gSea;                                     // 1: map() includes the water (there is none here)
vec4  gSchool[5];                               // place and heading
vec4  gRay, gTurtle, gShark, gDiver, gAngler;            // place and heading
float gDive, gHunt, gFlap;
vec4  gBell[5];                                 // jellyfish: place and pulse
vec3  gLook;

// The land: a plateau with hills and a lagoon, cut by a winding trench with terraced walls.
float axis(float z){ return -.05 + .42*sin(1.05*z - .35); }                                    // middle of the trench
float hill(vec2 q, vec2 c, float k){ q -= c; return exp(-dot(q, q)*k); }
float across(vec2 q){ return abs(q.x - axis(q.y) + .07*sin(3.3*q.y + 1.) + .03*sin(7.1*q.y)); }
float terrace(vec2 q){ return 1. - smoothstep(.55, 1.05, length((q - WRECK)*vec2(.9, 1.))); }  // where the wreck lies
// The coral heads: 0 in the winding sand channels between them, 1 on top. The channels follow one level of a slow noise.
float heads(vec2 q){ return smoothstep(.0, .16, abs(noise(q*1.55 + 21.) - .5)); }
float gHeads, gAcross;                           // heads() and across() where ground() was last asked
float ground(vec2 q){
  gHeads = heads(q); gAcross = across(q);
  float P = .98 - .10*smoothstep(-.5, 1., q.x) + .42*hill(q, vec2(-1.75, -.75), 1.6) + .52*hill(q, vec2(.55, -2.35), 1.3) + .34*hill(q, vec2(2.05, -.95), 1.8) - .46*hill(q, vec2(-2.15, 1.60), 1.25);
  P = mix(P + .10*gHeads*smoothstep(.95, 1.45, gAcross) - .05, .62, terrace(q));
  float F = .59 - .95*smoothstep(-2.7, -.5, q.y), t = clamp((gAcross - .17)/1.12, 0., 1.);
  t = mix(t, t*t*(3. - 2.*t), .4); t -= .024*sin(TAU*4.*t + 1.2*sin(1.7*q.y))*smoothstep(0., .12, t)*(1. - smoothstep(.9, 1., t));    // four ledges
  return F + (P - F)*t + .014*(sin(9.*q.x + 2.*q.y) + sin(8.*q.y - 3.*q.x));
}
float sandy(vec2 q){ return max(hill(q, vec2(-2.15, 1.60), 1.1), max(terrace(q), 1. - smoothstep(.12, .34, across(q)))); }
vec3 archAt(float x){ float u = (x - .07)/.62; return vec3(x, 1.20 - .10*u*u, ARCH_Z); }      // centre line of the rock arch
vec3 runAt(float w, vec2 r, float y){ float z = .75 + r.y*cos(w); return vec3(axis(z) + r.x*sin(w), y, z); }     // up and down the trench
vec4 run(float w, float way, vec2 r, float y){ vec3 a = runAt(w, r, y), b = runAt(w + .05*way, r, y); return vec4(a, atan(b.x - a.x, b.z - a.z)); }
vec4 loop_(float w, vec2 c, vec2 r, float y){ return vec4(c.x + r.x*cos(w), y, c.y + r.y*sin(w), atan(-r.x*sin(w), r.y*cos(w))); }

void setClock(float t, float age, float day){
  gT = t; gAge = age; gS = fract(age); gHour = fract(day)*24.;
  float s = gS, a = (gHour - 6.)/12.*PI, up = sin(a), e = up;
  bool isDay = up > 0.; gNight = 1. - smoothstep(-.2, .22, e); up = abs(up); if (!isDay) a -= PI;
  gL = normalize(vec3(-cos(a)*.8, .35 + up*1.10, .50));
  gLCol = isDay ? mix(vec3(1., .50, .24), vec3(1., .95, .84), smoothstep(.05, .6, up))*2.1*smoothstep(0., .22, up)
                : vec3(.24, .42, .80)*.70*smoothstep(0., .25, up);
  gGrow   = .22 + .78*smoothstep(0., 1.3, age);
  gWarm   = pulse(s, .33, .42, .50, .62);
  gBleach = pulse(s, .40, .50, .56, .82)*smoothstep(.5, 1.2, age);
  gSpawn  = pulse(s, .185, .200, .222, .240)*gNight;                                          // one week, a few nights after the full moon
  gJelly  = pulse(s, .60, .68, .93, .99);
  float w = t*.09; gSchool[0] = loop_(w, vec2(-1.65, -.45), vec2(.75, .95), 1.67 + .03*sin(w*2.));
  gSchool[1] = run(t*.10 + 2., 1., vec2(.24, 1.35), .72 + .05*sin(t*.2));
  w = -t*.10 + 4.; gSchool[2] = loop_(w, vec2(.95, -.65), vec2(1.15, 1.05), 1.67); gSchool[2].w += PI;
  w = t*.16; gSchool[3] = loop_(w, vec2(.05, .50), vec2(.34, .62), 1.60 + .04*sin(w*3.));
  gSchool[4] = run(-t*.07 + 1., -1., vec2(.10, 1.05), .06 + .04*sin(t*.17));
  w = -t*.075; gRay = loop_(w, vec2(0., .1), vec2(1.70, 1.45), 1.66 + .04*sin(w*2.)); gRay.w += PI; gFlap = sin(t*1.15);
  w = t*.055 + 1.; gTurtle = loop_(w, vec2(.15, .95), vec2(1.45, 1.05), 1.42 + .12*sin(w*2.));
  gShark = run(-t*.085 + 5., -1., vec2(.30, 1.45), .52 + .06*sin(t*.13)); gHunt = 1.;
  gAngler = run(t*.05 + 2.6, 1., vec2(.12, .75), -.10 + .03*sin(t*.4));
  w = t*.045 + .6; gDiver = loop_(w, vec2(.32, 1.62), vec2(.50, .55), 1.02 + .14*sin(t*.12)); gDive = (1. - gNight)*smoothstep(.25, .35, age)*(1. - pulse(s, .74, .78, .96, .99));
  for (int i = 0; i < 5; i++){
    float f = float(i), k = t*.03 + f*1.257; gBell[i] = vec4((1.0 + .38*sin(f*4.))*cos(k), 1.36 + .22*sin(t*.11 + f*2.3), (1.0 + .38*sin(f*4.))*sin(k) + .4, sin(t*1.6 + f*1.9));
  }
  gLook = wor(vec3(.05, .78, .75));
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
// The host runs setClock in a vertex shader, captures these rows in a buffer, and
// every pass reads them back. Add a clock global here when you add one above.
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i == 0) return vec4(gSchool[0]);
  if (i == 1) return vec4(gSchool[1]);
  if (i == 2) return vec4(gSchool[2]);
  if (i == 3) return vec4(gSchool[3]);
  if (i == 4) return vec4(gSchool[4]);
  if (i == 5) return vec4(gRay);
  if (i == 6) return vec4(gTurtle);
  if (i == 7) return vec4(gShark);
  if (i == 8) return vec4(gDiver);
  if (i == 9) return vec4(gAngler);
  if (i == 10) return vec4(gBell[0]);
  if (i == 11) return vec4(gBell[1]);
  if (i == 12) return vec4(gBell[2]);
  if (i == 13) return vec4(gBell[3]);
  if (i == 14) return vec4(gBell[4]);
  if (i == 15) return vec4(gL, gT);
  if (i == 16) return vec4(gLCol, gAge);
  if (i == 17) return vec4(gLook, gS);
  if (i == 18) return vec4(gHour, gNight, gWarm, gBleach);
  if (i == 19) return vec4(gSpawn, gGrow, gJelly, gDive);
  if (i == 20) return vec4(gHunt, gFlap, 0., 0.);
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gSchool[0] = uClockRow[0].xyzw;
  gSchool[1] = uClockRow[1].xyzw;
  gSchool[2] = uClockRow[2].xyzw;
  gSchool[3] = uClockRow[3].xyzw;
  gSchool[4] = uClockRow[4].xyzw;
  gRay = uClockRow[5].xyzw;
  gTurtle = uClockRow[6].xyzw;
  gShark = uClockRow[7].xyzw;
  gDiver = uClockRow[8].xyzw;
  gAngler = uClockRow[9].xyzw;
  gBell[0] = uClockRow[10].xyzw;
  gBell[1] = uClockRow[11].xyzw;
  gBell[2] = uClockRow[12].xyzw;
  gBell[3] = uClockRow[13].xyzw;
  gBell[4] = uClockRow[14].xyzw;
  gL = uClockRow[15].xyz;
  gT = uClockRow[15].w;
  gLCol = uClockRow[16].xyz;
  gAge = uClockRow[16].w;
  gLook = uClockRow[17].xyz;
  gS = uClockRow[17].w;
  gHour = uClockRow[18].x;
  gNight = uClockRow[18].y;
  gWarm = uClockRow[18].z;
  gBleach = uClockRow[18].w;
  gSpawn = uClockRow[19].x;
  gGrow = uClockRow[19].y;
  gJelly = uClockRow[19].z;
  gDive = uClockRow[19].w;
  gHunt = uClockRow[20].x;
  gFlap = uClockRow[20].y;
}
#endif
#endif

// ---- Rock ------------------------------------------------------------------
void rock(inout vec3 res, vec3 p, vec3 q){
  float d = max(max(length(p.xz) - SEA_R, q.y - 1.46), (q.y - gGround)*gSteep);
  d = max(d, .14 - .14*length((q - CAVE)/vec3(.32, .14, .20)));                                // the grotto
  if (d < res.x) res = vec3(d, M_LAND, 0.);
  own(res, O_ROCK_ARCH, 0.); float b = sdBox(q - vec3(.07, .92, ARCH_Z), vec3(1.05, .42, .20)); if (b > min(.12, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  d = smin(sdCapsule(q, vec3(-.86, .74, .47), vec3(-.36, 1.13, .54), .17, .120), sdCapsule(q, vec3(-.36, 1.13, .54), vec3(.24, 1.17, .49), .120, .105), .09);
  d = smin(d, sdCapsule(q, vec3(.24, 1.17, .49), vec3(.88, .64, .54), .105, .17), .09);
  d = (d + .016*sin(14.*q.x + 2.)*sin(13.*q.y)*sin(15.*q.z) + .006*sin(37.*q.x)*sin(33.*q.y + 1.)*sin(35.*q.z))*.62; if (d < res.x) res = vec3(d, M_LAND, 1.);
}

// ---- Corals ----------------------------------------------------------------
// Large ones, one per cell in staggered rows. Which species depends on the depth. Each fits
// in a radius of .150 and a height of .31 before scaling. One row of cells sits on the arch.
int species(float h, float k, float pick){
  int n = int(pick*7.99); h += .16*(k - .5);
  return h > .74 ? int[8](1, 2, 0, 6, 1, 5, 2, 8)[n] : h > .16 ? int[8](4, 3, 7, 10, 8, 4, 10, 0)[n] : int[8](9, 11, 12, 11, 9, 4, 12, 11)[n];
}
// Three grids, each turned its own way and with every row shifted at random: great colonies, corals of middle
// size, small ones. They overlap freely. heads() decides how many grow and how large, so they crowd together
// on the coral heads and leave the sand between them bare.
void corals(inout vec3 res, vec3 q){
  float trench = (1.10 - gAcross)/1.75 - .30;               // no great colony is nearer than this: none grow within 1.10 of its middle
  for (int n = 0; n < 3; n++){
  if (n == 2 && gCoarse > .5) break;
  float C = n == 0 ? .62 : n == 1 ? CELL : .19;
  float g0 = max(max((q.y - gGround - (n == 0 ? .98 : n == 1 ? .80 : .40))*gSteep, q.y - 1.80), length(q.xz) - 3.08); if (n == 0) g0 = max(g0, trench); if (n == 1) g0 = min(g0, sdBox(q - vec3(.07, 1.38, ARCH_Z), vec3(.65, .30, .20)));
  if (g0 > min(.07, res.x)){ if (g0 < res.x) res = vec3(g0, 0., 0.); continue; }
  vec2 T = n == 0 ? vec2(.8253, .5646) : n == 1 ? vec2(1, 0) : vec2(.9211, -.3894), u = vec2(T.x*q.x + T.y*q.z, T.x*q.z - T.y*q.x);      // cosine and sine of the turn
  float row = floor(u.y/C), off = h11(row + 40.*float(n) + 90.)*C; vec2 c = vec2(floor((u.x + off)/C), row), mid = (c + .5)*C - vec2(off, 0.), e = abs(u - mid); own(res, O_CORAL, c.x + 257.*c.y + 20000.*float(n)); c += 61.*float(n);
  float gap = n == 2 ? .020 : .010, wall = .5*C - max(e.x, e.y) + gap;      // every coral stays this far inside its cell
  if (wall < res.x && gFree < .5) res = vec3(wall, 0., 0.);
  // Its place, from the largest it could be. The sea bed is asked once, and only for a coral that can matter.
  float k = h21(c + 5.), pick = h21(c + 77.), v7 = fract(k*7.); if (n == 0 && pick > .85) continue;
  vec2 r2 = h22(c + 11.); float most = n == 0 ? 1.20 + .65*r2.x : n == 1 ? .70 + .30*v7 : .25 + .24*v7;
  vec2 m = mid + (h22(c + 31.) - .5)*2.*(.5*C - gap - .150*most); bool arch = n == 1 && row == 1. && abs(m.x - .07) < .46; if (arch) m.y = mid.y + .3*(m.y - mid.y);
  m = vec2(T.x*m.x - T.y*m.y, T.x*m.y + T.y*m.x); float side = length(q.xz - m); if (side - .156*most > res.x || length(m) > (n == 0 ? 2.80 : 2.92)) continue;
  float h = ground(m), wide = gAcross, crowd = mix(gHeads, .30 + .5*gHeads, 1. - smoothstep(.85, 1.2, wide)); if (arch){ h = archAt(m.x).y + .085; crowd = .7; }
  if (n == 0 && (wide < 1.10 || crowd < .55) || n == 1 && pick > 1.4*crowd || n == 2 && pick > .05 + 1.3*crowd) continue;
  float size = min(most*(n == 2 ? 1. : .55 + .45*crowd), (1.76 - h)/.33); if (size < .2) continue;       // nothing grows out of the sea
  float near = max(side - .156*size, q.y - h - .33*size); if (near > min(.035, res.x)){ if (near < res.x) res = vec3(near, 0., 0.); continue; }     // its box first
  float bare = sandy(m); if (!arch && (bare > .50 && (h > .15 || k > .5) || length(m - VENT) < .34 + .11*size || length((m - CAVE.xz)*vec2(.8, 1.)) < .24 || length(m - OCTO) < .10 + .12*size)) continue;
  float stand = noise(m*1.5 + 7.); stand = clamp((stand - .2)/.6, 0., .999);                    // neighbours tend to be one species
  int kind = species(h, k, h21(c + 41.) < .60 ? stand : h21(c + 23.)); if (n == 0) kind = int[8](2, 0, 1, 2, 8, 6, 2, 1)[int(h21(c + 23.)*7.99)];
  float z = size*gGrow*smoothstep(-.3, .5, gGrow*1.3 - k*.6), d; if (z < .05) continue;
  vec3 l = (q - vec3(m.x, h - .015, m.y))/z; float r = length(l.xz), a = atan(l.z, l.x) + k*20.;
  if (kind == 0){ d = (length((l - vec3(0, .02, 0))*vec3(1., 1.10, 1.)) - .134 - .005*sin(l.x*95. + 5.*sin(l.z*40.))*sin(l.z*70. + l.y*50.))*.70*z; if (d < res.x) res = vec3(d, M_BRAIN, k); }
  else if (kind == 1){                                                                         // staghorn: six arms, each forks twice
    float s = a - TAU/6.*floor(a/(TAU/6.) + .5); vec3 v = vec3(r*cos(s), l.y, abs(r*sin(s))); d = sdCapsule(v, vec3(.004, -.06, 0), vec3(.052, .120, 0), .021, .015); d = min(d, sdCapsule(v, vec3(.052, .120, 0), vec3(.092, .245, .024), .015, .007)); d = min(d, sdCapsule(v, vec3(.034, .070, 0), vec3(.132, .150, .016), .013, .007)); d = min(d, sdCapsule(v, vec3(.092, .117, .010), vec3(.112, .200, .034), .009, .006)); d = min(d, sdCapsule(l, vec3(0), vec3(.006, .295, 0), .020, .007));
    d *= .90*z; if (d < res.x) res = vec3(d, M_STAG, k);
  }
  else if (kind == 2){                                                                         // table coral, three floors
    float lip = .006*sin(a*7.) + .004*sin(a*17.); d = length(max(vec2(r - .134 - lip, abs(l.y - .125 - .16*r) - .003), 0.)) - .006; d = min(d, length(max(vec2(length(l.xz - vec2(.040, .030)) - .086, abs(l.y - .205 - .10*r) - .002), 0.)) - .006); d = min(d, length(max(vec2(length(l.xz + vec2(.030, -.020)) - .058, abs(l.y - .268) - .002), 0.)) - .005); d = min(d, sdCapsule(l, vec3(0, -.08, 0), vec3(.01, .26, .01), .034, .014)); d *= .78*z; if (d < res.x) res = vec3(d, M_PLATE, k);
  }
  else if (kind == 3){                                                                         // tube sponges
    d = 1e3; for (int i = 0; i < 5; i++){ float f = float(i), w = f*1.257 + k*9., H = .15 + .15*h11(f + k*9.); vec3 v = l - vec3(.066*cos(w), 0, .066*sin(w)); v.xz -= .10*l.y*vec2(cos(w), sin(w)); d = min(d, max(abs(length(v.xz) - .022 - .02*l.y) - .007, abs(l.y - H*.5 + .03) - H*.5 - .03)); } d *= .88*z; if (d < res.x) res = vec3(d, M_TUBE, k);
  }
  else if (kind == 4){                                                                         // sea fan, across the current
    vec3 v = l; v.x += .016*sin(gT*.9 + k*20.)*smoothstep(0., .3, l.y); v.xz = vec2(.8*v.x - .6*v.z, .6*v.x + .8*v.z); float f = length(v.xy - vec2(0, .170)) - .122 - .008*sin(9.*atan(v.x, v.y - .1)); d = max(f*.85, abs(v.z + .25*v.x*v.x) - .0045); d = min(d, sdCapsule(v, vec3(0, -.10, 0), vec3(0, .14, 0), .012, .006))*.86*z; if (d < res.x) res = vec3(d, M_FAN, k);
  }
  else if (kind == 5){                                                                         // anemone and its two tenants
    l /= 1.4; r /= 1.4; float n = 11., s = a - TAU/n*floor(a/(TAU/n) + .5); vec3 v = vec3(r*cos(s), l.y, r*sin(s)); v.x += .010*sin(gT*1.3 + k*9.)*smoothstep(.02, .1, l.y); d = sdCapsule(v, vec3(.045, .02, 0), vec3(.080, .095, 0), .0085, .008); d = min(d, sdCapsule(v, vec3(.022, .03, 0), vec3(.042, .115, 0), .0070, .0065)); d = min(d, length(l*vec3(1., 1.5, 1.)) - .058)*.80*1.4*z; if (d < res.x) res = vec3(d, M_ANEMONE, k);
    for (int i = 0; i < 2; i++){ float f = float(i)*PI + gT*.5 + k*9.; vec3 u = l - vec3(.055*cos(f), .150 + .012*sin(gT*1.1 + f), .055*sin(f)); vec2 w = vec2(-sin(f), cos(f)); u = vec3(dot(u.xz, vec2(w.y, -w.x)), u.y, dot(u.xz, w)); d = min(length(u*vec3(2., 1.2, .75)) - .017, sdCapsule(u, vec3(0, 0, -.018), vec3(0, 0, -.030), .003, .007))*.48*1.4*z; if (d < res.x) res = vec3(d, M_FISH, u.z > .004 && u.z < .010 || u.z < -.012 && u.z > -.018 ? 9. : 8.); }
  }
  else if (kind == 6){                                                                         // pillar coral
    d = 1e3; for (int i = 0; i < 6; i++){ float f = float(i), w = f*2.4 + k*9., t = .030 + .012*f, H = .29 - .028*f - .05*h11(f + k*7.); d = min(d, sdCapsule(l, vec3(t*cos(w), -.08, t*sin(w)), vec3(1.15*t*cos(w), H, 1.15*t*sin(w)), .024, .021)); } d = (d - .0025*sin(a*18.)*sin(l.y*90.))*.78*z; if (d < res.x) res = vec3(d, M_PILLAR, k);
  }
  else if (kind == 7){                                                                         // barrel sponge
    float R = .078 + .30*l.y - .55*l.y*l.y + .005*sin(a*13.); d = max(abs(r - R) - .015, abs(l.y - .085) - .125)*.72*z; if (d < res.x) res = vec3(d, M_BARREL, k);
  }
  else if (kind == 8){                                                                         // lettuce coral: nested leaves
    d = 1e3; for (int i = 0; i < 3; i++){ float f = float(i), R = .022 + .036*f + .22*l.y + .007*sin(a*(5. + 2.*f) + f*2.)*smoothstep(0., .1, l.y); d = min(d, max(abs(r - R) - .0055, abs(l.y - .06 + .018*f) - .110)); } d *= .74*z; if (d < res.x) res = vec3(d, M_LETTUCE, k);
  }
  else if (kind == 9){                                                                         // whip corals
    d = 1e3; for (int i = 0; i < 4; i++){ float f = float(i), w = f*1.7 + k*9., b = .02*sin(gT*.7 + f + k*9.); vec3 u = vec3(cos(w), 0, sin(w)), x = u*.022, y = u*(.080 + b) + vec3(0, .15 - .02*f, 0), t = u*(.055 - b) + vec3(-u.z*.05, .30 - .045*f, u.x*.05); d = min(d, min(sdCapsule(l, x - vec3(0, .1, 0), y, .0075, .0065), sdCapsule(l, y, t, .0065, .0045))); } d *= .95*z; if (d < res.x) res = vec3(d, M_WHIP, k);
  }
  else if (kind == 10){                                                                        // soft coral: a pale trunk and coloured tufts
    d = sdCapsule(l, vec3(0, -.08, 0), vec3(0, .20, 0), .026, .014)*z; if (d < res.x) res = vec3(d, M_SOFT, k + 1.);
    float s = a - TAU/5.*floor(a/(TAU/5.) + .5); vec3 v = vec3(r*cos(s), l.y, r*sin(s)); d = min(length(v - vec3(.082, .110, 0)) - .040, length(v - vec3(.062, .190, 0)) - .036); d = min(d, length(l - vec3(0, .245, 0)) - .042); d = (d - .008*sin(l.x*90.)*sin(l.y*85. + k*9.)*sin(l.z*90.))*.56*z; if (d < res.x) res = vec3(d, M_SOFT, k);
  }
  else if (kind == 11){                                                                        // tube worms: white tubes, red plumes
    d = 1e3; float t = 1e3; for (int i = 0; i < 7; i++){ float f = float(i), w = f*2.4 + k*9., R = .020 + .0095*f, H = .27 - .024*f, b = .010*sin(gT*.8 + f*2.); vec3 x = vec3(R*cos(w), -.1, R*sin(w)), y = vec3(1.5*x.x + b, H, 1.5*x.z); d = min(d, sdCapsule(l, x, y, .0085, .0095)); t = min(t, sdCapsule(l, y, y + vec3(b, .028, 0), .013, .008)); }
    d *= .95*z; if (d < res.x) res = vec3(d, M_WORM, k); t *= .95*z; if (t < res.x) res = vec3(t, M_WORM, k + 1.);
  }
  else {                                                                                       // glass sponge: a lattice vase
    float R = .030 + .32*l.y - .62*l.y*l.y; d = max(abs(r - R) - .005, abs(l.y - .115) - .165)*.74*z; if (d < res.x) res = vec3(d, M_GLASS, k);
  }
  }
}

// Small life: knobs, fingers and cups on rock, sea grass and garden eels on sand. The grid is
// turned against the large one, so the two never line up.
void turf(inout vec3 res, vec3 q){
  float g0 = max(max((q.y - gGround - .37)*gSteep, q.y - 1.62), length(q.xz) - 3.05); if (g0 > min(.05, res.x)){ if (g0 < res.x) res = vec3(g0, 0., 0.); return; }
  vec2 u = mat2(.8, .6, -.6, .8)*q.xz; float row = floor(u.y/TURF), off = h11(row + 300.)*TURF; vec2 c = vec2(floor((u.x + off)/TURF), row), mid = (c + .5)*TURF - vec2(off, 0.), e = abs(u - mid); float wall = .5*TURF - max(e.x, e.y) + .009; if (wall < res.x && gFree < .5) res = vec3(wall, 0., 0.);
  float k = h21(c + 71.); own(res, O_SEAWEED, c.x + 257.*c.y); vec2 m = (mid + (h22(c + 3.) - .5)*.024)*mat2(.8, .6, -.6, .8); if (length(q.xz - m) - .042 > res.x || length(m) > 3.0) return;
  if (k > .82 && sandy(m) < .5) return;
  float bare = sandy(m), h = ground(m), d; if (k > (bare > .5 ? 1.1*smoothstep(.30, .55, noise(m*3.1 + 5.)) : .12 + .70*gHeads)) return;      // in patches
  if (length((m - CAVE.xz)*vec2(.8, 1.)) < .22 || length((m - WRECK)*vec2(.9, 1.)) < .66 && bare > .5) return;
  if (max(length(q.xz - m) - .042, q.y - h - .165) > res.x) return;
  float z = gGrow*(.70 + .30*fract(k*17.)); vec3 l = (q - vec3(m.x, h, m.y))/z; l.xz = mat2(cos(k*40.), -sin(k*40.), sin(k*40.), cos(k*40.))*l.xz; vec3 v = vec3(abs(l.x), l.y, abs(l.z));
  if (bare > .5){
    if (h < .15) return;                                                                       // nothing on the trench floor
    if (k < .22){ float up = .5 + .5*smoothstep(-.6, .3, sin(gT*.35 + k*90.)); vec3 b = vec3(.012*sin(gT*1.3 + k*50.), .115*up, .006); d = min(sdCapsule(l, vec3(0, -.03, 0), b, .0058, .0052), sdCapsule(l, b, b + vec3(.016, .010, .004), .0058, .0048))*z; if (d < res.x) res = vec3(d, M_EEL, k); }
    else { float w = .014*sin(gT*1.1 + q.x*4. + q.z*3.); vec3 b = vec3(w, .10, 0); d = min(sdCapsule(v, vec3(.006, -.02, .004), vec3(.020, .100, .010) + b*vec3(0, 0, 0), .0042, .0018), sdCapsule(l, vec3(0, -.02, 0), vec3(w, .140, 0), .0042, .0016))*.95*z; if (d < res.x) res = vec3(d, M_GRASS, k); }
    return;
  }
  float n = fract(k*31.);
  if (n < .40) d = (length((l - vec3(0, .004, 0))*vec3(1., 1.15, 1.)) - .036 - .0025*sin(l.x*170.)*sin(l.y*160.)*sin(l.z*170.))*.62*z;
  else if (n < .78) d = min(sdCapsule(v, vec3(.004, -.03, .004), vec3(.025, .050, .017), .0105, .0075), sdCapsule(l, vec3(0, -.02, 0), vec3(0, .070, 0), .010, .0075))*.95*z;
  else d = max(abs(length(l.xz) - .016 - .20*max(l.y, 0.)) - .0045, abs(l.y - .012) - .045)*.90*z;
  if (d < res.x) res = vec3(d, M_TURF, k);
}

// ---- The trench floor ------------------------------------------------------
vec4 stack(int i){ return i == 0 ? vec4(.02, .46, -.02, .074) : i == 1 ? vec4(.19, .30, -.13, .060) : vec4(-.15, .22, .12, .055); }    // x, height, z, foot
void vents(inout vec3 res, vec3 q){
  own(res, O_HOT_VENT, 0.);
  vec3 l = q - vec3(VENT.x, -.36, VENT.y); float b = sdBox(l - vec3(.02, .22, 0), vec3(.34, .29, .34)); if (b > min(.10, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float d = 1e3; for (int i = 0; i < 3; i++){ vec4 a = stack(i); d = smin(d, sdCapsule(l, vec3(a.x, 0, a.z), vec3(a.x, a.y, a.z), a.w, a.w*.45), .03); }
  d = (d + .012*sin(l.x*42.)*sin(l.y*31. + 2.*sin(l.x*20.))*sin(l.z*40.))*.58; if (d < res.x) res = vec3(d, M_VENT, 0.);
  own(res, O_TUBE_WORMS, 0.); d = 1e3; float t = 1e3; for (int i = 0; i < 9; i++){ float f = float(i), w = f*.698 + .3*sin(f*5.), R = .225 + .055*sin(f*3.7), H = .09 + .075*h11(f + 3.), s = .008*sin(gT*.8 + f*2.); vec3 x = vec3(R*cos(w) + .02, 0, R*sin(w)), y = x + vec3(s, H, .02*sin(f*3.)); d = min(d, sdCapsule(l, x, y, .0085, .0095)); t = min(t, sdCapsule(l, y, y + vec3(s, .024, 0), .013, .008)); }
  if (d < res.x) res = vec3(d, M_WORM, .3); if (t < res.x) res = vec3(t, M_WORM, 1.3);
}
void moray(inout vec3 res, vec3 q){                                                            // looks out of the grotto
  own(res, O_MORAY_EEL, 0.);
  vec3 l = q - CAVE; float b = length(l - vec3(.18, .02, 0)) - .34; if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float o = .05*sin(gT*.45), w = .03*sin(gT*.9); vec3 A = vec3(-.16, -.06, -.08), B = vec3(.02, -.03, .06), C = vec3(.17 + o, .0, w), H = vec3(.27 + o, .055, .02 + 1.6*w);
  float d = smin(sdCapsule(l, A, B, .034, .038), sdCapsule(l, B, C, .038, .036), .02); d = smin(d, sdCapsule(l, C, H, .036, .030), .02); vec3 f = normalize(H - C); float gape = .010 + .010*sin(gT*1.7);
  d = min(d, sdCapsule(l, H, H + f*.055 + vec3(0, gape, 0), .026, .012)); d = min(d, sdCapsule(l, H - vec3(0, .008, 0), H + f*.048 - vec3(0, .012 + gape, 0), .020, .010))*.95; if (d < res.x) res = vec3(d, M_MORAY, 0.);
  d = length(vec3(l.x - H.x - .022, l.y - H.y - .018, abs(l.z - H.z) - .018)) - .0065; if (d < res.x) res = vec3(d, M_MORAY, 1.);
}
void octopus(inout vec3 res, vec3 q){
  own(res, O_OCTOPUS, 0.);
  vec3 l = q - vec3(OCTO.x, ground(OCTO) + .012, OCTO.y); float b = length(l - vec3(0, .06, 0)) - .20; if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float d = 1e3, p = .004*sin(gT*1.4); for (int i = 0; i < 8; i++){ float f = float(i), w = f*TAU/8. + .3*sin(f*3.), c = .35*sin(gT*.5 + f*2.); vec3 x = vec3(.030*cos(w), .024, .030*sin(w)), y = vec3(.088*cos(w + .2), .010 + .010*sin(gT*.8 + f), .088*sin(w + .2)), t = vec3(.135*cos(w + .5 + c), .012, .135*sin(w + .5 + c)); d = min(d, min(sdCapsule(l, x, y, .017, .010), sdCapsule(l, y, t, .010, .004))); }
  d = smin(d, length((l - vec3(0, .040, 0))*vec3(1., 1.2, 1.)) - .036, .02); d = smin(d, sdCapsule(l, vec3(-.008, .058, 0), vec3(-.050, .110, -.012), .034 + p, .044 + p), .02)*.80; if (d < res.x) res = vec3(d, M_OCTO, 0.);
  d = length(vec3(l.x - .020, l.y - .076, abs(l.z) - .022)) - .009; if (d < res.x) res = vec3(d, M_OCTO, 1.);
}

// ---- The wreck -------------------------------------------------------------
vec3 onWreck(vec3 q){ vec3 l = q - vec3(WRECK.x, WRECK_Y, WRECK.y); l.xz = vec2(.85*l.x + .527*l.z, .85*l.z - .527*l.x); l.xy = vec2(l.x, l.y - .10*l.x); l.yz = vec2(.90*l.y + .436*l.z, .90*l.z - .436*l.y); return l; }
float hullAt(vec3 l, float s){ float w = .235*s*sqrt(max(1. - l.x*l.x/.60, .0)); return length(vec2(l.z*1.05, min(l.y - .16, 0.)*1.05 )) - w; }
void wreck(inout vec3 res, vec3 q){
  own(res, O_SHIPWRECK, 0.);
  vec3 l = onWreck(q); float b = sdBox(l - vec3(0, .20, 0), vec3(.93, .44, .34)); if (b > min(.10, res.x)){ if (b < res.x) res = vec3(b*.95, 0., 0.); return; }
  float x = clamp(l.x/.74, -1., 1.), w = .235*sqrt(1. - x*x*.88), deck = .17 + .10*x*x; vec2 v = vec2(l.z, min(l.y - deck, 0.)); float shell = length(v) - w, d = max(abs(shell) - .009, l.y - deck); d = max(d, abs(l.x) - .74);
  float gap = length(vec2(l.x - .46, l.y - .05)) - .085 - .012*sin(l.x*40.) - .012*sin(l.y*31.); if (l.z > 0.) d = max(d, -gap*.7);      // the hole that sank her
  d = max(d, .12 + .03*sin(l.y*30.) - l.x)*.52; if (d < res.x) res = vec3(d, M_WOOD, 0.);                                              // aft, only the ribs are left
  vec3 u = l; u.x -= .148*clamp(floor(u.x/.148 + .5), -4., 4.); float rib = max(max(abs(length(v) - w + .016) - .010, abs(u.x) - .010), l.y - deck - .045)*.54; if (rib < res.x) res = vec3(rib, M_WOOD, 1.);
  d = max(sdBox(l - vec3(.38, deck - .035, 0), vec3(.26, .007, .25)), shell)*.60; if (d < res.x) res = vec3(d, M_WOOD, 2.);                                             // what is left of the deck
  d = min(sdCapsule(l, vec3(.12, -.02, 0), vec3(.10, .50, .02), .020, .014), sdCapsule(l, vec3(-.02, .42, -.14), vec3(.23, .40, .16), .009, .007)); d = min(d, sdCapsule(l, vec3(.70, .24, 0), vec3(.90, .34, 0), .014, .008)); d *= .95; if (d < res.x) res = vec3(d, M_WOOD, 3.);
  own(res, O_TREASURE_CHEST, 0.); u = l - vec3(-.20, .015, .335); d = min(sdBox(u, vec3(.050, .026, .032)) - .003, max(length(u.yz - vec2(.030, -.010)) - .036, abs(u.x) - .052)); d = max(d, -sdBox(u - vec3(0, .040, .018), vec3(.044, .020, .026))); d *= .90; if (d < res.x) res = vec3(d, M_GOLD, 0.);
  d = (length((u - vec3(0, .022, .010))*vec3(.7, 1.2, 1.)) - .026 + .003*sin(u.x*160.)*sin(u.z*170.))*.62; if (d < res.x) res = vec3(d, M_GOLD, 1.);
}

// ---- The swimmers ----------------------------------------------------------
vec3 facing(vec3 q, vec4 at){ vec3 l = q - at.xyz; float c = cos(at.w), s = sin(at.w); return vec3(c*l.x - s*l.z, l.y, s*l.x + c*l.z); }     // z forward
// A sphere around a swimmer, tested before anything is turned into its frame.
bool away(inout vec3 res, vec3 q, vec4 at, float R){ float b = length(q - at.xyz) - R; if (b < min(.10, res.x)) return false; if (b < res.x) res = vec3(b, 0., 0.); return true; }
void schools(inout vec3 res, vec3 q){
  for (int i = 0; i < 5; i++){
    vec3 n = i == 1 ? vec3(2., 1., 2.) : i == 3 ? vec3(2., 1., 1.) : vec3(1., 1., 2.), C = i == 1 ? vec3(.125, .115, .190) : i == 3 ? vec3(.110, .100, .152) : i == 4 ? vec3(.090, .090, .132) : vec3(.150, .150, .230); if (away(res, q, gSchool[i], length((n + .5)*C))) continue;
    vec3 l = facing(q, gSchool[i]); float z = i == 1 ? 1.15 : i == 3 ? .90 : i == 4 ? .74 : 1.45, b = sdBox(l, (n + .5)*C); if (b > min(.05, res.x)){ if (b < res.x) res = vec3(b + .010, 0., 0.); continue; }
    vec3 c = clamp(floor(l/C + .5), -n, n), h = h33(c + 7.*float(i) + 40.), u = l - C*c, w = .5*C - abs(u); float wall = min(min(w.x, w.y), w.z) + .010; if (wall < .010) wall = max(b, 0.) + .010; if (wall < res.x) res = vec3(wall, 0., 0.);      // a fish stays .010 inside its cell
    own(res, O_FISH, 1000.*float(i) + c.x + 10.*c.y + 100.*c.z); if (h.x > .74) continue; u = (u - (h - .5)*C*.26)/z; u.x += .10*u.z*sin(gT*7. + h.y*40.);
    float d = min(length(u*vec3(2.3, i == 0 || i == 4 ? .80 : 1.25, .62)) - .0175, max(sdCapsule(u, vec3(0, 0, -.026), vec3(0, 0, -.040), .003, .011), abs(u.x) - .003))*.42*z; if (d < res.x) res = vec3(d, M_FISH, float(i) + .5*step(.012, u.z));
  }
}
void manta(inout vec3 res, vec3 q){
  own(res, O_MANTA_RAY, 0.);
  if (away(res, q, gRay, .47)) return; vec3 l = facing(q, gRay); float b = length(l*vec3(.75, 1., 1.)) - .34; if (b > min(.08, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float x = abs(l.x), y = l.y - gFlap*1.6*x*x + .02*gFlap; float plan = max(dot(vec2(x, l.z - .13), vec2(.52, .854)), dot(vec2(x, -l.z - .10), vec2(.36, .933))); float d = max(plan, abs(y) - max(.034 - .085*x, .004))*.60; d = min(d, sdCapsule(vec3(x, y, l.z), vec3(.038, 0, .115), vec3(.034, -.012, .185), .012, .007)*.7); d = min(d, sdCapsule(vec3(x, y, l.z), vec3(0, 0, -.09), vec3(0, .01, -.34), .006, .002)*.7); if (d < res.x) res = vec3(d, M_MANTA, y);
}
void turtle(inout vec3 res, vec3 q){
  own(res, O_TURTLE, 0.);
  if (away(res, q, gTurtle, .20)) return; vec3 l = facing(q, gTurtle); float b = length(l) - .20; if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float f = sin(gT*1.5), d = max(length(l*vec3(1.05, 2.2, .85)) - .085, -l.y - .018)*.45; if (d < res.x) res = vec3(d, M_TURTLE, 0.); vec3 m = vec3(abs(l.x), l.yz);
  d = sdCapsule(l, vec3(0, .004, .08), vec3(0, .012, .125), .015, .018); d = min(d, max(sdCapsule(m, vec3(.060, -.004, .055), vec3(.150, .045*f, .015), .020, .010), abs(m.y - .5*f*max(m.x - .06, 0.)) - .006)*.75); d = min(d, sdCapsule(m, vec3(.045, -.006, -.075), vec3(.080, -.006 - .01*f, -.115), .012, .008)); if (d < res.x) res = vec3(d, M_TURTLE, 1.);
}
void shark(inout vec3 res, vec3 q){
  own(res, O_SHARK, 0.);
  if (gHunt < .02 || away(res, q, gShark, .37)) return; vec3 l = facing(q, gShark)/gHunt; float b = (length(l*vec3(1., 1., .7)) - .25)*gHunt; if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  l.x += .035*sin(gT*2.6 + l.z*7.)*smoothstep(.12, -.28, l.z); float d = sdCapsule(l, vec3(0, 0, .13), vec3(0, .008, -.20), .034, .008); d = min(d, sdCapsule(l, vec3(0, 0, .13), vec3(0, .004, .195), .034, .014));
  d = min(d, max(max(max(dot(l.yz - vec2(.085, -.01), vec2(.57, .82)), -l.z - .035), -l.y), abs(l.x) - .005)); vec3 m = vec3(abs(l.x), l.yz); d = min(d, sdCapsule(m, vec3(.02, -.012, .055), vec3(.115, -.035, .0), .013, .004)); d = min(d, max(sdCapsule(l, vec3(0, .01, -.19), vec3(0, .080, -.255), .014, .005), abs(l.x) - .006)); d = min(d, sdCapsule(l, vec3(0, .008, -.19), vec3(0, -.030, -.225), .010, .004)); d *= .60*gHunt; if (d < res.x) res = vec3(d, M_SHARK, l.y);
}
void jellies(inout vec3 res, vec3 q){
  if (gJelly < .02) return;
  for (int i = 0; i < 5; i++){ own(res, O_JELLYFISH, float(i));
    vec3 l = q - gBell[i].xyz; float b = length(l + vec3(0, .06, 0)) - .19; if (b > min(.05, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); continue; }
    float z = gJelly*(.8 + .1*float(i)); l /= z; float p = gBell[i].w, w = 1. + .13*p, r = length(l.xz); float d = max(abs(length(vec3(l.x/w, l.y*(1. + .12*p), l.z/w)) - .070) - .006, -l.y - .018)*.72*z; if (d < res.x) res = vec3(d, M_JELLY, float(i));
    float a = atan(l.z, l.x), s = a - TAU/7.*floor(a/(TAU/7.) + .5); vec3 v = vec3(r*cos(s) + .010*sin(l.y*40. + gT*2. + float(i)), l.y, r*sin(s)); d = min(sdCapsule(v, vec3(.052*w, -.015, 0), vec3(.040, -.150, 0), .0036, .0020), sdCapsule(l, vec3(0, .03, 0), vec3(.012*sin(gT + float(i)), -.10, 0), .015, .005))*.78*z; if (d < res.x) res = vec3(d, M_JELLY, float(i) + .5);
  }
}
void diver(inout vec3 res, vec3 q){
  own(res, O_DIVER, 0.);
  if (gDive < .02) return; vec3 l = facing(q, gDiver); float b = length(l) - .20; 
  if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); }
  else {
    l /= gDive; vec3 m = vec3(abs(l.x), l.yz); float k = sin(gT*2.2)*sign(l.x), d = sdCapsule(l, vec3(0, 0, .045), vec3(0, -.004, -.02), .020, .017); d = min(d, sdCapsule(m, vec3(.010, -.004, -.03), vec3(.013, .014*k, -.115), .010, .007)); d = min(d, sdCapsule(m, vec3(.022, 0, .04), vec3(.020, -.024, .095), .007, .006)); d *= .8*gDive; if (d < res.x) res = vec3(d, M_DIVER, 0.);
    d = max(sdCapsule(m, vec3(.013, .014*k, -.115), vec3(.016, .026*k, -.165), .008, .014), abs(m.y - .014*k - .25*k*max(-.115 - m.z, 0.)) - .003)*.7*gDive; if (d < res.x) res = vec3(d, M_DIVER, 1.); d = sdCapsule(l, vec3(0, .030, .035), vec3(0, .030, -.02), .012, .012)*gDive; if (d < res.x) res = vec3(d, M_DIVER, 1.); d = (length(l - vec3(0, .008, .083)) - .017)*gDive; if (d < res.x) res = vec3(d, M_DIVER, l.z > .090 ? 2. : 3.);
  }
  own(res, O_BOAT, 0.); l = q - vec3(.30, TOP + .015*sin(gT*.9), 1.45); b = length(l*vec3(1., 1., .7)) - .22; if (b > min(.06, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }      // their boat
  l /= gDive; l.xy += .04*sin(gT*.8)*vec2(-l.y, l.x); float d = max(length(vec3(l.x, min(l.y - .055, 0.)*1.0, l.z*.42)) - .080, l.y - .055)*.42; d = max(d, -(length(vec3(l.x, min(l.y - .060, 0.), l.z*.42)) - .066)*.42); d = min(d, sdBox(l - vec3(0, .045, -.06), vec3(.066, .004, .022))*.9)*gDive; if (d < res.x) res = vec3(d, M_BOAT, 0.);
}

void angler(inout vec3 res, vec3 q){                                                           // waits in the dark behind its own lamp
  own(res, O_ANGLERFISH, 0.);
  if (away(res, q, gAngler, .22)) return; vec3 l = facing(q, gAngler); float b = length(l - vec3(0, .03, .03)) - .18; if (b > min(.05, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); return; }
  float d = (length(l*vec3(1.25, 1., .80)) - .056)*.78; d = max(d, -(length((l - vec3(0, -.010, .070))*vec3(.8, 1.5, 1.)) - .030)*.62); d = min(d, max(sdCapsule(l, vec3(.008*sin(gT*3.), 0, -.055), vec3(.020*sin(gT*3.), .004, -.105), .012, .026), abs(l.x) - .012)*.75); if (d < res.x) res = vec3(d, M_ANGLER, 0.);
  d = min(sdCapsule(l, vec3(0, .048, .020), vec3(0, .100, .060), .0035, .0025), sdCapsule(l, vec3(0, .100, .060), vec3(0, .078, .112), .0025, .0022)); if (d < res.x) res = vec3(d, M_ANGLER, 0.);
  d = length(l - vec3(0, .072, .115)) - .0095; if (d < res.x) res = vec3(d, M_ANGLER, 1.); d = length(vec3(abs(l.x) - .034, l.y - .022, l.z - .038)) - .0075; if (d < res.x) res = vec3(d, M_ANGLER, 2.);
}

// ---- f(x, y, z, t) -> distance, material, instance -------------------------
vec3 map(vec3 p){
  vec3 q = loc(p), res = vec3(sdCyl(p - vec3(0, -.64, 0), 3.28, .14, .035), M_PLINTH, 0.);
  gGround = ground(q.xz);
  rock(res, p, q);
  own(res, 0., 0.);                             // the ground ends here
  corals(res, q);
  if (gCoarse < .5) turf(res, q);
  vents(res, q);
  moray(res, q);
  octopus(res, q);
  wreck(res, q);
  schools(res, q);
  manta(res, q);
  turtle(res, q);
  shark(res, q);
  jellies(res, q);
  angler(res, q);
  diver(res, q);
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
    if (h.x < .0006*t) return vec4(t, h.yz, h.x);      // tolerance: below a pixel at full HD
    safe = h.x; gone = h.x*STEP_SCALE*far; far = 1.32; t += gone;
    last = h;
    if (t > lim.y && h.x*STEP_SCALE + t - gone > lim.y) return vec4(-1.);
  }
  // Out of steps while skimming a silhouette: take the surface if it is within a few
  // pixels. Reporting a miss here leaves dark specks along edges.
  return last.x < .004*t ? vec4(t, last.yz, last.x) : vec4(-1.);
}

// Everything the shading asks of map() goes through this one loop, as in the undergrowth: the normal, occlusion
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
    gFree = ask == OCCLUSION ? 1. : 0.; gCoarse = ask == NORMAL ? 0. : 1.; gSteep = ask == SUN ? .45 : STEEP;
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
  vec3 day = mix(vec3(.72, .78, .78), vec3(.26, .50, .66), smoothstep(-.25, .45, rd.y));
  vec3 dusk = mix(vec3(1., .52, .30), vec3(.34, .28, .48), smoothstep(-.2, .35, rd.y));
  vec3 night = mix(vec3(.040, .055, .110), vec3(.010, .016, .050), smoothstep(-.2, .4, rd.y));
  vec3 c = mix(day, dusk, smoothstep(0., .45, gNight));
  return mix(c, night, smoothstep(.45, 1., gNight));
}
vec3 skyLight(){ return mix(vec3(.40, .52, .60), vec3(.065, .095, .20), gNight); }
// Light that reaches a point below the surface: colder with depth, drawn into bright nets.
float net(vec2 u){ float a = 0.; mat2 m = mat2(.80, .60, -.60, .80); vec2 v = u; for (int i = 0; i < 3; i++){ v = m*v*1.35 + gT*.22; a += abs(sin(v.x + 1.3*sin(v.y + gT*.5))); } return pow(1. - a/3., 3.); }
// The first metre takes the red, the trench keeps only blue.
vec3 sunAt(vec3 p){ float deep = max(TOP - p.y, 0.); if (deep <= 0. || dot(p.xz, p.xz) > SEA_R*SEA_R) return vec3(1.); vec2 u = (p.xz + gL.xz/gL.y*deep)*4.6; return exp(-deep*deep*vec3(.52, .24, .15) - deep*vec3(.10, .03, .02))*(.62 + 2.3*net(u)*exp(-.45*deep))*1.25; }

struct Surf { vec3 col, glow; float spec, gloss; };
float crust(vec3 q, vec3 n, float f){ n = abs(n); n /= n.x + n.y + n.z; return noise(q.zy*f + 5.)*n.x + noise(q.xz*f)*n.y + noise(q.xy*f + 9.)*n.z; }
void landColor(vec3 p, vec3 n, vec3 q, bool arch, inout Surf s){
  float nz = crust(q, n, 9.)*.6 + crust(q, n, 37.)*.4, h = ground(q.xz), deep = smoothstep(.75, -.1, q.y);
  if (!arch && length(p.xz) > SEA_R - .004 && h - q.y > .004){                                 // cut edge: old reef in layers, full of shells, on dark basalt
    float a = atan(p.z, p.x), y = h - p.y, w = p.y + .05*sin(a*4.) + .02*sin(a*11.); vec2 g = vec2(a*30., p.y*22.), c = floor(g); float band = noise(vec2(w*17., 3.));
    vec3 k = mix(vec3(.40, .33, .25), vec3(.62, .54, .42), band)*(.86 + .28*noise(vec2(a*14., p.y*50.))); k *= 1. - .35*smoothstep(.36, .20, length(fract(g) - .3 - .4*h22(c)))*step(.55, h21(c + 3.)); k *= 1. - .35*smoothstep(.030, .012, abs(fract(w*4.2) - .5)*.24);
    k = mix(k, vec3(.10, .095, .11)*(.6 + .8*noise(vec2(a*20., p.y*26.))), smoothstep(.02, -.10, w)); s.col = mix(vec3(.66, .54, .38)*(.85 + .3*noise(vec2(a*50., p.y*60.))), k, smoothstep(.03, .06, y + .02*sin(a*9.))); return;
  }
  vec3 sand = mix(vec3(.46, .38, .27), vec3(.60, .49, .33), nz)*(.92 + .10*sin(46.*(q.z + .3*q.x) + 5.*noise(q.xz*3.))); sand = mix(sand, vec3(.20, .21, .24)*(.7 + .6*nz), deep);
  vec3 rock = mix(vec3(.17, .13, .13), vec3(.36, .25, .24), nz);                                 // crusts of algae and sponge
  rock = mix(rock, mix(vec3(.50, .20, .30), vec3(.22, .11, .32), deep), .85*smoothstep(.46, .62, crust(q + 3., n, 6.))); rock = mix(rock, mix(vec3(.30, .36, .14), vec3(.07, .22, .28), deep), .8*smoothstep(.52, .66, crust(q + 9., n, 9.))); rock = mix(rock, mix(vec3(.72, .40, .12), vec3(.48, .15, .09), deep), .8*smoothstep(.62, .72, crust(q + 21., n, 12.)));
  rock = mix(rock, vec3(.62, .60, .56), .55*gBleach*(1. - deep)); rock *= .62 + .7*crust(q, n, 48.);
  float soft = arch ? 0. : max(smoothstep(.36, .56, max(sandy(q.xz), .75*(1. - 1.9*heads(q.xz))*smoothstep(.8, 1.1, across(q.xz))) + .15*(nz - .5)), .55*smoothstep(.80, .95, n.y)*smoothstep(.45, .7, nz)); s.col = mix(rock, sand, soft);
}

vec3 hue(float k, vec3 a, vec3 b, vec3 c){ k = fract(k*7.3); return k < .42 ? a : k < .78 ? b : c; }       // three natural colours for each species
vec3 alive(vec3 col, float k, inout Surf s){                                                  // bleaching, recovery, and the glow of the night
  float ill = smoothstep(.0, .3, gBleach*1.35 - fract(k*13.7)*.95); s.glow = (.02 + col*col)*gNight*.55*(1. - ill)*step(.45, fract(k*5.1)); return mix(col, vec3(.90, .89, .84), ill);
}
Surf surface(vec4 hit, vec3 p, vec3 n){
  float m = hit.y, id = hit.z; vec3 q = loc(p), ln = loc(n); Surf s = Surf(vec3(.5), vec3(0), .03, 12.); float nz = noise(q.xz*40. + q.y*33.);
  if (m == M_LAND) landColor(p, ln, q, id > .5, s);
  else if (m == M_BRAIN){ vec3 c = mix(hue(id, vec3(.36, .46, .12), vec3(.62, .42, .12), vec3(.12, .44, .34)), vec3(.40, .52, .18), .45); s.col = alive(c*(.62 + .5*smoothstep(-.4, .4, sin(q.x*140. + 5.*sin(q.z*60.))*sin(q.z*110. + q.y*70.))), id, s); }
  else if (m == M_STAG) s.col = alive(mix(hue(id, vec3(.72, .46, .16), vec3(.38, .36, .78), vec3(.82, .46, .44)), vec3(.95, .90, .75), smoothstep(.45, .8, nz)*.4), id, s);
  else if (m == M_PLATE) s.col = alive(mix(hue(id, vec3(.62, .40, .20), vec3(.30, .48, .30), vec3(.56, .32, .52))*.8, vec3(.85, .75, .60), .25 + .35*step(.6, nz))*(n.y > 0. ? 1. : .5), id, s);
  else if (m == M_PILLAR) s.col = alive(mix(hue(id, vec3(.70, .48, .14), vec3(.56, .36, .22), vec3(.46, .18, .40)), vec3(.72, .58, .28), .5)*(.7 + .5*nz), id, s);
  else if (m == M_BARREL) s.col = mix(vec3(.66, .22, .14), vec3(.98, .52, .34), smoothstep(-.3, .6, sin(q.y*70. + 9.*nz)))*(.7 + .5*nz);
  else if (m == M_LETTUCE) s.col = alive(mix(hue(id, vec3(.28, .52, .16), vec3(.82, .48, .10), vec3(.44, .20, .56)), vec3(.55, .66, .22), .35)*(.62 + .55*nz)*(n.y > -.2 ? 1. : .6), id, s);
  else if (m == M_WHIP) s.col = mix(vec3(.90, .20, .12), vec3(.92, .72, .14), step(.5, fract(id*11.)));
  else if (m == M_SOFT) s.col = id > 1. ? vec3(.90, .80, .82) : alive(mix(hue(id, vec3(.92, .14, .46), vec3(.98, .40, .08), vec3(.80, .06, .14)), vec3(1., .55, .70), .25)*(.75 + .5*nz), id, s);
  else if (m == M_WORM){ s.col = id > 1. ? vec3(.92, .06, .05) : vec3(.86, .84, .76)*(.8 + .2*sin(q.y*300.)); if (id > 1.) s.glow = vec3(.75, .05, .03)*.16; }
  else if (m == M_GLASS){ float a = q.x*70. + q.z*50.; s.col = vec3(.70, .84, .88)*(.55 + .6*step(.0, sin(a + q.y*90.)*sin(a - q.y*90.))); s.glow = vec3(.10, .55, .75)*(.07 + .10*pow(.5 + .5*sin(gT*.7 + id*30. - q.y*14.), 4.)); }
  else if (m == M_TURF) s.col = alive(mix(mix(vec3(.80, .34, .38), vec3(.66, .46, .14), smoothstep(.40, .55, noise(q.xz*1.7 + 3.))), vec3(.44, .26, .58), smoothstep(.52, .64, noise(q.xz*1.9 + 17.)))*(.70 + .6*fract(id*13.)), id, s);
  else if (m == M_GRASS) s.col = mix(vec3(.08, .26, .08), vec3(.36, .58, .16), smoothstep(0., .14, q.y - ground(q.xz)));
  else if (m == M_EEL) s.col = mix(vec3(.88, .84, .70), vec3(.12, .10, .08), step(.62, noise(vec2(q.y*150., q.x*140.))));
  else if (m == M_VENT){ float y = q.y + .36, hot = 0.; for (int i = 0; i < 3; i++){ vec4 a = stack(i); hot += smoothstep(.10, .0, length(q - vec3(VENT.x + a.x, a.y - .34, VENT.y + a.z))); } s.col = mix(vec3(.10, .085, .080), vec3(.46, .28, .10), smoothstep(.45, .75, noise(q.xz*25. + y*20.)))*(.6 + .7*nz); s.glow = vec3(1., .26, .04)*hot*hot*1.6; }
  else if (m == M_MORAY){ s.col = id > .5 ? vec3(.95, .90, .60) : mix(vec3(.86, .66, .12), vec3(.12, .085, .03), smoothstep(.42, .58, noise(vec2(q.x*55., q.y*45. + q.z*50.)))); s.spec = .5; s.gloss = 30.; }
  else if (m == M_OCTO){ vec3 mood = mix(vec3(.62, .20, .10), vec3(.46, .38, .28), .5 + .5*sin(gT*.35)); s.col = id > .5 ? vec3(.92, .80, .30) : mix(mood, mood*.45, smoothstep(.45, .7, noise(q.xz*70. + q.y*60.))); s.spec = .4; s.gloss = 25.; }
  else if (m == M_ANGLER){ s.col = id > 1.5 ? vec3(.85, .90, .80) : id > .5 ? vec3(.6, 1., .9) : vec3(.105, .080, .075)*(.6 + .8*nz); if (id == 1.) s.glow = vec3(.35, 1., .85)*(1.9 + .5*sin(gT*2.1)); s.spec = .3; }
  else if (m == M_TUBE) s.col = mix(hue(id, vec3(.95, .72, .06), vec3(.52, .18, .66), vec3(.95, .40, .06)), vec3(.95, .80, .12), .45)*(.75 + .4*nz);
  else if (m == M_FAN){ vec2 g = vec2(q.x*70. + q.z*50., q.y*80.); s.col = alive(mix(vec3(.62, .10, .40), vec3(.90, .42, .10), step(.5, fract(id*9.)))*(.55 + .6*smoothstep(.12, .3, abs(fract(g.x) - .5)*abs(fract(g.y) - .5)*4.)), id, s); }
  else if (m == M_ANEMONE){ s.col = alive(mix(vec3(.55, .62, .28), vec3(.88, .56, .72), smoothstep(-.2, .9, n.y)), id, s); s.glow += vec3(.10, .55, .30)*.22*gNight*(1. - gBleach); }
  else if (m == M_WOOD){ vec3 l = onWreck(q); s.col = mix(vec3(.20, .135, .085), vec3(.33, .25, .17), noise(vec2(l.x*9., l.y*60.)))*(1. - .35*smoothstep(.40, .48, abs(fract(l.y*22.) - .5))); s.col = mix(s.col, mix(vec3(.18, .30, .14), vec3(.60, .28, .34), noise(q.xz*9.)), .65*smoothstep(.45, .70, noise(q.xz*13. + q.y*15.))); }
  else if (m == M_GOLD){ s.col = id > .5 ? vec3(.95, .66, .16) : vec3(.30, .17, .08); s.spec = id; s.gloss = 30.; if (id > .5) s.glow = vec3(.9, .6, .15)*.10; }
  else if (m == M_FISH){
    if (id > 7.) s.col = id > 8.5 ? vec3(.95) : vec3(.96, .36, .04);
    else { float i = floor(id); vec3 l = facing(q, gSchool[int(i)]); bool head_ = fract(id) > .25; s.col = i < .5 ? (head_ ? vec3(.95) : vec3(.98, .78, .06)) : i < 1.5 ? vec3(.06, .36, .96) : i < 2.5 ? vec3(.80, .86, .92) : i < 3.5 ? (head_ ? vec3(1., .62, .20) : vec3(.98, .26, .42)) : vec3(.52, .60, .66); if (i > 3.5 && n.y < .1) s.glow = vec3(.10, .55, .95)*.55; if (i < .5 && abs(fract(l.z/.125 + .5) - .5) < .06) s.col = vec3(.05); if (i > 1.5 && i < 2.5 && n.y > .3) s.col = vec3(.20, .36, .46); if (i > .5 && i < 1.5 && !head_ && n.y < .0) s.col = vec3(.95, .74, .10); }
    s.spec = .6; s.gloss = 40.;
  }
  else if (m == M_MANTA){ vec3 l = facing(q, gRay); s.col = n.y > 0. ? mix(vec3(.050, .070, .105), vec3(.62, .66, .70), .8*smoothstep(.05, .02, abs(abs(l.x)*.7 - l.z + .015))*step(.03, abs(l.x))) : vec3(.88, .90, .90); s.spec = .3; }
  else if (m == M_TURTLE){ vec3 l = facing(q, gTurtle); vec2 g = vec2(l.x*26., l.z*22.); g.x += .5*mod(floor(g.y), 2.); vec2 f = abs(fract(g) - .5); s.col = id < .5 ? mix(vec3(.38, .22, .08), vec3(.16, .10, .05), smoothstep(.30, .48, max(f.x, f.y))) : mix(vec3(.46, .44, .24), vec3(.20, .22, .12), step(.55, nz)); s.spec = .25; }
  else if (m == M_SHARK){ s.col = mix(vec3(.80, .83, .84), vec3(.24, .30, .35), smoothstep(-.02, .0, id)); s.spec = .3; }
  else if (m == M_JELLY){ vec3 c = mod(floor(id), 3.) < 1. ? vec3(.92, .50, .74) : mod(floor(id), 3.) < 2. ? vec3(.56, .72, .98) : vec3(.92, .80, .55); s.col = c*.75; s.glow = c*(fract(id) > .25 ? .35 : .22 + .4*max(gBell[int(id)].w, 0.))*mix(.45, 1.6, gNight); s.spec = .5; s.gloss = 50.; }
  else if (m == M_DIVER){ s.col = id < .5 ? vec3(.045, .05, .06) : id < 1.5 ? vec3(.95, .74, .05) : id < 2.5 ? vec3(.20, .60, .75) : vec3(.05); s.spec = .4; }
  else if (m == M_BOAT) s.col = q.y > TOP + .045 ? vec3(.62, .42, .24) : fract((q.y - TOP)*24.) < .3 ? vec3(.85, .20, .10) : vec3(.90, .90, .86);
  else if (m == M_PLINTH){
    float a = atan(p.z, p.x), brass = smoothstep(.022, .018, abs(p.y + .60))*step(3.2, length(p.xz));
    s.col = mix(vec3(.035, .060, .080)*(.65 + .7*noise(vec2(a*5., p.y*60.))), vec3(.62, .40, .14), brass); s.spec = mix(.25, .9, brass); s.gloss = 40.;
  }
  return s;
}

vec3 localLight(vec3 p, vec3 n){                                                               // jellyfish, and the diver's torch
  vec3 lit = vec3(0), q = loc(p), m = loc(n);
  if (gJelly*gNight > .02) for (int i = 0; i < 5; i++){ vec3 d = gBell[i].xyz - q; float r = dot(d, d); lit += (i % 3 == 0 ? vec3(1., .45, .75) : i % 3 == 1 ? vec3(.45, .70, 1.) : vec3(1., .78, .45))*gJelly*gNight*.022*(.4 + .6*max(dot(m, d)*inversesqrt(r), 0.))/(r + .04); }
  { vec3 d = vec3(VENT.x + .03, .02, VENT.y) - q; float r = dot(d, d); lit += vec3(1., .34, .08)*(.026 + .004*sin(gT*3.1))*(.4 + .6*max(dot(m, d)*inversesqrt(r), 0.))/(r + .03); }
  { vec3 d = gAngler.xyz + vec3(sin(gAngler.w)*.115, .072, cos(gAngler.w)*.115) - q; float r = dot(d, d); lit += vec3(.25, 1., .85)*.012*(.4 + .6*max(dot(m, d)*inversesqrt(r), 0.))/(r + .012); }
  if (gDive > .02){ vec3 f = vec3(sin(gDiver.w), -1.15, cos(gDiver.w)); f = normalize(f); vec3 d = gDiver.xyz + f*.10 - q; float r = dot(d, d); lit += vec3(1., .92, .75)*gDive*.10*smoothstep(.86, .96, dot(-d*inversesqrt(r), f))*max(dot(m, d)*inversesqrt(r), 0.)/(r + .05); }
  return lit;
}
vec3 shadeSolid(vec3 rd, vec4 hit, vec3 p, vec3 n){
  Surf s = surface(hit, p, n); float ndl = max(dot(n, gL), 0.), sh = gSun, ao = gAO; vec3 sun = gLCol*sunAt(p);
  if (hit.y == M_JELLY || hit.y == M_FAN) ndl = max(ndl, .60);
  bool wet = p.y < TOP && length(p.xz) < SEA_R - .001; vec3 amb = skyLight()*(wet ? vec3(1.05, 1.08, 1.10)*exp(-max(TOP - p.y, 0.)*max(TOP - p.y, 0.)*vec3(.42, .24, .15)) : vec3(1.));
  vec3 lit = sun*ndl*sh + amb*(.65 + .35*n.y)*ao*.95 + sun*vec3(.7, .8, .8)*.14*max(.4 - .5*n.y, 0.)*ao + localLight(p, n)*ao;
  return s.col*lit + sun*s.spec*pow(max(dot(n, normalize(gL - rd)), 0.), s.gloss)*sh + s.glow;
}
// map() has no water, so nothing calls this. The frame needs the name.
vec3 shadeWater(vec3 rd, vec3 p, out vec3 n){ n = vec3(0, 1, 0); return vec3(0); }


vec3 table(vec3 p, vec3 rd, float t){
  float r = length(p.xz), plank = floor(p.x*.55), g = noise(vec2(p.x*9., p.z*.7 + plank*7.))*.6 + noise(vec2(p.x*34., p.z*1.6))*.4;
  vec3 c = mix(vec3(.090, .082, .074), vec3(.23, .205, .175), g)*(.85 + .3*h11(plank + 40.));   // harbour planks
  c *= .55 + .45*smoothstep(0., .018, .5 - abs(fract(p.x*.55) - .5));
  float sh = gSun;
  float ao = 1. - .7*exp(-3.2*max(r - 3.28, 0.));
  vec3 col = c*(gLCol*max(gL.y, 0.)*sh + skyLight()*ao + localLight(p, vec3(0, 1, 0))*smoothstep(3.2, 3.8, r));
  return mix(backdrop(normalize(vec3(rd.x, -.10, rd.z))), col, exp(-.0009*t*t)*smoothstep(26., 9., r));
}

// ---- Air --------------------------------------------------------------------
float gFlake;                                   // how much of this pixel is drifting eggs
// One night a year the corals spawn: millions of pink eggs rise through the water.
vec3 weather(vec3 col, vec3 ro, vec3 rd, vec3 right, vec3 up, vec3 fwd, float dist, vec2 lim, float tHit, float px){
  float loose = gSpawn;
  if (loose <= 0. || lim.y < lim.x) return col;
  float a = 0.; vec3 tone = vec3(1., .52, .62);
  for (int i = 0; i < 7; i++){
    float f = float(i), t = (dist + (f - 3.5)*.95)/dot(rd, fwd); if (t > tHit) break;
    vec3 p = ro + rd*t; vec2 g = vec2(dot(p, right), dot(p, up)); float drop;
    {
      g = vec2(g.x + .07*sin(gT*.8 + f + p.y*3.) + gT*.10, g.y - gT*(.16 + .02*f))*5.6 + f*17.3;
      vec2 c = floor(g); float h = h21(c + f*31.), w = max(.065, .9*5.6*px*t); vec2 q = fract(g) - .22 - .56*h22(c + f*3.);
      drop = smoothstep(h, h + .1, loose*.62)*smoothstep(w, w*.45, length(q));
    }
    a += drop*smoothstep(3.08, 2.9, length(p.xz))*smoothstep(TOP - .01, TOP - .06, p.y)*step(-.4, p.y);
  }
  gFlake = a;
  return mix(col, tone*.62, min(a, 1.)*.85);
}


// The sea: a cylinder of water, solved exactly. Colour by distance, shafts of light, then its skin.
float swell(vec2 q){ return .5*sin(5.*q.x + 2.*q.y - 1.6*gT) + .3*sin(9.*q.y - 4.*q.x - 2.1*gT) + .2*sin(15.*q.x + 11.*q.y - 2.9*gT); }
vec3 sea(vec3 col, vec3 ro, vec3 rd, float tHit, float jitter){
  float a = dot(rd.xz, rd.xz), b = dot(ro.xz, rd.xz), h = b*b - a*(dot(ro.xz, ro.xz) - SEA_R*SEA_R); if (h < 0.) return col; h = sqrt(h);
  float side0 = (-b - h)/a, side1 = (-b + h)/a, y0 = (TOP - ro.y)/rd.y, y1 = (-.45 - ro.y)/rd.y, t0 = max(max(side0, min(y0, y1)), 0.), t1 = min(min(side1, max(y0, y1)), tHit); if (t1 <= t0) return col;
  vec3 sun = gLCol*max(gL.y, .15), amb = skyLight(); float len = t1 - t0, dt = len/10.; vec3 through = exp(-len*vec3(.095, .046, .034)), glow = vec3(.003, .075, .150)*(sun*.60 + amb*1.25);
  float rays = 0., dim = 0.; for (int i = 0; i < 10; i++){ vec3 p = ro + rd*(t0 + dt*(float(i) + jitter)); float deep = TOP - p.y; rays += net((p.xz + gL.xz/gL.y*deep)*2.4)*exp(-1.1*deep); dim += exp(-.75*deep); }
  col = col*through + glow*(1. - through)*(.20 + 1.25*dim/10.) + gLCol*vec3(.30, .62, .66)*rays*dt*.10;
  vec3 x = ro + rd*t0, n; bool top = t0 > side0 + 1e-4; if (top){ float e = .01; vec2 q = x.xz; float s = swell(q); n = normalize(vec3(s - swell(q + vec2(e, 0)), e/.014, s - swell(q + vec2(0, e)))); } else n = normalize(vec3(x.x, 0, x.z));
  if (t0 > 0. && t0 < tHit){
    float fr = .025 + .97*pow(1. - max(dot(n, -rd), 0.), 5.); col = mix(col, backdrop(reflect(rd, n)), min(fr*(top ? .55 : .25), .7)); col += gLCol*pow(max(dot(n, normalize(gL - rd)), 0.), top ? 240. : 90.)*(top ? .9 : .12);
    float rim = top ? smoothstep(.030, .010, SEA_R - length(x.xz)) : smoothstep(.022, .006, TOP - x.y); col = mix(col, vec3(.75, .90, .92)*(sun*.5 + amb), .55*rim);
  }
  return col;
}
// Black smoke from the two tallest vents, on cards that face the camera.
vec3 smoker(vec3 col, vec3 ro, vec3 rd, vec3 right, float tHit){
  vec3 nh = normalize(vec3(rd.x, 0, rd.z));
  for (int i = 0; i < 2; i++){
    vec4 s = stack(i); vec3 c = wor(vec3(VENT.x + s.x, s.y - .34, VENT.y + s.z)); float t = dot(c - ro, nh)/dot(rd, nh); if (t < 0. || t > tHit) continue;
    vec3 p = ro + rd*t - c; float u = dot(p, right), v = p.y, top = i == 0 ? 1.15 : .80; if (v < -.02 || v > top || abs(u) > .5) continue;
    float w = .020 + .15*v, x = (u - .10*v*v - .030*sin(v*8. - gT*.7 + float(i)))/w, n = noise(vec2(u*15., v*10. - gT*.9 + float(i)*7.))*.65 + noise(vec2(u*33., v*23. - gT*1.7))*.35;
    float a = smoothstep(.22, .75, n + .30 - .45*x*x)*smoothstep(-.02, .04, v)*smoothstep(top, .10, v); col = mix(col, vec3(.050, .055, .070)*(skyLight() + gLCol*.25) + vec3(.55, .13, .02)*exp(-v*22.)*.5, a*.92);
  }
  return col;
}
// Small lights: bubbles by day, plankton by night.
vec3 sparks(vec3 col, vec3 ro, vec3 rd, float tHit){
  if (gDive > .02) for (int i = 0; i < 10; i++){
    float f = float(i), k = fract(gT*.23 + f/10.), born = gT - k/.23; vec4 at = loop_(born*.045 + .6, vec2(.32, 1.62), vec2(.50, .55), 1.02 + .14*sin(born*.12)); vec3 c = wor(vec3(at.x + .02*sin(f*7. + k*20.), at.y + .06 + k*(TOP - at.y - .06), at.z + .02*cos(f*5. + k*17.))), d = c - ro; float t = dot(d, rd), r = .006 + .010*k; if (t > tHit) continue;
    float e = sqrt(max(dot(d, d) - t*t, 0.))/r; col += (gLCol*.35 + skyLight()*.6)*gDive*(smoothstep(1.25, .95, e)*smoothstep(.35, 1., e) + .15*smoothstep(1.1, .9, e))*smoothstep(1., .96, k);
  }
  if (gNight > .5) for (int i = 0; i < 34; i++){
    float f = float(i), a = TAU*h11(f*3. + 1.) + gT*.02, r = 2.8*sqrt(h11(f + 20.)); vec3 c = vec3(r*cos(a), .10 + 1.6*h11(f*7. + 3.) + .04*sin(gT*.4 + f), r*sin(a)), d = c - ro; float t = dot(d, rd); if (t > tHit) continue;
    col += vec3(.12, .75, 1.)*(gNight - .5)*2.*pow(.5 + .5*sin(gT*(.5 + h11(f)) + f*4.), 3.)*.000055/(dot(d, d) - t*t + .000035);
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
      int k = int(a.x*13.99); vec4 u = k < 2 ? gSchool[int(a.y*4.99)] : k == 9 ? gAngler : k == 10 ? vec4(VENT.x, -.15, VENT.y, 0.) : k == 11 ? vec4(CAVE + vec3(.15, 0, 0), 0.) : k == 12 ? vec4(OCTO.x, ground(OCTO) + .05, OCTO.y, 0.) : k == 13 ? vec4(.07 + 1.2*(a.y - .5), 1.15, ARCH_Z, 0.) : k == 2 ? gRay : k == 3 ? gTurtle : k == 4 ? gShark : k == 5 ? gDiver : k == 6 ? gBell[int(a.y*4.99)] : k == 7 ? vec4(.30, TOP, 1.45, 0.) : vec4(WRECK.x, WRECK_Y + .14, WRECK.y, 0.);
      vec3 c = u.xyz;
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
    col = smoker(col, ro, rd, right, tHit);
    col = sparks(col, ro, rd, tHit);
    col = sea(col, ro, rd, tHit, h21(frag));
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
