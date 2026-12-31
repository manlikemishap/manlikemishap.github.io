// The low clouds as voxels, after Nubis Cubed (Schneider 2023): one tile of
// cloudscape is modelled in 3D, then measured twice. The tile is CELLS
// convection cells wide, as tall as the layer, and repeats sideways.
in vec2 uv;
uniform float slice,bornAt;
const float FINE=512.,TALL=64.,COARSE=128.,LOW=32.; // voxels: model, then distance and light
#ifdef MODEL
// Each cell of rising air is a heap of bubbles: a broad base, then turrets that
// climb from it. x: how deep inside the cloud, 0 at its skin. y: 0 where air
// mixes in and tears wisps, 1 where it swells into billows.
float join(float a,float b,float k){float h=max(k-abs(a-b),0.)/k;return max(a,b)+h*h*k*.25;}
void main(){
  float H=lowThick/lowCell,h=(slice+.5)/TALL,y=h*H;      // lengths in cells from here on
  vec2 at=uv*CELLS;
  // Rough the shape with bubbles of half a cell and less; the noise repeats with the tile.
  // The noise has a short period of its own, which would show as rows of equal billows across
  // a deck. Bend it by far more than a billow over several cells.
  vec2 stray=(textureLod(weather,uv,3.5).rb-.5)*1.4+(textureLod(weather,uv*2.+.41,3.).gb-.5)*.6;
  vec3 q=vec3(at+stray,y)/2.;
  vec4 n1=textureLod(billows,q,0.),n2=textureLod(billows,q*2.+.31,0.);
  vec2 bend=(vec2(textureLod(billows,q*.25+.13,0.).b,textureLod(billows,q*.25+.57,0.).b)-.35)*.5;
  vec2 p=at+bend*mix(1.,.5,lowTower);
  float deep=-1.,crown=.01;
  ivec2 home=ivec2(floor(p));
  for(int cx=-1;cx<=1;cx++)for(int cy=-1;cy<=1;cy++){
    ivec2 c=home+ivec2(cx,cy);
    vec3 r=hash(ivec3(c,1),int(CELLS)),r2=hash(ivec3(c,2),int(CELLS));
    vec2 o=vec2(c)+.5+(r.xy-.5)*.85;
    // Cells near each other share moist air. A cell swells and shrinks over its life.
    float moist=textureLod(weather,(vec2(c)+.5)/CELLS*vec2(1.,1.),3.).b;
    float rank=mix(r.z,moist,.55*(1.-lowPatch));
    rank+=.16*sin(6.2832*(bornAt/lowLife+r2.x));
    float s=clamp((lowCover-rank*(1.-.75*lowPatch))*1.6+.12,0.,1.5);
    if(s<=0.)continue;
    float R=mix(.20,.66,s)*mix(1.05,.95,lowTower);
    float top=H*mix(mix(.62,1.,r2.y),sat(.30+s*1.2)*mix(.45,1.,r2.y),lowTower);
    if(length(p-o)>R*1.7)continue;
    crown=max(crown,top);
    // The broad base.
    float lift=top*mix(.42,.26,lowTower);
    vec3 e=vec3(p-o,(y-lift)*(y<lift?.45:1.))/vec3(R,R,max(lift*1.25,.02));
    float f=(1.-length(e))*min(R,top*.6);
    for(int j=0;j<7;j++){
      vec3 b=hash(ivec3(c,5+j),int(CELLS));
      float a=6.2832*b.x,out_=sqrt(float(j)+.2)/2.7,rb=R*mix(.50,.27,out_)*(.75+.5*b.y);
      float reachUp=mix(top,top*.40,out_*out_)*mix(.8,1.,b.z);
      float rv=min(rb,reachUp*.55);
      // Turrets lean with the wind as they climb.
      vec3 at3=vec3(o+R*.74*out_*vec2(cos(a),sin(a)),max(reachUp-rv,rv*.7));
      vec3 g=vec3(p-at3.xy,(y-at3.z)*(y<at3.z?.75:1.))/vec3(rb,rb,rv);
      f=join(f,(1.-length(g))*min(rb,rv),.10*R);
      // A thick stem carries the turret up from the base.
      if(at3.z>rv*1.5){vec3 st=vec3((p-at3.xy)/(rb*.82),max(y-at3.z,0.)/rv);f=join(f,(1.-length(st))*rb*.7,.08*R);}
    }
    deep=join(deep,f,.05+.20*(1.-lowTower));
  }
  // Where the air cannot climb, the cells spread under a lid and join into a deck:
  // thick where air rises, thin or open in the seams between.
  float spread=smoothstep(.5,.15,lowTower);
  if(spread>0.){
    vec4 w=textureLod(weather,uv,1.),w2=textureLod(weather,uv*2.+.37,1.);
    float full=(lowCover-.62)*1.1+.55*(w.g-.45)+.30*(w2.g-.45)+.75*(w.b-.5)+.34*(n1.b-.3)+.16*(n2.b-.3);
    float half_=.5*H*sat(.35+full)*spread;
    deep=max(deep-spread*.35*1.,min(half_-abs(y-.06*H-half_),full*.5));
    crown=max(crown,H*sat(.35+full));
  }
  float t=y/crown;
  // Bubbles bulge out where the air rises, and the flat base stays calm.
  float bulge=(n1.b-.3)*.22+(n2.b-.3)*.15+(n2.a-.3)*.08;
  deep+=bulge*mix(.45,1.,lowTower)*smoothstep(.02,.35,t)*mix(min(1.,2.2*H),1.,lowTower)*(bulge>0.?smoothstep(-.12,.02,deep):1.); // no crumbs in clear air
  // The air reaches its dew point at one height, give or take.
  float floor_=(h-.02-.10*(n1.a-.35))/mix(.16,.06,lowTower);
  float profile=sat(deep/(.06+.34*lowSoft*min(1.,1.6*H)))*smoothstep(0.,1.,floor_)*smoothstep(1.,.93,h);
  frag=vec4(profile,sat(1.35*t-.12)*mix(.55,1.,lowTower),0.,1.);
}
#endif
#ifdef OCCUPIED
// Which coarse voxels hold any cloud. Four taps at corners reach every fine voxel inside.
out vec4 frag;
void main(){
  float m=0.;
  for(int i=0;i<4;i++)m=max(m,textureLod(modelMap,vec3(uv+(vec2(i&1,i>>1)-.5)*2./FINE,(slice+.5)/LOW),0.).r);
  frag=vec4(m>.002?0.:99.);
}
#endif
#ifdef SPREAD
// Exact squared distance to the nearest cloud, one axis at a time, in cells.
uniform highp sampler3D nearMap;
uniform ivec3 axis;
uniform float gap,margin; // margin: set on the last axis, to allow for the size of a voxel
out vec4 frag;
void main(){
  ivec3 at=ivec3(gl_FragCoord.xy,int(slice)),n=ivec3(int(COARSE),int(COARSE),int(LOW));
  float best=99.;
  for(int i=-14;i<=14;i++){
    ivec3 q=at+axis*i;
    if(q.z<0||q.z>=n.z)continue;
    best=min(best,texelFetch(nearMap,ivec3((q.xy+n.xy)%n.xy,q.z),0).r+sq(float(i)*gap));
  }
  frag=vec4(margin>0.?max(0.,sqrt(best)-margin):best);
}
#endif
#ifdef GLOW
// Optical depth from each coarse voxel to the open sky in four directions:
// toward the sun, straight up, straight down, and away from the sun. Working
// this out per voxel instead of per pixel lets shade reach across many clouds.
out vec4 frag;
float across(vec3 at,vec3 d,int n){
  float up=abs(d.y)/lowThick,L=min((d.y>0.?1.-at.z:at.z)/max(up,1e-4),7.*lowCell);
  float s=0.;
  for(int i=0;i<n;i++){
    float x=(float(i)+.5)/float(n),t=L*x*x;
    vec3 q=at+vec3(d.xz*t/(CELLS*lowCell),d.y*t/lowThick);
    s+=bulk(textureLod(modelMap,q,min(2.,8.*x)).rg,q.z)*2.*x*L/float(n);
  }
  return s*lowDense;
}
void main(){
  vec3 at=vec3(uv,(slice+.5)/LOW);
  frag=vec4(across(at,sun,20),across(at,vec3(0.,1.,0.),10),across(at,vec3(0.,-1.,0.),10),across(at,-sun,14));
}
#endif
