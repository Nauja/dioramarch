// Dioramarch, thirteenth scene: a hand's width of forest floor, seen by an insect, through the year.
// One 4D signed distance field, f(x, y, z, t). Like the others it is a complete file:
// paste it into Shadertoy's Image tab.
//
// The year starts on 1 March: s = 0 spring, 0.25 summer, 0.50 autumn, 0.75 winter.
// From the top: ferns and wings, mushrooms, litter, the ants' nest in the cut bank, a puddle, dew on a leaf.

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
#define SHADOW_STEPS 24
#define WATER_STEPS  8
#define STEP_SCALE  0.95

// ---- Material IDs ----------------------------------------------------------
#define M_SOIL     1.
#define M_WATER    2.
#define M_LOG      3.
#define M_SHELF    4.
#define M_CAP      5.
#define M_STEM     6.
#define M_BONNET   7.
#define M_FERN     8.
#define M_LEAF     9.
#define M_GRASS    10.
#define M_CLOVER   11.
#define M_PEBBLE   12.
#define M_ANT      13.
#define M_LOAD     14.
#define M_BROOD    15.
#define M_GARDEN   16.
#define M_SEED     17.
#define M_APHID    18.
#define M_WORM     19.
#define M_GRUB     20.
#define M_TOAD     21.
#define M_STAG     22.
#define M_SNAIL    23.
#define M_SHELL    24.
#define M_SPIDER   25.
#define M_CENTI    26.
#define M_WING     27.
#define M_BODY     28.
#define M_DRAGON   29.
#define M_CATER    30.
#define M_ACORN    31.
#define M_NEWT     32.
#define M_DROP     33.
#define M_ROOT     34.
#define M_STRIDER  35.
#define M_PUFF     36.
#define M_TWIG     37.
#define M_PLINTH   38.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_LOG             1.
#define O_SHELF_FUNGUS    2.
#define O_TOADSTOOL       3.
#define O_BONNET          4.
#define O_PUFFBALL        5.
#define O_FERN            6.
#define O_ANT             7.
#define O_QUEEN_ANT       8.
#define O_ANT_EGG         9.
#define O_LARVA           10.
#define O_SEED            11.
#define O_FUNGUS_GARDEN   12.
#define O_APHID           13.
#define O_BEETLE_GRUB     14.
#define O_EARTHWORM       15.
#define O_TRAPDOOR_SPIDER 16.
#define O_TOAD            17.
#define O_GNAT            18.
#define O_STAG_BEETLE     19.
#define O_SNAIL           20.
#define O_CENTIPEDE       21.
#define O_SALAMANDER      22.
#define O_POND_SKATER     23.
#define O_BUSH            24.
#define O_CATERPILLAR     25.
#define O_CHRYSALIS       26.
#define O_MOTH            27.
#define O_BUTTERFLY       28.
#define O_DRAGONFLY       29.
#define O_TWIGS           30.
#define O_SPIDER          31.
#define O_ACORN           32.
#define O_DEWDROP         33.
#define O_LEAF            34.
#define O_STONE           35.
#define O_ROOT            36.
#define O_SPROUT          37.

// ---- Layout ----------------------------------------------------------------
// Local axes: x to the right, z towards the opening camera.
const vec2  D = vec2(.58104, .81388), R = vec2(.81388, -.58104);
vec3 loc(vec3 p){ return vec3(dot(p.xz, R), p.y, dot(p.xz, D)); }
vec3 wor(vec3 q){ vec2 w = q.x*R + q.z*D; return vec3(w.x, q.y, w.y); }
const float SEA_R   = 3.1;
const float TABLE_Y = -0.78;
const float BOUND_R = 3.35;
const float BOUND_Y = 2.60;
const float gTide  = 0.;
const vec2  HOLE   = vec2(-.55, .78);            // way into the nest
const vec2  POOL   = vec2(.95, 2.02);
const float POOL_Y = -.255;
const vec3  DROP   = vec3(-1.05, .085, 1.78);    // above the leaf that holds the dew
const vec3  LOG_C  = vec3(-1.05, 1.02, -1.02);   // middle of the log
const vec2  LOG_D  = vec2(.625, .781);           // where its hollow end points
const vec2  BUSH   = vec2(2.02, .46);
const vec3  WEB    = vec3(-1.42, 1.50, .42);
const vec2  RING   = vec2(-.12, 1.76);           // the centipede's round
const vec3  TOAD   = vec3(-.24, .80, .16);       // place and size
const float LITTER = .40;                        // cells of dead leaves
const float SPROUT = .17;                        // cells of everything small and green
const float STEEP  = .74;                        // slope factor of up(), whose steepest slope is .87
// Rooms of the nest on the cut face: x, y, half width, half height.
const vec4 ROOM[5] = vec4[5](vec4(-1.00, .42, .25, .120), vec4(-.08, .40, .30, .130), vec4(.56, .24, .25, .145), vec4(-.54, .03, .36, .150), vec4(.22, -.015, .21, .105));
const vec2 KNOT = vec2(-.55, .42);               // where the shaft meets the galleries
float gUp, gLow, gCut;                           // both grounds and the bank under the point map() works on
float gFree = 0.;                                // 1: occlusion() asks, cell walls do not count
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
float gSea;                                     // 1: map() includes the water (there is none here)
float gT, gAge, gS, gHour;
float gNight, gSnow, gFall, gRain, gGold, gFern, gShroom, gBonnet, gDuel, gOut, gLitter, gGrow;
float gCat, gChrys, gFlit, gMoth, gHover, gNewt, gTongue, gGnat, gRound, gPush;
vec3  gL, gLCol, gLook;
vec4  gAnt[7];                                  // on the cut face: x, y, depth, heading
vec4  gBut, gMothAt, gDrag, gSnail;             // place and heading


// Two grounds: the forest floor behind the bank, the washed-out hollow in front of it.
float hill(vec2 q, vec2 c, float k){ q -= c; return exp(-dot(q, q)*k); }
float cut(float x){ return .98 + .12*sin(1.3*x + .4) + .018*sin(4.1*x); }
float up(vec2 q){
  float r = length(q - HOLE), h = .72 + .15*hill(q, vec2(1.35, -.50), 1.9) + .13*hill(q, vec2(-2.2, .15), 2.4) + .16*smoothstep(-.7, -2.7, q.y);
  h += .065*exp(-(r - .115)*(r - .115)*190.);                                                   // the crater the ants piled up
  return h + .016*sin(4.1*q.x + 1.3*q.y)*sin(3.7*q.y - q.x) + .009*sin(11.*q.x + 3.*q.y)*sin(10.*q.y - 4.*q.x);
}
float low(vec2 q){ return -.19 + .03*exp(-4.5*max(q.y - cut(q.x), 0.)) - .20*(1. - smoothstep(.15, .80, length((q - POOL)*vec2(.80, 1.)))) + .010*sin(7.*q.x + 2.*q.y)*sin(8.*q.y - 3.*q.x); }
float ground(vec2 q){ return q.y < cut(q.x) ? up(q) : low(q); }
vec4 loop_(float w, vec2 c, vec2 r, float y){ return vec4(c.x + r.x*cos(w), y, c.y + r.y*sin(w), atan(-r.x*sin(w), r.y*cos(w))); }
vec2 node(int i){ return i == 5 ? KNOT : ROOM[i].xy; }
// Back wall of the nest at a point of the cut face.
float backAt(vec2 f){ float z = -.074; for (int i = 0; i < 5; i++){ vec2 e = (f - ROOM[i].xy)/ROOM[i].zw; z = min(z, -.03 - .15*sqrt(max(1. - dot(e, e), 0.))); } return z; }

void setClock(float t, float age, float day){
  gT = t; gAge = age; gS = fract(age); gHour = fract(day)*24.;
  float s = gS, h = gHour;
  gSnow  = pulse(s, .76, .84, .94, 1.02);
  gFall  = pulse(s, .75, .79, .90, .94);
  gRain  = pulse(s, .515, .535, .560, .580);
  gGold  = pulse(s, .50, .62, .92, 1.06);
  float len = 12. + 3.2*cos(TAU*(s - .31)), rise = 12. - .5*len, set = 12. + .5*len;
  bool isDay = h > rise && h < set;
  float a = isDay ? (h - rise)/len*PI : mod(h - set, 24.)/(24. - len)*PI, high = sin(a), e = isDay ? high : -high;
  gNight = 1. - smoothstep(-.2, .22, e);
  gL = normalize(vec3(-cos(a)*.75, .22 + high*.95, .72));
  gLCol = isDay ? mix(vec3(1., .44, .16), vec3(1., .92, .74), smoothstep(.05, .6, high))*2.15*smoothstep(0., .22, high)
                : vec3(.28, .42, .78)*.55*smoothstep(0., .25, high);
  gLCol *= 1. - .70*max(gRain, .45*gFall);

  gGrow   = .45 + .55*smoothstep(0., 1.1, age);
  gFern   = pulse(s, .03, .20, .72, .86);                                                       // 0 rolled up, 1 open
  gShroom = .40 + .60*pulse(s, .24, .40, .74, .88);
  gBonnet = pulse(s, .30, .40, .72, .82)*smoothstep(.2, .5, age);
  gLitter = .42 + .58*pulse(s, .56, .70, .98, 1.22);
  gOut    = pulse(s, .06, .12, .64, .73);                                                       // ants above ground
  gDuel   = pulse(s, .24, .29, .48, .53)*smoothstep(.2, .5, age);
  gCat    = pulse(s, .09, .15, .26, .30); gChrys = pulse(s, .27, .30, .38, .41);
  gFlit   = pulse(s, .39, .43, .64, .70)*(1. - gNight)*(1. - gRain);
  gMoth   = pulse(s, .18, .25, .60, .70)*gNight*(1. - gRain);
  gHover  = pulse(s, .20, .27, .50, .56)*(1. - gNight)*(1. - gRain);
  gNewt   = pulse(s, .03, .08, .66, .74);
  float k = fract(t/9.); gTongue = smoothstep(.48, .495, k)*(1. - smoothstep(.505, .53, k)); gGnat = (1. - smoothstep(.494, .506, k) + smoothstep(.85, .97, k))*gNewt*(1. - gRain);
  gRound  = t*.16; gPush = .035*sin(t*.9) + .012*sin(t*3.7);
  for (int i = 0; i < 7; i++){                                                                  // to and fro between two rooms, on the back wall
    float f = float(i), u = fract(t*(.034 + .004*h11(f + 2.)) + f*.37); int m = i == 5 ? 3 : i == 6 ? 1 : 5, n = i < 5 ? i : i == 5 ? 4 : 2;
    vec2 A = node(m), B = node(n), d = B - A; d *= 1. - .06/length(d); float w = smoothstep(.04, .46, u) - smoothstep(.54, .96, u);
    vec2 c = A + d*w; gAnt[i] = vec4(c, backAt(c) + .006, atan(d.x, d.y) + PI*(smoothstep(.46, .54, u) + smoothstep(.96, 1., u)));
  }
  float w = t*.30; gBut = loop_(w, vec2(.55, .35), vec2(1.45, .85), 1.72 + .16*sin(w*2.3) + .05*sin(t*2.1));
  w = -t*.42 + 1.; gMothAt = loop_(w, vec2(.45, -.35), vec2(.62, .50), 1.58 + .10*sin(w*3.1)); gMothAt.w += PI;
  w = t*.23; gDrag = loop_(w + .55*sin(w*2.), vec2(.95, 1.95), vec2(.80, .55), .62 + .10*sin(w*3.)); 
  w = .28*sin(t*.03); gSnail = vec4(-1.66 + w, 0., .56 + .08*sin(w*4.), atan(1., .32*cos(w*4.))); gSnail.y = up(gSnail.xz);
  gLook = wor(vec3(0, .42, .98));
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
// The host runs setClock in a vertex shader, captures these rows in a buffer, and
// every pass reads them back. Add a clock global here when you add one above.
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i == 0) return vec4(gAnt[0]);
  if (i == 1) return vec4(gAnt[1]);
  if (i == 2) return vec4(gAnt[2]);
  if (i == 3) return vec4(gAnt[3]);
  if (i == 4) return vec4(gAnt[4]);
  if (i == 5) return vec4(gAnt[5]);
  if (i == 6) return vec4(gAnt[6]);
  if (i == 7) return vec4(gBut);
  if (i == 8) return vec4(gMothAt);
  if (i == 9) return vec4(gDrag);
  if (i == 10) return vec4(gSnail);
  if (i == 11) return vec4(gL, gT);
  if (i == 12) return vec4(gLCol, gAge);
  if (i == 13) return vec4(gLook, gS);
  if (i == 14) return vec4(gHour, gNight, gSnow, gFall);
  if (i == 15) return vec4(gRain, gGold, gFern, gShroom);
  if (i == 16) return vec4(gBonnet, gDuel, gOut, gLitter);
  if (i == 17) return vec4(gGrow, gCat, gChrys, gFlit);
  if (i == 18) return vec4(gMoth, gHover, gNewt, gTongue);
  if (i == 19) return vec4(gGnat, gRound, gPush, 0.);
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gAnt[0] = uClockRow[0].xyzw;
  gAnt[1] = uClockRow[1].xyzw;
  gAnt[2] = uClockRow[2].xyzw;
  gAnt[3] = uClockRow[3].xyzw;
  gAnt[4] = uClockRow[4].xyzw;
  gAnt[5] = uClockRow[5].xyzw;
  gAnt[6] = uClockRow[6].xyzw;
  gBut = uClockRow[7].xyzw;
  gMothAt = uClockRow[8].xyzw;
  gDrag = uClockRow[9].xyzw;
  gSnail = uClockRow[10].xyzw;
  gL = uClockRow[11].xyz;
  gT = uClockRow[11].w;
  gLCol = uClockRow[12].xyz;
  gAge = uClockRow[12].w;
  gLook = uClockRow[13].xyz;
  gS = uClockRow[13].w;
  gHour = uClockRow[14].x;
  gNight = uClockRow[14].y;
  gSnow = uClockRow[14].z;
  gFall = uClockRow[14].w;
  gRain = uClockRow[15].x;
  gGold = uClockRow[15].y;
  gFern = uClockRow[15].z;
  gShroom = uClockRow[15].w;
  gBonnet = uClockRow[16].x;
  gDuel = uClockRow[16].y;
  gOut = uClockRow[16].z;
  gLitter = uClockRow[16].w;
  gGrow = uClockRow[17].x;
  gCat = uClockRow[17].y;
  gChrys = uClockRow[17].z;
  gFlit = uClockRow[17].w;
  gMoth = uClockRow[18].x;
  gHover = uClockRow[18].y;
  gNewt = uClockRow[18].z;
  gTongue = uClockRow[18].w;
  gGnat = uClockRow[19].x;
  gRound = uClockRow[19].y;
  gPush = uClockRow[19].z;
}
#endif
#endif


