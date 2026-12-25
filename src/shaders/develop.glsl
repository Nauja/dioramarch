// Light to picture: lens blur, bloom, tone curve, gamma, vignette. Same curve as Shadertoy.
uniform highp sampler2D uTex, uLens, uGlow; uniform vec2 uOut;
uniform float uLensOn, uBloom, uVignette; uniform bool uRaw;
out vec4 o;
void main(){
  vec2 uv = gl_FragCoord.xy/uOut; vec3 c = texture(uTex, uv).rgb;
  c /= max(1. - max(c.r, max(c.g, c.b)), .015);
  if (uRaw){ o = vec4(c, 1.); return; }     // debug views are already colours
  if (uLensOn > 0.){
    vec2 q = .5/vec2(textureSize(uLens, 0));
    vec4 l = .25*(texture(uLens, uv + q) + texture(uLens, uv - q) + texture(uLens, uv + q*vec2(1, -1)) + texture(uLens, uv + q*vec2(-1, 1)));
    c = mix(c, l.rgb, l.a);
  }
  if (uBloom > 0.) c += texture(uGlow, uv).rgb*uBloom;
  c = c*(2.51*c + .03)/(c*(2.43*c + .59) + .14);
  c = pow(clamp(c, 0., 1.), vec3(1./2.2));
  vec2 v = uv - .5; c *= 1. - .9*uVignette*dot(v, v);
  o = vec4(c, 1.);
}
