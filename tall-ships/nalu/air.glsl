in vec2 uv;
layout(location=0) out vec4 frag;
#ifdef GEOMETRY
layout(location=1) out vec4 relief;
#endif
uniform sampler2D simScene;
void main(){
#ifdef GEOMETRY
  relief=vec4(0.);
#endif
  vec3 light=simCamera(textureLod(simScene,uv,0.).rgb);
  frag=vec4(encode(light),clamp(dot(light,LUMA)-1.5,0.,60.));
}