// ---- Tools for bodies ------------------------------------------------------
vec3 facing(vec3 q, vec4 at){ vec3 l = q - at.xyz; float c = cos(at.w), s = sin(at.w); return vec3(c*l.x - s*l.z, l.y, s*l.x + c*l.z); }     // z forward
// Leaves a bound b around an object, and says whether the point is too far away to look inside.
bool far(inout vec3 res, float b, float margin){ if (b < min(margin, res.x)) return false; if (b < res.x) res = vec3(b, 0., 0.); return true; }
void put(inout vec3 res, float d, float m, float id){ if (d < res.x) res = vec3(d, m, id); }
float egg(vec3 p, vec3 r){ return (length(p/r) - 1.)*min(r.x, min(r.y, r.z)); }
// A leaf along z from 0 to L, folded at its midrib, bent by c.
float leaf(vec3 l, float L, float W, float c){
  float t = clamp(l.z/L, 0., 1.), w = W*4.*t*(1. - t)*(1.2 - .4*t), y = l.y - c*l.z*l.z/L - .22*abs(l.x);
  return max(max(abs(y) - .0035, abs(l.x) - w), max(-l.z, l.z - L))*.55;
}

// ---- Soil ------------------------------------------------------------------
// Everything dug into the bank. f is the point on the cut face: x, y, z out of the bank.
float dug(vec3 f){
  float d = 1e3; for (int i = 0; i < 5; i++) d = min(d, egg(f - vec3(ROOM[i].xy, -.03), vec3(ROOM[i].zw, .15)));
  vec3 K = vec3(KNOT, -.035); d = smin(d, sdCapsule(f, vec3(-.55, .90, -.17), K, .050, .044), .03);
  for (int i = 0; i < 5; i++) d = smin(d, sdCapsule(f, i == 4 ? vec3(ROOM[3].xy, -.035) : K, vec3(ROOM[i].xy, -.035), .040, .040), .03);
  d = smin(d, sdCapsule(f, vec3(ROOM[1].xy, -.035), vec3(ROOM[2].xy, -.035), .040, .040), .03);
  return d;
}
float wormX(float y){ return 1.84 + .115*sin(y*8.5 + .4); }
float dug2(vec3 f){                                                                            // the neighbours: trapdoor spider, grub, earthworm
  float d = sdCapsule(f, vec3(-2.36, 1.05, -.10), vec3(-2.36, .26, -.05), .080, .085);
  d = min(d, egg(f - vec3(1.22, .02, -.02), vec3(.19, .15, .15)));
  d = min(d, (length(vec3(f.x - wormX(f.y), max(abs(f.y - .5) - .5, 0.), f.z + .03)) - .048)*.68);
  return d;
}
void soil(inout vec3 res, vec3 p, vec3 q, vec3 f){
  float R = length(p.xz) - SEA_R, d = max(max((q.y - gUp)*STEEP, (f.z - .010*sin(9.*q.x + 2.*sin(7.*q.y))*sin(12.*q.y))*.90), R);
  if (d < .06) d = max(d, -(q.x < -1.35 || q.x > .92 ? min(dug2(f), dug(f)) : dug(f))*.88);
  put(res, d, M_SOIL, 0.); put(res, max((q.y - gLow)*.78, R), M_SOIL, 1.);
}

// ---- Wood ------------------------------------------------------------------
vec3 onLog(vec3 q){ vec3 l = q - LOG_C; return vec3(dot(l.xz, LOG_D), l.y, dot(l.xz, vec2(LOG_D.y, -LOG_D.x))); }      // along, up, out to the right
void log_(inout vec3 res, vec3 q){
  own(res, O_LOG, 0.);
  vec3 l = onLog(q); float r = length(l.yz), b = max(r - .62, abs(l.x) - 1.22); if (far(res, b, .08)) return;
  float a = atan(l.z, l.y), R = .335 + .020*sin(2.*a + 1.7*l.x) + .009*sin(a*13. + 3.*sin(l.x*4.))*sin(l.x*7. + a*3.) + .006*sin(a*29. + 5.*sin(l.x*3.));
  float d = max(r - R, abs(l.x) - 1.12 - .035*sin(a*5. + 1.) - .02*sin(a*11.));
  d = max(d, -max(r - .235 - .012*sin(a*6. + l.x*5.), .10 - l.x))*.62; put(res, d, M_LOG, 0.);
  d = min(sdCapsule(l, vec3(.20, .20, .10), vec3(.34, .52, .22), .060, .040), 1e3); put(res, d*.9, M_LOG, 1.);           // a broken side branch
  if (l.z > .12) for (int i = 0; i < 5; i++){ own(res, O_SHELF_FUNGUS, float(i));                                                    // shelf fungi, one above the other
    float f = float(i), w = 1.35 + .28*sin(f*2.7), z = (.13 + .05*h11(f + 3.))*(.7 + .3*gShroom); vec3 c = vec3(-.62 + .30*f, .325*cos(w), .325*sin(w)), v = l - c; float g = length(v.xz);
    put(res, max(g - z - .006*sin(atan(v.z, v.x)*9. + f), abs(v.y + .22*g*g/z) - .030 + .022*g/z)*.72, M_SHELF, f + clamp(g/z, 0., .99));
  }
}

// ---- Mushrooms -------------------------------------------------------------
// x, z, height, radius of the cap
const vec4 AGARIC[5] = vec4[5](vec4(1.16, -.62, .98, .46), vec4(1.74, -.28, .62, .31), vec4(.80, -.18, .36, .19), vec4(.62, -1.35, .74, .35), vec4(-2.30, 1.0, .0, .0));
void agarics(inout vec3 res, vec3 q){
  for (int i = 0; i < 4; i++){ own(res, O_TOADSTOOL, float(i));
    vec4 A = AGARIC[i]; float z = gShroom*(.72 + .28*gGrow), H = A.z*z, C = A.w*z; vec3 l = q - vec3(A.x, up(A.xy) - .02, A.y); float r0 = length(l.xz);
    if (far(res, max(r0 - C - .09, l.y - H - .20*z), .06)) continue;
    l.xz -= .10*A.w*sin(vec2(1., 2.4)*(float(i) + 1.))*l.y*l.y/max(H, .1)*2.; float r = length(l.xz);
    float open_ = .55 + .45*smoothstep(.5, 1., gShroom), s = .13*C + .030*z;                      // young caps are round
    vec3 v = l - vec3(0, H - .30*C, 0); float k = mix(1.05, 1.75, open_), d = max(length(vec3(v.x, v.y*k, v.z)) - C, -(v.y + .06*C - .28*r*r/C)*.85)/k*.95 - .006; put(res, d, M_CAP, float(i) + clamp(r/C, 0., .98)*.9);
    d = min(sdCapsule(l, vec3(0), vec3(0, H - .22*C, 0), s, s*.72), egg(l - vec3(0, .02, 0), vec3(1.55, 1.7, 1.55)*s)); d = min(d, max(abs(r - s*.9 - .55*(H*.70 - l.y)) - .006, abs(l.y - H*.70 + .10*C) - .10*C)*.80)*.90; put(res, d, M_STEM, float(i));
  }
}
void bonnets(inout vec3 res, vec3 q, vec3 at, float R, float seed){                            // thin ones that glow at night
  if (gBonnet < .02) return; vec3 l = q - at; if (far(res, max(length(l.xz) - R - .10, abs(l.y - .20) - .27), .06)) return;
  for (int i = 0; i < 8; i++){ own(res, O_BONNET, float(i) + seed);
    float f = float(i) + seed, w = f*2.4, u = R*sqrt((mod(f, 8.) + .4)/8.), H = (.17 + .21*h11(f + 5.))*gBonnet*(.75 + .25*gGrow), c = .038 + .034*h11(f + 9.); c *= gBonnet;
    vec3 a = vec3(u*cos(w), -.04, u*sin(w)), t = vec3(a.x*1.35 + .010*sin(gT*.8 + f), H, a.z*1.35);
    put(res, sdCapsule(l, a, t, .0085, .0060), M_STEM, 5.);
    vec3 v = l - t; float g = length(v.xz); put(res, max(length(vec3(v.x, v.y*.72 + .010, v.z)) - c, -v.y - .030 + .10*g)*.85, M_BONNET, f);
  }
}
void puffs(inout vec3 res, vec3 q){
  own(res, O_PUFFBALL, 0.);
  vec3 l = q - vec3(.42, .72, -.02); if (far(res, length(l) - .26, .06)) return; float z = .55 + .45*gShroom;
  put(res, (length(l - vec3(0, .06, 0)) - .095*z - .003*sin(l.x*90.)*sin(l.y*90.)*sin(l.z*90.))*.75, M_PUFF, 0.); put(res, length(l - vec3(.13, .035, .06)) - .065*z, M_PUFF, 1.); put(res, length(l - vec3(-.07, .025, .12)) - .048*z, M_PUFF, 2.);
}

// ---- Ferns -----------------------------------------------------------------
// A frond is an arc: rolled tight in spring, a wide bow in summer. Leaflets are notches in a thin blade.
void fern(inout vec3 res, vec3 q, vec2 at, float z, float seed){
  own(res, O_FERN, seed);
  vec3 l = q - vec3(at.x, up(at) - .03, at.y); z *= .62 + .38*gGrow; if (far(res, max(length(l.xz) - 1.28*z, l.y - 1.62*z), .08)) return; l /= z;
  float o = smoothstep(0., 1., gFern), a = atan(l.z, l.x) + seed, n = 7., s = a - TAU/n*floor(a/(TAU/n) + .5), id = floor(a/(TAU/n) + .5), r = length(l.xz);
  float k = h11(id + seed*7.), S = mix(.50, 1.05, o)*(.86 + .14*k), Rr = mix(.085, .62 + .14*k, o), P = mix(4.6, 1.75, o), lean = mix(.10, .34, o);        // stalk, radius and angle of the bow
  l.y -= .012*sin(gT*.9 + id*2.)*r; vec2 v = vec2(r*cos(s), l.y); float side = r*sin(s); v = vec2(v.x*cos(lean) - v.y*sin(lean), v.x*sin(lean) + v.y*cos(lean));
  float stalk = length(vec3(v.x, v.y - clamp(v.y, 0., S), side)) - .013;                          // straight stalk, then the arc
  vec2 w = v - vec2(Rr, S); float ph = atan(w.y, -w.x), rho = length(w); if (ph < -1.2) ph += TAU; float e = clamp(ph, 0., P), arc = length(vec3(w - Rr*vec2(-cos(e), sin(e)), side)) - .011*(1. - .7*e/P);
  float len_ = Rr*ph + S*.45*step(0., ph), t = clamp(ph/P, 0., 1.), W = mix(.05, .25, o)*pow(1. - t, .75)*(.55 + .45*smoothstep(0., .25, t)), tooth = abs(fract(Rr*ph*21.) - .5);
  float blade = max(max(abs(rho - Rr + .10*abs(side)) - .0045, abs(side) - W*(.42 + 1.16*tooth) ), max(-ph, ph - P)*Rr*.7)*.42;
  put(res, min(min(stalk, arc)*.75, blade)*z, M_FERN, seed + t*.9);
  float wedge = r*sin(max(TAU/n*.5 - abs(s), 0.)) + .05; if (wedge*z < res.x && gFree < .5 && r > .30) res = vec3(wedge*z, 0., 0.);
}

