uniform sampler2D soundings,voyage;
out vec4 frag;
uniform float historyRate;
// Balance the hull with twelve readings per second, while the sources
// themselves and the sampled station pressures run at the full rate.
const int stride=3;
vec2 pairAt(int i,int j){
  return vec2(texelFetch(soundings,ivec2(i,j),0).r,texelFetch(soundings,ivec2(i,j+1),0).r);
}
vec2 courseRate(int i){
  vec4 a=texelFetch(voyage,ivec2(i,0),0);
  vec3 b=texelFetch(voyage,ivec2(i+1,0),0).xyz;
  return vec2(a.w,historyRate*atan(sin(a.z-b.z),cos(a.z-b.z)));
}
// Causal response to the plane under the hull. The light skiff reacts
// more quickly and banks under power, the yacht heels under sail.
vec3 attitudeAt(int i,vec2 rate){
  vec3 sum=vec3(0.),total=vec3(0.);
  vec3 damping=motorBoat?vec3(15.,11.,7.):vec3(8.3,6.1,3.8);
  for(int k=0;k<16;k++){
    float t=(float(k)+.5)/12.;
    vec3 w=t*exp(-t*damping);
    vec2 aft=pairAt(i+k*stride,0),mid=pairAt(i+k*stride,2),fore=pairAt(i+k*stride,4);
    vec2 beam=mix(mid,.5*(aft+fore),motorBoat?.54:.5);
    sum+=w*vec3(.5*(beam.x+beam.y),.5*dot(fore-aft,vec2(1.)),beam.x-beam.y);
    total+=w;
  }
  vec3 sea=sum/total;
  sea.y/=stationAt(0,2).y-stationAt(0,0).y;
  sea.z/=motorBoat?1.25:1.53;
  if(!motorBoat)return vec3(sea.x-immersion,atan(sea.y),radians(heel)+.85*atan(sea.z));
  float plane=smoothstep(2.,8.,rate.x);
  float trim=.04*plane+.83*atan(sea.y);
  float lift=sea.x+.86*trim+.025*plane+.235-immersion;
  float bank=radians(heel)+.53*atan(rate.x*rate.y/9.81)+.58*atan(sea.z);
  return vec3(lift,trim,bank);
}
// A uniform lift (a long swell) produces little radiation.
vec4 relativeWater(int i,int side,vec3 plane){
  vec4 water;
  for(int k=0;k<4;k++){
    vec2 xz=stationAt(side,k);
    water[k]=pairAt(i,2*k)[side]-dot(vec3(1.,xz),vec3(plane.x,-sin(plane.z),sin(plane.y)));
  }
  return water;
}
vec2 contactAt(int i,vec3 plane){
  vec2 lip=stationAt(1,3);
  return pairAt(i,6)-(plane.x+lip.y*sin(plane.y)+vec2(lip.x,-lip.x)*sin(plane.z));
}
void main(){
  int i=min(int(gl_FragCoord.x),textureSize(soundings,0).x-20*stride);
  vec2 rate=courseRate(i);
  vec3 plane=attitudeAt(i,rate);
  if(gl_FragCoord.y<1.){frag=vec4(plane,rate.y);return;}
  vec3 prior=attitudeAt(i+2*stride,courseRate(i+2*stride));
  if(gl_FragCoord.y>2.){
    int side=int(gl_FragCoord.y)-2;
    vec4 v=(relativeWater(i,side,plane)-relativeWater(i+2*stride,side,prior))*6.;
    frag=.4*tanh(v/.4);
    return;
  }
  // Pressure head and entrained air on each side of the flared bow.
  vec2 depth=contactAt(i,plane);
  vec2 entry=6.*(depth-contactAt(i+2*stride,prior));
  vec2 face=(pairAt(i,6)-pairAt(i,4))/(stationAt(0,3).y-stationAt(0,2).y)-plane.y;
  if(motorBoat){
    depth+=.17;
    vec2 impact=max(vec2(0.),rate.x*(.19+face)+.45*entry);
    vec2 head=clamp(.66*depth+impact*impact/19.62,0.,.36);
    frag=vec4(smoothstep(-.02,.16,head)*smoothstep(-.17,.02,depth),head);
  }else{
    vec2 impact=max(vec2(0.),rate.x*(.69+.57*face)+1.72*entry);
    vec2 jet=clamp(.53*impact*impact/19.62+.31*(depth-.15),.002,.24);
    frag=vec4(smoothstep(.026,.128,jet)*smoothstep(.05,.23,depth),jet);
  }
}
