uniform float capillaryStrength,microTile;
uniform sampler2D dispMicro,slopeMicro;
uniform vec2 size, boat;
uniform vec3 tiles;
uniform float rippleStrain,advection;
#ifdef WATER_GUIDE
uniform float fineDrift;
#else
const float fineDrift=.68;
#endif
float shortAmplitude(float compression){
  return clamp(1.+rippleStrain*compression,.42,1.65);
}
uniform float pitch, swellAngle, swellDrift;
uniform sampler2D dispLong,slopeLong;
uniform bool hasTrain;
uniform float trainAngle,trainTile,trainSpread;
uniform sampler2D trainMap;
uniform float clock, spin, focal, level, roll, height, dusk, sunX, sunH, glow;
uniform sampler2D noiseMap,dispMap0,dispMap1,slopeMap0,slopeMap1;
const float PI=3.14159265;
// The wind-wave tile repeats every few dozen metres, which shows as a
// regular pattern at a distance. Beyond a few tiles from the eye, each
// point instead blends three copies of the tile shifted by amounts
// that change from cell to cell of a triangular grid. Every copy is the
// same sea, so the blend is still a valid wave field with the same
// spectrum, and nothing repeats. Weights are normalised so the variance
// of a sum of independent fields is preserved.
// Copies are also turned, each its own way. One tile holds few long waves, and copies that
// were only shifted would show the same few directions everywhere: parallel lines from above.
struct Untiled{float near;vec3 weight;vec2 shift[3];vec2 middle[3];mat2 turned[3];};
uniform float loosen; // the widest turn of a copy, radians; 0 where renders are compared with footage
vec2 tileShift(vec2 cell){
  return fract(sin(vec2(dot(cell,vec2(127.1,311.7)),dot(cell,vec2(269.5,183.3))))*43758.5453);
}
Untiled scatter(vec2 world,float tile,float far,float most){
  Untiled u;
  u.near=sqrt(1.-far*far);
  u.weight=vec3(0.);
  if(far==0.)return u;
  float size=.8*tile;
  vec2 q=mat2(1.,0.,-.57735027,1.15470054)*(world/size+.33*sin(world.yx/size*vec2(1.31,1.73)+vec2(.4,2.1))+.21*sin(world/size*2.9));
  vec2 cell=floor(q),f=q-cell;
  float rest=1.-f.x-f.y;
  vec3 w;
  vec2 c[3];
  if(rest>0.){
    w=vec3(rest,f.y,f.x);
    c[0]=cell;c[1]=cell+vec2(0,1);c[2]=cell+vec2(1,0);
  }else{
    w=vec3(-rest,1.-f.y,1.-f.x);
    c[0]=cell+vec2(1);c[1]=cell+vec2(1,0);c[2]=cell+vec2(0,1);
  }
  for(int i=0;i<3;i++){
    u.shift[i]=tileShift(c[i]);
    u.middle[i]=size*vec2(c[i].x+.5*c[i].y,.8660254*c[i].y);
    float a=most*(2.*fract(u.shift[i].x*7.31+u.shift[i].y*3.17)-1.);
    u.turned[i]=mat2(cos(a),-sin(a),sin(a),cos(a));
  }
  w=w*w*w;
  u.weight=far*w/length(w);
  return u;
}
// Where copy i of the tile is read. What it says of directions is turned back by the transpose.
vec2 copyAt(Untiled u,int i,vec2 world,float tile){
  return u.turned[i]*(world-u.middle[i])+u.middle[i]+u.shift[i]*tile;
}
// From high up even the nearest water shows several tiles at once.
Untiled untile(vec2 world,float range){
  float up=loosen>0.?smoothstep(8.,35.,height):0.;
  return scatter(world,tiles.x,smoothstep(mix(2.,.3,up),mix(5.,1.4,up),range/tiles.x),loosen);
}
// The long waves too, though only from far above: near the sea they stay where boats feel them.
float aloft(float range,float tile){
  return loosen>0.?smoothstep(15.,60.,height)*smoothstep(.12,.5,range/tile):0.;
}
// Displacement and compression of the wind sea are linear in the field.
vec4 windField(sampler2D field,vec2 world,float mip,Untiled u){
  vec4 sum=u.near>0.?u.near*textureLod(field,world/tiles.x,mip):vec4(0.);
  if(u.near<1.)for(int i=0;i<3;i++){
    vec4 part=textureLod(field,copyAt(u,i,world,tiles.x)/tiles.x,mip);
    part.xz=transpose(u.turned[i])*part.xz;
    sum+=u.weight[i]*part;
  }
  return sum;
}
// How far a wave has turned in all past epochs (spectrum.js). In 24 bits of a turn the count
// is exact however long the clock has run.
float turnedBy(float perEpoch,int epoch){
  return 2.*PI*float((uint(perEpoch)*uint(epoch))&0xffffffu)/16777216.;
}
float sat(float v){return clamp(v,0.,1.);}
float sq(float v){return v*v;}
float bell(float v){return exp(-v*v);}
mat2 turn(float a){return mat2(cos(a),-sin(a),sin(a),cos(a));}
// Swells travel in a separate, undistorted frame. A straight wavefront
// stays straight even where the short-wave coordinates drift.
vec2 swellCoords(vec2 xz){return turn(-swellAngle)*xz;}
vec2 trainCoords(vec2 xz){
  // Gently vary the wavefronts over hundreds of metres so the crossing
  // pattern doesn't repeat across the drone's kilometre-wide view.
  vec2 q=turn(-trainAngle)*xz;
  vec2 bend=vec2(4.1,3.7)*sin(q*.015+q.yx*.009)+2.6*sin(q.yx*.026-q*.011);
  return q+smoothstep(0.,.3,trainSpread)*bend;
}
vec2 film(vec2 uv){return (uv-.5)*vec2(540.*size.x/size.y,540.);}
// Vertical and forward components of the camera ray.
vec2 elevation(vec2 p){
  return turn(pitch)*vec2(p.y+level-270.+roll*p.x,focal);
}
float above(vec2 p){return elevation(p).x;}
vec3 ray(vec2 p){
  vec2 yz=elevation(p);
  vec2 r=turn(spin)*vec2(p.x,yz.y);
  return normalize(vec3(r.x,yz.x,r.y));
}
// Identical near plane, principal point and depth for water and geometry.
vec4 projectView(vec3 v){
  vec2 camera=turn(-spin)*v.xz;
  vec2 upForward=turn(-pitch)*vec2(v.y,camera.y);
  camera.y=upForward.y;
  vec2 px=vec2(camera.x,upForward.x-roll*camera.x)*focal;
  px.y+=(270.-level)*camera.y;
  return vec4(px/vec2(270.*size.x/size.y,270.),camera.y-.2,camera.y);
}
float noise(vec2 p){
  vec2 f=fract(p);
  return textureLod(noiseMap,(floor(p)+f*f*(3.-2.*f)+.5)/256.,0.).x;
}
float fbm(vec2 p,float footprint){
  float s=0.,a=.54;
  for(int i=0;i<7;i++){
    if(footprint>=.85)break;
    s+=a*(noise(p)-.5)*(1.-smoothstep(.28,.85,footprint));
    p=mat2(1.76,1.09,-1.09,1.76)*p+vec2(82.5,3);
    footprint*=2.07;
    a*=.53;
  }
  return s;
}
float fbm(vec2 p){return fbm(p,0.);}
float az(vec3 v){return atan(v.x,v.z);}
vec3 sun(){return vec3(sin(sunX)*cos(sunH),sin(sunH),cos(sunX)*cos(sunH));}
uniform bool boatEnabled,motorBoat;
uniform float drift;
// The camera's response, from linear light to code values and back
// (analysis/camera_curve.py). 0 is a power curve, 1 is HLG, 2 the Rec.709 look of the same camera: a tone
// curve on log2 light and one saturation, 3 the drone's own curve
// (analysis/drone_exposure.py), 4 a plain camera. Light is in the camera's BT.2020 primaries
// for 1 and 2, so clips of one sea share one water colour. All run on past full signal, so light brighter than the sensor's limit survives
// until the lens has spread it.
#ifdef RESPONSE
const float response=RESPONSE;
#else
uniform float response;
#endif
const vec3 LUMA=vec3(.2126,.7152,.0722);
const float LOOK_X[11]=float[11](-10.0000,-8.5000,-7.0000,-6.0000,-5.0000,-4.0000,-3.0000,-2.0000,-1.2000,-0.5000,0.3000);
const float LOOK_Y[11]=float[11](-0.0799,0.0076,0.0388,0.0836,0.1583,0.2720,0.4177,0.5965,0.7740,0.8767,0.9965);
const float LOOK_SAT=1.1094;
const float DRONE_X[11]=float[11](-12.3906,-8.5303,-6.3882,-5.0282,-3.8189,-2.8453,-2.0080,-1.2869,-0.5978,-0.0199,0.5595);
const float DRONE_Y[11]=float[11](0.0157,0.0627,0.1255,0.1961,0.2941,0.4118,0.5490,0.6667,0.7843,0.8824,0.9725);
float lookUp(float x){
  int i=0;
  for(int j=1;j<10;j++)if(x>LOOK_X[j])i=j;
  return mix(LOOK_Y[i],LOOK_Y[i+1],(x-LOOK_X[i])/(LOOK_X[i+1]-LOOK_X[i]));
}
float droneUp(float x){
  int i=0;
  for(int j=1;j<10;j++)if(x>DRONE_X[j])i=j;
  return mix(DRONE_Y[i],DRONE_Y[i+1],(x-DRONE_X[i])/(DRONE_X[i+1]-DRONE_X[i]));
}
float droneDown(float y){
  int i=0;
  for(int j=1;j<10;j++)if(y>DRONE_Y[j])i=j;
  return exp2(mix(DRONE_X[i],DRONE_X[i+1],(y-DRONE_Y[i])/(DRONE_Y[i+1]-DRONE_Y[i])));
}
float lookDown(float y){
  int i=0;
  for(int j=1;j<10;j++)if(y>LOOK_Y[j])i=j;
  return exp2(mix(LOOK_X[i],LOOK_X[i+1],(y-LOOK_Y[i])/(LOOK_Y[i+1]-LOOK_Y[i])));
}
vec3 decode(vec3 c){
  if(response>3.5){ // a plain camera: sRGB with a soft shoulder
    c=clamp(c,0.,.9998);
    return -log(1.-mix(c/12.92,pow((c+.055)/1.055,vec3(2.4)),step(.04045,c)))/1.35;
  }
  if(response>2.5)return vec3(droneDown(c.r),droneDown(c.g),droneDown(c.b));
  if(response>1.5){
    float l=dot(c,LUMA);
    c=l+(c-l)/LOOK_SAT;
    return vec3(lookDown(c.r),lookDown(c.g),lookDown(c.b));
  }
  if(response>.5)return mix(max(c,0.)*c/3.,(exp((min(c,vec3(2.))-.55991073)/.17883277)+.28466892)/12.,step(.5,c));
  return pow(max(c,vec3(0.)),vec3(2.2));
}
vec3 encodeAs(vec3 x,float response){
  if(response>3.5){
    x=1.-exp(-1.35*max(x,vec3(0.)));
    return mix(12.92*x,1.055*pow(x,vec3(1./2.4))-.055,step(.0031308,x));
  }
  if(response>2.5){
    vec3 e=log2(max(x,vec3(1.e-5)));
    return max(vec3(droneUp(e.r),droneUp(e.g),droneUp(e.b)),vec3(0.));
  }
  if(response>1.5){
    vec3 e=log2(max(x,vec3(1.e-4)));
    vec3 c=vec3(lookUp(e.r),lookUp(e.g),lookUp(e.b));
    float l=dot(c,LUMA);
    return max(l+(c-l)*LOOK_SAT,vec3(0.));
  }
  if(response>.5)return mix(sqrt(3.*max(x,vec3(0.))),.17883277*log(max(12.*x-.28466892,vec3(1.e-6)))+.55991073,step(1./12.,x));
  return pow(max(x,vec3(0.)),vec3(1./2.2));
}
vec3 encode(vec3 x){return encodeAs(x,response);}
// Boat paint and spray were matched as code values at the flight's usual
// exposure, `paintStop` times the one the sea is rendered at.
uniform float paintStop;
vec3 fromPaint(vec3 c){return paintStop==1.?c:encode(decode(c)/paintStop);}
// The simulated sky (sky-sim.js): its dome in physical light, taken to the
// camera's own by three rows of a matrix that hold exposure and white balance.
uniform sampler2D simDome,simLight;
const int LEVELS=9; // samples of the sky at eye level, after the three lights in simLight
uniform vec3 simR,simG,simB;
uniform float simTurn;
// The camera's saturation can ask for less than nothing of a channel. Cut off there, a sunset
// turns into flat patches of pure red or yellow. Ease the strongest colours toward grey instead.
vec3 inGamut(vec3 c){
  float grey=max(dot(c,LUMA),0.),low=min(c.r,min(c.g,c.b)),most=1.-low/max(grey,1.e-12);
  const float KNEE=.9;
  if(most<=KNEE)return c;
  return grey+(c-grey)*(1.-(1.-KNEE)*exp((KNEE-most)/(1.-KNEE)))/most;
}
vec3 simCamera(vec3 x){
  return max(inGamut(vec3(dot(simR,x),dot(simG,x),dot(simB,x))),vec3(0.));
}
vec3 skyLight(float a,float e,float blur){
  vec2 uv=vec2(.5+(a+simTurn)/(2.*PI),sqrt(clamp(e,.0002,.5*PI)/(.5*PI)));
  // `blur` counts in texels of the filmed maps, 800 to a radian. The dome has 163.
  return simCamera(textureLod(simDome,uv,max(0.,blur-2.3)).rgb);
}
vec3 sky(float a,float e,float blur){return encode(skyLight(a,e,blur));}
#ifdef FRAME_LIGHT
// The same for the whole picture: water.glsl's three vertices read them for every pixel.
flat in vec3 frameSun,frameSea;
vec3 simSun(){return frameSun;}
vec3 seaLight(){return frameSea;}
#else
vec3 simSun(){return simCamera(texelFetch(simLight,ivec2(0),0).rgb);}
vec3 seaLight(){return texelFetch(simLight,ivec2(1,0),0).rgb;}
#endif
// What the sun adds to a white surface facing it, as displayed light.
vec3 sunShown(){return 1.6*pow(encode(simSun()/PI),vec3(2.2));}
// Non-repeating sea coordinates. Vary phase slowly over long distances
// and carry the short waves with broad orbital motion. The identical
// map is used for vertices, normals and hull sampling.
vec2 seaCoords(vec2 p){
  // Backtrace the short waves by the horizontal orbital excursion.
  // Leave the swell in its linear frame, including in the isolated view.
  if(swellDrift>0.){
    vec2 orbit=textureLod(dispLong,swellCoords(p)/tiles.z,0.).xz;
    p-=swellDrift*turn(swellAngle)*orbit;
  }
  vec2 q=turn(.274)*p;
  if(drift>0.){
    q+=drift*(vec2(23.,19.)*sin(q.yx*vec2(.0131,.0173)+q*vec2(.021,.0087))
      +vec2(6.2,7.7)*sin(q*vec2(.066,.054)-q.yx*.044)
      +vec2(1.36,1.09)*cos(q.yx*.37+q*.21));
  }
  return q;
}
