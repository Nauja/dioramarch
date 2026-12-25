// Last pass, shared by every scene. photo() is the plain picture, sharpened. A look (see
// LOOKS) then restyles it.
uniform sampler2D uTex; uniform vec2 uOut, uTexel; uniform float uSharp;
uniform bool uFxaa;                         // when temporal anti-aliasing cannot run
uniform highp sampler2D uTrace;             // distance, material, instance of each pixel
uniform bool uHasTrace;
uniform float uStrength, uSeed;             // strength 0: natural
uniform float uBloom, uContrast, uSaturation, uWarmth, uLift, uDuo, uChroma, uGrain, uVignette;
uniform float uInk, uInkWidth, uPaint, uSteps, uHatch, uDots, uPixel, uPaper;
uniform vec3 uInkColor, uPaperColor, uDark, uLight;
out vec4 o;
float luma(vec3 c){ return dot(c, vec3(.299, .587, .114)); }
vec3 fxaa(vec2 uv, vec3 m){
  vec2 px = uTexel;
  vec3 a = textureLod(uTex, uv + px*vec2(-1,-1), 0.).rgb, b = textureLod(uTex, uv + px*vec2(1,-1), 0.).rgb,
       c = textureLod(uTex, uv + px*vec2(-1,1), 0.).rgb,  d = textureLod(uTex, uv + px*vec2(1,1), 0.).rgb;
  float la = luma(a), lb = luma(b), lc = luma(c), ld = luma(d), lm = luma(m);
  float lo = min(lm, min(min(la, lb), min(lc, ld))), hi = max(lm, max(max(la, lb), max(lc, ld)));
  vec2 dir = vec2(-((la + lb) - (lc + ld)), (la + lc) - (lb + ld));
  float k = 1./(min(abs(dir.x), abs(dir.y)) + max((la + lb + lc + ld)*.03125, .0078));
  dir = clamp(dir*k, -8., 8.)*px;
  vec3 A = .5*(textureLod(uTex, uv + dir*(1./3. - .5), 0.).rgb + textureLod(uTex, uv + dir*(2./3. - .5), 0.).rgb);
  vec3 B = A*.5 + .25*(textureLod(uTex, uv - dir*.5, 0.).rgb + textureLod(uTex, uv + dir*.5, 0.).rgb);
  float lB = luma(B);
  return hi - lo < max(.03, hi*.1) ? m : (lB < lo || lB > hi) ? A : B;
}
vec3 photo(vec2 uv){
  vec3 m = textureLod(uTex, uv, 0.).rgb;
  if (uFxaa) m = fxaa(uv, m);
  if (uSharp > 0.){                         // contrast-adaptive: strong on soft detail, gentle on hard edges
    vec2 p = 1./uOut;
    vec3 a = textureLod(uTex, uv + vec2(p.x, 0), 0.).rgb, b = textureLod(uTex, uv - vec2(p.x, 0), 0.).rgb,
         c = textureLod(uTex, uv + vec2(0, p.y), 0.).rgb, d = textureLod(uTex, uv - vec2(0, p.y), 0.).rgb;
    vec3 lo = min(m, min(min(a, b), min(c, d))), hi = max(m, max(max(a, b), max(c, d)));
    float w = -.19*uSharp*sqrt(clamp(min(luma(lo), 1. - luma(hi))/max(luma(hi), .01), 0., 1.));
    m = clamp((m + w*(a + b + c + d))/(1. + 4.*w), 0., 1.);
  }
  return m;
}

float hash(vec2 p){ vec3 q = fract(vec3(p.xyx)*.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y)*q.z); }
float noise(vec2 p){
  vec2 i = floor(p), f = fract(p); f = f*f*(3. - 2.*f);
  return mix(mix(hash(i), hash(i + vec2(1,0)), f.x), mix(hash(i + vec2(0,1)), hash(i + vec2(1,1)), f.x), f.y);
}

