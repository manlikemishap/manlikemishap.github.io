uniform sampler2D inputMap;
uniform float chop,rippleChop,swellSharp;
uniform bool longOnly;
layout(location=0) out vec4 disp0;
layout(location=1) out vec4 disp1;
layout(location=2) out vec4 normal0;
layout(location=3) out vec4 normal1;
vec3 at(ivec2 p,int c){
  float shape=c==0?chop:c==1?rippleChop:1.;
  return texelFetch(inputMap,(p+N)%N+ivec2(0,c*N),0).zxw*vec3(shape,1,shape);
}
void field(int c,out vec4 disp,out vec4 slope){
  ivec2 p=ivec2(gl_FragCoord.xy);
  ivec2 x=ivec2(1,0),z=x.yx;
  float m=(c==3?microTile:tiles[c])/float(N);
  vec3 dx=(at(p+x,c)-at(p-x,c))*(.5/m);
  vec3 dz=(at(p+z,c)-at(p-z,c))*(.5/m);
  vec3 n=cross(dz+vec3(0,0,1),dx+vec3(1,0,0));
  // n.y is the area Jacobian of the horizontal displacement.
  // Positive compression concentrates the shorter waves near a crest.
  disp=vec4(at(p,c),1.-n.y);
  vec2 s=n.xz/max(.3,n.y);
  if(c==2){
    // The stored orbital displacement and its convergence are those of the
    // whole swell: they carry the wind sea and modulate the shorter waves.
    // The shape itself moves sideways only by the swell's sharpness.
    disp.w=-dx.x-dz.z;
    dx.xz*=swellSharp;
    dz.xz*=swellSharp;
    n=cross(dz+vec3(0,0,1),dx+vec3(1,0,0));
    s=n.xz/max(.3,n.y);
  }
  // Store the second moments in the plane of incidence and across it.
  // All cascades use the same axes when their variances are combined.
  float angle=c==0?0.:(c==1?.49:c==2?swellAngle+.274:-.92);
  vec2 component=turn(angle-.274-sunX)*s;
  slope=vec4(s,component*component);
}
void main(){
  if(longOnly){
    field(2,disp0,disp1);
    if(capillaryStrength>0.)field(3,normal0,normal1);
    return;
  }
  field(0,disp0,normal0);
  field(1,disp1,normal1);
}