// ---- Litter and sprouts: one thing per cell ---------------------------------
float trailZ(float x){ return mix(.76, .50 + .10*sin(2.1*x + .5), smoothstep(-.55, .35, x)); }
bool kept(vec2 m, float r){                                                                     // places where something else lives
  if (m.y > cut(m.x)) return length(m - DROP.xz) < .30 + r || length((m - POOL)*vec2(.80, 1.)) < .50 + r || abs(length(m - RING) - .36) < .07 + r || length(m - vec2(1.98, 1.50)) < .26 + r || m.y < cut(m.x) + .06 + r;
  vec3 l = onLog(vec3(m.x, 1., m.y)); return m.y > cut(m.x) - .05 - r || length(m - HOLE) < .20 + r || m.x > -.6 && m.x < 2. && abs(m.y - trailZ(m.x)) < .085 + r || abs(l.z) < .30 + r && abs(l.x) < 1.15 + r || length(m - TOAD.xz) < .24 + r || length(m - vec2(.45, 0.)) < .20 + r || length(m - vec2(-2.36, .75)) < .14 + r || m.x < -1.4 && abs(m.y - .52) < .10 + r;
}
float layer(vec3 q, float h){ return min(max(max(q.y - gUp - h, gUp - .06 - q.y)*STEEP, (q.z - gCut)*.96 - .05), (q.y - gLow - h)*.78); }
void litter(inout vec3 res, vec3 q){
  if (far(res, max(layer(q, .13), length(q.xz) - 3.02), .06)) return;
  vec2 c = floor(q.xz/LITTER), e = abs(q.xz - (c + .5)*LITTER), r2 = h22(c + 7.); float wall = .5*LITTER - max(e.x, e.y) + .012; if (wall < res.x && gFree < .5) res = vec3(wall, 0., 0.);
  float k = h21(c + 3.), z = smoothstep(0., .22, gLitter*1.05 - k); if (z < .05) return;
  vec2 m = (c + .5)*LITTER; own(res, O_LEAF, c.x + 257.*c.y); if (length(m) > 2.80 || kept(m, .11)) return;
  float w = r2.x*TAU, L = .320*z*(.80 + .20*r2.y); vec3 l = facing(q, vec4(m.x, ground(m) + .022, m.y, w)); l.z += .5*L; l.y += .10*(k - .5)*(l.z - .5*L);
  put(res, min(leaf(l, L, .080*z, .16 + .22*r2.y), sdCapsule(l, vec3(0, 0, .02), vec3(0, .01, -.035), .004, .003)), M_LEAF, k);
}
void sprouts(inout vec3 res, vec3 q){
  if (far(res, max(layer(q, .27), length(q.xz) - 3.02), .06)) return;
  vec2 u = mat2(.8, .6, -.6, .8)*q.xz, c = floor(u/SPROUT), e = abs(u - (c + .5)*SPROUT); float wall = .5*SPROUT - max(e.x, e.y) + .010; if (wall < res.x && gFree < .5) res = vec3(wall, 0., 0.);
  float k = h21(c + 71.); own(res, O_SPROUT, c.x + 257.*c.y); if (k > .74) return; vec2 m = ((c + .5)*SPROUT + (h22(c + 3.) - .5)*.03)*mat2(.8, .6, -.6, .8); if (length(q.xz - m) - .070 > res.x || length(m) > 2.98 || kept(m, .02)) return;
  float h = ground(m), n = fract(k*31.), g = noise(m*1.3 + 4.), z = gGrow*(.70 + .30*fract(k*17.)), green = 1. - .45*gSnow; vec3 l = q - vec3(m.x, h, m.y); if (max(length(l.xz) - .070, l.y - .25) > res.x) return; l /= z; float w = k*40.; l.xz = mat2(cos(w), -sin(w), sin(w), cos(w))*l.xz;
  if (g > .56 && n < .75){                                                                      // grass
    float b = .020*sin(gT*1.1 + q.x*3. + q.z*2.) + .012*sin(gT*2.7 + k*20.), H = .235*green; vec3 v = vec3(abs(l.x), l.y, l.z*sign(l.x + 1e-6));
    float d = min(sdCapsule(v, vec3(.004, -.02, 0), vec3(.016 + b*.3, H*.55, .008), .0060, .0045), sdCapsule(v, vec3(.016 + b*.3, H*.55, .008), vec3(.044 + b, H*.86, .018), .0045, .0014)); d = min(d, sdCapsule(l, vec3(0, -.02, 0), vec3(b, H, -.010), .0055, .0014)); put(res, d*.85*z, M_GRASS, k);
  } else if (g < .42 && n < .60){                                                               // wood sorrel: three leaves on a thread, folded at night
    float H = (.10 + .07*n)*green, a = atan(l.z, l.x), s = a - TAU/3.*floor(a/(TAU/3.) + .5), r = length(l.xz), fold = mix(.10, -.85, gNight); vec3 v = vec3(r*cos(s), l.y - H, abs(r*sin(s)));
    float d = max(length(v.xz - vec2(.028, .0105)) - .0185, abs(v.y - fold*v.x + .010) - .0028)*.62; put(res, min(d, sdCapsule(l, vec3(0, -.02, 0), vec3(0, H - .010, 0), .0032, .0026))*z, M_CLOVER, k);
  } else if (n < .80){                                                                          // moss: spore capsules on red threads
    float d = 1e3, t = 1e3; for (int i = 0; i < 4; i++){ float f = float(i), o = f*1.7 + k*9., H = .060 + .040*h11(f + k*50.); vec3 a = vec3(.026*cos(o), -.01, .026*sin(o)), b = vec3(1.4*a.x, H, 1.4*a.z); d = min(d, sdCapsule(l, a, b, .0026, .0022)); t = min(t, sdCapsule(l, b, b + vec3(.006, .012, 0), .0060, .0045)); }
    put(res, d*z, M_CLOVER, k + 1.); put(res, t*z, M_CLOVER, k + 2.);
  } else put(res, egg(l - vec3(0, .006, 0), vec3(.042, .024, .032))*z, M_PEBBLE, k);
}

// ---- Ants ------------------------------------------------------------------
// y up, z forward, .10 long.
float ant(vec3 l, float ph, float big){
  float d = min(egg(l - vec3(0, .024, -.030 - .012*big), vec3(.016, .0145, .021)*(1. + .75*big)), sdCapsule(l, vec3(0, .021, -.008), vec3(0, .024, .012), .0058, .0072)); d = min(d, egg(l - vec3(0, .026, .031), vec3(.0125, .0105, .0135)));
  float g = sign(l.x), s = sin(ph)*g; vec3 m = vec3(abs(l.x), l.yz);
  for (int i = 0; i < 3; i++){ float f = float(i) - 1., y = s*(i == 1 ? -1. : 1.)*.009; vec3 k = vec3(.026, .036, .004 + f*.017 + y*.5), t = vec3(.043, .001 + max(y, 0.)*.5, .004 + f*.034 + y); d = min(d, min(sdCapsule(m, vec3(.004, .021, .004 + f*.007), k, .0026, .0022), sdCapsule(m, k, t, .0022, .0014))); }
  return min(d, min(sdCapsule(m, vec3(.004, .031, .040), vec3(.014, .044, .052), .0017, .0014), sdCapsule(m, vec3(.014, .044, .052), vec3(.018, .036, .072), .0014, .0013)));
}
void trail(inout vec3 res, vec3 q){                                                             // out with empty jaws, home with a piece of leaf
  if (gOut < .02) return; float z0 = trailZ(q.x), b = max(max(abs(q.z - z0)*.80 - .115, (q.y - gUp - .17)*STEEP), max(-.62 - q.x, q.x - 1.98)); if (far(res, b, .05)) return;
  const float S = .25;
  for (int i = 0; i < 2; i++){
    float way = i == 0 ? 1. : -1., o = way*gT*.115, n = floor((q.x - o)/S + .5), x = n*S + o, near_ = S - abs(q.x - x) - .10; put(res, max(near_, .010)*.80, 0., 0.);
    float z = 1.12*gOut*smoothstep(-.58, -.44, x)*smoothstep(1.92, 1.80, x), k = h11(n + 60. + float(i)*31.); own(res, O_ANT, 2.*n + float(i)); if (z < .05 || k > .86) continue;
    float zz = trailZ(x) + way*.038, sl = (trailZ(x + .03) - trailZ(x - .03))/.06; vec3 l = facing(q, vec4(x, up(vec2(x, zz)) + .001, zz, atan(way, sl*way)))/z; if (length(l - vec3(0, .05, 0))*z - .12 > res.x) continue;
    put(res, ant(l, gT*13. + n*2., 0.)*.86*z, M_ANT, 0.);
    if (i == 1){ vec3 v = l - vec3(.004, .074, .012); v.xy = vec2(.94*v.x + .34*v.y, .94*v.y - .34*v.x); put(res, max(abs(v.x + 1.2*v.z*v.z) - .0028, length(v.yz*vec2(1., .82)) - .036 - .006*sin(atan(v.y, v.z)*3. + k*20.))*.70*z, M_LOAD, k); }
  }
}
void nest(inout vec3 res, vec3 f){                                                              // everybody at home
  if (far(res, max(sdBox(f - vec3(-.22, .20, -.08), vec3(1.08, .38, .16)), -1e3)*.88, .05)) return;
  for (int i = 0; i < 7; i++){ own(res, O_ANT, 1000. + float(i)); vec4 a = gAnt[i]; vec3 l = f - a.xyz; if (length(l) - .092 > res.x) continue; float s = sin(a.w), c = cos(a.w); put(res, ant(vec3(c*l.x - s*l.y, l.z, s*l.x + c*l.y)/1.05, gT*11. + float(i), 0.)*.90, M_ANT, 1.); }
  own(res, O_QUEEN_ANT, 0.); vec3 l = f - vec3(ROOM[3].xy + vec2(-.06, -.115), -.055); if (length(l) - .28 < res.x){                 // the queen
    put(res, ant(vec3(-l.z, l.y, l.x)/2.5, .6*sin(gT*.8), 1.)*2.5*.85, M_ANT, 2.);
    vec3 v = l - vec3(.255, .010, .010), c = clamp(floor(v/.030 + .5), vec3(-2, 0, -2), vec3(2, 1, 1)); v -= c*.030; own(res, O_ANT_EGG, c.x + 10.*c.y + 100.*c.z); put(res, egg(v, vec3(.0115, .0100, .0145))*.86, M_BROOD, 0.); }      // and her eggs
  l = f - vec3(ROOM[1].xy + vec2(0, -.080), -.050); if (length(l) - .24 < res.x){ vec3 c = clamp(floor(l/vec3(.058, .034, .070) + .5), vec3(-3, 0, -1), vec3(3, 1, 0)); vec3 v = l - c*vec3(.058, .034, .070); own(res, O_LARVA, c.x + 10.*c.y + 100.*c.z); float k = h11(c.x*3. + c.y*17. + c.z*7. + 40.), w = .004*sin(gT*1.5 + k*20.); put(res, sdCapsule(v, vec3(-.004, -.002, -.016), vec3(.004, .004 + w, .016), .0135, .0105)*.86, M_BROOD, 1. + step(.55, k)); }
  l = f - vec3(ROOM[0].xy + vec2(0, -.072), -.045); if (length(l) - .20 < res.x){ vec3 c = clamp(floor(l/vec3(.046, .034, .050) + .5), vec3(-3, 0, -1), vec3(3, 1, 0)); if (c.y > .5) c.x = clamp(c.x, -2., 1.); vec3 v = l - c*vec3(.046, .034, .050); own(res, O_SEED, c.x + 10.*c.y + 100.*c.z); put(res, egg(v, vec3(.0205, .0155, .0145))*.84, M_SEED, h11(c.x*5. + c.y*11. + c.z*3. + 20.)); }
  own(res, O_FUNGUS_GARDEN, 0.); l = f - vec3(ROOM[2].xy + vec2(0, -.045), -.060); if (length(l) - .22 < res.x) put(res, (egg(l, vec3(.150, .080, .085)) - .010*sin(l.x*75.)*sin(l.y*80. + 1.)*sin(l.z*70.) - .006*sin(l.x*31. + 2.)*sin(l.z*37.))*.50, M_GARDEN, 0.);     // the fungus they grow on leaves
  l = f - vec3(ROOM[4].xy + vec2(-.02, -.055), -.04); if (length(l) - .20 < res.x){ float c = clamp(floor(l.x/.056 + .5), -2., 2.); own(res, O_APHID, c); vec3 v = l - vec3(c*.056, .004*sin(gT*2. + c*3.), .012*sin(c*4.)); put(res, min(egg(v, vec3(.0195, .0170, .0215)), sdCapsule(vec3(v.x, v.y, abs(v.z)), vec3(0, .008, .010), vec3(.012, .020, .024), .0020, .0016))*.86, M_APHID, c); }      // and the lice they milk
}
void neighbours(inout vec3 res, vec3 f){                                                        // others who dig
  own(res, O_BEETLE_GRUB, 0.);
  vec3 l = f - vec3(1.22, -.03, -.03); if (!far(res, length(l) - .21, .05)){                       // a stag beetle, one year before its first duel
    float d = 1e3; for (int i = 0; i < 7; i++){ float t = float(i), w = -2.3 + t*.62 + .05*sin(gT*.7 + t); d = min(d, length(l - vec3(.080*cos(w), .022 + .072*sin(w), .010)) - .037 + .0016*t); } d = d*.95; put(res, d, M_GRUB, 0.); put(res, length(l - vec3(-.062, -.045, .025)) - .026, M_GRUB, 1.);
    vec3 v = vec3(l.x + .034, l.y + .018, abs(l.z - .012) - .020); put(res, sdCapsule(v, vec3(-.008, 0, 0), vec3(.034, .018, .006), .0045, .0025), M_GRUB, 1.); }
  own(res, O_EARTHWORM, 0.); l = f; if (!far(res, sdBox(f - vec3(1.82, .40, -.02), vec3(.21, .46, .08))*.88, .05)){             // earthworm: slides up and down its burrow
    float o = .5 + .5*sin(gT*.21), a = mix(.50, .80, o*(1. - gSnow)), e = mix(.03, .26, o), y = clamp(f.y, e, a), d = length(vec3(f.x - wormX(f.y), f.y - y, f.z + .026)) - mix(.014, .029, smoothstep(0., .13, min(y - e, (a - y)*1.4))); put(res, (d - .0013*sin(f.y*230.))*.66, M_WORM, a - f.y); }
  own(res, O_TRAPDOOR_SPIDER, 0.); float up_ = mix(.42, .70, smoothstep(.3, .9, gNight)*(1. - gSnow)); l = f - vec3(-2.36, up_, -.045);                                       // trapdoor spider: waits below by day, at the door by night
  if (!far(res, length(l) - .15, .05)){ float d = min(egg(l - vec3(0, -.040, 0), vec3(.040, .046, .038)), egg(l - vec3(0, .020, .006), vec3(.030, .030, .024))); vec3 m = vec3(abs(l.x), l.yz); for (int i = 0; i < 4; i++){ float t = float(i), w = .012*sin(gT*1.2 + t); vec3 k = vec3(.050, .052 - .026*t, .040); d = min(d, min(sdCapsule(m, vec3(.018, .026 - .008*t, .012), k, .0075, .006), sdCapsule(m, k, vec3(.066, .088 - .050*t + w, .010), .006, .0035))); } put(res, d*.88, M_SPIDER, 1.); }
  float open_ = .16 + .95*smoothstep(.3, .9, gNight)*(1. - gSnow); l = f - vec3(-2.36, .772, -.215); if (!far(res, length(l) - .24, .05)){ l.yz = vec2(cos(open_)*l.y - sin(open_)*l.z, sin(open_)*l.y + cos(open_)*l.z); put(res, max(length(l.xz - vec2(0, .115)) - .110, abs(l.y - .012) - .012)*.80, M_SOIL, 0.); }
}

