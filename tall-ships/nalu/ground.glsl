// The height of the water right under the eye. Waves also move sideways, so look for the
// point of the sea that has been carried there.
out vec4 frag;
void main(){
  vec2 from=vec2(0.);
  vec3 to=vec3(0.);
  float lod=log2(.02*float(N));
  for(int i=0;i<5;i++){
    to=heave(from,0.,.04,lod);
    from=-to.xz;
  }
  if(boatEnabled)to.y+=wakeSurface(boat,.04).x;
  frag=vec4(to.y,0.,0.,1.);
}
