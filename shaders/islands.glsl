// Dioramarch, twenty-second scene: islands floating above a sea of clouds.
// One 4D signed distance field, f(x, y, z, t). Like the others it is a complete file:
// paste it into Shadertoy's Image tab.
//
// The year starts on 1 March: s = 0 spring, 0.25 summer, 0.50 autumn, 0.75 winter.
// The clouds are the ground. Everything on an island is placed in the island's own frame, so it goes where the island goes.
// Rain, snow, spray, lanterns and glows are drawn after the march.

#define PI 3.14159265
#define TAU 6.2831853

// The host splits a frame into passes: 0 clock, 1 cone, 2 trace, 3 shade.
// Shadertoy does everything in one: 4.
#ifdef DIORAMARCH_HOST
  #define VIEW uView
#else
  #define PASS 4
  #define VIEW 0            // 0 beauty, 1 steps, 2 normals, 3 materials, 4 safety
  #define YEAR_SECONDS 144.0
  #define DAY_SECONDS  30.0
#endif

#define MAX_STEPS   150
#define SHADOW_STEPS 27
#define STEP_SCALE  0.95

// ---- Material IDs ----------------------------------------------------------
#define M_LAND     1.
#define M_WATER    2.
#define M_ISLE     3.
#define M_FALLS    4.
#define M_WALL     5.
#define M_ROOF     6.
#define M_TREE     7.
#define M_GREAT    8.
#define M_BARK     9.
#define M_STONE    10.
#define M_CRYSTAL  11.
#define M_BRIDGE   12.
#define M_AIRSHIP  13.
#define M_DRAGON   14.
#define M_WING     15.
#define M_PEOPLE   16.
#define M_VANE     17.
#define M_LAMP     18.
#define M_PLINTH   19.
#define M_CLOUD    20.
#define M_MOON     21.
#define M_SHEEP    22.

// Objects that can be picked in the page. own(res, O_X, n) says that everything after it, up to the
// next own(), is number n of kind O_X; kind 0 is the ground. It does nothing unless the host defines it.
#ifndef DIORAMARCH_OWN
  #define own(res, kind, n)
#endif
#define O_ISLAND     1.
#define O_WATERFALL  2.
#define O_CASTLE     3.
#define O_COTTAGE    4.
#define O_TREE       5.
#define O_GREAT_TREE 6.
#define O_WINDMILL   7.
#define O_SHRINE     8.
#define O_ROPE_BRIDGE 9.
#define O_AIRSHIP    10.
#define O_DRAGON     11.
#define O_PERSON     12.
#define O_SHEEP      13.
#define O_FLOATING_ROCK 14.
#define O_MOON       15.
#define O_CLOUD      16.

// ---- Layout ----------------------------------------------------------------
// Local axes: x to the right, z towards the opening camera.
const vec2  D = vec2(.58104, .81388), R = vec2(.81388, -.58104);
vec3 loc(vec3 p){ return vec3(dot(p.xz, R), p.y, dot(p.xz, D)); }
vec3 wor(vec3 q){ vec2 w = q.x*R + q.z*D; return vec3(w.x, q.y, w.y); }
const float SEA_R   = 3.1;
const float TABLE_Y = -0.78;
const float BOUND_R = 3.35;
const float BOUND_Y = 2.75;
const vec4  HOME[5] = vec4[5](vec4(-.05, .52, -.10, 1.10), vec4(-1.92, .30, .62, .62), vec4(1.80, .74, -.42, .66), vec4(-.62, 1.28, -1.92, .52), vec4(1.12, .18, 1.72, .42));      // the islands: castle, mill, great tree, shrine, hermit. Place and radius
const vec4  LOOSE[6] = vec4[6](vec4(-1.20, .95, -.95, .10), vec4(.92, 1.22, -1.55, .12), vec4(-.62, .12, 1.75, .11), vec4(2.45, .25, .75, .10), vec4(-2.35, .92, -.60, .09), vec4(.55, .10, 1.95, .06));
const vec2  KEEP  = vec2(-.22, -.34);            // these are in the castle island's frame
const vec2  LAKE  = vec2(.42, .30);
const vec2  BROOK = vec2(.60, .80);              // which way the lake runs out
const vec3  HUT[6] = vec3[6](vec3(-.66, .16, .7), vec3(-.42, .44, .3), vec3(-.08, .62, -.1), vec3(.56, -.32, -.8), vec3(.28, -.56, -.5), vec3(-.02, .16, .2));      // cottages: place and turn
const float STEEP = .80;                         // ground() is never steeper than .74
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
float gNight, gRain, gFall, gSnow, gBloom, gTurn, gDragon, gFest, gFlash, gBuilt, gBare, gLamp, gSea;
vec3  gL, gLCol, gLook;
vec4  gIsle[5], gDrake[9], gShip[2], gStone[6];      // islands and rocks: place and radius. The dragon: a chain of points with their thickness
vec4  gMoon, gWing;                              // gWing: the dragon's flight, its beat, size of the people, lanterns

float hill(vec2 q, vec2 c, float k){ q -= c; return exp(-dot(q, q)*k); }
float cone(vec2 q, vec2 c, float k, float w){ q -= c; float r = dot(q, q); return exp(-k*r/(sqrt(r) + w)); }
float span(float x, float a, float b, float c, float d){ return smoothstep(a, b, x)*(1. - smoothstep(c, d, x)); }
// The top of the clouds, always moving a little.
float ground(vec2 q){
  float a = q.x*2.1 + gT*.050, b = q.y*2.3 - gT*.035; return -.355 + .070*sin(a + 1.1*sin(b*.7 + 1.))*sin(b + .8*sin(a*.6)) + .035*sin(2.1*a - 1.3*b + 2.) + .020*sin(3.9*b + 1.7*a + 1.) + .012*sin(5.7*a + .8*b);
}
float dome(float r, float R){ return .055*(1. - r*r/(R*R)); }                                     // the top of an island above its rim
vec3 flight(float w){ float th = PI*w; return vec3(-.70 + 1.55*w + .10*sin(w*21.), -.85 + 2.72*sin(th), 2.30*cos(th)); }      // up in front, over the castle, down behind

void setClock(float t, float age, float day){
  gT = t; gAge = age; gS = fract(age); gHour = fract(day)*24.;
  float A = age, a = (gHour - 6.)/12.*PI, up = sin(a), e = up; bool isDay = up > 0.; gNight = 1. - smoothstep(-.2, .22, e); up = abs(up); if (!isDay) a -= PI;
  float s = gS;
  gRain   = pulse(s, .632, .655, .690, .712); gFall = pulse(s, .765, .785, .860, .885);
  gSnow   = pulse(s, .765, .830, .960, 1.040);
  gBloom  = pulse(s, .05, .09, .17, .22);
  gTurn   = pulse(s, .50, .60, .70, .74); gBare = pulse(s, .69, .76, 1.01, 1.07);
  gDragon = pulse(s, .420, .428, .555, .563)*step(.6, age);
  gFest   = pulse(s, .315, .335, .385, .400)*gNight*step(.5, age);
  gBuilt  = smoothstep(.24, .46, age); gLamp = smoothstep(.25, .75, max(gNight, .8*gRain))*gBuilt;
  float f1 = fract(t*.23), f2 = fract(t*.151 + .4); gFlash = gRain*(exp(-26.*f1)*(.6 + .4*sin(t*70.)) + exp(-20.*f2));

  gMoon = vec4(-1.7*cos(a) + .7, 1.95 + .42*up, -2.05 + .10*up, smoothstep(.35, .95, gNight)*(1. - gRain));
  gL = isDay ? normalize(vec3(-cos(a)*.95, .26 + up*.95, .50)) : normalize(vec3(gMoon.x*.7, 1.5, -.40)); gL = wor(gL);
  gLCol = isDay ? mix(vec3(1., .46, .26), vec3(1., .94, .82), smoothstep(.05, .6, up))*1.45*smoothstep(0., .22, up) : vec3(.42, .54, .86)*.74*smoothstep(0., .25, up);
  gLCol *= 1. - .62*gRain - .25*gFall;

  for (int i = 0; i < 5; i++){ float f = float(i), up1 = smoothstep(.040*f, .040*f + .27, age); vec4 H = HOME[i]; gIsle[i] = vec4(H.x, H.y + .035*sin(t*(.36 + .05*f) + f*1.9)*(1. + .8*gRain) - (H.y + 1.75)*(1. - up1), H.z, H.w); }
  for (int i = 0; i < 6; i++){ float f = float(i); vec4 H = LOOSE[i]; gStone[i] = vec4(H.x + .05*sin(t*.17 + f), H.y + .05*sin(t*.31 + f*2.) - (H.y + 1.6)*(1. - smoothstep(.04 + .02*f, .40, age)), H.z + .05*cos(t*.15 + f), H.w); }
  float w = fract(t*.062)*1.32; for (int i = 0; i < 9; i++){ float f = float(i), k = clamp(w - .0235*f, 0., 1.); gDrake[i] = vec4(flight(k), i == 0 ? .044 : .012 + .068*exp(-.28*(f - 3.)*(f - 3.)) + .022*exp(-.25*(f - 1.)*(f - 1.))); }
  float folk = smoothstep(6.4, 7.2, gHour)*(1. - smoothstep(21.2, 22., gHour)); gWing = vec4(.62*sin(t*3.4), clamp(w - .066, 0., 1.), folk*gBuilt*(1. - smoothstep(.2, .6, gRain)), 0.);
  for (int i = 0; i < 2; i++){ float f = float(i), k = t*(.115 - .028*f) + f*2.6; vec2 r = vec2(2.10 - .45*f, 1.35 - .25*f); float d = i == 0 ? 1. : -1.; gShip[i] = vec4(.10 + r.x*cos(k), 1.42 + .42*f + .06*sin(t*.4 + f), .15 + d*r.y*sin(k), atan(-r.x*sin(k), d*r.y*cos(k))); }
  gLook = wor(vec3(.05, .55, .10));
}

