// Inverse camera depth is linear in the depth attachment. Convert to
// signed blur in pixels. Infinity maps to zero inverse depth. Positive
// values are in front of the plane of focus.
uniform sampler2D sceneDepth;
uniform float focusInv,pupil;
in vec2 uv;
out float radius;
float defocus(vec2 p){
  float invZ=10.*(1.-textureLod(sceneDepth,p,0.).r);
  return clamp((invZ-focusInv)*pupil,-8.,8.)*size.y/540.;
}
void main(){
  float c=defocus(uv);
  // MSAA resolves one depth sample while the color may cover only part
  // of a pixel. Include that coverage at blurred foreground boundaries.
  float nearEdge=c;
  for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){
    nearEdge=max(nearEdge,defocus(uv+vec2(x,y)/size));
  }
  radius=mix(c,nearEdge,smoothstep(.75,1.75,nearEdge));
}