// Outline where the traced object changes or its distance bends. It comes from the
// geometry, so painted detail and shadows never draw false lines.
float edgeAt(vec2 uv, vec2 e){
  if (!uHasTrace){
    float a = luma(textureLod(uTex, uv - e, 0.).rgb), b = luma(textureLod(uTex, uv + e, 0.).rgb);
    float c = luma(textureLod(uTex, uv + e*vec2(1,-1), 0.).rgb), d = luma(textureLod(uTex, uv + e*vec2(-1,1), 0.).rgb);
    return smoothstep(.10, .28, length(vec2(a - b, c - d)));
  }
  vec4 m = texture(uTrace, uv); float k = 0.;
  for (int i = 0; i < 2; i++){
    vec2 v = i == 0 ? e : e*vec2(1, -1);
    vec4 a = texture(uTrace, uv - v), b = texture(uTrace, uv + v);
    a.yz *= step(0., a.x); b.yz *= step(0., b.x);        // every miss is the same nothing
    if (abs(a.y - b.y) > .5) k = 1.;
    else if (a.x > 0.){
      if (abs(a.z - b.z) > .01) k = max(k, .8);
      if (m.x > 0.) k = max(k, smoothstep(.006, .022, abs(a.x + b.x - 2.*m.x)/m.x));
    }
  }
  return k;
}
float edges(vec2 uv, float width){
  vec2 e = .5*width/uOut; float k = 0.;
  for (int i = 0; i < 4; i++) k += edgeAt(uv + (vec2(i & 1, i >> 1) - .5)*.8/uOut, e);
  if (k <= 0.) return 0.;
  // Where lines crowd together, as in an army, thin the ink so the colours survive.
  float crowd = 0.;
  for (int i = 0; i < 8; i++){ float a = float(i)*.7854 + .3; crowd += edgeAt(uv + vec2(cos(a), sin(a))*width*4./uOut, e)*.125; }
  return k*.25*(1. - .85*smoothstep(.28, .58, crowd));
}

// Kuwahara filter: of four neighbouring squares take the calmest. Reads as brush strokes.
vec3 paint(vec2 uv, float radius){
  vec3 best = vec3(0); float low = 1e9;
  for (int q = 0; q < 4; q++){
    vec2 s = vec2(q & 1, q >> 1)*2. - 1.; vec3 sum = vec3(0), sq = vec3(0);
    for (int i = 0; i < 16; i++){
      vec3 c = textureLod(uTex, uv + s*vec2(i & 3, i >> 2)*radius/3./uOut, 0.).rgb;
      sum += c; sq += c*c;
    }
    sum /= 16.; sq = abs(sq/16. - sum*sum);
    float v = sq.r + sq.g + sq.b;
    if (v < low){ low = v; best = sum; }
  }
  return best;
}
float screenDots(vec2 p, float angle, float size, float amount){
  float c = cos(angle), s = sin(angle);
  vec2 g = fract(mat2(c, -s, s, c)*p/size) - .5;
  return smoothstep(.08, -.08, length(g) - .72*sqrt(clamp(amount, 0., 1.)));
}
float hatchLines(vec2 p, vec2 dir, float amount){       // amount: 0 no ink, 1 solid
  float wob = 1.1*noise(p*.035);
  return smoothstep(.12, -.12, abs(fract(dot(p, dir)/5. + wob) - .5) - .5*clamp(amount, 0., .8));
}

