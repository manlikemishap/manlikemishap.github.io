// Spread the 1536 components across groups of fragments. Summing all
// of them in each of just 8 rows leaves most of a wide GPU idle.
out vec4 frag;
#ifdef REDUCE
uniform sampler2D partial;
void main(){
  ivec2 cell=ivec2(gl_FragCoord.xy);
  float total=0.;
  for(int y=cell.y;y<textureSize(partial,0).y;y+=8)
    total+=texelFetch(partial,ivec2(cell.x,y),0).r;
  frag=vec4(total,0.,0.,1.);
}
#else
uniform sampler2D voyage,frequencies;
uniform int groupSize,historyEpoch;
uniform float historyRate,historyTime; // of the newest sample, seconds into its epoch
void main(){
  int i=int(gl_FragCoord.x), row=int(gl_FragCoord.y);
  int first=(row/8)*groupSize;
  row%=8;
  vec4 hull=texelFetch(voyage,ivec2(i,0),0);
  // Stern, midships, forward and both faces of the stem.
  vec2 xz=hull.xy+turn(hull.z)*stationAt(row%2,row/2);
  vec2 wind=seaCoords(xz),swell=swellCoords(xz);
  float t=historyTime-float(i)/historyRate;
  float h=0.;
  for(int j=first;j<first+groupSize;j++){
    vec4 mode=texelFetch(frequencies,ivec2(j,0),0);
    vec3 info=texelFetch(frequencies,ivec2(j,1),0).xyz;
    float amp=info.x;
    vec2 p=mix(wind,swell,info.y);
    h+=amp*cos(dot(mode.xy,p)-mode.z*t-turnedBy(info.z,historyEpoch)+mode.w);
  }
  frag=vec4(h,0,0,1);
}
#endif