// ---- Host only: the clock is the same for every pixel, so compute it once ---
// The host runs setClock in a vertex shader, captures these rows in a buffer, and
// every pass reads them back. Add a clock global here when you add one above.
// Lists are read straight from the buffer: copied into global arrays they would not fit the registers.
#ifdef DIORAMARCH_HOST
vec4 clockRow(int i){
  if (i < 5) return gIsle[i];
  if (i < 14) return gDrake[i - 5];
  if (i < 16) return gShip[i - 14];
  if (i < 22) return gStone[i - 16];
  if (i == 22) return gMoon;
  if (i == 23) return gWing;
  if (i == 24) return vec4(gL, gT);
  if (i == 25) return vec4(gLCol, gAge);
  if (i == 26) return vec4(gLook, gS);
  if (i == 27) return vec4(gHour, gNight, gRain, gFall);
  if (i == 28) return vec4(gSnow, gBloom, gTurn, gDragon);
  if (i == 29) return vec4(gFest, gFlash, gBuilt, gBare);
  if (i == 30) return vec4(gLamp, 0., 0., 0.);
  return vec4(0);
}
#if PASS > 0
void loadClock(){
  gMoon = uClockRow[22];
  gWing = uClockRow[23];
  gL = uClockRow[24].xyz; gT = uClockRow[24].w;
  gLCol = uClockRow[25].xyz; gAge = uClockRow[25].w;
  gLook = uClockRow[26].xyz; gS = uClockRow[26].w;
  gHour = uClockRow[27].x; gNight = uClockRow[27].y; gRain = uClockRow[27].z; gFall = uClockRow[27].w;
  gSnow = uClockRow[28].x; gBloom = uClockRow[28].y; gTurn = uClockRow[28].z; gDragon = uClockRow[28].w;
  gFest = uClockRow[29].x; gFlash = uClockRow[29].y; gBuilt = uClockRow[29].z; gBare = uClockRow[29].w;
  gLamp = uClockRow[30].x;
}
#endif
#endif
#if defined(DIORAMARCH_HOST) && PASS > 0
  #define ISLE(i) uClockRow[(i)]
  #define DRAKE(i) uClockRow[5 + (i)]
  #define SHIP(i) uClockRow[14 + (i)]
  #define STONE(i) uClockRow[16 + (i)]
#else
  #define ISLE(i) gIsle[i]
  #define DRAKE(i) gDrake[i]
  #define SHIP(i) gShip[i]
  #define STONE(i) gStone[i]
#endif

// ---- Clouds below ----------------------------------------------------------
void land(inout vec3 res, vec3 p, vec3 q){ put(res, max(length(p.xz) - SEA_R, (q.y - gGround)*gSteep), M_LAND, 0.); }

// ---- Islands ---------------------------------------------------------------
void isles(inout vec3 res, vec3 q){
  for (int i = 0; i < 5; i++){ own(res, O_ISLAND, float(i)); vec4 I = ISLE(i); float R = I.w, H = R*(i == 0 ? .74 : .95); vec3 l = q - I.xyz; if (far(res, max(length(l.xz) - R*1.08 - .01, max(l.y - .06, -l.y - H*1.05 - .05)), .08)) continue;
    float a = atan(l.z, l.x), f = float(i), r = length(l.xz), rr = r/(1. + .050*sin(3.*a + f*2.) + .028*sin(7.*a + f)); vec2 n = normalize(vec2(H, R)); float d = dot(vec2(rr - R, -l.y), n); d = max(d, l.y - dome(r, R)); float deep = smoothstep(-.02, -.20, l.y);
    d += deep*(.034*R*sin(l.x*11./R*.6 + f)*sin(l.z*11./R*.6)*sin(l.y*7. + f) + .016*sin(l.x*19. + l.y*4.)*sin(l.z*21. + f)); put(res, d*.72, M_ISLE, f); }
  for (int i = 0; i < 6; i++){ own(res, O_FLOATING_ROCK, float(i)); vec4 S6 = STONE(i); vec3 l = q - S6.xyz; if (far(res, length(l + vec3(0, .45*S6.w, 0)) - S6.w*1.60, .05)) continue; l.xz = turn(l.xz, float(i)*1.3); float an = atan(l.z, l.x), r = length(l.xz) - S6.w*(.10*sin(3.*an + float(i)) + .06*sin(5.*an)); float d = max(dot(vec2(r - S6.w, -l.y - .1*S6.w), vec2(.80, .60)), l.y - .28*S6.w - .10*l.x); put(res, d*.80, M_ISLE, 5. + float(i)); }
}
// Water that runs over the rim and falls into the clouds. o is the lip, u the way it runs, w half its width.
void fall_(inout vec3 res, vec3 q, vec3 o, vec2 u, float w){
  vec3 l = q - o; l = vec3(dot(l.xz, vec2(u.y, -u.x)), l.y, dot(l.xz, u)); float low = -.46 - o.y; if (low > -.1) return; if (far(res, sdBox(l - vec3(0, low*.5, .05), vec3(w + .02, -low*.5 + .04, .14)), .05)) return;
  float k = clamp(-l.y, 0., .16), z = .10 - 3.4*(.16 - k)*(.16 - k); float d = sdBox(vec3(l.x, l.y - low*.5, l.z - z), vec3(w*(1. - .25*smoothstep(0., low, l.y)), -low*.5, .011)) - .006; d += .006*sin(l.x*70.)*sin(l.y*9. + gT*7.); put(res, d*.62, M_FALLS, 0.);
}
void falls(inout vec3 res, vec3 q){
  own(res, O_WATERFALL, 0.); vec4 I = ISLE(0); fall_(res, q, I.xyz + vec3(BROOK.x*I.w*.985, .0, BROOK.y*I.w*.985), BROOK, .085);
  own(res, O_WATERFALL, 1.); I = ISLE(3); fall_(res, q, I.xyz + vec3(.42*I.w*.985, .0, .9075*I.w*.985), vec2(.42, .9075), .050);
}