vec3 restyle(vec2 frag, vec3 plain){
  float unit = uOut.y/700.;                 // strokes keep their size at any resolution
  vec2 uv = frag/uOut, p = frag/unit;
  vec3 c = plain;
  float cell = 1.;
  if (uPixel > 0.){
    cell = max(2., floor(uPixel*unit + .5));
    uv = (floor(frag/cell) + .5)*cell/uOut;
    c = vec3(0);
    for (int i = 0; i < 4; i++) c += .25*textureLod(uTex, uv + (vec2(i & 1, i >> 1) - .5)*.5*cell/uOut, 0.).rgb;
  }
  else if (uPaint > 0.) c = paint(uv, uPaint*unit);
  else if (uChroma > 0.){
    vec2 d = (uv - .5)*dot(uv - .5, uv - .5)*uChroma;
    c.r = mix(c.r, textureLod(uTex, uv + d, 0.).r, .8); c.b = mix(c.b, textureLod(uTex, uv - d, 0.).b, .8);
  }
  if (uBloom > 0.){                         // the mip chain is a free wide blur
    vec3 b = vec3(0);
    for (int i = 2; i < 7; i++) b += max(textureLod(uTex, uv, float(i)).rgb - .52, 0.);
    c = 1. - (1. - c)*(1. - min(b*uBloom, .9));
  }

  c = pow(max(c, 0.), vec3(1. - uLift));
  c *= vec3(1. + uWarmth, 1., 1. - uWarmth);
  c = mix(vec3(luma(c)), c, uSaturation);
  c = mix(c, c*c*(3. - 2.*c), uContrast);
  float l = clamp(luma(c), 0., 1.);
  if (uSteps > 0.){                         // flat bands of brightness, hue kept
    float x = l*uSteps, f = floor(x) + smoothstep(.42, .58, fract(x));
    c *= clamp(f/uSteps, .06, 1.)/max(l, .02);
    l = clamp(luma(c), 0., 1.);
  }
  c = mix(c, mix(uDark, uLight, smoothstep(0., 1., l)), uDuo);

  if (uDots > 0.){                          // two-ink print: dark plate and warm plate
    float warm = clamp((plain.r - .5*(plain.g + plain.b))*2.6, 0., 1.);
    float slip = .9*unit;                   // plates never line up perfectly
    vec3 print = uPaperColor;
    print *= mix(vec3(1), vec3(1., .36, .30), screenDots(p + slip, .26, 5., warm));
    print *= mix(vec3(1), uInkColor, screenDots(p, 1.05, 4.2, pow(1. - l, 1.35)));
    c = mix(c, print, uDots);
  }
  if (uHatch > 0.){
    float dark = 1. - l;
    float h = hatchLines(p, vec2(.707, .707), (dark - .38)*1.0);
    h = max(h, hatchLines(p + 40., vec2(.707, -.707), (dark - .56)*1.2));
    h = max(h, hatchLines(p + 90., vec2(.10, .995), (dark - .72)*1.8));
    c = mix(c, uInkColor, h*uHatch);
  }
  if (uInk > 0.) c = mix(c, uInkColor, edges(uv, uPixel > 0. ? cell*1.5 : uInkWidth*unit)*uInk);
  if (uPixel > 0.){                         // ordered dither to a few levels per channel
    ivec2 b = ivec2(floor(frag/cell)) & 3;
    int x = b.x ^ b.y;
    float t = float(((x & 1) << 3) | ((b.y & 1) << 2) | (x & 2) | ((b.y & 2) >> 1))/16. + 1./32.;
    c = floor(clamp(c, 0., 1.)*8. + t)/8.;
  }
  if (uPaper > 0.){
    float fibre = noise(p*vec2(.9, .25))*.5 + noise(p*1.7)*.3 + noise(p*.05)*.4;
    c = mix(c, c*uPaperColor, uPaper)*(1. + uPaper*.22*(fibre - .6));
  }
  c += (hash(frag + uSeed) - .5)*uGrain*(1. - .6*l);
  vec2 v = frag/uOut - .5;
  return c*(1. - uVignette*smoothstep(.12, .75, dot(v, v)*1.6));
}

void main(){
  vec3 col = photo(gl_FragCoord.xy/uOut);
  if (uStrength > 0.) col = mix(col, clamp(restyle(gl_FragCoord.xy, col), 0., 1.), uStrength);
  float n = fract(52.9829189*fract(dot(gl_FragCoord.xy, vec2(.06711056, .00583715))));
  o = vec4(col + (n - .5)/255., 1.);
}
