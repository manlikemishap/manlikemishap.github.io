// Which triangle of the sea each pixel shows. Most triangles cover only a few pixels, and a
// GPU shades whole 2x2 blocks for each one, so shading while drawing them would run
// water.glsl several times per pixel. Draw only their numbers here and shade once after.
// One strip per row of the mesh, two triangles per cell.
#ifdef SEA_VERTEX
uniform sampler2DArray corners;
uniform ivec2 grid;
flat out uint number;
#ifdef OPEN_HULL
out vec3 local;
#endif
void main(){
  ivec2 at=ivec2(gl_VertexID>>1,gl_InstanceID+(gl_VertexID&1));
  vec3 v=texelFetch(corners,ivec3(at,0),0).xyz;
  gl_Position=projectView(v);
#ifdef OPEN_HULL
  local=skiffLocal(v);
#endif
  // LEADING is the place of the flat vertex in each triangle: 0 the first, 2 the last.
  number=uint(gl_InstanceID*2*grid.x+gl_VertexID-LEADING+1);
}
#else
flat in uint number;
out uvec4 frag;
#ifdef OPEN_HULL
in vec3 local;
// Cut through the thickness of the flared side. A constant breadth
// leaves a sliver of sea inside the liner when the boat rolls.
bool inSkiff(){
  if(abs(local.x)>.91||local.y<-.06||abs(local.z)>=-texelFetch(skiffShape,ivec2(0),0).x)return false;
  vec3 shape=skiffAt(local.z);
  float h=local.y-shape.y;
  float width=shape.x*(.83+.102*smoothstep(.02,.34,h));
  return h>.02&&abs(local.x)<width;
}
#endif
void main(){
#ifdef OPEN_HULL
  if(inSkiff())discard;
#endif
  frag=uvec4(number);
}
#endif
