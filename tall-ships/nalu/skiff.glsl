uniform sampler2D skiffShape;
vec3 skiffLocal(vec3 v){
  // Invert sailing.glsl, including the roll and trim on the crossing.
  vec3 motion=texelFetch(hullPose,ivec2(0,0),0).xyz;
  vec3 local=v+vec3(boat.x-yacht.x,height-motion.x,boat.y-yacht.y);
  local.xz=turn(-yacht.z)*local.xz;
  local.yz=turn(-motion.y)*local.yz;
  local.xy=turn(-motion.z)*local.xy;
  return local;
}
// Half breadth, chine height and gunwale height at this point along
// the loft. The stations are spaced by cosine, the panels are straight.
vec3 skiffAt(float z){
  int last=textureSize(skiffShape,0).x-1;
  float bow=texelFetch(skiffShape,ivec2(last,0),0).x;
  float u=acos(clamp(-z/bow,-1.,1.))/PI;
  int i=min(int(u*float(last)),last-1);
  vec4 a=texelFetch(skiffShape,ivec2(i,0),0),b=texelFetch(skiffShape,ivec2(i+1,0),0);
  return mix(a.yzw,b.yzw,sat((z-a.x)/(b.x-a.x)));
}
