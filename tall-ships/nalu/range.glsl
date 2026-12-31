// WebGL does not expose a depth texture to readPixels. Copy one sample
// losslessly into RGB8 when the user picks a focus point.
uniform sampler2D sceneDepth;
uniform vec2 pickUV;
out vec4 frag;
void main(){
  float d=floor((1.-textureLod(sceneDepth,pickUV,0.).r)*16777215.+.5);
  frag=vec4(floor(d/65536.),mod(floor(d/256.),256.),mod(d,256.),255.)/255.;
}
