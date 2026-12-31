// One texel per boat. Fit the displaced water plane under the running
// surface to the older waves only. The fresh pressure field is already
// supporting the boat, so feeding it back here would lift the hull twice.
uniform sampler2D wavePatch;
uniform float historyPhase;
out vec4 frag;
void main(){
  vec4 pose=mix(texelFetch(bowState,ivec2(0,0),0),texelFetch(bowState,ivec2(1,0),0),historyPhase);
  vec2 beam=vec2(0.);
  float pitchChange=0.;
  for(int j=0;j<4;j++){
    vec2 h;
    for(int side=0;side<2;side++){
      vec2 pos=yacht.xy+turn(yacht.z)*stationAt(side,j);
      float field=textureLod(wavePatch,wakeUV(pos),0.).b;
      h[side]=.49*tanh(field/.49);
    }
    beam+=vec4(.18,.37,.29,.16)[j]*h;
    pitchChange+=vec4(-.19,-.04,.08,.15)[j]*(h.x+h.y)*.5;
  }
  pose.xyz+=vec3(.5*(beam.x+beam.y),.86*atan(pitchChange),.48*atan((beam.x-beam.y)/(1.55*waterline.x)));
  frag=pose;
}
