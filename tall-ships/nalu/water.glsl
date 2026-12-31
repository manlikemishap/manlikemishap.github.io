const float SPOT=60.;
uniform float resolutionScale,grazingSlope,lensBlur;
// What a pixel shows of the sea's mesh, from the triangle that sea.glsl found there.
uniform highp usampler2D triangles;
uniform sampler2DArray corners; // the two outputs of mesh.glsl
uniform ivec2 grid;
vec3 view,facet;             // from the eye, and the normal of the triangle
vec2 world,swellPos;
float meshCell;
vec4 restX,restY;            // change of world and swellPos to the next pixel across and up
bool locate(){
  // A pixel beside the water continues its neighbour's triangle, so that derivatives in
  // the 2x2 block hold up to the edge. main() discards it at the end.
  ivec2 p=ivec2(gl_FragCoord.xy),mate=p^1;
  uint n=texelFetch(triangles,p,0).r;
  bool wet=n>0u;
  if(!wet){
    n=texelFetch(triangles,ivec2(mate.x,p.y),0).r;
    if(n==0u)n=texelFetch(triangles,ivec2(p.x,mate.y),0).r;
    if(n==0u)n=texelFetch(triangles,mate,0).r;
    if(n==0u)discard;
  }
  int k=int(n)-1,row=k/(2*grid.x);
  k-=row*2*grid.x;
  ivec2 a=ivec2(k>>1,row+(k&1)),b=ivec2((k+1)>>1,row+((k+1)&1)),c=ivec2((k>>1)+1,a.y);
  vec4 A=texelFetch(corners,ivec3(a,0),0),B=texelFetch(corners,ivec3(b,0),0),C=texelFetch(corners,ivec3(c,0),0);
  vec4 ra=texelFetch(corners,ivec3(a,1),0),rb=texelFetch(corners,ivec3(b,1),0)-ra,rc=texelFetch(corners,ivec3(c,1),0)-ra;
  // Homogeneous edge functions with the pixel at the origin, where they lose no digits.
  vec4 pa=projectView(A.xyz),pb=projectView(B.xyz),pc=projectView(C.xyz);
  vec2 at=2.*gl_FragCoord.xy/size-1.,step_=2./size;
  mat3x2 q=mat3x2(pa.xy-at*pa.w,pb.xy-at*pb.w,pc.xy-at*pc.w);
  mat3x2 qx=mat3x2(q[0]-vec2(step_.x*pa.w,0.),q[1]-vec2(step_.x*pb.w,0.),q[2]-vec2(step_.x*pc.w,0.));
  mat3x2 qy=mat3x2(q[0]-vec2(0.,step_.y*pa.w),q[1]-vec2(0.,step_.y*pb.w),q[2]-vec2(0.,step_.y*pc.w));
#define CROSS(u,v) ((u).x*(v).y-(u).y*(v).x)
#define SHARE(m) (vec2(CROSS(m[2],m[0]),CROSS(m[0],m[1]))/(CROSS(m[1],m[2])+CROSS(m[2],m[0])+CROSS(m[0],m[1])))
  vec2 s=SHARE(q),sx=SHARE(qx)-s,sy=SHARE(qy)-s;
  vec3 ab=B.xyz-A.xyz,ac=C.xyz-A.xyz;
  view=A.xyz+s.x*ab+s.y*ac;
  meshCell=A.w+s.x*(B.w-A.w)+s.y*(C.w-A.w);
  vec4 r=ra+s.x*rb+s.y*rc;
  world=r.xy;swellPos=r.zw;
  restX=sx.x*rb+sx.y*rc;
  restY=sy.x*rb+sy.y*rc;
  facet=cross(ab,ac);
  return wet;
}
uniform float peak,wavelength,skim,clearance;
uniform float glint, softness, baseRoughness2;
uniform float strainGain,waveStrain;
uniform float debugView,debugRange;
uniform vec3 bodyColor,midTint,zenithTint,sunLight;
uniform float fogReach,lowGain,midGain;
layout(location=0) out vec4 frag;
#ifdef GEOMETRY
// Height above the mean sea, slope in world axes, and how much of the pixel is water.
layout(location=1) out vec4 relief;
#endif
uniform vec3 simBody; // the water body was measured under this much light
uniform vec3 lowTint;
uniform sampler2D waterLayer;
uniform vec2 shadowOrigin;
uniform float surfaceSpan;
uniform bool aboveClouds;
// Aerial mode composites the visible clouds later. Here the layer is
// sunlight arriving at the sea, registered to the moving weather frame.
float waveSun(){
  if(surfaceSpan<=0.)return 1.;
  vec2 at=turn(simTurn)*(view.xz+boat)*.001;
  vec2 st=(at-shadowOrigin)/surfaceSpan+.5;
  float visible=texture(waterLayer,st).r;
  return mix(visible,1.,smoothstep(.25,.37,length(view.xz)*.001/surfaceSpan));
}
vec3 bodyLight(){return bodyColor*clamp(simCamera(seaLight())*simBody,0.,8.);}
float bodyShade=1.; // light that enters this face of a wave, against a level sea
vec3 optical(vec3 v,vec3 n,vec2 variance,vec3 body,out float mirrored){ // variance along the line of sight, and across
  // Radiance of a patch of waves smaller than the pixel. The patch has a
  // mean slope and a Gaussian spread of slopes. Integrate over the spread
  // along the line of sight, where the reflected elevation changes fastest,
  // by five-point Gauss-Hermite quadrature. Each facet counts by the area
  // it shows the eye, mirrors the sky with the Fresnel reflectance of its
  // own angle of incidence, and transmits the rest from the water body.
  // The spread across the line of sight moves the reflection sideways in
  // the sky. Near the horizon the sky lookup averages that; looking down,
  // where sideways is as wide as ahead, three points across cover it.
  vec2 spread=sqrt(max(variance,vec2(0.)));
  float sigma=spread.x;
  vec2 ahead=normalize(v.xz+vec2(0.,1.e-6));
  vec2 slope=-n.xz/max(n.y,1.e-3);
  float blur=log2(max(3.,spread.y*800.));
  // The dome packs more texels per degree around the horizon. Average
  // over that wider footprint when a whole field of facets fits a pixel.
  blur+=1.48*smoothstep(35.,105.,length(view));
  vec3 sum=vec3(0.),sky0=vec3(0.);
  float total=0.;
  mirrored=0.;
  float steep=smoothstep(.35,.6,-v.y);
  int across=steep>0.?3:1;
  for(int j=0;j<across;j++)for(int k=0;k<5;k++){
    float x=k==0?0.:(k<3?1.3556262:2.8569700)*(k%2==1?1.:-1.);
    float weight=k==0?.5333333:k<3?.2220759:.0112574;
    vec2 s=slope+ahead*x*sigma;
    if(j>0)s+=vec2(-ahead.y,ahead.x)*(j==1?1.7320508:-1.7320508)*spread.y;
    weight*=j==0?1.-steep/3.:steep/6.;
    vec3 m=normalize(vec3(-s.x,1.,-s.y));
    float facing=-dot(v,m);
    if(facing<=0.)continue;
    // projected area of a facet over a unit of level sea
    weight*=facing/m.y;
    float F=.02+.98*pow(1.-facing,5.);
    vec3 r=reflect(v,m);
    // A ray reflected downward meets another wave near grazing incidence
    // and continues to the sky just above the horizon.
    float e=asin(clamp(r.y,.002,1.));
    // The sky model is measured near the horizon and extended above the
    // frame: its brightness at 7 degrees and its brightness and colour at
    // 20 degrees and at 52 degrees and above are free.
    vec3 mid=midGain*midTint;
    vec3 tint=e<.12?vec3(mix(1.,lowGain,e/.12)):e<.35?mix(vec3(lowGain),mid,(e-.12)/.23):mix(mid,zenithTint,min(1.,(e-.35)/.55));
    // The long lens resolves a narrow golden strip at 3 degrees.
    if(e<.12)tint=e<.054?mix(vec3(1.),lowTint,e/.054):mix(lowTint,vec3(lowGain),(e-.054)/.066);
    vec3 incident=tint*skyLight(az(r),e,blur);
#ifdef WATER_ENVIRONMENT
    // Occlude only the part of the sky seen in this particular facet.
    // The same Fresnel weight and unresolved slope distribution apply.
    incident=environmentLight(view+vec3(boat.x,height,boat.y),r,spread,incident);
#endif
    sky0+=weight*F*incident;
    sum+=weight*(F*incident+(1.-F)*body);
    total+=weight;
  }
  // Where a crest has folded over, the eye meets the surface from behind:
  // shade it as a steep face, which shows the water body.
  if(total<=0.)return mix(body,skyLight(az(v),.3,blur),.02);
  mirrored=dot(sky0,LUMA)/max(1.e-9,dot(sum,LUMA));
  return sum/total;
}
// Seen at a low angle, facets tilted away hide behind those tilted towards
// the eye. The mesh does this for the waves it carries. The rest are only
// slopes of the shading normal, drawn as if every facet showed: move them by
// the difference between the mean slope of all facets and of the visible ones.
// `missing` is the variance of those slopes along the line of sight.
vec3 visibleFacet(vec3 v,vec3 n,float missing){
  float s=sqrt(max(missing,1.e-8));
  vec2 ahead=normalize(v.xz+vec2(0.,1.e-6));
  // cosine to the mean surface: the mesh's own normal at this pixel
  vec3 g=normalize(facet);
  if(g.y<0.)g=-g;
  // Far off, single triangles are smaller than a pixel: take the sea as level there.
  if(loosen>0.)g=normalize(mix(g,vec3(0.,1.,0.),smoothstep(40.,100.,length(view))));
  float open=clamp(-dot(v,g)/max(g.y,.2),.004,2.);
  float q=open/s;
  float density=.39894228*exp(-.5*q*q);
  float cdf=1./(1.+exp(-1.7*q));
  float shift=s*cdf/(q*cdf+density);
  vec2 slope=n.xz/max(n.y,1.e-3)-ahead*shift;
  return normalize(vec3(slope.x,1.,slope.y));
}
vec3 sunNow(){return simSun();}
float masking(float cosine,float alpha2){
  return 2.*cosine/(cosine+sqrt(alpha2+(1.-alpha2)*cosine*cosine));
}
// Sunlight mirrored by the same facets: the sun's illuminance in the units
// of the sky map, spread over the slopes inside the pixel. Nothing here is
// fitted but the variance of waves too short for the transforms.
vec3 sunlit(vec3 v,vec3 n,vec2 variance){
  vec3 light=sun(),eye=-v;
  float nv=max(.02,dot(n,eye));
  if(sunH<=0.||dot(n,light)<=0.)return vec3(0.);
  vec3 h=normalize(light+eye);
  float c=dot(n,h);
  if(c<=0.)return vec3(0.);
  vec2 alpha=2.*max(variance,vec2(0.))+baseRoughness2+2.2e-5;
  vec2 delta=turn(-sunX)*(h.xz*n.y-n.xz*h.y);
  float tan2=max(0.,1.-c*c)/(c*c);
  vec2 axis2=delta*delta/max(dot(delta,delta),1.e-9);
  float D=exp(-tan2*dot(axis2,1./alpha))/(PI*sqrt(alpha.x*alpha.y)*c*c*c*c);
  float mean=.5*(alpha.x+alpha.y);
  float F=.02+.98*pow(1.-sat(dot(eye,h)),5.);
  return glint*sunNow()*D*F*masking(nv,mean)*masking(dot(n,light),mean)/(4.*nv);
}
// Slope means and second moments, integrated over a projected pixel.
// Each sample lies on the same world-space patch as the geometry.
vec4 filtered(sampler2D field,vec2 pos,vec2 span,float lod,float tile){
  float mip=lod-log2(tile);
  vec2 uv=pos/tile;
#ifdef WATER_GUIDE
  if(rawSlopes)return textureLod(field,uv,0.);
#endif
  vec4 center=textureLod(field,uv,mip);
  if(mip< -1.8)return center;
  vec2 d=.2*span/tile;
  vec4 inner=textureLod(field,uv-d,mip)+textureLod(field,uv+d,mip);
  vec4 outer=textureLod(field,uv-2.*d,mip)+textureLod(field,uv+2.*d,mip);
  vec4 mean=mix(center,.24*center+.22*inner+.16*outer,smoothstep(-1.8,-.1,mip));
  // At grazing angles the pixel covers a long, narrow strip of sea. Add
  // samples along that strip instead of blurring neighbouring crests across it.
  if(loosen>0. && mip>-.5){
    float aspect=length(span)*float(N)/exp2(lod);
    float narrow=smoothstep(3.6,6.,aspect)*smoothstep(-.5,.7,mip);
    if(narrow>0.){
      vec4 line=.19*center+.168*inner+.125*outer;
      line+=.078*(textureLod(field,uv-3.*d,mip)+textureLod(field,uv+3.*d,mip));
      line+=.034*(textureLod(field,uv-4.*d,mip)+textureLod(field,uv+4.*d,mip));
      mean=mix(mean,line,narrow);
    }
  }
  return mean;
}