// ---- What stands on them ---------------------------------------------------
void tower(inout vec3 res, vec3 l, float r, float h, float cap){ put(res, sdCyl(l - vec3(0, h*.5 - .04, 0), r, h*.5 + .04, .004), M_WALL, 0.); put(res, sdCyl(l - vec3(0, h, 0), r*1.18, .018, .003), M_WALL, 1.); float R = length(l.xz); vec2 n = normalize(vec2(cap, r*1.35)); put(res, max(dot(vec2(R, l.y - h - cap - .016), n), h + .016 - l.y), M_ROOF, 0.); }
void castle(inout vec3 res, vec3 q){
  vec4 I = ISLE(0); vec3 l = q - I.xyz; own(res, O_CASTLE, 0.); vec3 k = l - vec3(KEEP.x, .035 - .95*(1. - gBuilt), KEEP.y); if (gBuilt > .02 && !far(res, sdBox(k - vec3(0, .40, 0), vec3(.40, .48, .30)), .08)){
    tower(res, k - vec3(0, 0, -.06), .115, .47, .27); vec3 m = vec3(abs(k.x), k.yz); tower(res, m - vec3(.270, 0, .13), .062, .27, .17); tower(res, m - vec3(.200, 0, -.17), .052, .36, .16);
    put(res, sdBox(k - vec3(0, .080, .13), vec3(.25, .105, .018)), M_WALL, 2.); put(res, sdBox(vec3(k.x - .050*clamp(floor(k.x/.050 + .5), -4., 4.), k.y - .195, k.z - .13), vec3(.0135, .016, .018)), M_WALL, 1.); put(res, sdBox(m - vec3(.255, .080, -.02), vec3(.018, .105, .14)), M_WALL, 2.);
    float d = sdBox(k - vec3(0, .11, -.05), vec3(.15, .14, .10)); put(res, d, M_WALL, 3.); put(res, sdCapsule(k, vec3(0, .74, -.06), vec3(0, .85, -.06), .0060, .0050), M_BARK, 0.); vec3 f = k - vec3(.052, .825, -.06); f.z += .012*sin(f.x*45. - gT*5.); put(res, sdBox(f, vec3(.048, .020, .003))*.8, M_ROOF, 1.); }
  if (gBuilt > .02 && !far(res, max(max(length(l.xz) - .88, l.y - .24), -l.y - .02), .06)) for (int i = 0; i < 6; i++){ own(res, O_COTTAGE, float(i)); vec3 H = HUT[i], v = l - vec3(H.x, .030 - .26*(1. - gBuilt), H.y); if (far(res, length(v - vec3(0, .07, 0)) - .145, .05)) continue; v.xz = turn(v.xz, H.z); float ax = abs(v.x), d = sdBox(v - vec3(0, .040, 0), vec3(.062, .060, .078)); vec2 n = vec2(.707, .707); d = min(d, max(max(max(ax - .062, abs(v.z) - .078), dot(vec2(ax, v.y), n) - .113), .098 - v.y)); put(res, d, M_WALL, 4. + float(i)); put(res, max(max(abs(v.z) - .092, ax - .086), abs(dot(vec2(ax, v.y), n) - .119) - .0085), M_ROOF, 2. + mod(float(i), 3.)); put(res, sdBox(v - vec3(.036, .150, -.035), vec3(.012, .034, .012)), M_WALL, 3.); }
}
void mill(inout vec3 res, vec3 q){
  vec4 I = ISLE(1); vec3 l = q - I.xyz; if (gBuilt < .02 || far(res, max(length(l.xz) - .60, abs(l.y - .30) - .42), .07)) return; own(res, O_WINDMILL, 0.); vec3 v = l - vec3(.10, .03 - .7*(1. - gBuilt), -.18); float r = length(v.xz);
  put(res, max(dot(vec2(r, v.y), vec2(.978, .208)) - .128, max(v.y - .30, -v.y - .04)), M_WALL, 12.); put(res, max(dot(vec2(r, v.y - .415), vec2(.72, .694)), .295 - v.y), M_ROOF, 1.); vec3 b = v - vec3(0, .315, 0); b.xz = turn(b.xz, -.15); put(res, sdCapsule(b, vec3(0), vec3(0, 0, .125), .0110, .0110), M_BARK, 0.); b.z -= .128; b.xy = turn(b.xy, gT*.8); vec2 e = abs(b.xy); if (e.x > e.y) b.xy = vec2(-b.y, b.x)*sign(b.x); else b.xy *= sign(b.y); put(res, min(sdBox(b - vec3(0, .13, 0), vec3(.0055, .135, .0055)), sdBox(b - vec3(0, .160, 0), vec3(.030, .095, .0035))), M_VANE, 0.);
  if (gCoarse < .5) for (int i = 0; i < 3; i++){ own(res, O_SHEEP, float(i)); float f = float(i); vec2 at = vec2(-.24 + .20*f, .26 + .06*sin(f*3.)) + .035*vec2(sin(gT*.13 + f*2.), cos(gT*.11 + f)); vec3 s = l - vec3(at.x, dome(length(at), I.w), at.y); s.y += .1*(1. - gBuilt); if (far(res, length(s - vec3(0, .035, 0)) - .065, .03)) continue; s.xz = turn(s.xz, f*2.1 + .4*sin(gT*.1 + f)); put(res, (length((s - vec3(0, .042, 0))*vec3(1.15, 1.15, .85)) - .0250)*.86, M_SHEEP, 0.); put(res, min(sdCapsule(s, vec3(0, .050, .026), vec3(0, .040, .044), .0095, .0070), sdCapsule(vec3(abs(s.x), s.y, abs(s.z)), vec3(.010, .030, .014), vec3(.010, .0, .014), .0050, .0050)), M_SHEEP, 1.); }
}
void greatTree(inout vec3 res, vec3 q){
  vec4 I = ISLE(2); vec3 l = q - I.xyz; own(res, O_GREAT_TREE, 0.); if (far(res, length(l - vec3(.0, .50, .0)) - .70, .10)) return; float z = .55 + .45*smoothstep(.1, 1.2, gAge); l /= z; float lean = .02*sin(gT*.5)*(1. + 1.5*gRain)*l.y; l.x -= lean;
  float r = length(l.xz), a = atan(l.z, l.x), d = sdCapsule(l, vec3(0, -.04, 0), vec3(.03, .40, .01), .085, .050); d = smin(d, max(r - .19 + .05*sin(a*5.) + .9*l.y, -l.y - .06)*.66, .06); d = smin(d, sdCapsule(l, vec3(.02, .30, 0), vec3(-.24, .56, .08), .040, .018), .03); d = smin(d, sdCapsule(l, vec3(.03, .34, 0), vec3(.28, .58, .05), .038, .018), .03); d = smin(d, sdCapsule(l, vec3(.03, .36, 0), vec3(.02, .66, -.18), .038, .018), .03); d = smin(d, sdCapsule(l, vec3(.03, .30, 0), vec3(.05, .54, .26), .032, .016), .03); put(res, d*.92*z, M_BARK, 1.);
  float leaf = 1. - .92*gBare; if (leaf < .10) return; vec3 v = l - vec3(.02, .70, .02); d = length(v - vec3(0, .06, -.02)) - .24; d = smin(d, length(v - vec3(-.27, -.07, .08)) - .165, .07); d = smin(d, length(v - vec3(.29, -.06, .04)) - .175, .07); d = smin(d, length(v - vec3(.03, -.05, -.25)) - .165, .07); d = smin(d, length(v - vec3(.05, -.10, .27)) - .160, .07);
  d += .030*sin(l.x*21. + 1.)*sin(l.y*23.)*sin(l.z*22. + 2.) + .24*(1. - leaf); put(res, d*.64*z, M_GREAT, 0.);
}
void shrine(inout vec3 res, vec3 q){
  vec4 I = ISLE(3); vec3 l = q - I.xyz; if (far(res, max(length(l.xz) - .36, abs(l.y - .20) - .28), .07)) return; own(res, O_SHRINE, 0.); float up = 1. - smoothstep(.20, .32, gAge); l.y += .50*up; float a = atan(l.z, l.x), S7 = TAU/7., r = length(l.xz); a -= S7*floor(a/S7 + .5); vec3 v = vec3(r*cos(a) - .27, l.y, r*sin(a));
  put(res, sdCyl(v - vec3(0, .125, 0), .024, .135, .003), M_STONE, 0.); put(res, max(abs(r - .27) - .034, abs(l.y - .275) - .016), M_STONE, 1.); put(res, sdCyl(l - vec3(0, .040, 0), .10, .035, .004), M_STONE, 2.); own(res, O_SHRINE, 1.); vec3 c = l - vec3(0, .215 + .018*sin(gT*.9), 0); c.xz = turn(c.xz, gT*.4); c = abs(c); put(res, max(dot(c, vec3(.82, .34, .46)), dot(c, vec3(.46, .34, .82))) - .042, M_CRYSTAL, 0.);
}
void hermit(inout vec3 res, vec3 q){
  vec4 I = ISLE(4); vec3 l = q - I.xyz; if (gBuilt < .02 || far(res, max(length(l.xz - vec2(-.06, .02)) - .50, abs(l.y - .12) - .26), .06)) return; own(res, O_COTTAGE, 7.); l.y += .4*(1. - gBuilt); vec3 v = l - vec3(.08, .035, -.08); v.xz = turn(v.xz, -.5); float r = length(v.xz);
  put(res, sdCyl(v - vec3(0, .050, 0), .092, .070, .004), M_WALL, 13.); put(res, max(dot(vec2(r, v.y - .265), vec2(.72, .694)), .110 - v.y), M_ROOF, 5.); vec3 d = l - vec3(-.34, .032, .14); d.xz = turn(d.xz, .38); put(res, sdBox(d, vec3(.17, .008, .045)), M_BRIDGE, 1.); put(res, min(sdCapsule(d, vec3(-.15, -.06, .035), vec3(-.15, .16, .035), .0075, .0065), sdCapsule(d, vec3(-.15, .16, .035), vec3(-.185, .16, .035), .0055, .0055)), M_BARK, 0.); put(res, length(d - vec3(-.185, .138, .035)) - .0165, M_LAMP, 0.);
}
void bridge(inout vec3 res, vec3 q, vec3 A, vec3 B, float id){
  vec3 ab = B - A; float L = length(ab.xz); vec2 u = ab.xz/L, e = q.xz - A.xz; float x = dot(e, u), z = dot(e, vec2(-u.y, u.x)), k = clamp(x/L, 0., 1.), y = mix(A.y, B.y, k) - .10*4.*k*(1. - k); float sw = (.010 + .03*gRain)*sin(gT*1.1 + id)*sin(k*PI); z -= sw;
  if (far(res, max(max(abs(z) - .06, abs(q.y - y - .04)*.72 - .07), max(-x, x - L)), .05)) return; own(res, O_ROPE_BRIDGE, id); float px = x - (floor(clamp(x, .01, L - .01)/.040) + .5)*.040; put(res, sdBox(vec3(px, (q.y - y)*.72, z), vec3(.0135, .005, .040)), M_BRIDGE, 1.); put(res, max(length(vec2(abs(z) - .042, (q.y - y - .085)*.72)) - .0060, max(-x, x - L)), M_BRIDGE, 0.);
}
void bridges(inout vec3 res, vec3 q){
  if (gBuilt < .75) return; vec4 a = ISLE(0), b = ISLE(1), c = ISLE(2); bridge(res, q, a.xyz + vec3(-1.02, .012, .30), b.xyz + vec3(.56, .012, -.10), 0.); bridge(res, q, a.xyz + vec3(1.04, .012, -.12), c.xyz + vec3(-.60, .012, .06), 1.);
}

