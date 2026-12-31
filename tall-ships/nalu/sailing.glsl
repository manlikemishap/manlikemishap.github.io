layout(location=0) in vec3 position;
layout(location=1) in vec3 normal;
layout(location=2) in vec4 material;
layout(location=3) in float radius; // of a tube, or 0
out vec3 pWorld;
out vec3 normalWorld;
out vec4 pigment;
out vec3 local;
out float cover; // how much of its drawn width a thin tube really fills
uniform float mirrorBoat;
vec3 orient(vec3 p,float trim,float list){
  p.xy=turn(list)*p.xy;
  p.yz=turn(trim)*p.yz;
  p.xz=turn(yacht.z)*p.xz;
  return p;
}
void main(){
  vec4 motion=texelFetch(hullPose,ivec2(0,0),0);
  float heave=motion.x,trim=motion.y,list=motion.z;
  vec3 p=position,n=normal;
  pigment=material;
  if(pigment.w>=16.){
    pigment.w-=16.;
    mat2 steering=turn(clamp(-.5*motion.w,-.46,.46));
    vec2 pivot=vec2(0.,-3.67);
    p.xz=pivot+steering*(p.xz-pivot);
    n.xz=steering*n.xz;
  }
  if(material.w==2.){
    float flap=.022*sin(p.y*4.1-clock*4.6+p.z)*sin(clock*1.4+p.y);
    p.x+=flap*smoothstep(.3,1.5,abs(p.z-.7));
  }
  local=p;
  cover=1.;

  pWorld=orient(p,trim,list)+vec3(yacht.x,heave,yacht.y);
  normalWorld=orient(n,trim,list);
  vec3 pos=pWorld;
  if(mirrorBoat>1.5){gl_Position=vec4(solarProject(pWorld),1.);return;}
  if(mirrorBoat>.5)pos.y=-pos.y;
  pos-=vec3(boat.x,height,boat.y);
  gl_Position=projectView(pos);
  if(radius>0.&&mirrorBoat<.5){
    // A wire thinner than a pixel would show as dashes. Draw it a pixel wide and let as much
    // of the picture behind it through as it is too wide.
    float needed=.6*gl_Position.w*540./(focal*size.y);
    if(needed>radius){
      cover=radius/needed;
      gl_Position=projectView(pos-normalWorld*(needed-radius)); // The normals of tubes point inward.
    }
  }
}
