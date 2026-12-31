in vec2 offset,place;
flat in vec4 energy;
flat in vec2 phase;
flat in int source;
flat in float share;
uniform float foamLifetime,wakeStep;
layout(location=0) out vec4 frag;
layout(location=1) out vec2 front; // clean face, turbulence behind the lip
float remaining(float seconds){
  return foamLifetime>0.?exp(-seconds/foamLifetime):0.;
}
// How hard a crest breaks as it passes a point on the water. It steepens
// first, then spills all along, then only in shrinking stretches. The
// pattern belongs to the water, so the lip and its trail always agree.
float spilling(float seconds){
  float patches=noise(place*.83)*.65+noise(turn(.7)*place*1.9)*.35;
  float limit=mix(-.2,.56,smoothstep(.2,3.4,seconds));
  return mix(.3,1.,smoothstep(.08,.65,seconds))*smoothstep(limit-.16,limit+.16,patches);
}
void main(){
  float d=offset.x/energy.w,age=energy.z;
  float h,air,film=0.,face=0.,chop=0.;
  if(source<2){
    // The ridge peels off the hull with a tight tip over a longer back.
    // Let that tip spread into the shoulder as the wave travels out.
    float young=(1.-smoothstep(.18,2.1,age))*smoothstep(2.5,4.5,energy.w/wakeStep);
    float shoulder=bell(d*(d>0.?1.48+.2*young:.76));
    float crest=mix(shoulder,bell(d*3.1),.29*young);
    float rebound=.29*bell(d+3.5)*smoothstep(-4.7,-4.,d);
    h=crest-.13*bell((d-1.45)*1.6)-.6*bell((d+1.95)*.92)+rebound;
    // Integrate the lip and clean face over a texel. Otherwise the thin
    // strip of air switches on and off as it travels between samples.
    float tongue=d-mix(.16,.42,smoothstep(.08,.7,age))*(noise(place*3.1)-.38);
    float edge=length(vec2(.13,wakeStep/energy.w));
    float lip=(1.-smoothstep(.07-edge,.07+edge,tongue))*exp(1.7*min(0.,d));
    float spill=spilling(age)*exp(-age*phase.y*.7);
    air=2.3*lip*spill;
    // Drive the chop with a broader band behind the crest. The sharp
    // foam edge would jerk the surface sideways as it passes a point.
    chop=spill*bell((d+.66)*1.22);
    // Integrate deposition along the normal to this moving front. For
    // any fixed water parcel, passage stays constant as age increases.
    // Unlike storing rendered frames this also works after a seek.
    float distanceRun=phase.x*age+offset.x;
    float passage=max(0.,distanceRun)/max(.001,phase.x);
    float elapsed=max(0.,age-passage);
    float swept=smoothstep(-.23,.24,distanceRun)*(1.-smoothstep(-.7,-.05,d));
    film=.72*exp(-phase.y*.7*passage)*spilling(passage)*swept*remaining(elapsed);
    face=smoothstep(.11-edge,.11+edge,tongue)*(1.-smoothstep(1.,2.1,tongue));
    face*=smoothstep(.1,.6,age)*(1.-smoothstep(4.,9.,age));
  }else if(source==2){
    float across=.5*sq(offset.x)/max(.65,phase.y);
    float along=offset.y*(.65+.08*age);
    h=bell(d)*cos(phase.x*(along-phase.y+across));
    air=0.;
  }else{
    // A depression just off the transom and a rising turbulent boil.
    h=bell(d)*(-1.37+2.28*smoothstep(.05,.49,age));
    float jet=bell(.89*d);
    if(source==3)jet*=mix(1.,1.-smoothstep(-.3,.02,offset.x*phase.y-phase.x),smoothstep(.05,.4,age));
    float broken=exp(-age*.94);
    air=jet*broken*exp(-age*.28);
    chop=air;
    film=jet*(1.-broken)*remaining(age);
  }
  float along=bell(offset.y);
  vec2 wave=vec2(h,air)*energy.xy*along;
  frag=vec4(wave,wave.x*smoothstep(.8,1.6,age),film*energy.y*along);
  front=vec2(share*face,energy.y*chop*smoothstep(0.,.36,age))*along;
}