// ---- Trees -----------------------------------------------------------------
int under(vec2 m){ for (int i = 0; i < 5; i++) if (length(m - HOME[i].xz) < HOME[i].w) return i; return -1; }
bool plot(int i, vec2 v, float R){
  if (length(v) > R - .11) return false;
  if (i == 0){ if (length(v - KEEP) < .46 || length(v - LAKE) < .30 || abs(dot(v, vec2(BROOK.y, -BROOK.x))) < .13 && dot(v, BROOK) > .3 || abs(v.x) > .72 && abs(v.y - .1) < .26) return false; for (int k = 0; k < 6; k++) if (length(v - HUT[k].xy) < .19) return false; return true; }
  if (i == 1) return length(v - vec2(.10, -.18)) > .24 && v.y < .12 && v.x < .40; if (i == 2) return length(v) > .34 && v.x > -.36; if (i == 3) return length(v) > .36 && v.y < .1; return length(v - vec2(.08, -.08)) > .19 && v.x > -.10;
}
void trees(inout vec3 res, vec3 q){
  const float C = .195; vec2 g = turn(q.xz, .7); float row = floor(g.y/C), off = h11(row + 9.)*C; vec2 c = vec2(floor((g.x + off)/C), row), mid = (c + .5)*C - vec2(off, 0.), e = .5*C - abs(g - mid); own(res, O_TREE, c.x + 64.*c.y); float wall = min(e.x, e.y) + .014;
  float hi = 9.; for (int i = 0; i < 5; i++){ vec4 I = ISLE(i); hi = min(hi, max(length(q.xz - I.xz) - I.w, abs(q.y - I.y - .13) - .16)); } if (far(res, hi, .05)) return;      // only a layer above each island
  if (wall < res.x && gFree < .5) res = vec3(wall, 0., 0.); vec2 m = turn(mid + (h22(c + 3.) - .5)*.030, -.7); if (length(q.xz - m) - .072 > res.x) return; float k = h21(c + 7.); if (k > .62) return; int i = under(m); if (i < 0) return; vec4 I = ISLE(i); vec2 v = m - I.xz; if (!plot(i, v, I.w)) return;
  float z = (.70 + .6*fract(k*13.))*smoothstep(.10 + .2*k, .24 + .2*k, gAge); if (z < .05) return; vec3 l = (q - vec3(m.x, I.y + dome(length(v), I.w), m.y))/z; put(res, sdCapsule(l, vec3(0, -.02, 0), vec3(0, .07, 0), .0100, .0080)*z, M_BARK, 0.);
  float d; if (fract(k*29.) < .5){ float r = length(l.xz); d = max(dot(vec2(r, l.y - .205), vec2(.93, .37)), .045 - l.y); d = min(d, max(dot(vec2(r, l.y - .160), vec2(.80, .60)), .035 - l.y)); put(res, d*.95*z, M_TREE, k); } else { d = length((l - vec3(0, .115, 0))*vec3(1., .85, 1.)) - .052 + .0065*sin(l.x*70. + k*9.)*sin(l.y*62.)*sin(l.z*70.); put(res, d*.76*z, M_TREE, 1. + k); }
}