// ---- Animals of the floor ---------------------------------------------------
void toad(inout vec3 res, vec3 q){
  own(res, O_TOAD, 0.);
  float br = .006*sin(gT*2.6); vec3 l = facing(q, vec4(TOAD.x, up(TOAD.xz) - .012 - .20*(1. - gNewt), TOAD.z, .42)); vec3 g = vec3(.05, .36, .52);
  if (gNewt < .02 || far(res, min(length(l - vec3(0, .10, .02)) - .29, sdCapsule(l, vec3(0, .16, .15), g, .03, .03)), .06)) return; vec3 m = vec3(abs(l.x), l.yz); float bump = .0035*sin(l.x*75.)*sin(l.y*70. + 1.)*sin(l.z*72.);
  float d = smin(egg(l - vec3(0, .105, -.04), vec3(.135 + br, .100, .150)), egg(l - vec3(0, .160, .105), vec3(.098, .062, .090)), .06); d = smin(d, length(m - vec3(.060, .205, .100)) - .030, .02);
  d = smin(d, sdCapsule(m, vec3(.100, .080, .070), vec3(.148, .040, .115), .034, .024), .02); d = smin(d, sdCapsule(m, vec3(.148, .040, .115), vec3(.128, .010, .175), .022, .014), .015); d = smin(d, egg(m - vec3(.135, .070, -.095), vec3(.055, .062, .100)), .02); d = smin(d, sdCapsule(m, vec3(.165, .012, -.06), vec3(.185, .010, .060), .020, .014), .015);
  put(res, (d - bump)*.60, M_TOAD, 0.); float blink = smoothstep(.97, 1., sin(gT*.9)); put(res, length(m - vec3(.066, .210, .108)) - .0285 + .006*blink, M_TOAD, blink > .5 ? 0. : 1.);
  if (gTongue > .01) put(res, sdCapsule(l, vec3(0, .145, .17), mix(vec3(0, .145, .17), g, gTongue), .009, .013), M_TOAD, 2.);
  if (gGnat > .02){ own(res, O_GNAT, 0.); vec3 v = l - g - .02*vec3(sin(gT*3.1), sin(gT*4.3), sin(gT*2.3))*gGnat; vec3 u = vec3(abs(v.x), v.yz); put(res, min(sdCapsule(v, vec3(0, 0, -.012), vec3(0, .002, .010), .005, .0065), max(length(u.xz - vec2(.020, -.004)) - .015, abs(u.y - .8*u.x*sin(gT*40.)) - .0018)*.6)*gGnat, M_ANT, 1.); }
}
// Stag beetle: y up, z forward, about .34 long with its jaws.
void stag(inout vec3 res, vec3 l, float ph, float z){
  own(res, O_STAG_BEETLE, ph);
  if (far(res, (length(l*vec3(1., 1.1, .82) - vec3(0, .05, .02)) - .19)*z, .05)) return; vec3 m = vec3(abs(l.x), l.yz); float gape = .016 + .010*sin(gT*1.7 + ph);
  put(res, egg(l - vec3(0, .055, -.060), vec3(.056, .042, .088))*z, M_STAG, 0.); put(res, min(egg(l - vec3(0, .056, .035), vec3(.050, .034, .030)), egg(l - vec3(0, .056, .076), vec3(.046, .026, .026)))*z, M_STAG, 1.);
  float d = min(sdCapsule(m, vec3(.026, .058, .090), vec3(.052 + gape, .068, .130), .0105, .0085), sdCapsule(m, vec3(.052 + gape, .068, .130), vec3(.014 + gape, .080, .184), .0085, .0038)); d = min(d, sdCapsule(m, vec3(.046 + gape, .070, .140), vec3(.026 + gape, .072, .146), .005, .003)); put(res, d*z, M_STAG, 2.);
  d = 1e3; for (int i = 0; i < 3; i++){ float f = float(i) - 1., s = .010*sin(gT*5. + ph + f*2.)*sign(l.x); vec3 k = vec3(.092, .070, -.010 - f*.052 + s), t = vec3(.128, .002, -.015 - f*.090 + s); d = min(d, min(sdCapsule(m, vec3(.040, .044, -.005 - f*.036), k, .0080, .0068), sdCapsule(m, k, t, .0068, .0038))); } put(res, d*z, M_STAG, 1.);
}
void duel(inout vec3 res, vec3 q){
  if (gDuel < .02) return; vec3 l = onLog(q) - vec3(-.30 + gPush, .335, 0); if (far(res, length(l*vec3(.62, 1., 1.)) - .29, .06)) return; float z = gDuel, r = .035*sin(gT*.9 + .5);
  vec3 a = l + vec3(.200, 0, 0), b = l - vec3(.200, 0, 0); a.xy += r*vec2(-a.y, a.x); b.xy += (r - .10)*vec2(-b.y, b.x);
  stag(res, vec3(-a.z, a.y, a.x)/z, 0., z*.98); stag(res, vec3(b.z, b.y, -b.x)/z, 2., z*.98);
}
void snail(inout vec3 res, vec3 q){
  own(res, O_SNAIL, 0.);
  vec3 l = facing(q, gSnail); if (far(res, length(l - vec3(0, .09, 0)) - .235, .06)) return; float w = .0025*sin(l.z*60. - gT*2.), hid = 1. - .85*gSnow; vec3 m = vec3(abs(l.x), l.yz);
  float d = smin(egg(l - vec3(0, .018, -.01), vec3(.040, .026 + w, .165*hid)), sdCapsule(l, vec3(0, .02, .06*hid), vec3(0, .070*hid, .140*hid), .026, .022), .03); d = min(d, sdCapsule(m, vec3(.010, .080, .145)*hid, vec3(.028, .145, .175 + .01*sin(gT*.8))*hid, .0060, .0050)); d = min(d, length(m - vec3(.028, .147, .176)*hid) - .0085*hid); put(res, d*.75, M_SNAIL, 0.);
  vec3 v = l - vec3(0, .108, -.040); float r = length(v.yz), a = atan(v.y, v.z), k = r - .085; d = length(vec2(max(r - .055, 0.), v.x*.86)) - .046 + .006*cos(a + r*110.)*smoothstep(.02, .05, r); d = min(d, egg(v - vec3(.030, .010, .004), vec3(.036, .046, .046))); put(res, d*.62, M_SHELL, fract(a/TAU + r*13.));
}
void centipede(inout vec3 res, vec3 q){                                                         // its body follows its own track
  own(res, O_CENTIPEDE, 0.);
  vec2 v = q.xz - RING; float r = length(v); if (far(res, max(abs(r - .36) - .13, abs(q.y + .13) - .13), .05)) return;
  float a = atan(v.y, v.x), h = gRound, back = mod(h - a, TAU); if (back > 5.6) back -= TAU; float L = 1.95, u = clamp(back, 0., L), wv = .022*sin(5.*a), R = .36 + wv, y = low(RING + R*vec2(cos(a), sin(a))) + .026;
  float at = h - u; vec3 c = vec3((.36 + .022*sin(5.*at))*cos(at), 0, (.36 + .022*sin(5.*at))*sin(at)); float seg = .0025*cos(back*.36/.042*TAU);
  vec3 w = vec3(v.x - c.x, (q.y - y)*1.35, v.y - c.z); float d = length(w) - .024 + .008*smoothstep(1.2, L, u) - seg; put(res, d*.60, M_CENTI, 0.);
  if (back > -.02 && back < L){                                                                 // legs in waves
    float g = .042/.36, n = floor(back/g) + .5, s = sign(r - R), x = (back - n*g)*.36, sw = .012*sin(gT*9. + n*.9 + s); vec3 l = vec3(abs(r - R), q.y - y, x); d = min(sdCapsule(l, vec3(.015, .0, 0), vec3(.044, .010, sw*.5), .0042, .0034), sdCapsule(l, vec3(.044, .010, sw*.5), vec3(.072, -.022, sw), .0034, .0018)); put(res, d*.62, M_CENTI, 1.); }
  vec2 H = vec2(cos(h), sin(h)), F = vec2(-H.y, H.x); vec3 l = vec3(dot(v - H*(.36 + .022*sin(5.*h)), H), q.y - y, dot(v, F)); vec3 m = vec3(abs(l.x), l.yz); d = min(egg(l, vec3(.030, .020, .028)), min(sdCapsule(m, vec3(.012, .004, .020), vec3(.050, .030, .075), .0034, .0026), sdCapsule(m, vec3(.050, .030, .075), vec3(.085, .012, .125), .0026, .0016))); put(res, d*.90, M_CENTI, 2.);
}
void newt(inout vec3 res, vec3 q){                                                              // a fire salamander by the puddle
  own(res, O_SALAMANDER, 0.);
  if (gNewt < .02) return; vec3 l = facing(q, vec4(1.98, low(vec2(1.98, 1.50)) - .10*(1. - gNewt), 1.50, -1.05)); if (far(res, length(l*vec3(.9, 1., .62)) - .30, .06)) return;
  float b = .05*sin(l.z*6. + .5) + .012*sin(gT*.6)*l.z*4.; l.x -= b; vec3 m = vec3(abs(l.x), l.yz); float br = .003*sin(gT*2.);
  float d = smin(sdCapsule(l, vec3(0, .052, .10), vec3(0, .050, -.13), .040 + br, .036), egg(l - vec3(0, .064, .185), vec3(.044, .030, .058)), .04); d = smin(d, sdCapsule(l, vec3(0, .048, -.14), vec3(0, .022, -.43), .031, .008), .03);
  for (int i = 0; i < 2; i++){ float z = i == 0 ? .095 : -.115, w = i == 0 ? .03 : -.03; d = smin(d, sdCapsule(m, vec3(.030, .045, z), vec3(.092, .038, z + w), .015, .012), .015); d = min(d, sdCapsule(m, vec3(.092, .038, z + w), vec3(.108, .006, z + w*2.2), .012, .009)); }
  put(res, d*.72, M_NEWT, 0.); put(res, length(m - vec3(.031, .083, .200)) - .0125, M_NEWT, 1.);
}
void striders(inout vec3 res, vec3 q){
  if (gNewt < .02 || far(res, max(length(q.xz - POOL) - .55, abs(q.y - POOL_Y - .03) - .05), .05)) return;
  for (int i = 0; i < 3; i++){ own(res, O_POND_SKATER, float(i)); float f = float(i), w = f*2.1 + .20*gT + .30*sin(gT*1.4 + f); vec3 l = facing(q, vec4(POOL.x + (.12 + .10*f)*cos(w), POOL_Y, POOL.y + (.10 + .07*f)*sin(w), w*1.3)); if (length(l) - .13 > res.x) continue; vec3 m = vec3(abs(l.x), l.yz);
    float d = sdCapsule(l, vec3(0, .026, -.032), vec3(0, .026, .030), .0050, .0065); d = min(d, sdCapsule(m, vec3(.004, .026, .004), vec3(.045, .032, .034), .0022, .0019)); d = min(d, sdCapsule(m, vec3(.045, .032, .034), vec3(.088, .001, .070), .0019, .0015)); d = min(d, sdCapsule(m, vec3(.004, .026, -.006), vec3(.045, .032, -.040), .0022, .0019)); d = min(d, sdCapsule(m, vec3(.045, .032, -.040), vec3(.080, .001, -.085), .0019, .0015)); put(res, d*gNewt, M_STRIDER, 0.); }
}

// ---- The bush, its caterpillar, and what comes of it -------------------------
vec3 stemAt(float y){ return vec3(BUSH.x + .10*sin(y*2.2), y, BUSH.y - .05*y); }
void bush(inout vec3 res, vec3 q){
  own(res, O_BUSH, 0.);
  float h0 = up(BUSH); vec3 l = q - vec3(BUSH.x, h0, BUSH.y); if (far(res, max(length(l.xz) - .52, l.y - 1.22), .07)) return; float z = .60 + .40*gGrow, open_ = pulse(gS, .04, .16, .66, .76), y = clamp(l.y, -.03, 1.02*z);
  vec3 c = stemAt(y) - vec3(BUSH.x, 0, BUSH.y); put(res, (length(l - c) - .022 + .010*y)*.90, M_TWIG, 0.);
  if (open_ > .03) for (int i = 0; i < 7; i++){ float f = float(i), t = (.26 + .125*f)*z, w = f*2.4 + .5; vec3 v = l - (stemAt(t) - vec3(BUSH.x, 0, BUSH.y)); float s = sin(w), k = cos(w); v = vec3(k*v.x - s*v.z, v.y - .35*(s*v.x + k*v.z), s*v.x + k*v.z); float L = .40*open_*(1. - .06*f); if (length(v - vec3(0, 0, .5*L)) - .26 > res.x) continue; v.y += .010*sin(gT*1.3 + f)*v.z*3.; put(res, leaf(v, L, .100*open_, -.40)*.86, M_LEAF, 2. + fract(f*.37)); }
  if (gCat > .02){ own(res, O_CATERPILLAR, 0.); float u = .42 + .10*sin(gT*.12), d = 1e3; for (int i = 0; i < 8; i++){ float f = float(i), y0 = u + .027*f + .004*sin(gT*2.4 - f*.8); vec3 a = stemAt(y0*z) - vec3(BUSH.x, 0, BUSH.y) + vec3(-.024 - .010*max(sin(gT*2.4 - f*.8), 0.), 0, .030); d = min(d, length(l - a) - .0215*gCat); } put(res, d*.95, M_CATER, l.y); }
  if (gChrys > .02){ own(res, O_CHRYSALIS, 0.); vec3 a = stemAt(.70*z) - vec3(BUSH.x, 0, BUSH.y) + vec3(-.045, 0, .035); put(res, egg(l - a, vec3(.026, .055, .026)*gChrys), M_CATER, 9.); }
}
void wings(inout vec3 res, vec3 q, vec4 at, float z, float id){                                 // butterfly by day, moth by night
  own(res, id > .5 ? O_MOTH : O_BUTTERFLY, 0.);
  if (z < .02 || far(res, length(q - at.xyz) - .20, .06)) return; vec3 l = facing(q, at)/z; float a = .25 + .95*sin(gT*(id > .5 ? 17. : 9.)); vec3 m = vec3(abs(l.x), l.yz), v = vec3(cos(a)*m.x + sin(a)*m.y, cos(a)*m.y - sin(a)*m.x, m.z);
  float d = max(min(length((v.xz - vec2(.080, .034))*vec2(.72, 1.05)) - .056, length((v.xz - vec2(.056, -.048))*vec2(.9, .9)) - .044), abs(v.y) - .0026)*.70; put(res, d*z, M_WING, id + clamp(length(v.xz)*3.5, 0., .99));
  put(res, min(sdCapsule(l, vec3(0, 0, -.055), vec3(0, .002, .040), .0065, .0085), sdCapsule(m, vec3(.003, .004, .045), vec3(.026, .020, .088), .0018, .0016))*z, M_BODY, id);
}
void dragonfly(inout vec3 res, vec3 q){
  own(res, O_DRAGONFLY, 0.);
  if (gHover < .02 || far(res, length(q - gDrag.xyz) - .25, .06)) return; float z = gHover; vec3 l = facing(q, gDrag)/z, m = vec3(abs(l.x), l.yz); float a = .22*sin(gT*31.), b = .22*sin(gT*31. + 1.6);
  float d = max(length((m.xz - vec2(.110, .034 - .06*m.x))*vec2(.235, 1.)) - .0215, abs(m.y - a*m.x - .012) - .0020); d = min(d, max(length((m.xz - vec2(.105, -.012 - .20*m.x))*vec2(.235, 1.)) - .0245, abs(m.y - b*m.x - .010) - .0020)); put(res, d*.80*z, M_DRAGON, 1.);
  d = min(sdCapsule(l, vec3(0, 0, -.02), vec3(0, .004, .035), .0165, .0175), sdCapsule(l, vec3(0, 0, -.03), vec3(0, .008, -.215), .0085, .0065)); put(res, d*z, M_DRAGON, 0.); put(res, (length(m - vec3(.013, .006, .058)) - .0155)*z, M_DRAGON, 2.);
}

