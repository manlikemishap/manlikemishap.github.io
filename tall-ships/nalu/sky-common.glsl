// Shared by every stage of the sky. Distances are in kilometres, radiance in
// kcd/m2 as linear BT.709, y is up and azimuth runs from +z toward +x.
const float PI=3.14159265,R0=6371.,TOP=80.,REACH=260.;
float sat(float x){return clamp(x,0.,1.);}
float sq(float x){return x*x;}
mat2 turn(float a){float c=cos(a),s=sin(a);return mat2(c,-s,s,c);}
uniform vec3 sun;          // direction toward the sun
uniform float eye;         // height of the eye
uniform float hazeHeight;  // scale height of the aerosol
// Eight wavelengths from 400 to 700 nm travel as two vec4.
struct Spectrum{vec4 a,b;};
uniform vec4 rayleigh[2],hazeOut[2],hazeSca[2],ozone[2];
uniform vec3 toRGB[8];     // sunlight times the CIE observer, per wavelength
vec3 rgbOf(Spectrum s){
  return s.a.x*toRGB[0]+s.a.y*toRGB[1]+s.a.z*toRGB[2]+s.a.w*toRGB[3]
        +s.b.x*toRGB[4]+s.b.y*toRGB[5]+s.b.z*toRGB[6]+s.b.w*toRGB[7];
}
// Height above the sea after going s along a ray that starts at height h.
float climb(float h,float mu,float s){return h+s*mu+s*s*(1.-mu*mu)/(2.*(R0+h+s*mu));}
vec3 density(float h){
  h=max(h,0.);
  return vec3(exp(-h/8.),exp(-h/hazeHeight),max(0.,1.-abs(h-25.)/15.));
}
// Distance from radius r along a direction to the sphere of radius R, far side.
// Written with R*R-r*r factored: subtracting the squares loses metres in 32 bits.
float leave(float r,float mu,float R){
  float gap=(R-r)*(R+r),q=sqrt(max(r*r*mu*mu+gap,0.));
  return mu>0.?gap/(r*mu+q):q-r*mu;
}
// Distance to the sea, or -1 for a ray that misses it.
float toSea(float r,float mu){
  float gap=(r-R0)*(r+R0),d=r*r*mu*mu-gap;
  return mu<0.&&d>0.?gap/(-r*mu+sqrt(d)):-1.;
}
float horizonMu(float r){return -sqrt(max(0.,1.-sq(R0/r)));}
// Table coordinates that keep detail where the light changes fastest.
vec2 texel(vec2 u,vec2 n){return (.5+clamp(u,0.,1.)*(n-1.))/n;}
const float EDGE=1012.75; // sqrt((R0+TOP)^2-R0^2)
vec2 lightUV(float h,float mu,vec2 n){
  float r=R0+max(h,.0005),rho=sqrt(r*r-R0*R0);
  mu=max(mu,horizonMu(r));
  float d=leave(r,mu,R0+TOP),least=TOP-h,most=rho+EDGE;
  return texel(vec2((d-least)/(most-least),rho/EDGE),n);
}
// Part of the sun's disc above the horizon seen from height h.
float sunUp(float h,float mu){
  float m=horizonMu(R0+max(h,.0005));
  return smoothstep(-.0047,.0047,mu-m);
}
uniform sampler2D sunTable;
uniform float boost;
// Illuminance of the sun at height h on a surface facing it, klx.
vec3 sunlight(float h,float mu){
  return boost*textureLod(sunTable,lightUV(h,mu,vec2(256.,64.)),0.).rgb*sunUp(h,mu);
}
// Directions: azimuth away from the sun, elevation above the visible horizon.
float dip(){return acos(R0/(R0+max(eye,.0002)));}
float awayFromSun(vec3 d){
  float a=abs(atan(d.x,d.z)-atan(sun.x,sun.z));
  return a>PI?2.*PI-a:a;
}
uniform sampler2D airMap,hazeMap;     // clear sky to space: air, and haze without its phase
uniform highp sampler3D airDepth,hazeDepth; // the same up to a distance
uniform sampler2D reachMap;           // what is left of light after a distance
uniform sampler2D ambientMap;         // mean sky radiance, and light rising from the sea
uniform float hazeForward;
float hg(float g,float c){return (1.-g*g)/(4.*PI*pow(max(1.+g*g-2.*g*c,1e-5),1.5));}
float hazePhase(float c){return .9*hg(hazeForward,c)+.1*hg(-.3,c);}
vec3 clearSky(vec3 d){
  float e=max(0.,asin(clamp(d.y,-1.,1.))+dip());
  vec2 uv=texel(vec2(sqrt(awayFromSun(d)/PI),sqrt(e/(.5*PI+dip()))),vec2(128.,160.));
  return textureLod(airMap,uv,0.).rgb+textureLod(hazeMap,uv,0.).rgb*hazePhase(dot(d,sun));
}
vec3 depthUV(vec3 d,float s){
  float e=asin(clamp(d.y,-1.,1.))+dip();
  return vec3(texel(vec2(sqrt(awayFromSun(d)/PI),.5+.5*sign(e)*sqrt(min(1.,abs(e)/(.5*PI)))),vec2(48.,96.)),
              (.5+sqrt(clamp(s/REACH,0.,1.))*31.)/32.);
}
// Light scattered into the ray by the air in its first s kilometres.
vec3 airlight(vec3 d,float s){
  vec3 q=depthUV(d,s);
  return textureLod(airDepth,q,0.).rgb+textureLod(hazeDepth,q,0.).rgb*hazePhase(dot(d,sun));
}
vec3 reach(vec3 d,float s){
  vec3 q=depthUV(d,s);
  return textureLod(reachMap,texel(vec2((q.z*32.-.5)/31.,(q.y*96.-.5)/95.),vec2(64.,96.)),0.).rgb;
}
uniform vec3 nightMean;             // light of the moonless sky itself
vec3 skyMean(){return texelFetch(ambientMap,ivec2(0),0).rgb+nightMean;}
vec3 seaMean(){return texelFetch(ambientMap,ivec2(1,0),0).rgb+.06*nightMean;}
// Repeatable noise. Every lattice wraps, so the textures tile.
uvec3 pcg(uvec3 v){
  v=v*1664525u+1013904223u;
  v.x+=v.y*v.z;v.y+=v.z*v.x;v.z+=v.x*v.y;
  v^=v>>16u;
  v.x+=v.y*v.z;v.y+=v.z*v.x;v.z+=v.x*v.y;
  return v;
}
vec3 hash(ivec3 p,int wrap){
  p=((p%wrap)+wrap)%wrap;
  return vec3(pcg(uvec3(p)+uvec3(wrap*17,wrap*3,7)))/4294967295.;
}
float gradientNoise(vec3 p,int wrap){
  ivec3 i=ivec3(floor(p));vec3 f=fract(p),u=f*f*f*(f*(f*6.-15.)+10.);
  float s=0.;
  for(int k=0;k<8;k++){
    ivec3 c=ivec3(k&1,(k>>1)&1,k>>2);
    vec3 w=mix(1.-u,u,vec3(c));
    s+=w.x*w.y*w.z*dot(normalize(hash(i+c,wrap)*2.-1.+1e-4),f-vec3(c));
  }
  return s;
}
// Distance to the nearest of scattered points, 1 at a point and 0 far away.
float cellNoise(vec3 p,int wrap){
  ivec3 i=ivec3(floor(p));vec3 f=fract(p);
  float d=9.;
  for(int x=-1;x<=1;x++)for(int y=-1;y<=1;y++)for(int z=-1;z<=1;z++){
    ivec3 c=ivec3(x,y,z);
    vec3 r=vec3(c)+hash(i+c,wrap)-f;
    d=min(d,dot(r,r));
  }
  return 1.-min(1.,sqrt(d));
}
