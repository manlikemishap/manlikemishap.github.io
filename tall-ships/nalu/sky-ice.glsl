// Cirrus grown the way it forms. Small cells high up shed ice crystals. The
// crystals sink through air that moves at a different speed, so each cell
// leaves a trail along the wind shear that thins as the ice evaporates.
in vec2 uv;
uniform float iceBend,iceTrail;
#ifdef FLOW
// Direction of the shear: a steady wind bent by broad, slow eddies.
out vec4 frag;
float swirl(vec2 p,float z){
  return gradientNoise(vec3(p*3.,z),3)+.55*gradientNoise(vec3(p*6.,z),6)+.3*gradientNoise(vec3(p*13.,z),13)+.12*gradientNoise(vec3(p*29.,z),29);
}
void main(){frag=vec4(swirl(uv,.21),swirl(uv,.63),0.,1.);}
#endif
#ifdef SEED
out vec4 frag;
float cover(vec2 p,int f,float z){
  return gradientNoise(vec3(p*float(f),z),f)+.6*gradientNoise(vec3(p*float(f*2),z),f*2)+.36*gradientNoise(vec3(p*float(f*4),z),f*4)+.2*gradientNoise(vec3(p*float(f*8),z),f*8);
}
void main(){
  // Cells gather in families; within one, a few shed far more ice than the rest.
  vec3 speck=hash(ivec3(gl_FragCoord.xy,3),2048);
  float lump=gradientNoise(vec3(uv*110.,.4),110)+.8*gradientNoise(vec3(uv*290.,.7),290);
  float a=smoothstep(-.12,.75,cover(uv,5,.11)+.42*lump);
  float b=smoothstep(-.05,.8,cover(uv,9,.47)-.42*lump);
  frag=vec4(a*pow(speck.x,7.)*3.,b*pow(speck.y,7.)*3.,a*.6,1.);
}
#endif
#ifdef GROW
uniform sampler2D seedMap,flowMap;
out vec4 frag;
// Walk from a point back up its trail and add the ice that fell from each cell passed.
float trail(vec2 p,float side,float len,bool first){
  float s=0.,n=0.;
  float jitter=hash(ivec3(gl_FragCoord.xy,11),2048).y-.5;
  const int N=128;
  for(int i=0;i<N;i++){
    float x=(float(i)+.5+jitter)/float(N);
    vec4 f=textureLod(flowMap,p,0.);
    float a=iceBend*(first?f.x:f.y)*3.2+side;
    p-=vec2(sin(a),cos(a))*len/float(N);
    // A cell's head is dense and its tail fades and spreads.
    float w=exp(-2.2*x)*(1.-exp(-14.*x));
    vec4 v=textureLod(seedMap,p,.2+1.3*x);
    s+=w*(first?v.r:v.g);n+=w;
  }
  return s/n;
}
void main(){
  float veil=gradientNoise(vec3(uv*4.,.9),4)+.55*gradientNoise(vec3(uv*9.,.9),9)+.3*gradientNoise(vec3(uv*19.,.9),19)+.17*gradientNoise(vec3(uv*41.,.9),41);
  // Threads average to about .3 where cells are plentiful.
  frag=vec4(4.5*trail(uv,0.,iceTrail,true),5.*trail(uv,.5,iceTrail*.55,false),sat(.5+veil),textureLod(seedMap,uv,3.).b);
}
#endif
