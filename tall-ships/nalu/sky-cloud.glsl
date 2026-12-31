// The cloud layers. Ice and the middle sheet are thin and met at one point;
// the low clouds have depth and are marched through.
uniform sampler2D weather,iceMap,dryMap;
uniform highp sampler3D billows;
uniform float clock;
// --- ice, near 9 km ---
uniform float iceHeight,iceDepth,iceVeil,iceCover,icePatch,iceHeading,iceContrast,iceForward,iceHalo,iceTile,iceFine;
uniform vec2 iceShift,iceDrift; // Drift: how far the wind has carried a layer by now, km
uniform vec4 trailLine[4];   // contrails: two ends on the map, km
uniform vec3 trailShape[4];  // width in km, optical depth, raggedness
// --- the middle sheet ---
uniform float sheetHeight,sheetDepth,sheetVary,sheetSize,sheetBreak;
uniform vec2 sheetShift,sheetDrift;
// --- low clouds ---
uniform float lowBase,lowThick,lowCover,lowPatch,lowPatchSize,lowCell,lowSoft,lowDense,lowTower,lowFray,lowBillow;
uniform vec2 lowShift,lowWind,lowDrift;
uniform float lowReach; // how far the deck stretches, km
uniform float edgeAt,edgeBearing,edgeWave; // where the deck ends, km from the eye
// How much diffuse light a cloud of this optical depth lets through (two-stream).
float diffused(float tau){return 1./(1.+.115*tau);}
float iceAmount(vec2 at,float blur){
  vec2 q=turn(-iceHeading)*(at-iceShift-iceDrift);
  float lod=max(0.,log2(max(blur,1e-4)*2048./iceTile));
  vec4 a=textureLod(iceMap,q/iceTile,lod);
  // Turbulence curls the threads (the curl noise of Schneider and Vos).
  float e=.004;vec2 s=q/(iceTile*.21);float sl=max(0.,lod+2.25-1.);
  float n0=textureLod(weather,s,sl).b,nx=textureLod(weather,s+vec2(e,0.),sl).b,ny=textureLod(weather,s+vec2(0.,e),sl).b;
  q+=vec2(ny-n0,n0-nx)/e*iceTile*.0011*iceFine;
  // The same trails at smaller sizes thread through the large ones.
  vec4 b=textureLod(iceMap,turn(.23)*q/(iceTile*.37)+.37,lod+1.43);
  vec4 c=textureLod(iceMap,turn(-.17)*q/(iceTile*.141)+.71,lod+2.83);
  float broad=textureLod(weather,q/(iceTile*1.7)+.19,max(0.,lod-1.)).r;
  float some=smoothstep(1.-iceCover-icePatch*.5,1.-iceCover+icePatch*.5+.05,broad);
  float strand=a.r+.8*a.g,small=b.r+.8*b.g,fine=c.r+.8*c.g;
  strand=mix(strand,(.62*strand+.3*small)*(.55+.55*small+.4*fine),iceFine);
  // Finest of all: threads a few tens of metres wide, seen only well overhead.
  vec4 f=textureLod(iceMap,turn(.11)*q/(iceTile*.052)+.13,lod+4.27);
  strand*=mix(1.,.45+1.5*(f.r+.8*f.g),.6*iceFine);
  strand=pow(max(strand,0.)*1.6,iceContrast);
  float tau=iceDepth*strand*some+iceVeil*(.3+a.b*(.5+broad))*(.4+mix(1.1,.9*small+.9*fine,iceFine));
  for(int i=0;i<4;i++){
    if(trailShape[i].y<=0.)continue;
    vec4 l=trailLine[i]+vec4(iceDrift,iceDrift);
    vec2 d=l.zw-l.xy,p=at-l.xy;
    float len=length(d);d/=len;
    float along=dot(p,d),off=p.x*d.y-p.y*d.x;
    if(along<-2.||along>len+2.)continue;
    float rag=trailShape[i].z;
    // Read at the size of a pixel on the layer, so far trails do not break into combs.
    float puff=textureLod(weather,vec2(along*.11,float(i)*.37+.1),max(0.,log2(blur*.11*1024.))).a,puff2=textureLod(weather,vec2(along*.031,off*.03+float(i)*.21),max(0.,log2(blur*.031*1024.))).b;
    off+=rag*trailShape[i].x*2.*(puff2-.5);
    float w=trailShape[i].x*(1.+rag*(puff-.5));
    w=sqrt(w*w+blur*blur);
    tau+=trailShape[i].y*trailShape[i].x/w*exp(-sq(off/w))*(1.-.75*rag*(1.-puff))*smoothstep(0.,1.2,along)*smoothstep(0.,1.2,len-along);
  }
  return max(tau,0.);
}
// Ice crystals throw most light forward, more in a ring 22 degrees out.
float icePhase(float c){
  float a=acos(clamp(c,-1.,1.))*57.29578;
  float ring=exp(-sq((a-23.)/(a<23.?.9:4.5)))/(4.*PI);
  return .42*hg(iceForward,c)+.40*hg(.62,c)+.18/(4.*PI)+iceHalo*ring;
}
float sheetAmount(vec2 at,float blur){
  if(sheetDepth<=0.)return 0.;
  vec2 q=at-sheetShift-sheetDrift;
  float lod=max(0.,log2(max(blur,1e-4)*1024./(sheetSize*6.)));
  float a=textureLod(weather,q/(sheetSize*6.),lod).r,b=textureLod(weather,turn(.7)*q/(sheetSize*2.3)+.4,lod+1.4).a;
  float c=textureLod(weather,turn(1.9)*q/(sheetSize*3.7),lod+.7).b;
  float n=.5*a+.25*b+.25*c;
  float tau=sheetDepth*exp(sheetVary*(n-.5)*4.);
  if(sheetBreak<=0.)return tau;
  // Where it breaks up it thins out into rags first. A small part of the full depth already
  // hides the sky, so let the light that comes through change evenly instead of the depth.
  float rag=textureLod(weather,turn(.4)*q/(sheetSize*.83)+.17,lod+2.86).a;
  n+=.16*(rag-.5)*sat(sheetBreak*3.);
  float cover=smoothstep(sheetBreak-.15,sheetBreak+.15,n+.12);
  float body=smoothstep(sheetBreak-.1,sheetBreak-.1+.5*sat(sheetBreak*3.),n+.12);
  return -log(1.-cover*(1.-exp(-min(tau,3.))))+max(0.,tau-3.)*body*body;
}
// Sunlight and skylight under the sheet, as shares of what reaches it.
float sheetDirect(){return sheetDepth>0.?mix(1.,exp(-sheetDepth/max(sun.y,.05)),1.-sat(sheetBreak*1.6)):1.;}
vec3 sheetGlow(){ // mean radiance of its lower side
  float mu=max(sun.y,.02);
  return (sunlight(sheetHeight,sun.y)*mu/PI+skyMean())*diffused(sheetDepth)*.86;
}
// --- low clouds: how much water is at a point ---
const float CELLS=16.; // convection cells across one tile of cloudscape
uniform highp sampler3D modelMap,sdfMap,glowMap;
uniform sampler2D moistureMap;
uniform vec2 moistureFrame; // span in km and wind time relative to the map
uniform float lowStreets;
uniform vec2 lowHome; // the place on the tile where the scene was set
// World position relative to the origin of the moving weather map, in km.
vec2 cloudFrame(vec2 at){
  return at-lowShift-lowHome*(CELLS*lowCell)-lowWind*moistureFrame.y;
}
// One tile of cloudscape would repeat across the sky. Away from the start, the sky is laid
// out in patches, each with the tile moved somewhere else. Where patches meet, both wear
// thin and whatever is left of either shows, so there is no seam. This only removes cloud
// from each copy, which keeps the distances safe.
struct Patches{vec2 at[3];vec3 worn,angle;}; // angle: how far each patch is turned
Patches patchesAt(vec2 at){
  vec2 q=(at-lowShift-lowDrift)/(CELLS*lowCell);
  Patches P;
  vec2 k=mat2(1.,0.,-.57735027,1.15470054)*((q-lowHome)/1.15);
  vec2 cell=floor(k),f=k-cell;
  float rest=1.-f.x-f.y,side=rest>0.?0.:1.;
  vec3 w=rest>0.?vec3(rest,f.y,f.x):vec3(-rest,1.-f.x,1.-f.y);
  vec2 c[3]=vec2[3](cell+side,cell+(rest>0.?vec2(0.,1.):vec2(0.,1.)),cell+vec2(1.,0.));
  for(int i=0;i<3;i++){
    vec2 middle=c[i];
    middle=vec2(middle.x+.5*middle.y,.8660254*middle.y)*1.15;
    vec2 move=fract(sin(vec2(dot(c[i],vec2(127.1,311.7)),dot(c[i],vec2(269.5,183.3))))*43758.5453);
    // A translation alone repeats the same groups at the same bearing.
    // Rigid rotations preserve the precomputed distances to the cloud.
    bool home=length(middle)<.9;
    P.angle[i]=home?0.:6.2831853*fract(move.x+move.y);
    P.at[i]=home?q:(lowStreets>0.?turn(P.angle[i])*(q-middle):q)+move;
  }
  P.worn=clamp((max(w.x,max(w.y,w.z))-w)*3.2,0.,1.);
  return P;
}
// The same patches a short way on, in km. Within a small part of a cell their wear
// barely changes, so they only have to move.
Patches nudged(Patches P,vec2 by){
  by/=CELLS*lowCell;
  for(int i=0;i<3;i++)P.at[i]+=lowStreets>0.?turn(P.angle[i])*by:by;
  return P;
}
// The model at a point: how deep in cloud, and wisp or billow.
vec2 modelAt(Patches P,float h,float lod){
  vec2 best=vec2(0.);
  for(int i=0;i<3;i++){
    if(P.worn[i]>=1.)continue;
    vec2 m=textureLod(modelMap,vec3(P.at[i],h),lod).rg;
    m.x-=P.worn[i];
    if(m.x>best.x)best=m;
  }
  return best;
}
float clearAt(Patches P,float h){
  float d=.12*CELLS; // a new patch may begin this far on
  for(int i=0;i<3;i++)if(P.worn[i]<1.)d=min(d,textureLod(sdfMap,vec3(P.at[i],h),0.).r);
  return d;
}
vec4 glowAt(Patches P,float h){
  vec4 s=vec4(0.);float n=0.;
  for(int i=0;i<3;i++)if(P.worn[i]<1.){float w=sq(1.-P.worn[i]);s+=w*textureLod(glowMap,vec3(P.at[i],h),0.);n+=w;}
  return s/n;
}
uniform float lowLife,lowWisp;
// Broad dry air wears clouds away. This is not part of the tile, so it hides the repeats
// and can end the deck anywhere. It only ever removes, which keeps the distances safe.
float dryness(vec2 at){
  vec2 q=at-lowShift-lowDrift,r=q;
  if(lowStreets>0.){
    // Let broad airflow bend smaller convection cells in the wind frame.
    vec2 flow=textureLod(dryMap,turn(.41)*q/393.+.48,0.).rg-.5;
    r+=smoothstep(18.,38.,length(q))*flow*17.*lowStreets;
  }
  float broad=textureLod(dryMap,r/(lowPatchSize*4.),0.).r;
  float lumps=textureLod(dryMap,turn(1.2)*r/(lowCell*13.)+.3,0.).g;
  float dry=lowPatch*1.5*sat((1.-lowCover-broad)*2.4+.45)+.22*sat(1.25-lowCover)*(1.-lumps);
  if(lowStreets>0.){
    float bands=textureLod(dryMap,turn(-.52)*r/vec2(171.,82.)+.42,0.).r;
    dry+=lowStreets*smoothstep(6.,33.,length(q))*(.64-.72*bands);
  }
  // A host can place weather in the same frame as the cloud columns.
  // Only erode existing cells, preserving their distance bounds.
  if(moistureFrame.x>0.){
    vec2 uv=cloudFrame(at)/moistureFrame.x;
    float fade=1.-smoothstep(.45,.5,max(abs(uv.x),abs(uv.y)));
    float amount=textureLod(moistureMap,uv+.5,0.).r;
    dry=max(0.,dry+fade*(128./255.-amount)*2.7);
  }
  if(edgeAt<900.){
    vec2 n=vec2(sin(edgeBearing),cos(edgeBearing));
    float past=dot(at,n)-edgeAt+edgeWave*((broad-.5)*2.+.55*(lumps-.5));
    dry+=1.3*smoothstep(-.5*edgeWave,.65*edgeWave+.05,past);
  }
  if(lowReach<900.)dry+=1.3*smoothstep(lowReach*.85,lowReach*1.1,length(at)+(broad-.5)*lowReach*.25+(lumps-.5)*lowReach*.12);
  return dry;
}
float erode(float x,float n){return sat((x-n)/(1.-n));}
// Droplets grow as air climbs, so a cloud is thin at its base and dense near its top.
float thicker(float h){return .45+.75*sat(h*1.6);}
// Water without the fine detail, as a share of the full density.
float bulk(vec2 m,float h){
  float x=erode(m.x,.30*lowFray);
  return (1.-exp(-3.2*x))*thicker(h);
}
float lowBulk(vec2 at,float h,float lod){
  if(h<=0.||h>=1.)return 0.;
  vec2 m=modelAt(patchesAt(at),h,lod);
  if(m.x<=0.)return 0.;
  m.x-=dryness(at);
  return m.x>0.?bulk(m,h):0.;
}
float inside; // depth in the cloud at the last point asked about, 0 at its skin
// The model fixes the outline to some tens of metres. Noise eats into it from
// there down to a metre or so: webs of vapour where the cloud mixes with dry
// air, round billows where it is still growing (the up-rez step of Nubis Cubed).
float sampleDensity(Patches patches,vec2 at,float h,float foot,float dry){
  inside=0.;
  if(h<=0.||h>=1.)return 0.;
  vec2 m=modelAt(patches,h,clamp(log2(foot*512./(CELLS*lowCell)),0.,3.));
  m.x-=dry;
  if(m.x<=0.)return 0.;
  inside=m.x;
  // Detail drifts with the cloud and boils slowly up through it.
  vec3 q=vec3(at-lowShift-lowDrift,h*lowThick-.0009*clock)/(lowBillow*.5);
  // The warp must travel with the model too. 'at' alone is eye-relative.
  q.xy+=.9*(textureLod(weather,(at-lowShift-lowDrift)/(lowBillow*9.),2.).rb-.5);
  float lod=log2(foot*128./(lowBillow*.5));
  vec4 a=textureLod(billows,q,max(0.,lod));
  vec4 b=textureLod(billows,q*3.17+a.a*.06,max(0.,lod+1.66));
  float web=mix(.55*a.r+.45*b.r,.4*a.g+.6*b.g,m.x);
  float swell=1.-(.38*a.b+.30*a.a+.32*b.b);
  // Folding the finest noise over itself doubles its frequency twice for free.
  float close=sat(1.-foot*90./lowBillow);
  web=mix(web,1.-pow(abs(abs(b.g*2.-1.)*2.-1.),4.),.10*close);
  swell=mix(swell,pow(abs(abs(b.a*2.-1.)*2.-1.),2.),.08*close);
  float n=lowFray*mix(web*.80,swell*.95,sat(m.y-lowWisp));
  float x=erode(m.x,min(n,.96));
  return (1.-exp(-mix(16.,3.,sat(lowSoft))*x))*thicker(h);
}
float lowDensity(vec2 at,float h,float foot,float dry){
  return sampleDensity(patchesAt(at),at,h,foot,dry);
}
// How a cloud throws sunlight on, for light that has met one droplet.
float dropPhase(float c){return .55*hg(.86,c)+.30*hg(.5,c)+.15*hg(-.25,c);}
// What the light inside a cloud depends on. Call this right after sampleDensity at the same
// point. The path tracer in offline/ calls it too, so the network learns from these very numbers.
struct Setting{float front;vec4 a,b;}; // front: optical depth toward the sun
Setting settingAt(Patches patches,vec2 here,float h,float foot,float dry,float rho,float left,float c){
  float deep=inside;
  // The nearest stretch toward the sun with every detail, the rest from the voxels.
  float near=min(.09*lowCell,.35*lowThick),up=near*sun.y/lowThick,tau=near*rho*lowDense;
  float wet=1.-sat(dryness(here+sun.xz*lowCell*.8));
  vec4 far=glowAt(nudged(patches,sun.xz*near),h+up),g=glowAt(patches,h)*(1.-dry);
  // Deep in shade, or behind nearly opaque cloud, the detail would not be seen.
  if(far.x*wet<4.&&left>.12){
    tau=0.;
    for(int j=0;j<2;j++){
      float x=j==0?.18:.62,w=j==0?.36:.64;
      vec2 by=sun.xz*near*x;
      tau+=w*near*lowDense*sampleDensity(nudged(patches,by),here+by,h+up*x,foot+near*.10,dry);
    }
  }
  Setting s;
  s.front=tau+far.x*wet;
  // Depths toward the sun, twice, then away from it, up and down; how far inside the skin;
  // the angle between the line of sight and the sun; and how high the sun stands.
  s.a=1./(1.+vec4(1.,.15,.15,.15)*vec4(s.front,s.front,g.w,g.y));
  s.b=vec4(1./(1.+.15*g.z),deep,sqrt(max(0.,.5-.5*c)),sun.y);
  return s;
}
#ifdef USE_SHADOW
// The low clouds along sunbeams, stored where each beam leaves the cloud base: optical depth,
// and the share of light that gets through. Blurring depth would let one thick cloud darken the
// gaps around it, so anything that needs light over a wide area must average the light.
uniform sampler2D shadowMap;
uniform vec2 shadowDrift;
const float SHADE=80.;
vec2 shadowAt(vec2 at,float blur){
  vec2 u=(at-shadowDrift)/(2.*SHADE)+.5;
  float edge=max(abs(u.x-.5),abs(u.y-.5));
  float lod=log2(max(1.,blur*768./(2.*SHADE)));
  return textureLod(shadowMap,edge<.5?u:vec2(.5),edge<.5?lod:8.).rg;
}
// Share of light that still reaches the air under the sheet. In the open the air scatters the
// beam and the light of the whole sky; under the sheet it has the sheet's own glow.
float underSheet(){
  if(sheetDepth<=0.)return 1.;
  float open=dot(sunlight(0.,sun.y)/(4.*PI)+.5*skyMean()+.5*seaMean(),vec3(.2126,.7152,.0722));
  float glow=.5*dot(sheetGlow(),vec3(.2126,.7152,.0722));
  return min(1.,sheetDirect()+max(1.5*diffused(sheetDepth)*max(sun.y,.05),glow/max(open,1.e-9)));
}
// The same at any point: direct beam plus what the cloud spreads.
float lit(vec3 p,float h,float blur,float under){
  float v=h<sheetHeight?under:1.;
  // Clouds over the sheet cast no shadows under it.
  if(lowCover>0.&&h<lowBase+.5*lowThick&&!(sheetDepth>0.&&h<sheetHeight&&lowBase>sheetHeight)){
    float t=max(0.,lowBase-h)/max(sun.y,.03);
    vec2 s=shadowAt(p.xz+sun.xz*t,blur);
    // With a low sun the light under a sheet comes from all of it, and reaches in from the sides.
    float around=sheetDepth>0.?(1.-.6*sat(lowCover))*(1.-smoothstep(.15,.6,sun.y)):0.;
    v*=s.y+(1.-s.y)*min(1.,max(.12,around)+1.5*diffused(s.x)*max(sun.y,.05));
  }
  return v;
}
#endif
