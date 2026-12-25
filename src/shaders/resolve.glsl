// Temporal anti-aliasing and upscaling. Every frame samples a slightly different point in
// each pixel; this follows each point back to the previous frame and averages.
// In: the scene in linear light, alpha = distance, negative behind a flake or raindrop. Out: squashed light, alpha = blur (-1..1).
uniform highp sampler2D uTex, uHist;
uniform vec2 uRes, uOut, uJitter;
uniform vec3 uCam, uCamWas;                 // yaw, pitch, distance
uniform float uFocal, uFocalWas, uRoll, uRollWas;
uniform float uBlend;                       // least weight of the new frame; 1 starts afresh
uniform bool uStill, uTemporal;
layout(std140) uniform Clock { vec4 uNow[ROWS]; };    // the last row is the camera target
layout(std140) uniform Was { vec4 uThen[ROWS]; };
out vec4 o;
vec3 squash(vec3 c){ return c/(1. + max(c.r, max(c.g, c.b))); }       // so one bright sample cannot win
vec3 toY(vec3 c){ return vec3(dot(c, vec3(.25, .5, .25)), .5*(c.r - c.b), dot(c, vec3(-.25, .5, -.25))); }
vec3 toRGB(vec3 c){ return vec3(c.x + c.y - c.z, c.x + c.z, c.x - c.y - c.z); }
float blurAt(float z){                      // thin lens focused on the camera target
  float c = (z - uCam.z)/z*(uFocal*uFocal/7.29);         // wide lenses keep more in focus
  return clamp(c < 0. ? (c + .12)*.75 : (c - .10)*1.3, c < 0. ? -1. : 0., c < 0. ? 0. : 1.);
}
void basis(vec3 cam, vec3 ta, float roll, out vec3 ro, out vec3 f, out vec3 r, out vec3 u){   // as cameraRay
  ro = ta + cam.z*vec3(cos(cam.y)*sin(cam.x), sin(cam.y), cos(cam.y)*cos(cam.x));
  f = normalize(ta - ro); r = normalize(cross(f, vec3(0, 1, 0))); u = cross(r, f);
  float c = cos(roll), s = sin(roll); vec3 a = r; r = c*a + s*u; u = c*u - s*a;
}
vec4 history(vec2 uv){                      // Catmull-Rom in 5 reads, so moving does not blur
  vec2 p = uv*uOut, c = floor(p - .5) + .5, f = p - c;
  vec2 w0 = f*(-.5 + f*(1. - .5*f)), w1 = 1. + f*f*(-2.5 + 1.5*f), w2 = f*(.5 + f*(2. - 1.5*f)), w3 = f*f*(-.5 + .5*f);
  vec2 w = w1 + w2, a = (c - 1.)/uOut, m = (c + w2/w)/uOut, b = (c + 2.)/uOut;
  vec4 s = texture(uHist, vec2(m.x, a.y))*w.x*w0.y + texture(uHist, vec2(a.x, m.y))*w0.x*w.y
         + texture(uHist, m)*w.x*w.y + texture(uHist, vec2(b.x, m.y))*w3.x*w.y + texture(uHist, vec2(m.x, b.y))*w.x*w3.y;
  return s/(w.x*w0.y + w0.x*w.y + w.x*w.y + w3.x*w.y + w.x*w3.y);
}
void main(){
  vec2 uv = gl_FragCoord.xy/uOut, at = uv*uRes - uJitter;
  ivec2 c = ivec2(floor(at)), top = ivec2(uRes) - 1;
  vec4 sum = vec4(0); vec3 m1 = vec3(0), m2 = vec3(0), lo = vec3(9), hi = vec3(-9);
  float total = 0., peak = 0., near = 1e3, fast = 0.;
  for (int y = -1; y < 2; y++) for (int x = -1; x < 2; x++){
    ivec2 i = c + ivec2(x, y);
    vec4 s = texelFetch(uTex, clamp(i, ivec2(0), top), 0);
    if (!(s.r + s.g + s.b < 1e5)) s.rgb = vec3(0);                    // a NaN would never leave the history
    float z = abs(s.a);
    vec2 d = vec2(i) + .5 - at, t = max(1. - abs(d), 0.);
    float w = uTemporal ? exp(-2.6*dot(d, d)) : t.x*t.y;
    vec3 q = squash(max(s.rgb, 0.)), k = toY(q);
    sum += w*vec4(q, blurAt(z)); total += w; if (s.a < 0.) fast += w; peak = max(peak, w);
    m1 += k; m2 += k*k; lo = min(lo, k); hi = max(hi, k); near = min(near, z);
  }
  vec4 now = sum/total;
  o = now;
  if (!uTemporal || uBlend >= 1.) return;
  if (uStill){ o = mix(texelFetch(uHist, ivec2(gl_FragCoord.xy), 0), now, uBlend); return; }
  vec3 ro, f, r, u, ro2, f2, r2, u2;
  basis(uCam, uNow[ROWS - 1].xyz, uRoll, ro, f, r, u); basis(uCamWas, uThen[ROWS - 1].xyz, uRollWas, ro2, f2, r2, u2);
  float side = min(uOut.x, uOut.y)*.9;
  vec2 e = (2.*gl_FragCoord.xy - uOut)/side;
  vec3 d = ro + normalize(f*uFocal + r*e.x + u*e.y)*near - ro2;
  vec2 back = (vec2(dot(d, r2), dot(d, u2))/dot(d, f2)*uFocalWas*side + uOut)*.5/uOut;
  if (any(lessThan(back, vec2(0))) || any(greaterThan(back, vec2(1)))) return;
  vec4 h = history(back);
  // History may only hold colours found around the pixel now, which removes ghosts.
  m1 /= 9.; vec3 sd = sqrt(max(m2/9. - m1*m1, 0.))*1.25;
  vec3 a = max(m1 - sd, lo), b = min(m1 + sd, hi), mid = .5*(a + b), ext = .5*(b - a) + 1e-4, v = toY(h.rgb) - mid, k = abs(v/ext);
  h.rgb = toRGB(mid + v/max(1., max(k.x, max(k.y, k.z))));
  h.a = clamp(h.a, -1., 1.);
  o = mix(h, now, max(max(uBlend, clamp(.13*peak, .04, 1.)), .85*fast/total));
  o.rgb = max(o.rgb, 0.);
}
