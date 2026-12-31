uniform vec4 yacht;
uniform vec4 waterline; // half beam, length, draft, propeller z (zero for none)
uniform vec4 pressure;  // bow and stern centres, then their half breadths
uniform sampler2D hullMirror,bowState,hullPose,yachtDepth;
uniform float foam,wakeWidth,wakeHeight,wakeTurbulence,heel,immersion,breaking;
// Four pressure stations on each side of the waterline.
vec2 stationAt(int side,int station){
  if(motorBoat)
    return vec2(vec4(.61,.69,.58,.46)[station]*(side==0?-1.:1.),vec4(-2.8,-.9,.85,1.75)[station]);
  float x=vec4(.61,.98,.49,.395)[station]*(side==0?-1.:1.);
  return vec2(x,vec4(-2.43,0.,2.32,3.02)[station]);
}
// The same sun projection and irradiance drive the hull and entrained air.
vec3 solarProject(vec3 pos){
  vec3 right=vec3(cos(sunX),0.,-sin(sunX));
  vec3 up=cross(sun(),right);
  vec3 p=pos-vec3(yacht.x,motorBoat?.35:4.1,yacht.y);
  if(motorBoat)return vec3(dot(p,right),dot(p,up),-dot(p,sun()))/4.9;
  return vec3(dot(p,right)/6.,dot(p,up)/8.8,-dot(p,sun())/11.);
}
float sailLight(vec3 pos,float incidence){
  vec3 s=.5+.5*solarProject(pos);
  if(!boatEnabled||any(greaterThan(abs(s-.5),vec3(.498))))return 1.;
  float z=s.z-(.00063+.0012*(1.-abs(incidence)));
  float sum=0.;
  for(int i=-1;i<=1;i++)for(int j=-1;j<=1;j++){
    float d=textureLod(yachtDepth,s.xy+vec2(i,j)/1024.,0.).r;
    sum+=smoothstep(-.0005,.0005,d-z);
  }
  // Woven sails transmit a little light.
  return mix(.07,1.,sum/9.);
}
vec3 skyIrradiance(){
  // The sky itself, averaged over wide parts of it.
  vec3 all=.4*skyLight(sunX+PI,.95,8.)+.3*skyLight(sunX+1.6,.5,8.)+.3*skyLight(sunX-1.6,.5,8.);
  return 1.25*pow(encode(all),vec3(2.2));
}
vec3 directLight(){
  return sunShown();
}
uniform sampler2DArray wakeMap;
uniform vec3 wakeGrid,fineGrid; // world centre and span in metres
vec2 wakeUV(vec2 pos){return (pos-wakeGrid.xy)/wakeGrid.z+.5;}
vec4 wakeSample(vec2 uv,float footprint,float layer,bool fine){
  vec2 atlas=vec2(textureSize(wakeMap,0).xy);
  float side=fine?atlas.x-atlas.y:atlas.y;
  // Keep the filter inside this square, including at coarse mip levels.
  float width=clamp(footprint*side,1.,atlas.x-atlas.y);
  vec2 p=clamp(uv*side,vec2(width),vec2(side-width));
  if(fine)p.x+=atlas.y;
  return textureLod(wakeMap,vec3(p/atlas,layer),log2(width));
}
vec4 wakeField(vec2 pos,float cell,float layer){
  vec2 local=(pos-fineGrid.xy)/fineGrid.z;
  float fine=(1.-smoothstep(.28,.45,length(local)))*(1.-smoothstep(.22,.5,cell));
  vec4 detail=vec4(0.);
  if(fine>0.){
    detail=wakeSample(local+.5,cell/fineGrid.z,layer,true);
    if(fine==1.)return detail;
  }
  vec2 uv=wakeUV(pos);
  float edge=max(abs(uv.x-.5),abs(uv.y-.5));
  if(edge>=.494)return vec4(0.);
  vec4 wide=(1.-smoothstep(.45,.494,edge))*wakeSample(uv,cell/wakeGrid.z,layer,false);
  return mix(wide,detail,fine);
}
// Analytic value-noise gradient. Each octave has a fixed size in metres,
// independent of camera distance, mesh density or orientation of the hull.
vec3 lumps(vec2 pos,float frequency,float angle,vec2 driftRate,float footprint){
  mat2 r=turn(angle);
  vec2 p=r*pos*frequency+driftRate*clock;
  ivec2 i=ivec2(floor(p));
  vec2 f=fract(p),s=f*f*(3.-2.*f);
  float a=texelFetch(noiseMap,i&255,0).x;
  float b=texelFetch(noiseMap,(i+ivec2(1,0))&255,0).x;
  float c=texelFetch(noiseMap,(i+ivec2(0,1))&255,0).x;
  float d=texelFetch(noiseMap,(i+ivec2(1,1))&255,0).x;
  vec2 gradient=6.*f*(1.-f)*vec2(mix(b-a,d-c,s.y),mix(c-a,d-b,s.x));
  float value=mix(mix(a,b,s.x),mix(c,d,s.x),s.y)-.5;
  return vec3(-transpose(r)*gradient,value)*(1.-smoothstep(.2,.72,footprint*frequency));
}

// The mesh, camera and normal read the same choppy water between the
// wake texels. Retain sub-cell slopes as the mesh recedes.
vec4 wakeSurface(vec2 pos,float cell){
  vec4 wave=wakeField(pos,cell,0.);
  if(wave.w>.001&&cell<.15&&wakeTurbulence>0.){
    float lift=wakeHeight*wakeTurbulence*(1.-exp(-wave.w));
    vec2 flow=.13*vec2(noise(1.25*pos+.36*clock),noise(turn(-.78)*pos*1.74-.51*clock));
    vec3 a=lumps(pos+flow,5.8,.4,vec2(.81,-.73),cell);
    vec3 b=lumps(pos+flow,11.5,-.61,vec2(-1.13,1.37),cell);
    wave.x+=lift*(.067*a.z+.029*b.z);
    wave.yz+=lift*(.067*5.8*a.xy+.029*11.5*b.xy);
  }
  return wave;
}
