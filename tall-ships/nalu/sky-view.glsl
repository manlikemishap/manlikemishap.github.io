// The camera: film position to ray and back. In a dome view the frame is the
// whole upper hemisphere instead, compass across and elevation up.
uniform vec2 aspect;               // half the film's width and height, in focal lengths
uniform vec4 pose;                 // pitch, roll, heading, horizon offset in focal lengths
uniform float dome;
// Normal at the camera in the survey's east/up/north frame. Only the
// atmospheric tables want a zenith angle relative to this moving vertical.
uniform vec3 zenith;
vec3 airRay(vec3 d){
  float y=clamp(dot(d,zenith),-1.,1.);
  d.xz*=sqrt(max(0.,1.-y*y)/max(dot(d.xz,d.xz),1.e-12));
  d.y=y;
  return d;
}
vec3 domeRay(vec2 u){
  float a=(u.x-.5)*2.*PI,e=u.y*u.y*.5*PI;
  return vec3(sin(a)*cos(e),sin(e),cos(a)*cos(e));
}
vec2 domeUV(vec3 d){
  return vec2(.5+atan(d.x,d.z)/(2.*PI),sqrt(clamp(asin(clamp(d.y,-1.,1.))/(.5*PI),0.,1.)));
}
vec3 viewRay(vec2 u){
  if(dome>.5)return domeRay(u);
  vec2 p=(u*2.-1.)*aspect;
  vec2 yz=turn(pose.x)*vec2(p.y+pose.w+pose.y*p.x,1.);
  vec2 xz=turn(pose.z)*vec2(p.x,yz.y);
  return normalize(vec3(xz.x,yz.x,xz.y));
}
// v[0] is an earlier pose, v[1].xy its film size.
vec2 pastUV(vec3 d,vec4 v[2]){
  vec2 c=turn(-v[0].z)*d.xz;
  vec2 yz=turn(-v[0].x)*vec2(d.y,c.y);
  if(yz.y<=0.)return vec2(-1.);
  vec2 p=vec2(c.x,yz.x)/yz.y;
  p.y-=v[0].w+v[0].y*p.x;
  return .5+.5*p/v[1].xy;
}
