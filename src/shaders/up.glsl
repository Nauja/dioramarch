// Bloom, coming back up: a soft tent, added onto the level above.
uniform highp sampler2D uTex; uniform vec2 uOut;
out vec4 o;
void main(){
  vec2 uv = gl_FragCoord.xy/uOut, p = 1./vec2(textureSize(uTex, 0)), q = p*.5; vec3 s = vec3(0);
  for (int i = 0; i < 4; i++){
    vec2 a = i == 0 ? vec2(1, 0) : i == 1 ? vec2(-1, 0) : i == 2 ? vec2(0, 1) : vec2(0, -1), b = vec2(i & 1, i >> 1)*2. - 1.;
    s += texture(uTex, uv + a*p).rgb + 2.*texture(uTex, uv + b*q).rgb;
  }
  o = vec4(s/12., 1.);
}