// ---- In the air ------------------------------------------------------------
void person(inout vec3 res, vec3 v, float s, float f, float swing, float hat){
  v /= s; vec3 m = vec3(abs(v.x), v.yz); float g = v.x > 0. ? 1. : -1., d = sdCapsule(m, vec3(.010, .058, 0), vec3(.011, .008, g*swing), .0105, .0095); d = min(d, sdCapsule(v, vec3(0, .066, 0), vec3(0, .096, .003), .0205, .0170)); d = min(d, sdCapsule(m, vec3(.020, .098, 0), vec3(.030, .070, .018 - g*swing), .0085, .0070)); put(res, d*s, M_PEOPLE, f);
  vec3 h = v - vec3(0, .130, .003); put(res, (length(h) - .0160)*s, M_PEOPLE, 20.); if (hat > .5) put(res, min(sdCyl(h - vec3(0, .009, 0), .0290, .0025, .001), length((h - vec3(0, .012, 0))*vec3(1., .9, 1.)) - .0150)*s, M_PEOPLE, 21.); else put(res, max(length(h - vec3(0, .003, -.002)) - .0180, -h.y + .004)*s, M_PEOPLE, 22. + f);
}
void folk(inout vec3 res, vec3 q){
  if (gWing.z < .05) return; vec4 I = ISLE(0); vec3 l = q - I.xyz; if (far(res, max(length(l.xz - vec2(.02, .35)) - .50, abs(l.y - .12) - .12), .05)) return;
  for (int i = 0; i < 4; i++){ own(res, O_PERSON, float(i)); float f = float(i); vec2 m = vec2(-.24 + .17*f, .36 + .10*sin(f*2.6)) + .06*vec2(sin(gT*.21 + f*2.), cos(gT*.17 + f)); vec3 v = l - vec3(m.x, dome(length(m), I.w), m.y); if (far(res, length(v - vec3(0, .06, 0)) - .09, .04)) continue; v.xz = turn(v.xz, atan(cos(gT*.21 + f*2.), -sin(gT*.17 + f))); person(res, v, .78*gWing.z, f, .012*sin(gT*3. + f*2.), 0.); }
}
void airships(inout vec3 res, vec3 q){
  float s = 1.05*gBuilt; if (s < .1) return; for (int i = 0; i < 2; i++){ own(res, O_AIRSHIP, float(i)); vec4 F = SHIP(i); vec3 l = q - F.xyz; if (far(res, length(l) - .46*s, .08)) continue; l.xz = turn(l.xz, F.w); l /= s; float a = atan(l.y, l.x), r = length(l.xy);
    put(res, (length(vec3(l.xy, l.z*.42)) - .135 + .004*cos(a*10.))*.82*s, M_AIRSHIP, float(i)); vec3 g = l - vec3(0, -.195, .02); put(res, (sdBox(g, vec3(.026, .022, .078)) - .012)*s, M_AIRSHIP, 3.); put(res, sdCapsule(vec3(abs(l.x), l.y, abs(l.z - .02) - .06), vec3(.022, -.17, 0), vec3(.040, -.10, .0), .0045, .0045)*s, M_BARK, 0.);
    vec3 f = l - vec3(0, 0, -.270); float d = min(sdBox(f, vec3(.0050, .120, .046)), sdBox(f, vec3(.120, .0050, .046))); put(res, max(d, dot(vec2(max(abs(f.x), abs(f.y)), f.z), vec2(.7, .714)) - .078)*s, M_AIRSHIP, 4. + float(i)); vec3 pr = l - vec3(0, -.195, -.080); pr.xy = turn(pr.xy, gT*13.); put(res, sdBox(pr, vec3(.040, .0060, .0045))*s, M_BARK, 0.); put(res, (length(l - vec3(0, -.190, .118)) - .0125)*s, M_LAMP, 1.); }
}
void dragon(inout vec3 res, vec3 q){
  if (gDragon < .05) return; own(res, O_DRAGON, 0.); float d = 9.; vec4 a = DRAKE(0); if (length(q - DRAKE(3).xyz) - 1.05 > res.x) return;
  for (int i = 1; i < 9; i++){ vec4 b = DRAKE(i); d = smin(d, sdCapsule(q, a.xyz, b.xyz, a.w*gDragon, b.w*gDragon), .025); a = b; } put(res, d*.96, M_DRAGON, 0.);
  vec3 h = DRAKE(0).xyz, z = normalize(h - DRAKE(1).xyz + 1e-4), x = normalize(cross(vec3(0, 1, 0), z)), y = cross(z, x), e = q - h; vec3 l = vec3(dot(e, x), dot(e, y), dot(e, z)); l /= gDragon; if (length(l) - .2 < res.x){ vec3 m = vec3(abs(l.x), l.yz); d = sdBox(l - vec3(0, .008, .062), vec3(.018, .012, .050)) - .012; d = smin(d, sdBox(l - vec3(0, -.024, .050), vec3(.014, .005, .046)) - .007, .004); d = min(d, sdCapsule(m, vec3(.018, .030, .0), vec3(.040, .075, -.085), .0110, .0040)); put(res, d*gDragon, M_DRAGON, 1.); put(res, (length(m - vec3(.022, .026, .048)) - .0095)*gDragon, M_LAMP, 2.); }
  float W = 1.3*gDragon; vec3 c = DRAKE(3).xyz; z = normalize(DRAKE(2).xyz - DRAKE(4).xyz + 1e-4); x = normalize(cross(vec3(0, 1, 0), z)); y = cross(z, x); e = q - c; l = vec3(abs(dot(e, x)), dot(e, y), dot(e, z))/W; if (length(l) - .72 < res.x){ l.xy = turn(l.xy, -gWing.x*.8); vec3 v = l; float bend = max(v.x - .24, 0.); v.y += bend*(.55*gWing.x + .2); float w = v.x, back = -.03 - .24*smoothstep(0., .16, w)*(1. - .75*smoothstep(.2, .66, w)) - .025*abs(sin(w*17.)); d = max(max(w - .64, .03 - w), max(v.z - .085 + .25*w*w, back - v.z)); d = max(d*.55, abs(v.y) - .0055); put(res, d*.74*W, M_WING, 0.); put(res, sdCapsule(v, vec3(.03, 0, .070), vec3(.60, 0, -.01), .0145, .0060)*.74*W, M_DRAGON, 2.); }
}
void clouds(inout vec3 res, vec3 p){
  for (int i = 0; i < 3; i++){ own(res, O_CLOUD, float(i));
    float f = float(i), a = gT*.035 + f*2.1 + 2.2, z = (.88 - .10*f)*(1. + .25*gRain); vec3 c = vec3(1.9*cos(a), 2.40 - .10*f, 1.9*sin(a)), v = p - c; if (far(res, length(v) - .56, .10)) continue;
    v.xz = vec2(v.x*cos(a) + v.z*sin(a), -v.x*sin(a) + v.z*cos(a)); v /= z; v.y *= 1.4; float d = length(v - vec3(0, .02, 0)) - .15; d = smin(d, length(v - vec3(.02, -.03, .19)) - .115, .08); d = smin(d, length(v - vec3(-.03, -.03, -.20)) - .125, .08); d = smin(d, length(v - vec3(.10, -.03, -.05)) - .10, .08);
    put(res, (d + .014*sin(15.*v.x + gT*.3)*sin(15.*v.y)*sin(15.*v.z))/1.80*z, M_CLOUD, f); }
}

// ---- f(x, y, z, t) -> distance, material, instance -------------------------
vec3 map(vec3 p){
  vec3 q = loc(p), res = vec3(sdCyl(p - vec3(0, -.64, 0), 3.28, .14, .035), M_PLINTH, 0.);
  gGround = ground(q.xz);
  land(res, p, q);
  own(res, 0., 0.);                             // the ground ends here
  isles(res, q); falls(res, q); trees(res, q); castle(res, q); mill(res, q); greatTree(res, q); shrine(res, q); hermit(res, q); bridges(res, q); folk(res, q); airships(res, q); dragon(res, q);
  float b = 1.65 - q.y; if (b > min(.15, res.x)){ if (b < res.x) res = vec3(b, 0., 0.); } else { if (gMoon.w > .03){ own(res, O_MOON, 0.); put(res, length(q - gMoon.xyz) - .22*gMoon.w, M_MOON, 0.); } clouds(res, p); }
  own(res, 0., 0.);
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
  vec3 day = mix(vec3(.80, .86, .90), vec3(.22, .48, .80), smoothstep(-.25, .45, rd.y)), dusk = mix(vec3(1., .54, .38), vec3(.42, .32, .58), smoothstep(-.2, .35, rd.y)), night = mix(vec3(.050, .070, .150), vec3(.014, .020, .070), smoothstep(-.2, .4, rd.y));
  vec3 c = mix(mix(day, dusk, smoothstep(0., .45, gNight)), night, smoothstep(.45, 1., gNight)); c = mix(c, mix(vec3(.26, .28, .33), vec3(.040, .048, .075), gNight), .88*gRain); return mix(c, vec3(.66, .70, .76)*mix(1., .14, gNight), .5*gFall) + vec3(.55, .60, .85)*.5*gFlash;
}
vec3 skyLight(){ return mix(mix(vec3(.38, .47, .60), vec3(.070, .096, .200), gNight), mix(vec3(.26, .29, .35), vec3(.075, .09, .15), gNight), gRain) + vec3(.55, .60, .85)*.9*gFlash; }

