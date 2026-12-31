// How far the waves carry the point of the sea that rests at `pos`, seen from `range` metres,
// without anything finer than exp2(lod) texels of a one-metre tile.
uniform float swellSharp,peak;
vec3 heave(vec2 pos,float range,float cell,float lod){
  vec2 world=seaCoords(pos+boat),swellPos=swellCoords(pos+boat);
  vec4 windSea=windField(dispMap0,world,lod-log2(tiles.x),untile(world,range));
  // Where the mesh is coarser than the waves, its corners would pick crests at random and
  // draw chevrons on the sea. The shading carries those waves instead.
  if(loosen>0.)windSea*=1.-smoothstep(8.,32.,height)*smoothstep(.3,.9,cell/max(peak,.5));
  vec3 offset=windSea.xyz;
  mat2 rot=turn(.49);
  vec2 capillary=world-advection*windSea.xz;
  vec3 ripple=textureLod(dispMap1,transpose(rot)*capillary/tiles.y,lod-log2(tiles.y)).xyz;
  ripple*=shortAmplitude(windSea.w);
  ripple.xz=rot*ripple.xz;
  offset+=ripple;
  vec3 swell=textureLod(dispLong,swellPos/tiles.z,lod-log2(tiles.z)).xyz;
  Untiled apart=scatter(swellPos,tiles.z,aloft(range,tiles.z),.22*loosen);
  if(apart.near<1.){
    swell*=apart.near;
    for(int i=0;i<3;i++){
      vec3 part=textureLod(dispLong,copyAt(apart,i,swellPos,tiles.z)/tiles.z,lod-log2(tiles.z)).xyz;
      part.xz=transpose(apart.turned[i])*part.xz;
      swell+=apart.weight[i]*part;
    }
  }
  offset.y+=swell.y;
  if(hasTrain){
    vec2 q=trainCoords(pos+boat);
    Untiled other=scatter(q,trainTile,aloft(range,trainTile),.3*loosen);
    offset.y+=other.near*textureLod(trainMap,q/trainTile,lod-log2(trainTile)).x;
    if(other.near<1.)for(int i=0;i<3;i++)
      offset.y+=other.weight[i]*textureLod(trainMap,copyAt(other,i,q,trainTile)/trainTile,lod-log2(trainTile)).x;
  }
  if(capillaryStrength>0.){
    mat2 microRot=turn(-.92);
    vec2 shortPos=transpose(microRot)*(capillary-fineDrift*ripple.xz);
    vec3 fine=textureLod(dispMicro,shortPos/microTile,lod-log2(microTile)).xyz;
    fine.xz=microRot*fine.xz;
    offset+=fine*shortAmplitude(windSea.w);
  }
  offset.xz=turn(-.274)*offset.xz+swellSharp*(turn(swellAngle)*swell.xz);
  return offset;
}
