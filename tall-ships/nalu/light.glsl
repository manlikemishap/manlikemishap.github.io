// Covers the picture, and reads the light that is the same for all of it.
flat out vec3 frameSun,frameSea,frameLevel[LEVELS];
void main(){
  frameSun=simSun();
  frameSea=seaLight();
  for(int i=0;i<LEVELS;i++)frameLevel[i]=simCamera(texelFetch(simLight,ivec2(3+i,0),0).rgb);
  gl_Position=vec4(vec2((gl_VertexID<<1)&2,gl_VertexID&2)*2.-1.,0.,1.);
}
