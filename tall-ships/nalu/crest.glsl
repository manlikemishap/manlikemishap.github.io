// Bound harmonics in the local frame of a wave group. The imaginary
// (orbital) displacement is the quadrature component of each progressive
// wave. H² - D·D gives the second harmonic without advancing a second
// clock, so it stays locked to the crest even in crossing seas.
uniform sampler2D inputMap;
uniform float crestFocus,rippleFocus,swellSharp;
uniform vec3 crestScale;
out vec4 frag;
vec2 orbital(ivec2 p,int c){
  return texelFetch(inputMap,(p+N)%N+ivec2(0,c*N),0).zw;
}
void main(){
  ivec2 st=ivec2(gl_FragCoord.xy),p=st%N;
  int c=st.y/N;
  frag=texelFetch(inputMap,st,0);
  // Wind waves, the short gravity waves in the ripple band and swells
  // develop bound crests. Capillaries stay linear.
  float strength=c==0?crestFocus:c==1?rippleFocus:c==2?swellSharp:0.;
  if(strength<=0.)return;
  float scale=crestScale[c];
  ivec2 dx=ivec2(1,0),dz=dx.yx;
  float r=.5*float(N)/tiles[c];
  vec2 u=(orbital(p+dx,c)-orbital(p-dx,c))*r;
  vec2 v=(orbital(p+dz,c)-orbital(p-dz,c))*r;
  // Strongest compressive strain, even if expansion on the second
  // axis would cancel it in the divergence. Limit growth at a fold.
  float compression=.5*(length(vec2(u.x-v.y,u.y+v.x))-u.x-v.y);
  float h=frag.x;
  vec2 d=frag.zw;
  float power=h*h+dot(d,d);
  float envelope=sqrt(2.*sq(scale)+.42*power);
  float squeeze=smoothstep(.005,.19,compression);
  float bound=(h*h-dot(d,d))/envelope;
  frag.x+=strength*(.27*bound+.23*squeeze*max(0.,h)-.041*scale);
  frag.zw*=1.+strength*(.31*h/envelope+.14*squeeze)*(1.-smoothstep(.18,.38,compression));
}
