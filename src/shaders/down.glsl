// Bloom, going down: each level is half the last. The first keeps only strong light.
uniform highp sampler2D uTex; uniform vec2 uOut; uniform float uCut;
out vec4 o;
vec4 tap(vec2 uv){
  vec3 c = min(textureLod(uTex, uv, 0.).rgb, 24.); float b = max(c.r, max(c.g, c.b));
  if (uCut <= 0.) return vec4(c, 1.);
  float knee = clamp(b - uCut*.6, 0., uCut*.8); knee = knee*knee/(1.6*uCut);
  return vec4(c*max(knee, b - uCut)/max(b, 1e-4), 1.)/(1. + b*.5);
}
void main(){
  vec2 uv = gl_FragCoord.xy/uOut, px = 1./vec2(textureSize(uTex, 0));
  vec4 s = tap(uv)*4. + tap(uv + px) + tap(uv - px) + tap(uv + px*vec2(1, -1)) + tap(uv + px*vec2(-1, 1));
  o = vec4(s.rgb/s.w, 1.);
}
