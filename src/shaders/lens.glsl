// Depth of field: a disc of samples, each spreading as far as its own blur reaches.
uniform highp sampler2D uTex; uniform vec2 uOut; uniform float uRadius;    // in pixels
out vec4 o;
void main(){
  vec2 uv = gl_FragCoord.xy/uOut; vec4 c = texture(uTex, uv);
  float mine = abs(c.a)*uRadius, total = 1., front = 0.; vec3 sum = c.rgb;
  float spin = 6.2832*fract(52.9829189*fract(dot(gl_FragCoord.xy, vec2(.06711056, .00583715))));
  const int N = 44;
  for (int i = 0; i < N; i++){
    float r = sqrt((float(i) + .5)/float(N))*uRadius, g = float(i)*2.39996 + spin*.15;
    vec4 s = texture(uTex, uv + vec2(cos(g), sin(g))*r/uOut);
    float size = abs(s.a)*uRadius;
    if (s.a > c.a) size = min(size, mine*1.5);                        // what is behind stays behind sharp edges
    float m = smoothstep(r - .7, r + .7, size);
    sum += mix(sum/total, s.rgb, m); total += 1.;
    if (s.a < c.a - .05 && s.a < 0.) front += m;
  }
  o = vec4(sum/total, max(smoothstep(.25, 1.1, mine), min(front/float(N)*2.5, 1.)));
}
