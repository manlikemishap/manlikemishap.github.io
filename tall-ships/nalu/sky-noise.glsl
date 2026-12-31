// Tileable noise the clouds are built from, made once at start.
in vec2 uv;
out vec4 frag;
#ifdef VOLUME
uniform float slice;
// Alligator noise: the tallest of the bumps that overlap a point, less the second
// tallest. It is high in the middle of each bubble and zero along every crease.
float alligator(vec3 p,int wrap){
  ivec3 i=ivec3(floor(p));vec3 f=fract(p);
  float a=0.,b=0.;
  for(int x=-1;x<=1;x++)for(int y=-1;y<=1;y++)for(int z=-1;z<=1;z++){
    ivec3 c=ivec3(x,y,z);
    float d=length(vec3(c)+hash(i+c,wrap)-f);
    if(d>=1.)continue;
    float v=(.55+.45*hash(i+c+ivec3(0,0,wrap*3+1),wrap*7).x)*smoothstep(1.,0.,d);
    if(v>a){b=a;a=v;}else b=max(b,v);
  }
  return a-b;
}
float bubbles(vec3 p,int f){return .60*alligator(p*float(f),f)+.27*alligator(p*float(f*2)+.5,f*2)+.13*alligator(p*float(f*4)+.25,f*4);}
// Swirl the point along the curl of a smooth field, so nothing piles up.
vec3 f_shift(){return vec3(1.37,2.71,.53);}
vec3 swirl(vec3 p,int f,float size){
  const float e=.02;
  vec3 q=p*float(f);
  float a=gradientNoise(q,f),b=gradientNoise(q+f_shift(),f);
  vec3 da=vec3(gradientNoise(q+vec3(e,0,0),f),gradientNoise(q+vec3(0,e,0),f),gradientNoise(q+vec3(0,0,e),f))-a;
  vec3 db=vec3(gradientNoise(q+f_shift()+vec3(e,0,0),f),gradientNoise(q+f_shift()+vec3(0,e,0),f),gradientNoise(q+f_shift()+vec3(0,0,e),f))-b;
  return p+size/float(f)*cross(da,db)/(e*e);
}
// r, g: webs, coarse and fine. b, a: billows, coarse and fine.
void main(){
  vec3 p=vec3(uv,(slice+.5)/SIZE);
  float r=bubbles(swirl(p,3,.55),4),g=bubbles(swirl(p,6,.55),9);
  frag=vec4(r,g,bubbles(p,4),bubbles(p,9))*2.5-.13; // spread to fill 0 to 1
}
#endif
#ifdef DRY
uniform sampler2D weather;
void main(){frag=texelFetch(weather,ivec2(gl_FragCoord.xy),0).rbbb;}
#endif
#ifdef WEATHER
// r: broad patches, g: convection cells, b: independent patches, a: small lumps.
float fbm(vec2 p,int f,float seed,float fall){
  float s=0.,a=1.,n=0.;
  for(int i=0;i<7;i++){s+=a*gradientNoise(vec3(p*float(f),seed),f);n+=a*a;a*=fall;f*=2;}
  return s/sqrt(n);
}
// Spread a bell-shaped value evenly over 0 to 1, so a threshold is a cover fraction.
float even(float x){return .5+.5*tanh(x*4.6);}
void main(){
  float f1=-9.;
  vec2 bend=vec2(fbm(uv,6,.37,.5),fbm(uv,6,.71,.5))*.045;
  float cells=.75*cellNoise(vec3((uv+bend)*24.,.5),24)+.25*cellNoise(vec3((uv+bend)*48.,.5),48);
  frag=vec4(even(fbm(uv,4,.13,.62)),sat((cells-.18)*1.35),even(fbm(uv,5,.57,.6)),even(fbm(uv,22,.29,.62)));
}
#endif