// Second moments along two axes, after a turn, for waves with no preferred diagonal.
vec2 turnedMoment(vec2 m,mat2 r){
  float c2=2.*r[0][0]*r[0][0]-1.;
  return .5*(m.x+m.y)+.5*(m.x-m.y)*c2*vec2(1.,-1.);
}
// The same patch of sea from scattered copies: means add with their weights, variances
// with squared weights. `basis` leads to the axes that the second moments are kept in.
vec4 scattered(sampler2D field,vec4 own,Untiled u,vec2 at,vec2 span,float lod,float tile,mat2 basis){
  vec2 mean=u.near*own.xy,o=basis*own.xy;
  vec2 spread=u.near*u.near*(own.zw-o*o);
  for(int i=0;i<3;i++){
    vec4 part=filtered(field,copyAt(u,i,at,tile),u.turned[i]*span,lod,tile);
    vec2 p=basis*part.xy;
    mean+=u.weight[i]*(transpose(u.turned[i])*part.xy);
    spread+=u.weight[i]*u.weight[i]*turnedMoment(part.zw-p*p,u.turned[i]);
  }
  o=basis*mean;
  return vec4(mean,spread+o*o);
}

// The variance of slopes finer than `mip` around a point, from the same copies as the waves.
// Read from the plain tile it would draw the tile's repeats across the sea in rows.
vec2 unseen(sampler2D field,vec2 at,float tile,float mip,mat2 basis,Untiled u){
  vec4 own=u.near>0.?textureLod(field,at/tile,mip):vec4(0.);
  vec2 o=basis*own.xy,sum=u.near*u.near*max(own.zw-o*o,vec2(0.));
  if(u.near<1.)for(int i=0;i<3;i++){
    vec4 part=textureLod(field,copyAt(u,i,at,tile)/tile,mip);
    vec2 p=basis*part.xy;
    sum+=u.weight[i]*u.weight[i]*turnedMoment(max(part.zw-p*p,vec2(0.)),u.turned[i]);
  }
  return sum;
}
// In a trough the eye can be level with the mean sea or under it. What counts then is the water below it.
float eyeOver(){return max(height,min(clearance,1.));}
vec2 fronts(vec2 ahead,float depth,float integration,float distanceScale,float density){
  // Use inverse range at the horizon so the number of strips per
  // pixel stays bounded. A quadratic kernel prevents seams as a strip
  // enters or leaves the footprint, even with a rising camera.
  float row=log2(1.+distanceScale*depth/eyeOver())*density;
  float u=fract(row);
  vec3 weights=normalize(vec3(.5*sq(1.-u),.5+u-u*u,.5*u*u));
  vec2 face=vec2(0.);
  for(int j=0;j<3;j++){
    float reach=distanceScale/max(.01,exp2((floor(row)-.5+float(j))/density)-1.);
    float across=reach/focal*(540./size.y)*integration;
    vec2 at=seaCoords(boat+ahead*reach);
    vec2 axis=turn(.274)*ahead*min(.18*peak,reach*.006);
    float mip=log2(max(.029*peak,.78*across)*float(N)/tiles.x);
    vec2 value=textureLod(slopeMap0,at/tiles.x,mip).xy;
    value+=.5*(textureLod(slopeMap0,(at+axis)/tiles.x,mip).xy+textureLod(slopeMap0,(at-axis)/tiles.x,mip).xy);
    face+=.5*value*weights[j];
  }
  return face;
}
// Match the camera axes and scale of analysis/surface_export.py.
vec3 normalMap(vec2 slope){
  vec2 s=turn(-spin)*slope;
  vec3 m=normalize(vec3(s.x,1.,s.y));
  return vec3(.5+2.*m.x,.5+2.*m.z,m.y);
}
vec3 heightMap(float h,float span){
  float u=.5+.5*h/length(vec2(h,span));
  return mix(mix(vec3(.025,.103,.202),vec3(.081,.56,.6),sat(2.*u)),vec3(1.,.936,.68),sat(2.*u-1.));
}
uniform float highUp,seaOnly;
flat in vec3 frameLevel[LEVELS];
// The clear sky level with an eye high above the sea, by the angle from the sun.
vec3 levelLight(float turned){
  float x=clamp(sqrt(turned/PI)*float(LEVELS-1),0.,float(LEVELS-1));
  int i=int(x+.5);
  float f=x-float(i);
  vec3 b=frameLevel[i],a=i>0?frameLevel[i-1]:frameLevel[1],c=i<LEVELS-1?frameLevel[i+1]:frameLevel[LEVELS-2];
  return a*(.5*sq(.5-f))+b*(.75-f*f)+c*(.5*sq(.5+f));
}
// Light the air scatters in front of the sea. Toward the horizon it meets the sky there. Air
// over nearer water is lit from all around, so single clouds on the horizon leave no mark on it.
vec3 hazeLight(float a,float wide){
  vec3 light=skyLight(a,.012,4.);
  if(wide<=0.)return light;
  vec3 sum=vec3(0.);float all=0.;
  for(int i=-4;i<=4;i++){
    float x=.11*float(i),w=exp(-x*x/.08);
    sum+=w*skyLight(a+x,.012,5.8);all+=w;
  }
  return mix(light,sum/all,wide);
}
void shade(){
  vec3 v=normalize(view);
  float depth=max(-v.y,.00001);
  float range=length(view);
  float y=-above(film(gl_FragCoord.xy/size));
  vec2 gx=restX.xy,gy=restY.xy;
  vec2 major=dot(gx,gx)>dot(gy,gy)?gx:gy;
  // At silhouettes adjacent fragments can straddle a fold. Bound their
  // derivatives by the footprint of a flat sea along the same ray.
  float scale=range/focal*(540./size.y);
  float span=clamp(length(major),scale,2.*scale/depth);
  // Near the surface the eye sees the fronts of small waves rather than
  // the plane behind them. Their RMS slope limits the apparent stretch.
  float tilt=loosen>0. ? (1.-smoothstep(8.,25.,height))*min(.05,.25*sqrt(baseRoughness2)) : 0.;
  float aerial=smoothstep(8.,32.,height);
  if(loosen>0.)aerial=max(aerial,smoothstep(25.,90.,range)); // so is the far sea from any height
  if(aerial>0.){
    // Principal length of the pixel ellipse. Division by the pixel scale
    // keeps the eigenvalue calculation well conditioned at the horizon.
    vec2 u=gx/scale,w=gy/scale;
    float a=dot(u,u),b=dot(w,w);
    float stretch=sqrt(.5*(a+b+length(vec2(a-b,2.*dot(u,w)))));
    // Blend the geometric estimate toward the pinhole projection as
    // unresolved surfaces flatten. Suppress spikes at occluding contours.
    // At sea level, near-facing facets occlude the troughs. The
    // projected area of the visible water is larger than that of a flat
    // plane at grazing incidence, especially near the horizon.
    float faceTilt=max(grazingSlope/(1.+.085*height),tilt);
    float aspect=inversesqrt(depth*depth+faceTilt*faceTilt+1.e-7);
    float smoothSpan=scale*mix(clamp(stretch,1.,2.*aspect),aspect,smoothstep(.018,.19,scale));
    span=mix(span,smoothSpan,aerial);
  }
  // A soft lens spreads every point over the same angle at any output
  // resolution, half a 540-line film pixel. A sharp one resolves the pixel.
  float integration=mix(size.y/1080.,1.,dusk) * mix(1.,resolutionScale,smoothstep(840.,2060.,size.y));
  integration=mix(1.,integration,min(1.,lensBlur));
  span*=integration;
  scale*=integration;
  float footprint=max(scale*.75,span*.22);
  mat2 rot=turn(.49), longRot=turn(.274+swellAngle);
  vec2 stepUV=normalize(major+1.e-8)*span;
  vec2 sxz=restX.zw,syz=restY.zw;
  vec2 alongSwell=normalize((dot(sxz,sxz)>dot(syz,syz)?sxz:syz)+1.e-8)*span;
  if(aerial>0.){
    // Transport one continuous pixel footprint through all five bands.
    // The long axis of a foreshortened patch points away from the eye.
    // Blend towards a circular footprint at nadir, without switching
    // between screen derivatives as the camera pitches or rolls.
    float width=length(vec2(.69*scale,(loosen>0. ? .118 : .165)*span));
    vec2 radial=v.xz*(span/sqrt(.15+dot(v.xz,v.xz)));
    vec2 a=turn(.274)*radial,b=swellCoords(radial);
    // The integration taps are symmetric. Use the nearer sign to
    // interpolate the axes without the offsets cancelling each other.
    stepUV=mix(stepUV,dot(stepUV,a)<0.?-a:a,aerial);
    alongSwell=mix(alongSwell,dot(alongSwell,b)<0.?-b:b,aerial);
    footprint=mix(footprint,width,aerial);
  }
  // One row of pixels to the next is a long step over the far sea, often past several waves.
  // Average over all of that step, or every row shows a wave of its own and flickers as the
  // camera bobs. What is averaged away stays as the spread of slopes.
  float leap=0.;
  if(loosen>0.){
    float ratio=length(view.xz)/eyeOver();
    leap=scale*ratio*inversesqrt(1.+sq(ratio*tilt));
    footprint=max(footprint,.144*leap*smoothstep(.25,1.3,leap/max(peak,.5)));
  }
  float lod=log2(footprint*float(N))+softness;
  // Even the variance in a narrow strip can jump between successive
  // rows. Widen the average for each band as its waves become unresolved.
  // A pixel may already span several wind waves and only part of a swell.
  // From just above a crest the projection changes quickly over the
  // last few rows. Start integrating before a pixel spans a whole wave.
  float periods=leap/max(peak,.5);
  float grazing=(1.-smoothstep(.025,.046,depth*focal/540.))*(1.-smoothstep(720.,1650.,eyeOver()*focal));
  float windWidth=leap*mix(.98*smoothstep(.82,3.1,periods),1.24*smoothstep(.14,1.1,periods),grazing);
  float longWidth=.75*leap*smoothstep(.04,.44,leap/wavelength);
  float windLod=log2(max(footprint,windWidth)*float(N))+softness;
  float longLod=log2(max(footprint,longWidth)*float(N))+softness;
  Untiled cells=untile(world,length(view.xz));
  // Far off only the scattered copies count.
  vec4 A=cells.near>0.?filtered(slopeMap0,world,stepUV,windLod,tiles.x):vec4(0.);
  mat2 basis=turn(-sunX-.274);
  if(cells.near<1.)A=scattered(slopeMap0,A,cells,world,stepUV,windLod,tiles.x,basis);
  // Toward the horizon a pixel spans many waves. Their mean slope is nothing and their
  // spread is all that shows; a few samples of them would beat against the pixels.
  float drawn=loosen>0.?1.-aerial*smoothstep(.6,5.3,max(span,leap)/max(peak,.5)):1.;
  A.xy*=drawn;
  // Couple the shortest waves to local compression on the wind sea.
  // Carry the same phase offset and energy into the filtered moments.
  vec4 windSea=windField(dispMap0,world,lod-log2(tiles.x),cells)*drawn;
  vec2 capillary=world-advection*windSea.xz;
  float rippleLod=windLod;
  vec2 ripplePos=transpose(rot)*capillary;
  vec4 B=filtered(slopeMap1,ripplePos,transpose(rot)*stepUV,rippleLod,tiles.y);
  // From high up many tiles of ripples show at once. Once a pixel spans a tile it shows none.
  float seen=aloft(tiles.y,tiles.y)*(1.-smoothstep(-3.,-1.,rippleLod-log2(tiles.y)));
  if(seen>0.){
    Untiled loose=scatter(ripplePos,tiles.y,seen,loosen);
    B=scattered(slopeMap1,B,loose,ripplePos,transpose(rot)*stepUV,rippleLod,tiles.y,basis*rot);
  }
  // Unresolved wind waves still break up the long reflections across
  // the ray. Take samples at real ranges, spaced geometrically so each
  // covers a similar fraction of the apparent depth of the water.
  float skipped=leap*size.y/(1080.*integration*max(peak,.5));
  // A pixel of a long lens spans fewer waves, so they show from higher up.
  float faces=.57*smoothstep(.035,.56,skipped)*(1.-smoothstep(8.,25.,height*min(1.,700./focal)));
  faces*=mix(.2,1.,smoothstep(.61,1.24,peak));
  if(faces>0.){
    vec2 ahead=normalize(v.xz);
    // At greater altitude or magnification a strip can project onto
    // many rows. Blend fixed range grids so lifting the camera never
    // drags a wave across the water.
    // Each grid is 3.27 times finer than the last, so a strip stays about
    // a pixel tall through a long lens.
    float magnified=eyeOver()*focal,level=max(0.,floor(log2(magnified/1270.)/1.7083));
    float start=1270.*exp2(1.7083*level),finer=smoothstep(start,3.2677*start,magnified);
    vec2 face=vec2(0.);
    if(finer<1.)face+=sqrt(1.-finer)*fronts(ahead,depth,integration,78.*exp2(1.4695*level),29.*exp2(.6656*level));
    if(finer>0.)face+=sqrt(finer)*fronts(ahead,depth,integration,216.*exp2(1.4695*level),46.*exp2(.6656*level));
    float projected=depth*focal/540.;
    face*=smoothstep(.0,.022,projected)*(1.-.68*smoothstep(.005,.019,B.z+B.w));
    vec2 old=basis*A.xy;
    A.xy=A.xy*sqrt(1.-faces*faces)+face*faces;
    vec2 updated=basis*A.xy;
    // Transfer the slope we can now see out of the unresolved spread.
    // Bound the transfer so a single steep facet cannot erase the
    // roughness of all the other waves inside the pixel.
    vec2 missing=max(A.zw-old*old,vec2(0.));
    vec2 seen=basis*face*faces;
    A.zw+=updated*updated-old*old-min(.61*missing,seen*seen);
  }
  Untiled apart=scatter(swellPos,tiles.z,aloft(length(view.xz),tiles.z),.22*loosen);
  vec4 C=apart.near>0.?filtered(slopeLong,swellPos,alongSwell,longLod,tiles.z):vec4(0.);
  if(apart.near<1.)C=scattered(slopeLong,C,apart,swellPos,alongSwell,longLod,tiles.z,basis*longRot);
  // Sample compression on the same moving surface. Scale both slope
  // and variance to keep reflection roughness consistent across mips.
  float drawnLong=loosen>0.?1.-aerial*smoothstep(.16,1.36,max(span,leap)/wavelength):1.;
  C.xy*=drawnLong;
  float compression=textureLod(dispLong,swellPos/tiles.z,lod-log2(tiles.z)).w;
  vec2 crossSlope=vec2(0.);
  if(hasTrain){
    vec2 q=trainCoords(turn(swellAngle)*swellPos);
    vec2 alongTrain=turn(swellAngle-trainAngle)*alongSwell;
    vec4 train=filtered(trainMap,q,alongTrain,lod,trainTile);
    Untiled other=scatter(q,trainTile,aloft(length(view.xz),trainTile),.3*loosen);
    if(other.near<1.){
      train*=other.near;
      for(int i=0;i<3;i++){
        vec4 part=filtered(trainMap,copyAt(other,i,q,trainTile),other.turned[i]*alongTrain,lod,trainTile);
        train+=other.weight[i]*vec4(part.xy,transpose(other.turned[i])*part.zw);
      }
    }
    crossSlope=turn(trainAngle)*train.zw*drawnLong;
    compression+=train.y;
  }
  compression*=drawnLong;
  float amp=clamp(1.+strainGain*compression,.5,1.6)*shortAmplitude(windSea.w);
  B*=vec4(vec2(amp),vec2(amp*amp));
  float wind=clamp(1.+waveStrain*compression,.58,1.48);
  A*=vec4(vec2(wind),vec2(wind*wind));
  vec4 fineBand=vec4(0.);
  if(capillaryStrength>0.){
    // Carry centimetre ripples with the larger orbital motion, sampling
    // both axes over the same footprint used for the other cascades.
    mat2 microRot=turn(-.92);
    vec3 rider=textureLod(dispMap1,transpose(rot)*capillary/tiles.y,lod-log2(tiles.y)).xyz;
    vec2 shortPos=transpose(microRot)*(capillary-fineDrift*rot*rider.xz*shortAmplitude(windSea.w));
    fineBand=filtered(slopeMicro,shortPos,transpose(microRot)*stepUV,lod,microTile);
    fineBand.xy=microRot*fineBand.xy;
    fineBand*=vec4(vec2(amp),vec2(amp*amp));
  }
  vec2 slope=turn(-.274)*(A.xy+rot*B.xy+longRot*C.xy+fineBand.xy)+crossSlope;
#ifndef WATER_ENVIRONMENT
  if(boatEnabled)slope+=wakeSurface(view.xz+boat,footprint).yz;
#endif
  vec3 n=normalize(vec3(slope.x,1,slope.y));
  float nv=max(0.,-dot(v,n));
  vec3 r=reflect(v,n);
  float fresnel=.02+.98*pow(1.-sat(nv),5.);
  float a=az(v);
  // The far sea ends softly at the horizon. A crest near the eye can stand above it.
  float edge=max(smoothstep(-.65,.65,y),1.-smoothstep(160.,600.,range));
#ifdef GEOMETRY
  relief=vec4(view.y+height,slope,edge);
#endif
#ifndef WATER_GUIDE
  // The two map comparisons only need the surface. Skip lighting the
  // water, tracing its reflection and shading the sun and the wake foam.
  if(debugView==1.||debugView==8.){
    vec3 shown=debugView==1.?normalMap(slope):heightMap(view.y+height,debugRange);
    if(edge<1.)shown=mix(sky(a,0.,0.),shown,edge);
    frag=vec4(shown,0.);
    return;
  }
#endif
  // Sub-grid bubbles belong to the material. Keep them out of the
  // geometric slope readback and light the wake with their own normal.
  Froth froth=clearWater;
#ifndef WATER_ENVIRONMENT
  if(boatEnabled){
    froth=aeration(view.xz+boat,turn(swellAngle)*swellPos,footprint);
    slope+=froth.slope;
    n=normalize(vec3(slope.x,1.,slope.y));
    r=reflect(v,n);
  }
#endif
  float roughAir=wakeTurbulence*(.65*froth.air+.35*froth.cover);
  // For resolved waves, integrate the local linearized normal over
  // the footprint. For smaller waves the filtered second moments retain
  // the slope variance that would disappear from the averaged normal.
  vec3 mips=vec3(windLod,rippleLod,longLod)-log2(tiles);
  vec3 coverage=smoothstep(vec3(-.7),vec3(.8),mips);
  vec2 u=basis*A.xy, w=basis*(rot*B.xy), z=basis*(longRot*C.xy);
  vec2 moment=coverage.x*(A.zw-u*u)+coverage.y*(B.zw-w*w)+coverage.z*(C.zw-z*z);
  vec2 fineAxes=basis*fineBand.xy;
  moment+=smoothstep(-.7,.8,lod-log2(microTile))*(fineBand.zw-fineAxes*fineAxes);
  vec2 sx=turn(-sunX)*dFdx(slope),sy=turn(-sunX)*dFdy(slope);
  vec2 resolved=(sx*sx+sy*sy)*sq(integration)/12.;
  // Blend the two overlapping estimates of the same roughness with
  // continuous derivatives as the projected waves shrink below a pixel.
  vec2 local=resolved/(sqrt(sqrt(1.+pow(resolved/.003,vec2(4.)))));
  vec2 distant=max(moment,vec2(0.));
  vec2 blended=.5*(local+distant+sqrt((local-distant)*(local-distant)+.10*local*distant));
  vec2 variance=mix(max(min(resolved,vec2(.003)),distant),blended,aerial);
  // Air between the eye and distant water scatters in the light of the
  // horizon sky and hides the water, both in linear light.
  // baseRoughness2 is the slope variance of waves below the FFT cutoff,
  // the same that widens the sun's glint.
  // Slope variance between the scale of the mesh and that of the pixel,
  // along the line of sight.
  // Averaged over the pixel's whole length: from high up it covers more than a tile, and one
  // sample in it would draw the tile's repeats against the rows of pixels.
  float cellLod=loosen>0.?mix(meshCell,max(meshCell,log2(max(span,1e-4)*float(N))),aerial):meshCell;
  vec4 coarseB=textureLod(slopeMap1,transpose(rot)*capillary/tiles.y,cellLod-log2(tiles.y));
  vec2 ub=basis*(rot*coarseB.xy);
  vec2 between=unseen(slopeMap0,world,tiles.x,cellLod-log2(tiles.x),basis,cells)*wind*wind+max(coarseB.zw-ub*ub,vec2(0.))*amp*amp-max(moment,vec2(0.));
  // Once a pixel averages whole waves this is the small difference of two samples, which is
  // noise. Take the same share of the smooth total instead.
  // Steep small waves spread too wide for one tilted normal: it would draw the far sea as a
  // band of its own. Leave more of them to the spread, as nearer by, and all of them for the sun.
  float steepness=smoothstep(.015,.05,moment.x+moment.y);
  float hidden=mix(.75,.3,steepness);
  between=mix(max(between,vec2(0.)),hidden*moment,1.-drawn);
  moment*=mix(1.,1.-hidden,1.-drawn);
  vec3 level=n;
  vec2 sight=turn(-sunX)*normalize(v.xz+vec2(0.,1.e-6));
  n=visibleFacet(v,n,dot(max(between,vec2(0.)),sight*sight));
  vec2 spread=vec2(dot(moment,sight*sight),dot(moment,sight.yx*sight.yx))+.5*baseRoughness2;
  // Unresolved bubbles broaden the sky reflection and extinguish the
  // narrow water glint under a whitecap before the lens spreads it.
  spread+=.011*roughAir;
  variance+=.011*roughAir;
  if(skim>0.&&sunH>0.){
    // A face turned to the sun takes in more light than one turned away. Where the eye looks
    // toward the sun through a crest, light comes out of it that went in behind.
    vec3 s=sun();
    float up=max(.12,s.y),direct=.55*smoothstep(.02,.3,s.y);
    float lean=clamp(dot(n,s)/(n.y*up),0.,2.5);
    float crest=smoothstep(-.05,.45,(view.y+height)/max(.25,peak*.25));
    float through=crest*sq(sat(dot(normalize(vec3(v.x,-.15,v.z)),normalize(vec3(s.x,.15,s.z)))))*sat(length(slope)*2.5);
    bodyShade=mix(1.,1.-direct+direct*lean+1.6*direct*through,skim*exp(-range/40.));
  }
  // Backscatter from entrained air passes through the same refracting
  // interface as the body of the sea, under the reflected sky.
  vec3 body=bodyLight()*bodyShade;
  float visible=waveSun();
#ifdef WATER_ENVIRONMENT
  // Apply the scene shadow before the lens spreads bright sun glints.
  float sunAccess=environmentSun(view+vec3(boat.x,height,boat.y));
  visible*=sunAccess;
  body*=mix(.38,1.,sunAccess);
#endif
  if(froth.air>0.)body=mix(body,bubbleLight()*vec3(.063,.183,.176),froth.air);
  float mirrored;
  vec3 lit=optical(v,n,spread,body,mirrored);
  float sunSpot=0.;
  if(sunNow().g>0.){
    // Occlusion narrows the distribution of facets that can reflect
    // the sun once the wind sea is smaller than a pixel.
    float apart=steepness*(1.-drawn);
    lit+=visible*sunlit(v,apart>0.?normalize(mix(n,level,apart)):n,variance*(1.-.53*(1.-steepness)*(1.-drawn)));
  }
#ifndef WATER_ENVIRONMENT
  if(boatEnabled)lit=churn(lit,view+vec3(boat.x,height,boat.y),froth,n,r);
#endif
  if(sunNow().g>0.)sunSpot=max(0.,dot(lit,LUMA)-1.);
  float thick=1.-exp(-range*.0016*fogReach);
  // The horizon shows what air scatters for each angle from the sun. A ray
  // that looks down takes the light of the bearing with its own angle.
  // A sun below the horizon counts as on it. Bearings alone would meet in a point straight down.
  float up=max(sunH,0.);
  float turned=acos(clamp((dot(v.xz,vec2(sin(sunX),cos(sunX)))*cos(up)+v.y*sin(up))/max(.05,cos(up)),-1.,1.));
  float wide=smoothstep(.002,.035,depth)*smoothstep(.002,.01,thick);
  float right=smoothstep(-.12,.12,v.x*cos(sunX)-v.z*sin(sunX));
  vec3 air=vec3(0.);
  if(right>0.)air+=right*hazeLight(sunX+turned,wide);
  if(right<1.)air+=(1.-right)*hazeLight(sunX-turned,wide);
  // Far above the sea the sky at eye level is not the one the water mirrors.
  if(highUp>0.)air=mix(air,levelLight(turned),highUp);
  lit=mix(lit,air,thick);
  if(aboveClouds){vec4 low=textureLod(waterLayer,gl_FragCoord.xy/size,0.);lit=lit*low.a+simCamera(low.rgb);}
  vec3 col=255.*encode(lit);
  // Among or over clouds the sky at the horizon is not the one seen from the water, and mixing
  // that in would draw a line. The air has already brought the two colours together there.
  float blend=max(edge,seaOnly);
  if(blend<1.)col=mix(255.*sky(a,0.,0.),col,blend);
  frag=vec4(max(col/255.,vec3(0)),min(SPOT,sunSpot));
  if(debugView>0.){
    // Debug pane: show one intermediate quantity of the surface model.
    float u=.5+.5*(view.y+height)/debugRange;
    if(debugView==3.)u=degrees(atan(length(slope)))/20.;
    if(debugView==4.)u=.5+windSea.w;
    if(debugView==5.)u=fresnel;
    if(debugView==6.)u=mirrored;
    if(debugView==7.)u=log2(max(1.e-6,footprint)*1000.)/log2(1000.);
    vec3 shown=mix(mix(vec3(.025,.103,.202),vec3(.081,.56,.6),sat(2.*u)),vec3(1.,.936,.68),sat(2.*u-1.));
    frag=vec4(mix(sky(a,0.,0.),shown,edge),0.);
  }
#ifdef WATER_GUIDE
  inspectWater(frag,view.y+height,length(slope),nv,windSea.w,footprint,mirrored);
#endif
}
void main(){
  bool wet=locate();
  shade();
  if(!wet)discard;
}
