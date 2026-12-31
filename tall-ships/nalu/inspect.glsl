// Additional output only in the guide. Geometry and shading share the usual pass.
layout(location=1) out vec4 probe;
uniform int fieldView;
uniform float splitAt, heightRange;
uniform bool rawSlopes,throughLens;

// Unpolarized Fresnel reflectance for a smooth air / water boundary.
// This is a reference quantity, not the renderer's empirical color weight.
float boundaryFresnel(float mu){
  const float eta=1.333;
  float t=sqrt(1.-(1.-mu*mu)/(eta*eta));
  float s=(mu-eta*t)/(mu+eta*t);
  float p=(eta*mu-t)/(eta*mu+t);
  return .5*(s*s+p*p);
}
vec3 scaleColor(float u){
  vec3 dark=vec3(.025,.103,.202), mid=vec3(.081,.56,.6), light=vec3(1.,.936,.68);
  return mix(mix(dark,mid,sat(2.*u)),light,sat(2.*u-1.));
}
void inspectWater(inout vec4 color,float elevation,float gradient,float mu,float convergence,float footprint,float weight){
  float tilt=degrees(atan(gradient));
  float fresnel=boundaryFresnel(sat(mu));
  float level=dot(clamp(color.rgb,0.,1.),vec3(.2126,.7152,.0722));
  probe=vec4(elevation,tilt,level,fieldView==3?convergence:fieldView==5?footprint:fieldView==6?weight:fresnel);
  // The lens reads the sun's highlights from this channel.
  if(throughLens)return;
  // The opaque guide has a free channel for the incidence angle plot.
  color.a=sat(mu);
  if(fieldView==0||gl_FragCoord.x/size.x<splitAt)return;
  float u=.5+.5*elevation/heightRange;
  if(fieldView==2)u=tilt/20.;
  if(fieldView==3)u=.5+convergence;
  if(fieldView==4)u=fresnel;
  if(fieldView==5)u=log2(max(1.e-6,footprint)*1000.)/log2(1000.);
  if(fieldView==6)u=weight;
  color.rgb=scaleColor(u);
}
