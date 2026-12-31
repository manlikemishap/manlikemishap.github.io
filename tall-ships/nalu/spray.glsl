// Each short-lived plume leaves the chine at a past position of the hull.
// Its flight is ballistic, so a paused or rewound frame needs no stored particles.
out vec2 disc;
flat out vec4 mist;
float randomAt(int i){
  return texelFetch(noiseMap,ivec2(i&255,(i>>8)&255),0).r;
}
void main(){
  int id=gl_InstanceID;
  float side=(id&1)==0?-1.:1.;
  bool prop=waterline.w!=0.&&id%5==0;
  float seed=randomAt(id);
  float period=.54+.28*randomAt(id+4000);
  float t=clock/period+seed;
  float age=fract(t)*period;
  int k=id+int(mod(floor(t),256.))*193;
  float a=randomAt(k+8000),b=randomAt(k+12000),c=randomAt(k+16000);
  Emission e=emitted(age*historyRate+historyPhase,side);
  float drive=sq(e.speed)/(sq(e.speed)+26.);
  float impact=prop?.75:.24+.51*e.hit.x+.87*e.hit.y;
  float z=prop?waterline.w-.47*c:chineStart(e)+.48-1.86*c;
  float x=side*(prop?.23:waterline.x);
  float up=(.96+1.36*a)*(.62+.47*impact)*(.62+.38*drive);
  vec2 velocity=vec2(side*(1.26+1.58*b)*wakeWidth,prop?-2.7:1.74*b);
  vec2 world=e.pos+turn(e.angle)*(vec2(x,z)+age*velocity);
  float launch=e.motion.x+z*sin(e.motion.y)-x*sin(e.motion.z);
  float y=launch-.057+age*(up-4.905*age);
  vec3 center=vec3(world.x-boat.x,y-height,world.y-boat.y);
  float radius=.009+.037*sq(randomAt(k+20000))+.029*age;
  float opacity=drive*impact*foam*breaking*smoothstep(0.,.042,age)*(1.-smoothstep(.19,.52,age));
  // Sun and sky tint the drops just as they tint the bubbles below.
  vec3 light=skyIrradiance()+.77*directLight();
  mist=vec4(fromPaint((.78+.18*b)*sqrt(max(vec3(0.),light))),min(.78,.46*opacity));
  disc=vec2(float(gl_VertexID&1),float(gl_VertexID>>1))*2.-1.;
  gl_Position=projectView(center);
  // A short streak along the projected velocity, even from directly above.
  vec2 flow=turn(e.angle)*velocity;
  vec4 tip=projectView(center+.012*vec3(flow.x,up-9.81*age,flow.y));
  vec2 scale=focal/vec2(270.*size.x/size.y,270.);
  vec2 streak=(tip.xy-gl_Position.xy*(tip.w/max(.1,gl_Position.w)))/scale;
  vec2 axis=normalize(streak+vec2(.00001,0.));
  gl_Position.xy+=scale*(disc.x*(axis*radius+streak)+disc.y*radius*vec2(-axis.y,axis.x));
}
