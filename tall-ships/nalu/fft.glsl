// Stockham inverse transform. Each N-row block holds an independent wave band.
uniform sampler2D inputMap;
uniform int stride;
uniform bool vertical;
out vec4 frag;
void main(){
  ivec2 st=ivec2(gl_FragCoord.xy);
  int i=vertical?st.y%N:st.x;
  int j=i%stride;
  int k=i/stride*(stride/2) + j%(stride/2);
  ivec2 ax=vertical?ivec2(0,1):ivec2(1,0);
  vec4 a=texelFetch(inputMap,st+ax*(k-i),0);
  vec4 b=texelFetch(inputMap,st+ax*(k+N/2-i),0);
  float angle=6.283185307*float(j)/float(stride);
  frag=a+cos(angle)*b+sin(angle)*b.yxwz*vec4(-1,1,-1,1);
}
