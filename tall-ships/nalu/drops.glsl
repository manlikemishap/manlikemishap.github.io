in vec2 disc;
flat in vec4 mist;
layout(location=0) out vec4 frag;
#ifdef GEOMETRY
layout(location=1) out vec4 relief;
#endif
void main(){
  // Soft coverage of a cluster of droplets. Preserve the water and hull depth.
  frag=vec4(mist.rgb,mist.a*sq(max(0.,1.-dot(disc,disc))));
#ifdef GEOMETRY
  relief=vec4(0.);
#endif
}