// ---- Odds and ends -----------------------------------------------------------
vec3 onWeb(vec3 q){ vec3 l = q - WEB; return vec3(.90*l.x + .436*l.z, l.y, .90*l.z - .436*l.x); }                      // z is out of the web
void twigs(inout vec3 res, vec3 q){                                                             // the frame of the web, and its owner
  own(res, O_TWIGS, 0.);
  vec3 l = onWeb(q); if (!far(res, sdBox(l - vec3(0, -.08, 0), vec3(.66, .84, .14)), .07)){
    float d = min(sdCapsule(l, vec3(-.52, -.86, 0), vec3(-.60, .15, .01), .030, .020), sdCapsule(l, vec3(-.60, .15, .01), vec3(-.18, .70, 0), .020, .010)); d = min(d, min(sdCapsule(l, vec3(.46, -.86, 0), vec3(.56, .12, 0), .026, .017), sdCapsule(l, vec3(.56, .12, 0), vec3(.28, .66, 0), .017, .008))); d = min(d, sdCapsule(l, vec3(.55, .10, 0), vec3(.63, .34, -.05), .011, .005)); put(res, (d - .003*sin(l.y*60.)*sin(l.x*50.))*.90, M_TWIG, 1.);
    float s = 1. - gSnow; own(res, O_SPIDER, 0.); vec3 v = l - vec3(.012*sin(gT*.7), .0, .018), m = vec3(abs(v.x), v.yz); if (s > .05 && length(v) - .13 < res.x){ d = min(egg(v - vec3(0, .026, .006), vec3(.028, .034, .026)), egg(v - vec3(0, -.018, .004), vec3(.017, .019, .014))); for (int i = 0; i < 4; i++){ float f = float(i); vec3 k = vec3(.048, .038 - .032*f, .026), t = vec3(.076, .072 - .054*f, -.012); d = min(d, min(sdCapsule(m, vec3(.010, -.010 - .004*f, .004), k, .0042, .0034), sdCapsule(m, k, t, .0034, .0020))); } put(res, d*.90, M_SPIDER, 0.); }
  }
}
void acorn(inout vec3 res, vec3 q, vec4 at, float tilt){
  own(res, O_ACORN, at.x);
  vec3 l = facing(q, at); if (far(res, length(l) - .17, .06)) return; l.yz = vec2(cos(tilt)*l.y - sin(tilt)*l.z, sin(tilt)*l.y + cos(tilt)*l.z);
  put(res, egg(l, vec3(.068, .100, .068)), M_ACORN, 0.); put(res, (max(length(l*vec3(1., .85, 1.)) - .084, .030 - l.y) - .003*sin(atan(l.z, l.x)*12.)*sin(l.y*120.))*.80, M_ACORN, 1.); put(res, sdCapsule(l, vec3(0, .09, 0), vec3(.012, .135, 0), .010, .008), M_ACORN, 1.);
}
// Beads of dew: place from DROP, radius. The heights follow the curve of the leaf.
const vec4 DEW[7] = vec4[7](vec4(0.03, -0.149, 0.02, 0.080), vec4(-0.17, -0.181, -0.03, 0.046), vec4(0.19, -0.158, -0.04, 0.036), vec4(-0.03, -0.162, -0.13, 0.026), vec4(0.12, -0.144, 0.12, 0.024), vec4(-0.27, -0.205, 0.05, 0.020), vec4(0.31, -0.131, 0.03, 0.018));
vec3 onLeaf(vec3 l){ vec3 v = l - vec3(-.43, -.225, .06); return vec3(.98*v.z + .17*v.x, v.y, .98*v.x - .17*v.z); }
void dewAndLeaf(inout vec3 res, vec3 q){
  own(res, O_LEAF, .5);
  vec3 l = q - DROP; if (far(res, sdBox(l - vec3(0, -.15, 0), vec3(.53, .19, .44)), .07)) return; put(res, leaf(onLeaf(l), .88, .26, .10)*.95, M_LEAF, 1.4);
  float wet = 1. - gSnow; if (wet < .15) return;                                                  // none in the frost
  for (int i = 0; i < 7; i++){ own(res, O_DEWDROP, float(i)); vec4 D = DEW[i]; D.y -= .5*D.w*gSnow; D.w *= wet; put(res, egg(l - D.xyz, D.w*vec3(1., .74, 1.)), M_DROP, float(i)); }
}
void stones(inout vec3 res, vec3 q){
  own(res, O_STONE, step(-.5, q.x) + step(1.7, q.x));      // the two in the middle touch
  if (!far(res, sdBox(q - vec3(.4, -.06, 1.35), vec3(2.6, .20, .32)), .08)){ float d = egg(q - vec3(-1.72, -.13, 1.44), vec3(.24, .13, .17)); d = min(d, egg(q - vec3(.98, -.15, 1.28), vec3(.17, .10, .12))); d = min(d, egg(q - vec3(2.42, -.16, 1.42), vec3(.19, .12, .15))); d = min(d, egg(q - vec3(.72, -.17, 1.38), vec3(.10, .07, .09))); put(res, d*.95, M_PEBBLE, .33); }
}
void roots(inout vec3 res, vec3 f){                                                             // hang out of the bank
  own(res, O_ROOT, f.x > 1.6 ? 0. : f.x > 0. ? 1. : f.x > -1.6 ? 2. : 3.);
  if (!far(res, max(abs(f.z) - .07, abs(f.y - .28) - .46)*.88, .05)){
    float d = 1e3; for (int i = 0; i < 4; i++){ vec4 a = i == 0 ? vec4(2.32, .10, -.10, .030) : i == 1 ? vec4(.88, -.10, .55, .022) : i == 2 ? vec4(-1.35, .06, .34, .020) : vec4(-1.86, .16, .02, .026); float t = clamp((.74 - f.y)/(.74 - a.z), 0., 1.), x = a.x + a.y*t + .045*sin(t*9. + a.x*5.)*t; d = min(d, length(vec3(f.x - x, max(abs(f.y - .5*(.74 + a.z)) - .5*(.74 - a.z), 0.), f.z - .004)) - a.w*(1.05 - .8*t)); } put(res, d*.60, M_ROOT, 0.); }
}

