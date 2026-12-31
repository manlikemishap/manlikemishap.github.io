// The clear atmosphere: air, aerosol and ozone round a spherical Earth.
// Each stage fills one small table; they rerun only when the air or sun changes.
in vec2 uv;
uniform sampler2D passA,passB,multiA,multiB;
uniform float albedo; // of the sea
Spectrum outA(vec3 n){return Spectrum(n.x*rayleigh[0]+n.y*hazeOut[0]+n.z*ozone[0],n.x*rayleigh[1]+n.y*hazeOut[1]+n.z*ozone[1]);}
// Share of sunlight that arrives at height h, per wavelength.
Spectrum arriving(float h,float mu){
  vec2 q=lightUV(h,mu,vec2(256.,64.));
  float up=sunUp(h,mu);
  return Spectrum(textureLod(passA,q,0.)*up,textureLod(passB,q,0.)*up);
}
Spectrum multiple(float h,float mu){
  vec2 q=texel(vec2(.5+.5*sign(mu)*sqrt(abs(mu)),sqrt(clamp(h/TOP,0.,1.))),vec2(48.,32.));
  return Spectrum(textureLod(multiA,q,0.),textureLod(multiB,q,0.));
}
#ifdef PASS
// What is left of a beam between height h and space.
layout(location=0) out vec4 a;
layout(location=1) out vec4 b;
void main(){
  vec2 u=(uv*vec2(256.,64.)-.5)/vec2(255.,63.);
  float rho=u.y*EDGE,r=max(sqrt(rho*rho+R0*R0),R0+.0005),h=r-R0;
  float least=TOP-h,d=least+u.x*(rho+EDGE-least);
  float mu=d<1e-4?1.:clamp((EDGE*EDGE-rho*rho-d*d)/(2.*r*d),-1.,1.);
  Spectrum t=Spectrum(vec4(0.),vec4(0.));
  for(int i=0;i<80;i++){
    float x=(float(i)+.5)/80.,s=d*x*x;
    Spectrum o=outA(density(sqrt(r*r+s*s+2.*r*mu*s)-R0));
    t.a+=o.a*2.*x*d/80.;t.b+=o.b*2.*x*d/80.;
  }
  a=exp(-t.a);b=exp(-t.b);
}
#endif
#ifdef SUNLIGHT
out vec4 frag;
void main(){frag=vec4(rgbOf(Spectrum(textureLod(passA,uv,0.),textureLod(passB,uv,0.))),1.);}
#endif
#ifdef MULTI
// Light scattered twice or more, assumed even in direction (Hillaire 2020).
layout(location=0) out vec4 a;
layout(location=1) out vec4 b;
void main(){
  vec2 u=(uv*vec2(48.,32.)-.5)/vec2(47.,31.);
  float m=2.*u.x-1.,mu=sign(m)*m*m,h=max(.0005,u.y*u.y*TOP),r=R0+h;
  vec3 s=vec3(sqrt(1.-mu*mu),mu,0.);
  Spectrum second=Spectrum(vec4(0.),vec4(0.)),again=second;
  for(int k=0;k<64;k++){
    float y=1.-(2.*float(k)+1.)/64.,p=float(k)*2.39996323;
    vec3 d=vec3(sqrt(1.-y*y)*cos(p),y,sqrt(1.-y*y)*sin(p));
    float sea=toSea(r,d.y),L=sea>=0.?sea:leave(r,d.y,R0+TOP);
    vec4 ta=vec4(1.),tb=vec4(1.);
    for(int i=0;i<24;i++){
      float x=(float(i)+.5)/24.,t=L*x*x,dt=2.*x*L/24.;
      float rr=sqrt(r*r+t*t+2.*r*d.y*t);
      vec3 n=density(rr-R0);
      Spectrum o=outA(n),lit=arriving(rr-R0,(r*mu+t*dot(d,s))/rr);
      vec4 sa=n.x*rayleigh[0]+n.y*hazeSca[0],sb=n.x*rayleigh[1]+n.y*hazeSca[1];
      vec4 wa=ta*(1.-exp(-o.a*dt))/max(o.a,1e-7),wb=tb*(1.-exp(-o.b*dt))/max(o.b,1e-7);
      second.a+=wa*sa*lit.a/(4.*PI);second.b+=wb*sb*lit.b/(4.*PI);
      again.a+=wa*sa;again.b+=wb*sb;
      ta*=exp(-o.a*dt);tb*=exp(-o.b*dt);
    }
    if(sea>=0.){
      float mg=(r*mu+L*dot(d,s))/R0;
      Spectrum lit=arriving(.0005,mg);
      second.a+=ta*lit.a*max(mg,0.)*albedo/PI;second.b+=tb*lit.b*max(mg,0.)*albedo/PI;
    }
  }
  a=second.a/64./max(1.-again.a/64.,.05);
  b=second.b/64./max(1.-again.b/64.,.05);
}
#endif
#if defined(VIEW)||defined(DEPTH)
layout(location=0) out vec4 air;
layout(location=1) out vec4 haze;
uniform float slice;
void main(){
  float e,far=0.;
#ifdef VIEW
  vec2 u=(uv*vec2(128.,160.)-.5)/vec2(127.,159.);
  e=u.y*u.y*(.5*PI+dip())-dip()+2e-5;
  const int N=48;
#else
  vec2 u=(uv*vec2(48.,96.)-.5)/vec2(47.,95.);
  float m=2.*u.y-1.;
  e=clamp(sign(m)*m*m*.5*PI-dip(),-.5*PI,.5*PI);
  far=REACH*sq(slice/31.);
  const int N=28;
#endif
  float w=u.x*u.x*PI,elevation=asin(clamp(sun.y,-1.,1.));
  float mu=sin(e),c=mu*sun.y+cos(e)*cos(elevation)*cos(w),r=R0+max(eye,.0005);
  float sea=toSea(r,mu),L=sea>=0.?sea:leave(r,mu,R0+TOP);
#ifdef VIEW
  if(e>-dip())L=leave(r,mu,R0+TOP);
#else
  L=min(L,far);
#endif
  float ray=3./(16.*PI)*(1.+c*c);
  Spectrum clear=Spectrum(vec4(0.),vec4(0.)),dust=clear;
  vec4 ta=vec4(1.),tb=vec4(1.);
  for(int i=0;i<N;i++){
    float x=(float(i)+.5)/float(N),t=L*x*x,dt=2.*x*L/float(N);
    float rr=sqrt(r*r+t*t+2.*r*mu*t),h=rr-R0,ms=(r*sun.y+t*c)/rr;
    vec3 n=density(h);
    Spectrum o=outA(n),lit=arriving(h,ms),more=multiple(h,ms);
    vec4 wa=ta*(1.-exp(-o.a*dt))/max(o.a,1e-7),wb=tb*(1.-exp(-o.b*dt))/max(o.b,1e-7);
    clear.a+=wa*(n.x*rayleigh[0]*(lit.a*ray+more.a)+n.y*hazeSca[0]*more.a);
    clear.b+=wb*(n.x*rayleigh[1]*(lit.b*ray+more.b)+n.y*hazeSca[1]*more.b);
    dust.a+=wa*n.y*hazeSca[0]*lit.a;dust.b+=wb*n.y*hazeSca[1]*lit.b;
    ta*=exp(-o.a*dt);tb*=exp(-o.b*dt);
  }
  air=vec4(max(rgbOf(clear),0.),1.);
  haze=vec4(max(rgbOf(dust),0.),1.);
}
#endif
#ifdef REACHED
out vec4 frag;
void main(){
  vec2 u=(uv*vec2(64.,96.)-.5)/vec2(63.,95.);
  float m=2.*u.y-1.,e=clamp(sign(m)*m*m*.5*PI-dip(),-.5*PI,.5*PI),mu=sin(e),r=R0+max(eye,.0005);
  float sea=toSea(r,mu),L=min(sea>=0.?sea:leave(r,mu,R0+TOP),REACH*u.x*u.x);
  Spectrum t=Spectrum(vec4(0.),vec4(0.));
  for(int i=0;i<32;i++){
    float s=L*(float(i)+.5)/32.;
    Spectrum o=outA(density(sqrt(r*r+s*s+2.*r*mu*s)-R0));
    t.a+=o.a*L/32.;t.b+=o.b*L/32.;
  }
  frag=vec4(clamp(rgbOf(Spectrum(exp(-t.a),exp(-t.b)))/rgbOf(Spectrum(vec4(1.),vec4(1.))),0.,1.),1.);
}
#endif
#ifdef AMBIENT
// Cosine-weighted mean radiance of the clear sky, and what the sea returns of it and the sun.
out vec4 frag;
void main(){
  vec3 s=vec3(0.);
  for(int i=0;i<96;i++){
    float q=(float(i)+.5)/96.,p=float(i)*2.39996323;
    s+=clearSky(vec3(sqrt(q)*cos(p),sqrt(1.-q),sqrt(q)*sin(p)))/96.;
  }
  if(gl_FragCoord.x>1.)s=albedo*(s+sunlight(.0005,sun.y)*max(sun.y,0.)/PI);
  frag=vec4(s,1.);
}
#endif
