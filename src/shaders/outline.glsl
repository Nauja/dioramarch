// A line around the selected objects: light, with a thin dark edge so that it shows on snow too.
uniform sampler2D uMask; uniform vec2 uOut, uShift; uniform float uWide;
out vec4 outColor;
void main(){
  // The mask was sampled at jittered points; looking that much aside keeps the line still.
  vec2 at = gl_FragCoord.xy/uOut - uShift; float in_ = texture(uMask, at).r, line = 0., edge = 0.;
  for (int i = 0; i < 16; i++){
    float a = float(i)*.392699; vec2 d = vec2(cos(a), sin(a))*uWide/uOut;
    line = max(line, texture(uMask, at + d).r); edge = max(edge, texture(uMask, at + d*1.7).r);
  }
  float out_ = 1. - smoothstep(.35, .75, in_), l = smoothstep(.25, .75, line)*out_, e = smoothstep(.25, .75, edge)*out_;
  outColor = vec4(vec3(1., .80, .30)*l + vec3(.10, .05, .02)*max(e - l, 0.)*.75, max(l, e*.75));
}
