// Stars as points of light. Each has the illuminance its magnitude means, spread over the
// blur of an eye, dimmed by the air and by the clouds in front of it.
#ifdef STARS_VERTEX
layout(location=0) in vec3 at;    // equatorial direction
layout(location=1) in vec2 light; // magnitude, colour index
uniform mat3 fromEquator;
uniform sampler2D lowMapped;
uniform vec4 nowView[2];
uniform float pixel,lines,stars;
uniform bool clouded;
out vec3 shine;
flat out float core,wide;
void main(){
  gl_PointSize=1.;gl_Position=vec4(2.,2.,2.,1.);shine=vec3(0.);core=1.;wide=1.;
  vec3 d=normalize(fromEquator*at);
  if(d.y<=.002)return;
  vec2 q=pastUV(d,nowView);
  if(any(lessThan(q,vec2(-.01)))||any(greaterThan(q,vec2(1.01))))return;
  float mag=light.x*255./25.-2.,index=light.y*255./80.-.5;
  core=max(.72,.72*lines/1080.);
  float E=2.54e-9*pow(10.,-.4*mag)*stars*boost;
  float open=clouded?textureLod(lowMapped,clamp(q,0.,1.),0.).a:1.;
  if(iceDepth>0.||iceVeil>0.)open*=exp(-iceAmount(d.xz/max(d.y,.03)*iceHeight,.1)/max(d.y,.12));
  if(sheetDepth>0.)open*=exp(-sheetAmount(d.xz/max(d.y,.03)*sheetHeight,.1)/max(d.y,.03));
  vec3 air=sunlight(eye,d.y)/max(sunlight(TOP-1.,1.),vec3(1e-9));
  // Turbulent air makes low stars twinkle.
  float deep=min(12.,1./max(d.y,.08)),k=float(gl_VertexID)*1.618;
  float shimmer=sin(clock*31.+k*7.)*.5+sin(clock*19.3+k*13.)*.3+sin(clock*47.7+k*3.)*.2;
  E*=max(.2,1.+shimmer*min(.55,.055*pow(deep,1.25)));
  // Only bright stars excite the cones, and even those look pale.
  vec3 hue=mix(vec3(.80,.94,1.25),vec3(1.28,.93,.62),sat((index+.2)/1.8));
  hue=mix(vec3(.95,1.,1.07),hue,.55*sat((3.4-mag)/2.6));
  shine=E*open*air*hue/(pixel*pixel);
  gl_PointSize=wide=min(64.,core*(7.+4.5*max(0.,3.2-mag)));
  gl_Position=vec4(q*2.-1.,0.,1.);
}
#else
in vec3 shine;
flat in float core,wide;
out vec4 frag;
void main(){
  vec2 p=(gl_PointCoord-.5)*wide;
  float r2=dot(p,p),s2=core*core,c2=6.*s2;
  // A sharp middle, and the wide faint skirt that a bright star has in any eye.
  float light=.82*exp(-.5*r2/s2)/(2.*PI*s2)+.18*sqrt(c2)/(2.*PI*pow(r2+c2,1.5));
  frag=vec4(shine*light*smoothstep(.5*wide,.38*wide,sqrt(r2)),0.);
}
#endif