// ---- f(x, y, z, t) -> distance, material, instance -------------------------
vec3 map(vec3 p){
  vec3 q = loc(p), res = vec3(sdCyl(p - vec3(0, -.64, 0), 3.28, .14, .035), M_PLINTH, 0.);
  gUp = up(q.xz); gLow = low(q.xz); gCut = cut(q.x); vec3 f = vec3(q.xy, q.z - gCut);
  soil(res, p, q, f);
  own(res, 0., 0.);                             // the ground ends here
  // One test for each level before the many tests inside it.
  if (!far(res, max(.64 - q.y, q.z - 1.12), .10)){                                             // the forest floor and all that stands on it
    log_(res, q);
    agarics(res, q);
    bonnets(res, q, vec3(.22, .72, -.62), .15, 0.);
    bonnets(res, q, vec3(-.88, 1.32, -.62), .10, 8.);
    puffs(res, q);
    bush(res, q);
    fern(res, q, vec2(1.72, -1.62), 1.02, 1.);
    fern(res, q, vec2(-2.28, -.28), .86, 2.);
    trail(res, q);
    toad(res, q);
    duel(res, q);
    snail(res, q);
    twigs(res, q);
    acorn(res, q, vec4(-1.12, .795, .62, .6), 1.25);
    acorn(res, q, vec4(1.42, .86, .16, 2.4), 1.40);
  }
  if (!far(res, max(max(f.z - .12, -.52 - f.z)*.88, q.y - 1.12), .08)){                          // the cut bank
    roots(res, f);
    if (gCoarse < .5) nest(res, f);
    neighbours(res, f);
  }
  if (!far(res, max(.96 - q.z, q.y - .42), .10)){                                               // the hollow in front
    stones(res, q);
    centipede(res, q);
    newt(res, q);
    striders(res, q);
    dewAndLeaf(res, q);
    acorn(res, q, vec4(-1.95, -.115, 1.95, 1.9), 1.35);
  }
  litter(res, q);
  if (gCoarse < .5) sprouts(res, q);
  wings(res, q, gBut, gFlit, 0.);
  wings(res, q, gMothAt, gMoth*.85, 1.);
  dragonfly(res, q);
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

// What rays() below found out about this pixel, for the shading that follows.
float gAO, gSun; vec4 gMirror;

// ---- Shading ---------------------------------------------------------------

vec3 backdrop(vec3 rd){                                                                        // the rest of the forest, out of focus
  float a = atan(rd.x, rd.z), tr = noise(vec2(a*7., 1.))*.6 + noise(vec2(a*17., 5.))*.4, y = smoothstep(-.35, .5, rd.y);
  vec3 day = mix(vec3(.085, .105, .055), mix(vec3(.17, .27, .11), vec3(.30, .22, .085), gGold), y); day = mix(day, vec3(.55, .60, .62), .6*gSnow); day *= .72 + .5*smoothstep(.35, .65, tr);
  vec3 night = mix(vec3(.012, .022, .030), vec3(.020, .040, .062), y)*(.7 + .5*tr);
  return mix(day*(1. - .35*gRain), night, gNight);
}
vec3 skyLight(){ return mix(mix(vec3(.25, .33, .25), vec3(.34, .40, .48), gSnow), vec3(.060, .090, .16), gNight)*(1. - .15*gRain); }
// Sun through leaves far above: moving patches. The shafts in the air use the same function.
float canopy(vec3 p){ vec2 u = p.xz - gL.xz/gL.y*(p.y - .7); u += .05*sin(gT*.35 + u.yx*1.5); return mix(smoothstep(.34, .66, noise(u*1.15 + 3.)*.62 + noise(u*2.9 + 7.)*.38), .75, .8*gSnow); }

struct Surf { vec3 col, glow; float spec, gloss; };
float crust(vec3 q, vec3 n, float f){ n = abs(n); n /= n.x + n.y + n.z; return noise(q.zy*f + 5.)*n.x + noise(q.xz*f)*n.y + noise(q.xy*f + 9.)*n.z; }
// Threads of fungus through the soil. At night, signals run along them.
float threads(vec2 u, out float beat){ float w = noise(u*2.1)*2.6, a = abs(noise(u*5.2 + w) - .5), b = abs(noise(u*9.5 - w + 11.) - .5); beat = pow(.5 + .5*sin(noise(u*1.7 + 3.)*22. - gT*1.3), 8.); return max(smoothstep(.030, .006, a), .6*smoothstep(.034, .008, b)); }
void earth(vec3 u, vec3 n, float deep, inout Surf s){                                          // u: along the cut, height, into it
  float nz = noise(u.xy*30.)*.6 + noise(u.xy*77.)*.4, w = deep + .05*sin(u.x*3.) + .03*noise(u.xy*7.);
  vec3 c = mix(vec3(.050, .036, .026), vec3(.150, .092, .052), smoothstep(.05, .17, w)); c = mix(c, vec3(.32, .185, .085), smoothstep(.34, .52, w)); c = mix(c, vec3(.30, .235, .165), smoothstep(.70, .84, w)); c *= .66 + .68*nz;
  vec2 g = u.xy*8.5, i = floor(g), e = fract(g) - .3 - .4*h22(i); float k = h21(i + 5.), st = smoothstep(.27, .20, length(e*vec2(1., 1.3))*(1.3 - .4*k))*step(1. - .22 - .30*smoothstep(.5, .9, w), k); c = mix(c, mix(vec3(.20, .185, .165), vec3(.36, .27, .18), fract(k*9.))*(.7 + .5*nz + .9*e.y), st);
  float beat, th = threads(u.xy, beat)*smoothstep(.03, .10, deep)*smoothstep(.85, .45, deep)*(1. - st); c = mix(c, vec3(.60, .55, .45), th*.38); s.glow += vec3(.10, .62, .42)*th*(.05 + .75*beat)*gNight*(.35 + .65*gBonnet);
  vec2 am = u.xy - vec2(.74, -.03); float r = length(am), a = atan(am.y, am.x); if (r < .092){ float sp = fract(log(max(r, .004))*1.35 - a/TAU); c = mix(vec3(.46, .38, .27), vec3(.20, .14, .09), smoothstep(.30, .0, min(sp, 1. - sp)*1.6))*(.75 + .35*step(.45, fract(a*4.5 + r*30.))); }     // an old neighbour, in stone
  s.col = c;
}
void floorColor(vec3 p, vec3 n, vec3 q, float id, inout Surf s){
  float nz = crust(q, n, 13.)*.55 + crust(q, n, 41.)*.45, R = length(p.xz); vec2 m = q.xz;
  bool rim = R > SEA_R - .004, bank = id < .5 && n.y < .62 && q.y < up(m) - .012; if (rim || bank){ float h = id < .5 ? up(m) : up(m - vec2(0, 1.2)); earth(vec3(rim ? atan(p.z, p.x)*3.1 : q.x, q.y, 0), n, h - q.y, s); if (bank && q.z - cut(q.x) < -.03) s.col *= .75; return; }
  if (id > .5){ vec3 c = mix(vec3(.13, .090, .058), vec3(.30, .22, .145), nz); float wet = smoothstep(.09, .0, q.y - POOL_Y); vec2 g = m*17., i = floor(g); float k = h21(i), pe = smoothstep(.33, .24, length(fract(g) - .3 - .4*h22(i + 2.)))*step(.74, k); c = mix(c, mix(vec3(.13, .125, .115), vec3(.30, .24, .17), fract(k*7.))*(.6 + .6*nz), pe*.85); c = mix(c, vec3(.13, .22, .055)*(.7 + .7*nz), .8*smoothstep(.56, .70, noise(m*2.1 + 9.))*(1. - wet)); s.col = c*(1. - .45*wet); s.spec = .25*wet; s.gloss = 30.; return; }
  float moss = smoothstep(.36, .56, noise(m*1.3 + 4.) + .25*(nz - .5) + .18*hill(m, vec2(1.35, -.5), 1.5)); vec3 hum = mix(vec3(.080, .050, .032), vec3(.24, .145, .080), nz);
  vec2 g = m*7., gi = floor(g), gu = fract(g) - .5; float ga = TAU*h21(gi + 8.); gu = mat2(cos(ga), -sin(ga), sin(ga), cos(ga))*gu; float nd = smoothstep(.030, .012, abs(gu.x + .25*gu.y*gu.y))*smoothstep(.36, .33, abs(gu.y))*step(.35, h21(gi)); hum = mix(hum, vec3(.40, .24, .11), .6*nd);                      // fallen needles
  vec3 gr = mix(vec3(.028, .070, .012), vec3(.15, .27, .040), nz*nz*1.5); s.col = mix(hum, gr, moss*(1. - .35*gGold)); float cr = length(m - HOLE); s.col = mix(s.col, vec3(.33, .20, .11)*(.55 + .8*crust(q, n, 70.)), smoothstep(.25, .15, cr));
}
// ---- Dew ---------------------------------------------------------------------
// Clear water: the leaf shows through, dark towards the light and bright on the far side where the sun gathers,
// with the open sky mirrored on top and along the rim.
vec3 dewdrop(vec3 rd, vec3 n, vec3 p){
  vec3 amb = skyLight(), sun = gLCol*canopy(p)*gSun, away_ = normalize(vec3(-gL.x, -.25, -gL.z)), rl = reflect(rd, n); float face = max(dot(n, -rd), 0.), far_ = .5 + .5*dot(n, away_);
  vec3 leaf_ = mix(vec3(.20, .34, .12), vec3(.52, .36, .14), gGold), c = leaf_*(sun*.5 + amb)*mix(.30, 1.25, far_) + vec3(.55, .66, .60)*(sun + .5*amb)*pow(far_, 7.);
  vec3 sky = (amb*2.1 + gLCol*.16)*vec3(.92, 1., 1.06);
  c *= mix(.45, 1., smoothstep(.10, .50, face)); c = mix(c, mix(backdrop(rl)*1.3, sky, smoothstep(.0, .55, rl.y)), .10 + .75*pow(1. - face, 2.5));
  c = mix(c, sky*1.25, .75*smoothstep(.90, .95, dot(n, normalize(vec3(-.35, .85, .30) - rd*.6))));        // a gap in the leaves above
  return c + gLCol*4.*gSun*pow(max(dot(n, normalize(gL - rd)), 0.), 500.);
}
Surf surface(vec4 hit, vec3 p, vec3 n){
  float m = hit.y, id = hit.z; vec3 q = loc(p), ln = loc(n); Surf s = Surf(vec3(.5), vec3(0), .03, 12.); float nz = noise(q.xz*40. + q.y*33.), fresh = 1. - gGold;
  if (m == M_SOIL) floorColor(p, ln, q, id, s);
  else if (m == M_LOG){ vec3 l = onLog(q); float a = atan(l.z, l.y), g = noise(vec2(a*9., l.x*5.))*.6 + noise(vec2(a*23., l.x*14.))*.4, r = length(l.yz); s.col = mix(vec3(.050, .034, .023), vec3(.235, .160, .105), g); if (r < .29 || abs(l.x) > 1.08) s.col = mix(vec3(.40, .26, .13), vec3(.20, .12, .06), noise(vec2(r*60. + 2.*g, a*1.5)));
    s.col = mix(s.col, mix(vec3(.06, .13, .025), vec3(.25, .40, .07), nz)*(1. - .25*gGold), step(.29, r)*smoothstep(.45, .80, ln.y + .7*(noise(vec2(l.x*5., a*2.)) - .4))); s.col = mix(s.col, vec3(.40, .45, .33)*(.7 + .5*nz), .75*step(.29, r)*smoothstep(.64, .70, crust(l + 4., vec3(0, l.yz), 7.)));
    float sl = gBonnet*smoothstep(.026, .0, abs(noise(vec2(l.x*6., a*3.) + 1.4*noise(vec2(l.x*3., a))) - .5))*smoothstep(.25, .6, l.x)*step(.29, r); s.col = mix(s.col, vec3(.94, .74, .06), sl); }      // slime mould, looking for food
  else if (m == M_SHELF){ float k = fract(id); s.col = ln.y > .2 ? mix(mix(vec3(.24, .12, .06), vec3(.72, .42, .16), .5 + .5*sin(k*34.)), vec3(.96, .88, .68), smoothstep(.80, .95, k)) : vec3(.86, .78, .62); }
  else if (m == M_CAP){ int i = int(id); float k = fract(id)/.9; if (ln.y < -.05){ vec4 A = AGARIC[i]; float a = atan(q.z - A.y, q.x - A.x); s.col = vec3(.90, .85, .72)*(.62 + .38*smoothstep(.2, .5, abs(fract(a*14.) - .5))); }
    else { vec4 A = AGARIC[i]; vec2 u = (q.xz - A.xy)/(A.w*gShroom)*3.1; vec2 c = floor(u), f = fract(u); float sp = 1e3; for (int j = 0; j < 9; j++){ vec2 o = vec2(j % 3, j/3) - 1., h = h22(c + o + float(i)*13.); sp = min(sp, length(o + h - f) - .13 - .18*h21(c + o + 4.)); }
      s.col = mix(mix(vec3(.78, .045, .020), vec3(.90, .23, .035), smoothstep(.55, 1., k)), vec3(.95, .90, .78), smoothstep(.05, -.03, sp)); s.spec = .55*(1. - gSnow); s.gloss = 45.; } }
  else if (m == M_STEM) s.col = id > 4.5 ? vec3(.62, .55, .46) : vec3(.90, .87, .78)*(.78 + .25*noise(vec2(atan(q.z, q.x)*70., q.y*9.)));
  else if (m == M_BONNET){ vec3 c = mix(vec3(.60, .46, .34), vec3(.80, .72, .58), fract(id*.37)); s.col = c*(.80 + .2*nz); s.glow = vec3(.16, 1., .46)*gNight*gBonnet*(ln.y < .1 ? 1.15 : .55)*(.85 + .15*sin(gT*.8 + id)); }
  else if (m == M_PUFF) s.col = vec3(.86, .82, .72)*(.76 + .3*nz);
  else if (m == M_FERN){ float t = fract(id)/.9; s.col = mix(mix(vec3(.030, .115, .018), vec3(.13, .30, .045), t*.8 + .3*nz), mix(vec3(.30, .13, .035), vec3(.52, .29, .07), nz), smoothstep(.25, .9, gGold)); s.col = mix(s.col, vec3(.36, .42, .10), 1. - smoothstep(.2, .8, gFern)); }
  else if (m == M_LEAF){ float k = fract(id); vec3 dead = k < .3 ? vec3(.46, .20, .065) : k < .55 ? vec3(.36, .21, .10) : k < .8 ? vec3(.56, .27, .05) : vec3(.48, .10, .04); vec3 c = id > 1.9 ? mix(vec3(.13, .33, .045), vec3(.62, .33, .045), smoothstep(.0, .5, gGold)) : id > 1. ? mix(vec3(.20, .40, .07), vec3(.66, .36, .07), gGold) : mix(vec3(.24, .155, .09), dead, .35 + .65*gGold); s.col = c*(.45 + .85*crust(q, ln, 17.))*(n.y > 0. ? 1. : .8); s.spec = .12; s.gloss = 20.; }
  else if (m == M_GRASS) s.col = mix(mix(vec3(.05, .15, .02), vec3(.30, .50, .09), smoothstep(0., .22, q.y - ground(q.xz))), vec3(.52, .44, .20), .75*gGold);
  else if (m == M_CLOVER) s.col = id > 2. ? vec3(.62, .36, .10) : id > 1. ? vec3(.52, .14, .06) : mix(vec3(.14, .38, .06), vec3(.42, .60, .14), nz)*(1. - .4*gGold);
  else if (m == M_PEBBLE) s.col = mix(mix(vec3(.15, .155, .15), vec3(.33, .28, .21), fract(id*9.))*(.55 + .75*crust(q, ln, 26.)), vec3(.10, .17, .045), .75*smoothstep(.50, .66, crust(q, ln, 9.))*smoothstep(-.2, .5, ln.y));
  else if (m == M_ANT){ s.col = id > 1.5 ? vec3(.36, .10, .035) : id > .5 ? vec3(.40, .125, .040) : vec3(.29, .075, .030); s.spec = .6; s.gloss = 35.; }
  else if (m == M_LOAD) s.col = mix(vec3(.20, .50, .06), vec3(.50, .66, .14), fract(id*7.))*(.8 + .3*nz);
  else if (m == M_BROOD){ s.col = id > 1.5 ? vec3(.74, .54, .32) : vec3(.93, .89, .78); s.spec = .4; s.gloss = 30.; }
  else if (m == M_GARDEN){ s.col = mix(vec3(.58, .62, .52), vec3(.90, .90, .82), nz); s.col = mix(s.col, vec3(.24, .38, .10), .7*smoothstep(.62, .74, noise(q.xy*31.))); s.glow = vec3(.10, .40, .28)*.10*gNight; }
  else if (m == M_SEED) s.col = mix(vec3(.72, .48, .16), vec3(.40, .20, .07), step(.6, id))*(.8 + .3*nz);
  else if (m == M_APHID){ s.col = vec3(.52, .72, .18); s.spec = .5; s.gloss = 30.; }
  else if (m == M_WORM){ s.col = mix(vec3(.66, .30, .25), vec3(.86, .52, .42), .5 + .5*sin(q.y*115.)); if (abs(id - .20) < .035) s.col = vec3(.88, .50, .32); s.spec = .5; s.gloss = 25.; }
  else if (m == M_GRUB){ s.col = id > .5 ? vec3(.52, .23, .07) : vec3(.93, .87, .70)*(.90 + .1*nz); s.spec = .4; }
  else if (m == M_TOAD){ s.col = id > 1.5 ? vec3(.88, .32, .32) : id > .5 ? vec3(.88, .56, .10) : mix(mix(vec3(.23, .17, .085), vec3(.42, .33, .17), nz), vec3(.70, .62, .42), smoothstep(.15, -.35, ln.y)); s.spec = id > .5 ? .9 : .2; s.gloss = id > .5 ? 60. : 15.;
    if (id > .5 && id < 1.5){ vec3 l = facing(q, vec4(TOAD.x, up(TOAD.xz) - .012, TOAD.z, .42)); if (length((vec2(l.y - .213, l.z - .112))*vec2(2.2, 1.)) < .016) s.col = vec3(.01); } }
  else if (m == M_STAG){ s.col = id < .5 ? vec3(.20, .055, .020) : id < 1.5 ? vec3(.030, .022, .020) : vec3(.34, .085, .030); s.spec = 1.1; s.gloss = 38.; }
  else if (m == M_SNAIL){ s.col = mix(vec3(.50, .42, .31), vec3(.33, .27, .20), nz); s.spec = .5; s.gloss = 25.; }
  else if (m == M_SHELL){ s.col = mix(vec3(.86, .68, .36), vec3(.38, .18, .07), smoothstep(.10, .03, abs(id - .5)) + .25*nz); s.spec = .6; s.gloss = 40.; }
  else if (m == M_SPIDER){ s.col = id > .5 ? vec3(.20, .115, .070)*(.7 + .6*nz) : vec3(.56, .33, .12); if (id < .5){ vec3 l = onWeb(q); if (l.y > .0 && l.z > .0 && min(abs(l.x)*.8, abs(l.y - .036)) < .0045) s.col = vec3(.96, .92, .80); } }
  else if (m == M_CENTI){ s.col = id > 1.5 ? vec3(.52, .10, .030) : id > .5 ? vec3(.84, .56, .14) : vec3(.46, .15, .050); s.spec = .8; s.gloss = 35.; }
  else if (m == M_WING){ float k = fract(id); if (id < 1.){ s.col = mix(vec3(.96, .42, .04), vec3(.98, .72, .18), smoothstep(.3, .6, k)*nz); s.col = mix(s.col, vec3(.035, .025, .02), smoothstep(.46, .52, k) + smoothstep(.25, .32, abs(fract(k*7.) - .5))*.0); if (k > .55 && nz > .56) s.col = vec3(.95, .93, .86); } else s.col = mix(vec3(.62, .66, .48), vec3(.86, .84, .66), .5 + .5*sin(k*24.)); }
  else if (m == M_BODY) s.col = id > .5 ? vec3(.80, .76, .62) : vec3(.07, .05, .04);
  else if (m == M_DRAGON){ s.col = id > 1.5 ? vec3(.10, .34, .30) : id > .5 ? vec3(.36, .47, .52) : fract(q.x*0. + length(q - gDrag.xyz)*26.) < .22 ? vec3(.03, .05, .07) : vec3(.05, .42, .78); s.spec = 1.; s.gloss = 45.; if (id > .5 && id < 1.5) s.glow = vec3(.05, .07, .08)*(1. - gNight); }
  else if (m == M_CATER){ s.col = id > 8. ? mix(vec3(.30, .48, .14), vec3(.80, .66, .22), smoothstep(.6, .9, nz)) : mix(vec3(.42, .66, .10), vec3(.045, .04, .03), step(.62, fract((id - .10*sin(gT*.12))*37.))); s.spec = .3; }
  else if (m == M_ACORN){ s.col = id > .5 ? vec3(.34, .24, .14)*(.7 + .6*nz) : vec3(.52, .28, .085)*(.86 + .25*nz); s.spec = id > .5 ? 0. : .6; s.gloss = 35.; }
  else if (m == M_NEWT){ s.col = id > .5 ? vec3(.01) : mix(vec3(.020, .020, .024), vec3(.98, .72, .02), smoothstep(.54, .58, noise(q.xz*19. + 6.)*smoothstep(-.2, .4, ln.y) + .06)); s.spec = .9; s.gloss = 45.; }
  else if (m == M_ROOT) s.col = mix(vec3(.30, .195, .115), vec3(.52, .38, .24), nz);
  else if (m == M_STRIDER) s.col = vec3(.055, .045, .035);
  else if (m == M_TWIG) s.col = id > .5 ? mix(vec3(.12, .085, .060), vec3(.33, .25, .175), nz) : mix(vec3(.26, .20, .10), vec3(.30, .34, .12), nz);
  else if (m == M_PLINTH){
    float a = atan(p.z, p.x), brass = smoothstep(.022, .018, abs(p.y + .60))*step(3.2, length(p.xz));
    s.col = mix(vec3(.060, .046, .030)*(.65 + .7*noise(vec2(a*5., p.y*60.))), vec3(.62, .40, .14), brass); s.spec = mix(.25, .9, brass); s.gloss = 40.;
  }
  if (gSnow > .01 && m != M_PLINTH && m != M_DROP){ float cold = smoothstep(.35, .75, n.y + .35*(nz - .5))*smoothstep(-.1, .5, gSnow*1.25 - .35*noise(q.xz*5.)); if (m == M_SOIL && ln.y < .62) cold = 0.; if (q.z > cut(q.x) - .25 && q.y < up(vec2(q.x, min(q.z, cut(q.x)))) - .12) cold *= smoothstep(.02, .12, q.z - cut(q.x)); s.col = mix(s.col, vec3(.74, .79, .87), cold*.90); }
  float wet = gRain*smoothstep(.2, .7, n.y); s.col *= 1. - .22*wet; s.spec += .35*wet;
  return s;
}

vec3 fireflyAt(int i){ float f = float(i), a = f*2.4 + gT*(.05 + .02*h11(f)), r = .5 + 1.9*h11(f + 3.); return vec3(r*cos(a) + .12*sin(gT*.7 + f), .75 + 1.15*h11(f + 8.) + .10*sin(gT*.5 + f*2.), r*sin(a)*.9 - .1 + .12*cos(gT*.6 + f)); }
float blink(int i){ float f = float(i); return pow(max(sin(gT*(.8 + .3*h11(f + 1.)) + f*2.7), 0.), 3.)*gNight*pulse(gS, .24, .32, .48, .56)*(1. - gRain); }
vec3 localLight(vec3 p, vec3 n){                                                               // mushrooms and fireflies. No shadow rays.
  vec3 lit = vec3(0), q = loc(p), m = loc(n); if (gNight < .02) return lit;
  if (gBonnet > .02) for (int i = 0; i < 2; i++){ vec3 d = (i == 0 ? vec3(.22, 1.00, -.62) : vec3(-.88, 1.60, -.62)) - q; float r = dot(d, d); lit += vec3(.12, .85, .40)*gNight*gBonnet*.050*(.35 + .65*max(dot(m, d)*inversesqrt(r), 0.))/(r + .05); }
  for (int i = 0; i < 4; i++){ float b = blink(i); if (b < .02) continue; vec3 d = fireflyAt(i) - q; float r = dot(d, d); lit += vec3(.75, .95, .20)*b*.030*(.3 + .7*max(dot(m, d)*inversesqrt(r), 0.))/(r + .02); }
  return lit;
}
bool isThin(float m){ return m == M_FERN || m == M_LEAF || m == M_CLOVER || m == M_GRASS || m == M_LOAD || m == M_WING; }     // light shines through
vec3 shadeSolid(vec3 rd, vec4 hit, vec3 p, vec3 n){
  if (hit.y == M_DROP) return dewdrop(rd, n, p);
  Surf s = surface(hit, p, n); float raw = dot(n, gL), ndl = max(raw, 0.); bool thin = isThin(hit.y);
  float leafy = thin ? .55*max(-raw, 0.) + .18 : 0.; float sh = gSun, ao = gAO; vec3 sun = gLCol*(.16 + 1.05*canopy(p)); if (length(p.xz) > SEA_R + .01) sun = gLCol*.75;
  vec3 lit = sun*(ndl + leafy*vec3(.9, 1.2, .5))*sh + skyLight()*(.65 + .35*n.y)*ao*.95 + sun*.11*max(.4 - .5*n.y, 0.)*ao + localLight(p, n)*ao;
  vec3 q = loc(p); if (q.y < .60 && q.z < cut(q.x) + .02) lit += (sun*.10 + skyLight()*.30)*ao;                  // light bounced into the nest
  return s.col*lit + sun*s.spec*pow(max(dot(n, normalize(gL - rd)), 0.), s.gloss)*sh + s.spec*skyLight()*.30*pow(1. - max(dot(n, -rd), 0.), 4.)*ao + s.glow;
}
// map() has no water, so nothing calls this. The frame needs the name.
vec3 shadeWater(vec3 rd, vec3 p, out vec3 n){ n = vec3(0, 1, 0); return vec3(0); }

vec3 table(vec3 p, vec3 rd, float t){
  float r = length(p.xz), plank = floor(p.x*.55), g = noise(vec2(p.x*9., p.z*.7 + plank*7.))*.6 + noise(vec2(p.x*34., p.z*1.6))*.4;
  vec3 c = mix(vec3(.082, .066, .048), vec3(.215, .170, .120), g)*(.85 + .3*h11(plank + 40.));   // an old desk
  c *= .55 + .45*smoothstep(0., .018, .5 - abs(fract(p.x*.55) - .5));
  float sh = gSun;
  float ao = 1. - .7*exp(-3.2*max(r - 3.28, 0.));
  vec3 col = c*(gLCol*max(gL.y, 0.)*sh + skyLight()*ao + localLight(p, vec3(0, 1, 0))*smoothstep(3.2, 3.8, r));
  return mix(backdrop(normalize(vec3(rd.x, -.10, rd.z))), col, exp(-.0009*t*t)*smoothstep(26., 9., r));
}

// ---- Air --------------------------------------------------------------------
float gFlake = 0.;                                      // something falling in front of this pixel
// Snow and rain: flat slices, each falling at one constant speed. From down here, both are huge.
vec3 weather(vec3 col, vec3 ro, vec3 rd, vec3 right, vec3 up, vec3 fwd, float dist, vec2 lim, float tHit, float px){
  float loose = gFall;
  if (max(loose, gRain) <= 0. || lim.y < lim.x) return col;
  float a = 0.; vec3 tone = gFall > 0. ? vec3(.90, .93, .96) : vec3(.70, .80, .82);
  for (int i = 0; i < 7; i++){
    float f = float(i), t = (dist + (f - 3.5)*.95)/dot(rd, fwd); if (t > tHit) break;
    vec3 p = ro + rd*t; vec2 g = vec2(dot(p, right), dot(p, up)); float drop;
    if (gRain > 0.){
      g = vec2(g.x + .10*g.y, g.y + gT*(3.0 + .1*f))*vec2(9., 2.2) + f*17.3; g.y += 7.*h11(floor(g.x) + f*5.);
      vec2 c = floor(g); float h = h21(c + f*31.), w = max(.075, .55*9.*px*t); vec2 q = fract(g) - vec2(.2 + .6*h21(c + 3.), .5);
      drop = .34*sqrt(.075/w)*smoothstep(h, h + .1, gRain*.70)*smoothstep(1.64*w, .36*w, abs(q.x))*smoothstep(.40, .1, abs(q.y));
    } else {
      g = vec2(g.x + .09*sin(gT*.7 + f + p.y*3.) + gT*.06, g.y + gT*(.30 + .04*f))*4.2 + f*17.3;
      vec2 c = floor(g); float h = h21(c + f*31.), w = max(.095, .9*4.2*px*t); vec2 q = fract(g) - .26 - .48*h22(c + f*3.);
      drop = smoothstep(h, h + .1, loose*.60)*smoothstep(w, w*.45, length(q))*(.75 + .25*cos(6.*atan(q.y, q.x) + gT*h));
    }
    a += drop*smoothstep(BOUND_R, 2.6, length(p.xz))*smoothstep(BOUND_Y, 1.8, p.y);
  }
  gFlake = a;
  return mix(col, tone*mix(vec3(1.), vec3(.30, .38, .52), gNight), min(a, 1.)*.85);
}


// The puddle: a flat skin over the hollow, with one short mirror ray.
bool skin(vec3 ro, vec3 rd, float tHit, out vec3 p, out vec3 n, out vec3 r){
  float t = (POOL_Y - ro.y)/rd.y; p = n = r = vec3(0); if (rd.y > 0. || t < 0. || t > tHit) return false; p = ro + rd*t; vec3 q = loc(p); vec2 v = q.xz - POOL; if (length(v*vec2(.80, 1.)) > .72 || length(p.xz) > SEA_R - .01) return false;
  vec2 g = .010*vec2(sin(9.*q.x + 5.*q.z + gT*1.1), cos(8.*q.z - 6.*q.x + gT*.9));
  for (int i = 0; i < 3; i++){ float f = float(i), w = f*2.1 + .20*gT + .30*sin(gT*1.4 + f); vec2 d = v - vec2((.12 + .10*f)*cos(w), (.10 + .07*f)*sin(w)); float r = length(d) + 1e-4; g += d/r*.10*sin(r*70. - gT*5.)*exp(-r*13.)*gNewt; }
  if (gRain > .01) for (int i = 0; i < 9; i++){ float f = float(i), k = gT*1.1 + f*.37, n = floor(k); vec2 d = v - 1.1*(h22(vec2(n, f)) - .5); float r = length(d) + 1e-4, u = fract(k); g += d/r*.35*sin((r - u*.35)*60.)*exp(-abs(r - u*.35)*22.)*(1. - u)*gRain; }
  n = normalize(wor(vec3(-g.x, 1., -g.y))); r = reflect(rd, n); r.y = abs(r.y); return true;
}
vec3 puddle(vec3 col, vec3 ro, vec3 rd, float tHit, vec3 p, vec3 n, vec3 r){
  float t = (POOL_Y - ro.y)/rd.y; vec3 sky = backdrop(r)*1.25; float fr = .03 + .97*pow(1. - max(dot(n, -rd), 0.), 5.);
  vec4 h = gMirror;
  if (h.x > 0.){ vec3 y = p + n*.01 + r*h.x; Surf s = surface(h, y, normalize(vec3(-r.x, .4, -r.z))); sky = s.col*(gLCol*.45*canopy(y) + skyLight()*.8) + s.glow; }
  float run = tHit - t; vec3 sun = gLCol*canopy(p), through = exp(-run*vec3(6.0, 3.2, 4.2)); col = col*through + vec3(.050, .062, .026)*(sun*.4 + skyLight())*(1. - through);
  col = mix(col, sky, mix(min(fr*1.8 + .16, .95), .75, .85*gSnow)) + gLCol*pow(max(dot(n, normalize(gL - rd)), 0.), 260.)*canopy(p); return mix(col, vec3(.62, .72, .80)*(sun*.4 + skyLight()), .45*gSnow);
}
// The web is thinner than any pixel, so it is drawn on its plane instead of marched.
vec3 web(vec3 col, vec3 ro, vec3 rd, float tHit, float px){
  vec3 o = onWeb(loc(ro)), d = onWeb(loc(ro + rd)) - o; float t = -o.z/d.z; if (t < 0. || t > tHit || gSnow > .98) return col; vec2 v = (o + d*t).xy; v.y += .02*sin(gT*.7)*(1. - dot(v, v)); float r = length(v), a = atan(v.y, v.x); if (r > .74) return col;
  float n = 17., k = a*n/TAU, sp = abs(fract(k) - .5), c = cos((sp - .5)*TAU/n), w = max(.0016, .75*px*t), thin = min(1., .0016/w*1.6), R = r*mix(1., c, .8), lim_ = .50 + .06*sin(a*3. + 1.);       // the rings sag between the spokes
  float line = smoothstep(w*1.5, w*.4, (.5 - sp)*TAU/n*r)*smoothstep(.62, .60, r*(1. + .10*sin(a*3.))), g = R/.031 + a/TAU, ring = smoothstep(w*1.5, w*.4, abs(fract(g) - .5)*.031)*step(.06, r)*smoothstep(lim_, lim_ - .01, r);
  float dew = (1. - smoothstep(9., 13., gHour)*(1. - gRain))*smoothstep(3., 6., gHour + 24.*gRain)*ring*smoothstep(.55, .9, sin(a*140. + floor(g)*2.)); float on = max(line, ring)*thin; vec3 L = gLCol*(.25 + .75*canopy(ro + rd*t))*(.30 + 1.2*pow(max(dot(rd, gL), 0.), 4.)) + skyLight();
  return mix(col, vec3(.90, .93, .95)*L, on*.70*(1. - gSnow)) + L*dew*1.4*(1. - gSnow);
}
// Dust in shafts of sun, spores from the puffballs, mist after rain.
vec3 air_(vec3 col, vec3 ro, vec3 rd, vec2 lim, float tHit, float jitter){
  float t1 = min(lim.y, tHit), dt = (t1 - lim.x)/9., s = 0.; if (dt <= 0.) return col; for (int i = 0; i < 9; i++){ vec3 p = ro + rd*(lim.x + dt*(float(i) + jitter)); s += canopy(p)*smoothstep(3.3, 2.7, length(p.xz))*smoothstep(-.3, .5, p.y)*smoothstep(BOUND_Y, 1.6, p.y); }
  s *= dt; float mist = .0050 + .008*pulse(gS, .50, .56, .60, .68); col += (gLCol*.75 + skyLight()*.4)*vec3(1., .95, .72)*s*mist*(1. + 1.4*pow(max(dot(rd, gL), 0.), 3.));
  float out_ = pulse(gS, .55, .60, .72, .76)*(1. - gRain); if (out_ > .01) for (int i = 0; i < 8; i++){ float f = float(i), k = fract(gT*.13 + f/8.); vec3 c = wor(vec3(.42 + .30*k*k + .03*sin(f*5.), .87 + .75*k, -.02 + .06*sin(f*3. + k*4.))) - ro; float t = dot(c, rd), r = .025 + .13*k; if (t > tHit + r) continue; col = mix(col, vec3(.50, .40, .24)*(gLCol*.5 + skyLight()), out_*.38*(1. - k)*smoothstep(0., .1, k)*exp(-(dot(c, c) - t*t)/(r*r)*2.)); }
  return col;
}
vec3 sparks(vec3 col, vec3 ro, vec3 rd, float tHit){                                            // motes by day, fireflies by night
  for (int i = 0; i < 16; i++){ float b = blink(i); if (b < .01) continue; vec3 d = wor(fireflyAt(i)) - ro; float t = dot(d, rd); if (t < tHit) col += vec3(.80, 1., .22)*b*.00075/(dot(d, d) - t*t + .00028); }
  if (gNight < .6 && gRain < .5) for (int i = 0; i < 22; i++){ float f = float(i), a = TAU*h11(f*3. + 1.) + gT*.03, r = 2.5*sqrt(h11(f + 20.)); vec3 c = vec3(r*cos(a), .8 + 1.4*h11(f*7. + 3.) + .08*sin(gT*.3 + f), r*sin(a)), d = c - ro; float t = dot(d, rd); if (t < tHit) col += gLCol*canopy(c)*.0000075/(dot(d, d) - t*t + .000022); }
  return col;
}

// ---- Safety view -----------------------------------------------------------
// f(p) claims a ball of radius f(p) around p is empty. So for any solid point q,
// f(p) <= |p - q| must hold. Half the samples test objects with the water removed,
// half test the water surface. Returns the violation, 0 if safe, -1 if no sample.
bool safetyAt(vec2 px, float seed, int i, out vec3 q){
  bool wet = mod(px.x, 2.) > .5;
  vec3 a = h33(vec3(px, seed + float(i)*13.));
  float r = 3.05*sqrt(a.x), g = a.y*TAU;
  q = vec3(r*cos(g), wet ? mix(-.1, .1, a.z) + gTide : mix(-.4, 2.0, a.z), r*sin(g));
  if (wet && mod(px.y, 2.) > .5) q.y = ground(loc(q).xz) - .05*a.z;     // half of the wet samples test dry land
  if (!wet && h11(px.y + seed) > .5){          // half of these aim at the small, moving things
    int k = int(a.x*15.99), j = int(a.y*6.99); vec3 l;
    vec3 c = k == 0 ? vec3(gAnt[j].xy, cut(gAnt[j].x) + gAnt[j].z) : k == 1 ? vec3(ROOM[min(j, 4)].xy, cut(ROOM[min(j, 4)].x) - .06) : k == 2 ? vec3(-.4 + 2.2*a.y, .80, trailZ(-.4 + 2.2*a.y)) : k == 3 ? TOAD + vec3(0, .1, 0) : k == 4 ? LOG_C + vec3(-.19, .40, -.23) : k == 5 ? gSnail.xyz : k == 6 ? vec3(RING.x + .36*cos(gRound - a.y*2.), -.13, RING.y + .36*sin(gRound - a.y*2.)) : k == 7 ? vec3(1.98, -.05, 1.50) : k == 8 ? vec3(POOL.x, POOL_Y, POOL.y) : k == 9 ? vec3(BUSH.x, .8 + a.y, BUSH.y) : k == 10 ? gBut.xyz : k == 11 ? gMothAt.xyz : k == 12 ? gDrag.xyz : k == 13 ? WEB : k == 14 ? vec3(j < 3 ? -2.36 : j < 5 ? 1.22 : 1.82, .15 + .5*a.y, .95) : vec3(AGARIC[j % 4].x, .8 + AGARIC[j % 4].z*a.y, AGARIC[j % 4].y);
    q = wor(c + (h33(vec3(px + 7., seed + float(i)*5.)) - .5)*vec3(.5, .4, .5));
  }
  return wet || q.y >= ground(loc(q).xz) + .02;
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
vec3 cameraTarget(float dist){ return mix(gLook, vec3(0, .46, 0), smoothstep(4.6, 7.6, dist)); }   // closer means closer to the story
vec3 cameraRay(vec2 frag, vec2 res, vec3 cam, out vec3 ro, out vec3 f, out vec3 right, out vec3 up){
  vec2 uv = (2.*frag - res)/min(res.y*.9, res.x*.9);
  vec3 ta = cameraTarget(cam.z); AIM(ta)
  ro = ta + cam.z*vec3(cos(cam.y)*sin(cam.x), sin(cam.y), cos(cam.y)*cos(cam.x));
  f = normalize(ta - ro); right = normalize(cross(f, vec3(0, 1, 0))); up = cross(right, f); TILT(right, up)
  return normalize(f*LENS + right*uv.x + up*uv.y);
}

#if PASS > 2
// Everything the shading asks of map() goes through this one loop: the normal, occlusion, the
// sun's shadow, the mirror in the puddle, and the safety test. The compiler copies map() into
// every place that calls it. With one call for each question this scene took 4 GB to compile.
// Returns the normal; the rest is left in gAO, gSun and gMirror. x is where to start.
#define NORMAL 0
#define OCCLUSION 1
#define SUN 2
#define MIRROR 3
#define SAFETY 4
#define SAFETY2 5
vec3 rays(int ask, vec3 rd, vec3 p, float tHit, float mat, bool wet, vec3 mo, vec3 md, vec2 px, out float bad){
  bool drop_ = mat == M_DROP, thin = isThin(mat); float e = max(.0008, .00035*tHit), o = 0., w = 1., k = 1., t = 0., len = 0.; vec2 lim = vec2(0);
  vec3 n = ask == NORMAL ? vec3(0) : vec3(0, 1, 0), from = vec3(0), at = vec3(0); int i = 0; gAO = gSun = 1.; gMirror = vec4(-1.); bad = -1.;
  for (int c = 0; c < SHADOW_STEPS + 46; c++){
    if (ask == SUN && i == 0){                                                                 // does the sun reach this side at all?
      float raw = dot(n, gL); bool sees = dot(gLCol, vec3(1)) > .01 && (raw > 0. || thin); from = p + n*(raw < 0. ? -.006 : .006); lim = clipBound(from, gL, 0.); t = max(lim.x, .012);
      if (!sees || lim.y < lim.x || length(p.xz) > 9.){ gSun = sees ? 1. : 0.; ask = MIRROR; }
    }
    if (ask == MIRROR && i == 0){ if (!wet) break; t = 0.; }
    if (ask == SAFETY && !safetyAt(px, floor(gT*10.), i, at)){ if (++i > 7) break; continue; }
    vec3 s = .5773*(2.*vec3(((i + 3) >> 1) & 1, (i >> 1) & 1, i & 1) - 1.), x = ask == NORMAL ? p + s*e : ask == OCCLUSION ? p + n*.04*float(i + 1) : ask == SUN ? from + gL*t : ask == MIRROR ? mo + md*t : at;
    gFree = ask == OCCLUSION ? 1. : 0.; gCoarse = ask == OCCLUSION || ask == SUN || ask == MIRROR ? 1. : 0.;
    vec3 m = map(x); float h = m.x; i++;
    if (ask == NORMAL){ n += s*h; if (i > 3){ n = normalize(n); n = normalize(n - rd*max(dot(n, rd), 0.)); i = 0; ask = drop_ ? SUN : OCCLUSION; } }
    else if (ask == OCCLUSION){ o += w*(.04*float(i) - h); w *= .7; if (i > 3){ gAO = clamp(1. - 2.6*o, 0., 1.); i = 0; ask = SUN; } }
    else if (ask == SUN){
      if (m.y > 0.) k = min(k, .5 + .5*h/(.045*t + .002));                                     // the edge of an empty cell casts no shadow
      t += clamp(h, .014 + .022*t, .4);
      if (k < 0. || t > lim.y || i >= SHADOW_STEPS){ k = max(k, 0.); gSun = k*k*(3. - 2.*k); i = 0; ask = MIRROR; }
    }
    else if (ask == MIRROR){ if (h < .0010*t + .0003){ if (m.y > 0.) gMirror = vec4(t, m.yz, h); break; } t += h*STEP_SCALE; if (t > 2.6 || i > 33) break; }
    else if (ask == SAFETY){
      if (h > 0.){ if (i > 7) break; continue; }
      vec3 b = h33(vec3(px.yx, floor(gT*10.) + 57.)); float z = 2.*b.x - 1., a = b.y*TAU; len = .02 + .9*b.z; at += len*vec3(sqrt(1. - z*z)*vec2(cos(a), sin(a)), z).xzy; ask = SAFETY2;
    }
    else { bad = max(h - len, 0.); break; }
  }
  gFree = gCoarse = 0.; return n;
}
#endif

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

#if PASS > 2
vec4 render(vec2 frag, vec2 res, vec3 cam){              // cam = yaw, pitch, distance
  if (VIEW == 4){
    float bad; gSea = mod(floor(frag.x), 2.); rays(SAFETY, vec3(0), vec3(0), 0., 0., false, vec3(0), vec3(0), floor(frag), bad);   // red unsafe, green tested, black no sample
    return vec4(bad > .0008 ? vec3(1., 0., 0.) : bad < 0. ? vec3(0.) : vec3(0., .4, .25), 0.);
  }
  vec3 ro, f, right, up, rd = cameraRay(frag, res, cam, ro, f, right, up);

  vec2 lim = clipBound(ro, rd, 0.);
  float steps = 0., tHit = 1e5;
  vec3 col = backdrop(rd);
  vec4 hit = vec4(-1.);
  gSea = 1.;
  if (lim.y > lim.x) hit = primary(frag, ro, rd, lim, steps);

  bool solid = hit.x > 0., wet = false; vec3 p, n, mp, mn, mr; float bad;
  if (solid || rd.y < 0.){
    tHit = solid ? hit.x : (TABLE_Y - ro.y)/rd.y; p = ro + rd*tHit;
    if (VIEW == 3 && solid) return vec4(.5 + .5*cos(hit.y*2.4 + hit.z*.35 + vec3(0, 2.1, 4.2)), 0.);
    gSea = 0.; wet = lim.y > lim.x && skin(ro, rd, tHit, mp, mn, mr);
    n = rays(solid ? NORMAL : SUN, rd, p, tHit, solid ? hit.y : 0., wet, mp + mn*.01, mr, frag, bad);
    if (VIEW == 2 && solid) return vec4(n*.5 + .5, 0.);
    if (VIEW == 0) col = solid ? shadeSolid(rd, hit, p, n) : table(p, rd, tHit);
  }
  if (VIEW == 1){
    float x = steps/float(MAX_STEPS);
    return vec4(clamp(vec3(3.*x - 1., 1.6*x*(2.2 - 2.*x), .25 + .9*x - 2.*x*x), 0., 1.), 0.);
  }
  if (VIEW > 1) return vec4(.05, .05, .06, 0.);

  float px = 2./(.9*LENS*min(res.x, res.y));
  if (lim.y > lim.x){
    if (wet) col = puddle(col, ro, rd, tHit, mp, mn, mr);
    col = web(col, ro, rd, tHit, px);
    col = air_(col, ro, rd, lim, tHit, h21(frag));
    col = sparks(col, ro, rd, tHit);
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
#endif

#ifndef DIORAMARCH_HOST
void mainImage(out vec4 o, in vec2 frag){
  vec2 m = iMouse.z > 0. ? iMouse.xy/iResolution.xy : vec2(.5 + .04*sin(iTime*.1), .45);
  setClock(iTime, .06 + iTime/YEAR_SECONDS, .36 + iTime/DAY_SECONDS);
  o = vec4(render(frag, iResolution.xy, vec3((m.x - .5)*TAU + .5, mix(.12, 1.2, m.y), 8.2)).rgb, 1.);
  o.rgb += (h21(frag) - .5)/255.;
}
#endif
