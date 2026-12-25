// What any scene can have above it: fireworks, a rainbow, shooting stars. Light added to
// the shaded scene before the effects. alpha = how far to pull the distance into focus,
// or the depth of field would blur every spark.
uniform highp sampler2D uTrace;             // x = distance, negative where the ray met nothing
uniform vec2 uOut, uJitter; uniform vec3 uCam, uShow;      // fireworks, rainbow, shooting stars
uniform float uTime, uFocal, uRoll;
layout(std140) uniform Clock { vec4 uNow[ROWS]; };
out vec4 o;
float h11(float n){ n = fract(n*.1031); n *= n + 33.33; n *= n + n; return fract(n); }
vec3 dirOf(float n){ float z = 2.*h11(n) - 1., a = 6.2832*h11(n + 71.); return vec3(sqrt(1. - z*z)*vec2(cos(a), sin(a)), z); }
vec3 paint(float k){ return k < .2 ? vec3(1., .25, .15) : k < .4 ? vec3(1., .72, .22) : k < .6 ? vec3(.30, 1., .45) : k < .8 ? vec3(.35, .55, 1.) : vec3(1., .35, .80); }
void main(){
  vec3 ta = uNow[ROWS - 1].xyz, ro = ta + uCam.z*vec3(cos(uCam.y)*sin(uCam.x), sin(uCam.y), cos(uCam.y)*cos(uCam.x)), f = normalize(ta - ro), r = normalize(cross(f, vec3(0, 1, 0))), u = cross(r, f);
  { float c = cos(uRoll), s = sin(uRoll); vec3 a = r; r = c*a + s*u; u = c*u - s*a; }
  vec2 e = (2.*(gl_FragCoord.xy + uJitter) - uOut)/(min(uOut.x, uOut.y)*.9); vec3 rd = normalize(f*uFocal + r*e.x + u*e.y), sum = vec3(0);
  float hit = texelFetch(uTrace, ivec2(gl_FragCoord.xy), 0).x; if (hit <= 0.) hit = rd.y < 0. ? (-.78 - ro.y)/rd.y : 1e4;
  if (uShow.x > 0.) for (int i = 0; i < 5; i++){                      // shells: a climb, a burst, a slow fall
    float fi = float(i), T = 2.9, w = uTime/T + fi*.2, id = floor(w)*5. + fi, k = fract(w); vec3 c = vec3(2.*h11(id) - 1., 0., 1.2*h11(id + 9.) - .9)*1.35; c.y = 1.45 + .60*h11(id + 17.);
    vec3 col = paint(h11(id + 31.)), col2 = paint(h11(id + 47.)); float up = k/.30;
    if (up < 1.){ vec3 d = vec3(c.x, mix(.2, c.y, 1. - (1. - up)*(1. - up)), c.z) - ro; float t = dot(d, rd); if (t < hit) sum += vec3(1., .75, .4)*.00040*(1. - .6*up)/(dot(d, d) - t*t + .00016); continue; }
    float q = (k - .30)/.70, R = (.62 + .38*h11(id + 5.))*(1. - exp(-4.5*q)), fade = pow(1. - q, 1.6), drop = .42*q*q; vec3 m = c - vec3(0, drop, 0) - ro; float tm = dot(m, rd), near = dot(m, m) - tm*tm;
    if (near > (R + .16)*(R + .16)) continue;
    for (int j = 0; j < 46; j++){ float fj = float(j); vec3 v = dirOf(id*53. + fj)*R*(j % 3 == 0 ? .62 : 1.), d = m + v; float t = dot(d, rd); if (t > hit) continue; float tw = q > .5 ? .55 + .45*sin(uTime*40. + fj*9.) : 1.; sum += (j % 3 == 0 ? col2 : col)*fade*tw*.00062/(dot(d, d) - t*t + .00016); }
    sum += col*exp(-16.*q)*.016/(near + .03);
  }
  sum *= uShow.x;
  float sharp = min(dot(sum, vec3(1.)), 1.);
  if (uShow.y > 0.){                                                  // like a real one, it always stands opposite the viewer
    vec3 n = normalize(vec3(f.x, 0., f.z)); float t = dot(n*1.9 - ro, n)/max(dot(rd, n), 1e-3); vec3 p = ro + rd*t; float R = length(vec2(dot(p, r), (p.y + .55)*1.08)), x = (R - 2.55)/.36;
    if (t > 0. && t < hit && p.y > -.75){
      vec3 c = max(1. - 3.4*abs(vec3(x) - vec3(.80, .52, .24)), 0.); c.r += .45*max(1. - 9.*abs(x - .04), 0.); float x2 = (R - 3.20)/.42; vec3 c2 = max(1. - 3.4*abs(vec3(x2) - vec3(.20, .48, .76)), 0.);
      sum += (c*.30 + c2*.07)*uShow.y*smoothstep(-.75, .1, p.y);
    }
  }
  if (uShow.z > 0.){
    float k = fract(uTime/7.), id = floor(uTime/7.); if (k < .16){
      float q = k/.16; vec3 v = normalize(vec3(h11(id + 2.) > .5 ? 1. : -1., -.45, .3)), c = vec3(2.*h11(id) - 1., 0., -.6 + h11(id + 5.)) - v*.9 + v*1.8*q; c.y += 2.05;
      vec3 w = ro - c; float b = dot(rd, v), d1 = dot(rd, w), e1 = dot(v, w), g = max(1. - b*b, .02), a = clamp((e1 - b*d1)/g, -.80, 0.), t = b*a - d1; vec3 x = w + rd*t - v*a, add = vec3(.8, .9, 1.)*sin(3.1416*q)*(1. + a/.80)*uShow.z*.00045/(dot(x, x) + .00005); if (t < hit){ sum += add; sharp = min(sharp + 2.*add.g, 1.); }
    }
  }
  o = vec4(sum, sharp);
}