struct Surf { vec3 col, glow; float spec, gloss; };
vec3 leafColor(float k){ vec3 c = mix(vec3(.060, .175, .045), vec3(.155, .275, .070), fract(k*7.)); return mix(c, mix(vec3(.62, .22, .04), vec3(.66, .10, .04), step(.5, fract(k*17.))), gTurn); }
// Paint belongs to the thing it is on: patterns are drawn in the coordinates of what moves, not of the ground under it.
vec3 body(float id, float k, vec3 q){
  if (k == M_DRAGON && id < 1.5){                                                                     // along the chain, from the head to the tail
    float best = 9., at = 0.; vec3 b = q; for (int i = 1; i < 9; i++){ vec3 a = DRAKE(i - 1).xyz, d = DRAKE(i).xyz - a, e = q - a; float L = max(length(d), 1e-3), h = clamp(dot(e, d)/(L*L), i == 1 ? -3. : 0., 1.), r = length(e - d*h); vec3 z = d/L, x = normalize(cross(vec3(0, 1, 0), z) + 1e-5); if (r < best){ best = r; b = vec3(dot(e, x), dot(e, cross(z, x)), at + h*L); } at += L; } return b; }
  if (k == M_WING || k == M_DRAGON){ vec3 z = normalize(DRAKE(2).xyz - DRAKE(4).xyz + 1e-4), x = normalize(cross(vec3(0, 1, 0), z)), e = q - DRAKE(3).xyz; vec3 l = vec3(abs(dot(e, x)), dot(e, cross(z, x)), dot(e, z)); l.xy = turn(l.xy, -gWing.x*.8); return vec3(l.x, 0., l.z); }
  if (k == M_AIRSHIP){ vec4 F = SHIP(length(q - SHIP(0).xyz) < length(q - SHIP(1).xyz) ? 0 : 1); q -= F.xyz; q.xz = turn(q.xz, F.w); return q; }
  if (k == M_ISLE && id > 4.5) return q - STONE(int(id) - 5).xyz;
  int j = 0; for (int i = 1; i < 5; i++) if (length(q.xz - ISLE(i).xz) - ISLE(i).w < length(q.xz - ISLE(j).xz) - ISLE(j).w) j = i; q.y -= ISLE(j).y - HOME[j].y;      // whatever stands on an island goes up and down with it
  return q;
}
Surf surface(vec4 hit, vec3 p, vec3 n){
  Surf s = Surf(vec3(.4), vec3(0), .08, 20.); vec3 q = loc(p), m = loc(n); float id = hit.z, k = hit.y; vec3 bq = body(id, k, q); float nz = noise(bq.xz*23. + bq.y*19.)*.6 + noise(bq.xy*61. + bq.z*47.)*.4;
  if (k == M_LAND){ float a = atan(q.z, q.x); s.col = mix(vec3(.80, .83, .88), vec3(.24, .26, .32), .85*gRain); if (n.y < .5 && length(q.xz) > SEA_R - .02) s.col *= .82 + .16*sin(p.y*42. + 3.*noise(vec2(a*7., p.y*4.))); s.glow = vec3(.50, .56, .90)*gFlash*(.2 + .8*noise(q.xz*1.4 + floor(gT*.23)*3.))*.8; }
  else if (k == M_ISLE){
    int i = int(id); vec3 grass = mix(vec3(.085, .195, .045), vec3(.175, .285, .070), nz)*(.8 + .4*noise(q.xz*60.)); grass = mix(grass, vec3(.32, .25, .09)*(.8 + .4*nz), .65*gTurn); vec3 rock = mix(vec3(.21, .175, .16), vec3(.46, .39, .33), noise(vec2(bq.y*21. + 2.*nz, bq.x*4. + bq.z*3.)))*(.65 + .55*nz);
    if (id > 4.5) s.col = mix(rock, grass, smoothstep(.55, .8, n.y)); else { vec4 I = ISLE(i); vec3 l = q - I.xyz; float r = length(l.xz), edge = l.y - dome(r, I.w); s.col = mix(rock, vec3(.20, .125, .070)*(.7 + .5*nz), smoothstep(-.10, -.045, edge + .02*nz)); s.col = mix(s.col, grass, smoothstep(-.035, -.012, edge + .014*sin(atan(l.z, l.x)*31.))*step(.0, l.y + .04));
      if (n.y > .7){ vec2 v = l.xz; float wet = 0., road = 9.; if (i == 0){ float along = dot(v, BROOK), off = abs(dot(v, vec2(BROOK.y, -BROOK.x)) + .025*sin(along*13.)); wet = min(length((v - LAKE)*vec2(1., 1.2)) - .215, max(off - .070, .40 - along)); road = min(abs(length(v - KEEP - vec2(0, .10)) - .52), max(abs(v.x + .22), abs(v.y) - .2)); road = min(road, abs(v.y - .30 + .25*abs(v.x))); } else if (i == 3) wet = max(abs(dot(v, vec2(.9075, -.42))) - .045, .02 - dot(v, vec2(.42, .9075))); else wet = 9.;
        if (i == 0) s.col = mix(s.col, vec3(.48, .38, .26)*(.8 + .3*nz), .8*gBuilt*smoothstep(.040, .022, road + .012*nz)); if (i == 1 && v.y < .55){ vec2 f = turn(v - vec2(-.24, .02), .2); float field = max(abs(f.x) - .19, abs(f.y) - .13); s.col = mix(s.col, mix(vec3(.60, .44, .12), vec3(.20, .30, .06), smoothstep(.30, .10, abs(gS - .15)))*(.75 + .35*sin(f.x*120.)), step(field, 0.)*gBuilt*(1. - gSnow)); }
        float flowers = step(1.02, h21(floor(q.xz*24.) + 9.) + .4*gBloom)*smoothstep(.30, .16, length(fract(q.xz*24.) - .5)); s.col = mix(s.col, h21(floor(q.xz*24.)) < .5 ? vec3(.86, .80, .90) : vec3(.90, .55, .70), flowers*gBloom); float ice = gSnow; if (wet < .03){ s.col = mix(s.col, vec3(.44, .36, .24), smoothstep(.03, .01, wet)); if (wet < 0.){ s.col = mix(mix(vec3(.03, .22, .27), vec3(.09, .36, .40), smoothstep(-.05, .0, wet)), vec3(.58, .72, .80), ice*.8); s.spec = .9; s.gloss = 90.; s.glow = vec3(.05, .11, .17)*(1. - .85*gNight); } }
      } }
  }
  else if (k == M_FALLS){ float st = noise(vec2(dot(q.xz, vec2(37., -31.)), q.y*5. + gT*3.2))*.6 + noise(vec2(dot(q.xz, vec2(83., -71.)), q.y*11. + gT*6.))*.4; s.col = mix(vec3(.34, .62, .72), vec3(.86, .92, .94), smoothstep(.30, .62, st)); s.col = mix(s.col, vec3(.70, .82, .90), .7*gSnow); s.glow = skyLight()*.18; s.spec = .4; }
  else if (k == M_WALL){
    float lit = 0.; if (id < 3.5){ vec3 l = q - ISLE(0).xyz - vec3(KEEP.x, .035, KEEP.y); vec2 b = vec2((abs(m.x) > .6 ? l.z : l.x)*38., l.y*30.); b.x += .5*mod(floor(b.y), 2.); s.col = mix(vec3(.60, .57, .52), vec3(.74, .71, .64), h21(floor(b)))*(.85 + .2*nz); if (id < .5 && abs(m.y) < .4){ bool big = length(l.xz - vec2(0, -.06)) < .13; vec2 o = big ? vec2(0, -.06) : abs(l.z - .13) < abs(l.z + .17) ? vec2(.270*sign(l.x), .13) : vec2(.200*sign(l.x), -.17); float an = atan(l.x - o.x, l.z - o.y)*(big ? 3. : 1.6), y = big ? l.y - .30 - .10*clamp(floor((l.y - .30)/.10 + .5), -1., 1.) : l.y - .20; lit = step(max(abs(fract(an + .5) - .5) - .13, abs(y)/.022*.13 - .13), 0.); } if (id > 1.5 && id < 2.5 && m.z > .5 && max(abs(l.x) - .042, length(vec2(l.x, max(l.y - .07, 0.))) - .042) < 0.) s.col = vec3(.18, .10, .055); }
    else if (id < 11.5){ int i = int(id) - 4; vec3 H = HUT[i], l = q - ISLE(0).xyz - vec3(H.x, .030, H.y), t = m; l.xz = turn(l.xz, H.z); t.xz = turn(m.xz, H.z); s.col = mix(vec3(.74, .69, .58), vec3(.66, .50, .36), h11(id))*(.85 + .2*nz); if (abs(t.y) < .5){ float u = abs(t.x) > .5 ? l.z : l.x, x = abs(u) - .034, y = l.y - .056; s.col = mix(s.col, vec3(.24, .14, .08), step(min(abs(l.y - .096), abs(abs(u) - (abs(t.x) > .5 ? .074 : .058))), .0045)); if (t.z > .5 && max(abs(u) - .013, l.y - .058) < 0.) s.col = vec3(.26, .13, .07); else lit = step(max(abs(x) - .0115, abs(y) - .0145), 0.); } }
    else if (id < 12.5){ vec3 l = q - ISLE(1).xyz - vec3(.10, .03, -.18); s.col = vec3(.76, .73, .66)*(.85 + .2*nz); float an = atan(l.x, l.z); if (abs(an) < .20 && l.y < .085) s.col = vec3(.26, .14, .08); lit = step(max(abs(an - .5) - .13, abs(l.y - .17) - .020), 0.); } else { vec3 l = q - ISLE(4).xyz - vec3(.08, .035, -.08); s.col = vec3(.70, .60, .46)*(.8 + .3*nz); float an = atan(l.x, l.z); if (abs(an + .1) < .22 && l.y < .080) s.col = vec3(.26, .14, .08); lit = step(max(abs(an - .55) - .16, abs(l.y - .062) - .018), 0.); }
    s.col = mix(s.col, vec3(.05, .055, .07), lit); s.glow = vec3(1., .60, .24)*lit*gLamp*1.35;
  }
  else if (k == M_ROOF){ float t = step(.5, fract(bq.y*34. + .3*sin(atan(m.z, m.x)*6.))); s.col = (id < .5 ? vec3(.085, .210, .430) : id < 1.5 ? vec3(.62, .10, .06) : id < 2.5 ? vec3(.52, .19, .09) : id < 3.5 ? vec3(.44, .24, .12) : id < 4.5 ? vec3(.36, .15, .10) : vec3(.52, .40, .20))*(.78 + .22*t)*(.85 + .3*nz); s.spec = .2; }
  else if (k == M_TREE) s.col = (id < 1. ? mix(vec3(.028, .105, .055), vec3(.060, .170, .075), nz) : mix(leafColor(id), vec3(.86, .52, .62), .75*gBloom*step(.55, fract(id*5.))))*(.65 + .6*nz);
  else if (k == M_GREAT){ vec3 c = mix(vec3(.075, .200, .045), vec3(.190, .320, .075), nz); c = mix(c, mix(vec3(.80, .42, .55), vec3(.95, .74, .80), nz), gBloom); c = mix(c, mix(vec3(.72, .16, .03), vec3(.86, .48, .06), nz), gTurn); s.col = c*(.70 + .5*noise(q.xz*47. + q.y*39.)); }
  else if (k == M_BARK) s.col = mix(vec3(.150, .100, .065), vec3(.31, .22, .15), noise(vec2(bq.y*9., bq.x*40. + bq.z*40.)))*(.8 + .3*nz);
  else if (k == M_STONE) s.col = mix(vec3(.46, .47, .46), vec3(.66, .67, .64), nz)*mix(1., .72, step(.6, noise(bq.xz*9. + bq.y*5.))*.6);
  else if (k == M_CRYSTAL){ s.col = vec3(.25, .75, .85); s.spec = 1.; s.gloss = 50.; s.glow = vec3(.16, .78, .95)*(.45 + .25*sin(gT*1.3) + 1.7*smoothstep(.25, .8, gNight)); }
  else if (k == M_BRIDGE) s.col = id < .5 ? vec3(.44, .35, .22) : mix(vec3(.28, .18, .10), vec3(.46, .32, .19), nz);
  else if (k == M_AIRSHIP){ int i = int(mod(id, 2.)); s.spec = .3; if (id > 2.5 && id < 3.5) s.col = vec3(.36, .21, .11)*(.8 + .3*nz); else if (id > 3.5) s.col = i == 0 ? vec3(.62, .09, .06) : vec3(.07, .26, .40); else { vec4 F = SHIP(i); vec3 l = q - F.xyz; l.xz = turn(l.xz, F.w); float a = floor((atan(l.y, l.x)/TAU + .5)*10. + .25); s.col = i == 0 ? (mod(a, 2.) < 1. ? vec3(.78, .70, .54) : vec3(.66, .12, .07)) : (mod(a, 2.) < 1. ? vec3(.80, .76, .66) : vec3(.08, .32, .46)); if (abs(l.z) > .285) s.col = vec3(.70, .50, .16); s.glow = s.col*vec3(1., .7, .4)*.16*gLamp*smoothstep(.05, -.12, l.y); } }
  else if (k == M_DRAGON){ s.col = mix(vec3(.05, .24, .17), vec3(.12, .42, .24), step(.5, noise(bq.xz*60. + bq.y*50.)))*(.8 + .4*nz); s.col = mix(s.col, vec3(.72, .60, .28), smoothstep(-.3, -.7, n.y)); s.spec = .6; s.gloss = 30.; }
  else if (k == M_WING){ s.col = mix(vec3(.10, .30, .18), vec3(.46, .40, .16), smoothstep(.3, .7, nz)); s.glow = s.col*.30*(1. - gNight); }
  else if (k == M_PEOPLE){ float f = mod(id, 7.); s.col = id > 21.5 ? vec3(.22, .12, .06) : id > 19.5 ? vec3(.72, .49, .36) : f < 1. ? vec3(.62, .10, .07) : f < 2. ? vec3(.10, .26, .52) : f < 3. ? vec3(.70, .46, .10) : vec3(.18, .40, .20); }
  else if (k == M_VANE) s.col = vec3(.80, .76, .66)*(.75 + .3*step(.3, fract(q.y*50.)));
  else if (k == M_LAMP){ s.col = id > 1.5 ? vec3(.9, .5, .05) : vec3(.70, .55, .26); s.glow = id > 1.5 ? vec3(1., .50, .06)*1.6 : vec3(1., .62, .24)*2.6*gLamp; }
  else if (k == M_SHEEP) s.col = id < .5 ? vec3(.76, .73, .66)*(.85 + .2*nz) : vec3(.07, .06, .055);
  else if (k == M_MOON){ vec3 l = (q - gMoon.xyz)/.22; float sea = noise(l.xy*2.6 + 4.)*.65 + noise(l.xy*6.)*.35; s.col = vec3(.8); s.glow = vec3(.95, .93, .82)*mix(1.25, .70, smoothstep(.42, .66, sea))*gMoon.w; }
  else if (k == M_CLOUD) s.col = mix(vec3(.80, .82, .86), vec3(.25, .27, .32), gRain);
  else if (k == M_PLINTH){ float a = atan(p.z, p.x), brass = smoothstep(.022, .018, abs(p.y + .60))*step(3.2, length(p.xz)); s.col = mix(vec3(.105, .058, .032)*(.65 + .7*noise(vec2(a*5., p.y*60.))), vec3(.62, .42, .15), brass); s.spec = mix(.25, .9, brass); s.gloss = 40.; }
  if (k == M_ISLE || k == M_ROOF || k == M_TREE || k == M_BARK || k == M_WALL || k == M_STONE || k == M_BRIDGE){ float w = gSnow*smoothstep(.38, .72, n.y + .40*(nz - .5))*(s.gloss > 80. ? .35 : 1.); s.col = mix(s.col, vec3(.68, .74, .82), w); s.glow *= 1. - w; }
  return s;
}

