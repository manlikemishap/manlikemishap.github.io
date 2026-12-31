uniform sampler2D seed;
uniform float seedTime; // seconds into the present epoch
uniform int epoch;
out vec4 frag;
vec2 wave(ivec2 st){
  vec4 s=texelFetch(seed,st,0);
  float a=s.z*seedTime+turnedBy(s.w,epoch);
  return mat2(cos(a),-sin(a),sin(a),cos(a))*s.xy;
}
void main(){
  ivec2 cell=ivec2(gl_FragCoord.xy), index=cell%N;
  // The seed has fixed slots so phases are independent of the active
  // bands. Close the gap before the FFT when only the cross sea is on.
  if(cell.y>=3*N && capillaryStrength==0.)cell.y+=N;
  ivec2 k=(index+N/2)%N-N/2;
  vec2 d=vec2(k)/max(1.,length(vec2(k)));
  vec2 h=.5*(wave(cell)+wave((N-index)%N+cell-index)*vec2(1,-1));
  if(cell.y>=4*N){
    // Transform height + i |k| height and the two negative derivatives.
    // Analytic slopes retain the short end of this longer wavelength band.
    float w=2.*PI*length(vec2(k))/trainTile;
    frag=vec4(h+w*vec2(-h.y,h.x),w*vec2(d.x*h.y+d.y*h.x,-d.x*h.x+d.y*h.y));
    return;
  }
  // Pack the horizontal Gerstner displacements into a single complex FFT.
  frag=vec4(h,vec2(-d.x*h.y-d.y*h.x,d.x*h.x-d.y*h.y));
}
