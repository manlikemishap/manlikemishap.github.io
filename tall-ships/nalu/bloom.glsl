// Light far brighter than the picture can show spreads in every lens and eye. Take that
// light out, halve the picture again and again, and add the sizes up on the way back:
// each octave of width gets a little less energy than the last, as in the glare of a real lens.
in vec2 uv;
out vec4 frag;
uniform sampler2D source,wider;
uniform int step_;
void main(){
  vec2 t=1./vec2(textureSize(source,0));
  if(step_==2){ // up: this size, and all wider ones smoothed
    vec2 w=1./vec2(textureSize(wider,0));
    float s=0.;
    for(int x=-1;x<=1;x++)for(int y=-1;y<=1;y++)
      s+=float((2-abs(x))*(2-abs(y)))/16.*textureLod(wider,uv+vec2(x,y)*w,0.).r;
    frag=vec4(textureLod(source,uv,0.).r+.72*s,0.,0.,1.);
    return;
  }
  float s=0.;
  for(int x=-1;x<=1;x++)for(int y=-1;y<=1;y++){
    vec2 p=uv+vec2(x,y)*t*(step_==0?.75:1.);
    float k=float((2-abs(x))*(2-abs(y)))/16.;
    s+=k*(step_==0?max(0.,textureLod(source,p,0.).a):textureLod(source,p,0.).r);
  }
  frag=vec4(s,0.,0.,1.);
}