void lamp(inout vec3 lit, vec3 q, vec3 m, vec3 at, vec3 tone, float reach){ vec3 d = at - q; float r = dot(d, d); lit += tone*(.35 + .65*max(dot(m, d)*inversesqrt(r), 0.))/(r + .015)*smoothstep(reach, reach*.2, sqrt(r)); }
vec3 localLight(vec3 p, vec3 n){                                                             // windows, the crystal, the hermit's lantern
  if (gNight < .05 && gRain < .05) return vec3(0); vec3 lit = vec3(0), q = loc(p), m = loc(n); vec4 I = ISLE(0);
  if (gLamp > .01){ lamp(lit, q, m, I.xyz + vec3(KEEP.x, .16, KEEP.y + .34), vec3(1., .60, .24)*.050*gLamp, 1.2); for (int i = 0; i < 6; i++){ vec2 f = turn(vec2(0, 1), -HUT[i].z)*.13; lamp(lit, q, m, I.xyz + vec3(HUT[i].x + f.x, .09, HUT[i].y + f.y), vec3(1., .58, .22)*.0085*gLamp, .6); } I = ISLE(4); lamp(lit, q, m, I.xyz + vec3(-.44, .18, .25), vec3(1., .62, .24)*.018*gLamp, .9); I = ISLE(1); lamp(lit, q, m, I.xyz + vec3(.16, .12, .06), vec3(1., .58, .22)*.012*gLamp, .7); }
  I = ISLE(3); lamp(lit, q, m, I.xyz + vec3(0, .22, 0), vec3(.16, .74, .95)*.035*smoothstep(.25, .8, gNight), 1.3); return lit;
}
vec3 shadeSolid(vec3 rd, vec4 hit, vec3 p, vec3 n){
  Surf s = surface(hit, p, n); float ndl = max(dot(n, gL), 0.), sh = gSun, ao = gAO; bool soft = hit.y == M_CLOUD || hit.y == M_LAND; if (soft){ ndl = .40 + .50*ndl; sh = mix(1., sh, .55); ao = mix(1., ao, .6); }
  vec3 local = localLight(p, n), lit = gLCol*ndl*sh + skyLight()*(.65 + .35*n.y)*ao*.95 + gLCol*vec3(.80, .86, .95)*.20*max(.5 - .5*n.y, 0.)*ao + local*ao;
  return s.col*lit + (gLCol*sh + .5*local)*s.spec*pow(max(dot(n, normalize(gL - rd)), 0.), s.gloss) + s.glow;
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
void puff(inout vec3 col, vec3 ro, vec3 rd, float tHit, vec3 at, float s, vec3 tone, float a){ vec3 d = wor(at) - ro; float t = dot(d, rd); if (t > tHit + s) return; float e = dot(d, d) - t*t; col = mix(col, tone, a*exp(-e/(s*s)*2.)*smoothstep(-s, s, tHit - t)); }
vec3 air(vec3 col, vec3 ro, vec3 rd, vec3 right, vec2 lim, float tHit, float jitter){
  vec3 tone = gLCol*.55 + skyLight()*.95; tone = mix(tone, tone*.6, gRain);
  for (int j = 0; j < 2; j++){ vec4 I = ISLE(j == 0 ? 0 : 3); vec2 u = j == 0 ? BROOK : vec2(.42, .9075); vec2 at = I.xz + u*(I.w*.985 + .10); if (I.y < -.3) continue; for (int i = 0; i < 6; i++){ float f = float(i), k = fract(gT*.21 + f/6.); puff(col, ro, rd, tHit, vec3(at.x + .12*(h11(f) - .5), -.30 + .26*k, at.y + .12*(h11(f + 5.) - .5)), .05 + .11*k, tone, .42*(1. - k)*smoothstep(0., .12, k)); } }
  for (int i = 0; i < 9; i++){ float f = float(i), a = f*2.4 + gT*.020; vec2 at = (1.0 + .19*f)*vec2(cos(a), sin(a)); puff(col, ro, rd, tHit, vec3(at.x, -.16 + .06*sin(gT*.2 + f), at.y), .30, tone, .26); }      // shreds of cloud between the islands
  if (gFest > .01) for (int i = 0; i < 26; i++){ float f = float(i), k = fract(gT*.022 + h11(f + 2.)), a = f*2.4; vec2 at = vec2(-.05, .1) + (.25 + .034*f)*vec2(cos(a), sin(a)); vec3 c = vec3(at.x + .22*k + .05*sin(gT*.4 + f), .62 + 1.9*k, at.y + .05*cos(gT*.3 + f)); halo(col, ro, rd, tHit, c, vec3(1., .56, .18)*.00042*gFest*smoothstep(0., .05, k)*smoothstep(1., .8, k), .00055); }
  if (gLamp > .01){ halo(col, ro, rd, tHit, ISLE(4).xyz + vec3(-.44, .17, .24), vec3(1., .62, .24)*.0008*gLamp, .003); for (int i = 0; i < 2; i++){ vec4 F = SHIP(i); halo(col, ro, rd, tHit, F.xyz + vec3(.12*sin(F.w), -.20, .12*cos(F.w)), vec3(1., .66, .30)*.0006*gLamp, .0018); } }
  halo(col, ro, rd, tHit, ISLE(3).xyz + vec3(0, .22, 0), vec3(.16, .74, .95)*(.0004 + .0018*smoothstep(.25, .8, gNight)), .008); halo(col, ro, rd, tHit, gMoon.xyz, vec3(.46, .52, .70)*.009*gMoon.w, .09);
  if (gDragon > .5){ vec4 h = DRAKE(0), n = DRAKE(1); float fire = smoothstep(.75, .95, sin(gT*.9)); if (fire > .01 && h.y > .2) for (int i = 0; i < 6; i++){ float k = (float(i) + fract(gT*3.))/6.; vec3 v = normalize(h.xyz - n.xyz + 1e-4); puff(col, ro, rd, tHit, h.xyz + v*(.14 + .42*k), .018 + .055*k, mix(vec3(2.2, 1.3, .4), vec3(1.5, .35, .06), k), .8*fire*(1. - k)); } }
  return col;
}

// ---- Safety view -----------------------------------------------------------
// f(p) claims a ball of radius f(p) around p is empty. So for any solid point q, f(p) <= |p - q| must hold. A quarter of
// the samples test the clouds, half the islands and what stands on them, a quarter the things in the air.
// Returns the violation, 0 if safe, -1 if no sample.
float safetyTest(vec2 px, float seed){
  int kind = int(mod(px.x, 4.)); gSea = 0.;
  for (int i = 0; i < 8; i++){
    vec3 a = h33(vec3(px, seed + float(i)*13.)); float r = 3.05*sqrt(a.x), g = a.y*TAU; vec3 q = vec3(r*cos(g), 0., r*sin(g)); q.y = ground(q.xz) - .05*a.z;
    if (kind == 1 || kind == 2){ int j = int(h21(px + seed + float(i))*4.99); vec4 I = ISLE(j); q = I.xyz + vec3(I.w*1.05*sqrt(a.x)*cos(g), kind == 1 ? .75*a.z*a.z : -I.w*1.2*a.z, I.w*1.05*sqrt(a.x)*sin(g)); }
    if (kind == 3){ int k = int(a.x*20.99); vec3 c = k < 9 ? DRAKE(k).xyz : k < 13 ? SHIP(k % 2).xyz : k < 19 ? STONE(k - 13).xyz : k == 19 ? gMoon.xyz : ISLE(3).xyz + vec3(0, .2, 0); q = c + (h33(vec3(px + 7., seed + float(i)*5.)) - .5)*vec3(.6, .5, .6); }
    vec3 p = wor(q); if (kind != 0 && q.y < ground(q.xz) + .012 || map(p).x > 0.) continue;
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
vec3 cameraTarget(float dist){ return mix(gLook, vec3(0, .75, 0), smoothstep(4.6, 7.6, dist)); }   // closer means closer to the story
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
  setClock(iTime, 1.60 + iTime/YEAR_SECONDS, .655 + iTime/DAY_SECONDS);
  o = vec4(render(frag, iResolution.xy, vec3((m.x - .5)*TAU + .5, mix(.12, 1.2, m.y), 8.2)).rgb, 1.);
  o.rgb += (h21(frag) - .5)/255.;
}
#endif
