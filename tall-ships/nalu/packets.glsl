// Integrate moving sources in the water's frame. Every time sample on
// the course excites both divergent and transverse gravity waves.
out vec2 offset;
flat out vec4 energy; // height, air, age, half width
flat out vec2 phase;  // front speed and decay, transverse wavenumber and travel, or room ahead
flat out int source;
flat out float share;    // of this sample in the sum along its crest
out vec2 place;          // on the water, in metres
void main(){
  int strip=gl_InstanceID/9,lane=gl_InstanceID%9;
  source=lane/2; // bow, stern, transverse pair, flank foam, centre wash
  float side=lane%2==0?-1.:1.;
  float sampleIndex=float(strip+1);
  float age=(sampleIndex-historyPhase)/historyRate;
  Emission e=emitted(sampleIndex,side);
  float speed=e.speed,beam=waterline.x;
  if(speed==0.){
    gl_Position=vec4(2.,2.,0.,1.);
    return;
  }
  float u2=sq(speed),drive=u2/(u2+.82*9.81*beam);
  float impact=.72+.41*e.hit.x+1.12*e.hit.y;
  // At small Froude number the envelope spreads with the Kelvin wedge.
  // At speed the finite beam limits the short waves the hull can make.
  float c0=sqrt(9.81*.56*beam);
  float wedge=.34*speed;
  float driftSpeed=wakeWidth*wedge*inversesqrt(sqrt(1.+sq(sq(wedge/c0))));
  vec2 origin,normal=vec2(1.,0.);
  float h,air,width,spread=.51+.084*age;
  phase=vec2(0.);
  if(source<2){
    bool bow=source==0;
    float z=bow?chineStart(e):pressure.y;
    float x=bow?mix(pressure.z,.86*beam,drive):pressure.w;
    float c=driftSpeed*(bow?1.:.79);
    // Include the sideways velocity of each end as the boat turns.
    float forward=clamp((c-side*e.motion.w*z)/max(speed,.25),-.75,.82);
    normal=vec2(side*sqrt(1.-forward*forward),forward);
    origin=vec2(side*x,z)+normal*c*age;
    float load=bow?impact:1.+.18*side*e.motion.w;
    width=mix(.175,bow?.29:.34,drive)+(.037+.052*drive)*age;
    float velocity=bow?dot(e.velocity.zw,vec2(.58,.42)):dot(e.velocity.xy,vec2(.78,.22));
    float lift=drive*load*(bow?.235:.255)*smoothstep(0.,.11,age);
    h=lift*exp(-.145*age)-.071*velocity*exp(-1.6*age);
    // Keep the initial strength. The wake at every point swept by this
    // front depends on its strength when it reached that point.
    air=drive*load*(bow?1.52:.96);
    phase=vec2(c,bow?.73:.59);
  }else if(source==2){
    // Deep water: k=g/U², group velocity U/2. The two signed ends
    // interfere according to the waterline length and speed at emission.
    float k=9.81/max(.04,u2),travel=.5*speed*age;
    origin=vec2(0.,(lane==4?chineStart(e):pressure.y)+travel);
    phase=vec2(k,travel);
    width=(.67*beam+.34*travel)*wakeWidth;
    spread=.65+.08*age;
    float depth=waterline.z;
    float response=beam*depth*k*exp(-.42*k*depth-sq(.14*k));
    h=-side*.32*drive*response*exp(-.22*age)*beam/width;
    air=0.;
  }else if(source==3){
    // Air shed from the bow is carried outward, slows down and diffuses.
    // Unlike the pressure crest it stays behind in the water.
    float outflow=4.*driftSpeed*(1.-exp(-age*.25));
    float flank=sqrt(sqrt(sq(sq(beam+.046))+sq(sq(outflow))));
    origin=vec2(side*flank,chineStart(e));
    width=.127+.14*pow(age,.7);
    h=0.;
    // More of the deep hull shears past the water. A broad, low energy
    // sheet persists after the fresh white lip has collapsed.
    float shear=sqrt(waterline.z/beam)*speed/(speed+.72);
    // Keep this sheet behind the bow wave. On a straight course the
    // front passes this far outside the sheet's own centre line.
    float forward=clamp(driftSpeed/max(speed,.25),0.,.82);
    phase.x=mix(pressure.z,.86*beam,drive)+driftSpeed*age*inversesqrt(1.-forward*forward)-flank;
    phase.y=side; // outward is along +x or -x
    air=shear*(1.32+1.1*e.hit.x)*(.86+1.08*exp(-age*1.34));
  }else{
    // The stern leaves a turbulent core. The outboard adds momentum
    // along the shaft axis and entrains extra air in this same core.
    float thrust=waterline.w!=0.?drive:0.;
    origin=vec2(e.motion.w*1.1*(1.-exp(-age*3.)),waterline.w!=0.?waterline.w:pressure.y);
    origin.y-=1.75*thrust*(1.-exp(-age*1.8));
    width=wakeWidth*(.45*beam+(.21+.39*thrust)*sqrt(age)+.077*age);
    spread=.59+.23*age;
    h=(.052*drive+.046*thrust)*exp(-1.21*age);
    float drag=drive*sqrt(waterline.z/beam);
    air=(1.57*drag+1.68*thrust)*exp(-.28*age)+.35*thrust;
  }
  // Normalize along a crest by distance travelled and drain the last
  // seconds of history smoothly, including after a change of throttle.
  float interval=min(age,1./historyRate);
  float weight=speed*interval*.56419/spread*(1.-smoothstep(8.,12.,age));
  share=weight;
  energy=vec4(weight*h*wakeHeight,weight*air*breaking,age,width);
  vec2 corner=vec2(float(gl_VertexID&1),float(gl_VertexID>>1))*2.-1.;
  offset=vec2((source<2?4.7:2.45)*width,2.55)*corner;
  // Cover the full path back to the original contact point. The wave
  // travels on, the film deposited on the sea has its own lifetime.
  if(source<2&&corner.x<0.)offset.x=min(offset.x,-phase.x*age-.35);
  vec2 q=origin+normal*offset.x+vec2(-normal.y,normal.x)*offset.y*spread;
  place=e.pos+turn(e.angle)*q;
  gl_Position=vec4(2.*wakeUV(place)-1.,0.,1.);
}
