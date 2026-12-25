// Half size copy in linear light, shared by depth of field and bloom.
uniform highp sampler2D uTex; uniform vec2 uOut;
out vec4 o;
void main(){
  vec4 c = texture(uTex, gl_FragCoord.xy/uOut);
  c.rgb /= max(1. - max(c.r, max(c.g, c.b)), .04);
  o = c;
}
