uniform ivec2 grid;
uniform float debugView;
uniform float clearance; // the eye above the water right under it
uniform float skim;      // 1 for a free camera close over the waves, which stand all around it
uniform float lowest;    // how far the deepest troughs lie below the mean sea
// One pixel per corner of the mesh. sea.glsl draws its triangles from this and water.glsl
// shades them, so a corner shared by six triangles is only worked out once.
layout(location=0) out vec4 corner; // position from the eye, and the size of a mesh cell
layout(location=1) out vec4 rest;   // where that point of the sea rests, for the wind waves and the swell
void main(){
  vec2 uv=floor(gl_FragCoord.xy)/vec2(grid);
  float x=(uv.x-.5)*540.*size.x/size.y*1.16;
  // Pointing straight down, tan(-pi/2) can wrap to the opposite infinity.
  float top=pitch< -1.5707?315.:min(315.,270.-level-focal*tan(pitch));
  float refine=.68*(1.-smoothstep(254.,315.,top));
  float f=mix(uv.y,uv.y*uv.y,refine);
  vec2 yz=elevation(vec2(0.,mix(top,-350.,f)));
  float y=max(.04,-yz.x);
  // Close over the waves, lay the rows out from the water under the eye instead of the mean sea,
  // and let them reach some metres past every side of the view: waves lean in from there.
  float over=mix(height,clearance,skim);
  vec2 flat_=vec2(x,yz.y)*over/y;
  float spread=1.;
  if(skim>0.){
    // Where the sea lies lower than the water under the eye, the edges of the view meet it further
    // out. Rows that go on to the horizon already reach far enough.
    float drop=max(0.,height+lowest-over),down=smoothstep(290.,315.,top);
    float near=smoothstep(.62,1.,uv.y),far=smoothstep(.38,0.,uv.y);
    float ahead=max(top<315.?3.:0.,drop*max(0.,yz.y)/y*down);
    float behind=max(3.,drop*max(0.,-yz.y)/y);
    float more=max(0.,ahead-3.)*far;
    float aside=3.+down*abs(x)/focal*(drop*max(0.,-sin(pitch))+more*cos(pitch));
    spread+=skim*(more+max(0.,behind-3.)*near)/max(1.,length(flat_));
    flat_.x+=skim*aside*(2.*uv.x-1.);
    flat_.y+=skim*(ahead*far-behind*near);
  }
  vec2 pos=turn(spin)*flat_;
  rest=vec4(seaCoords(pos+boat),swellCoords(pos+boat));
  // Project the actual vertex spacing onto the mean sea plane. Each
  // displacement is band limited to the size of a mesh cell in metres.
  float dx=1.16*540.*size.x/(size.y*float(grid.x));
  float dy=(top+350.)*mix(1.,2.*uv.y,refine)/float(grid.y);
  float cell=spread*over/y*max(dx,dy*length(vec2(x*cos(pitch),focal))/y);
  // Far off, the edge of a wave is finer than a pixel and would flicker as the camera moves.
  // The mesh keeps only what is broader than a few of its cells there; the shading has the rest.
  float coarser=loosen>0.?mix(.48,5.,smoothstep(.13,1.,cell)*smoothstep(24.,68.,length(pos))):.48;
  float lod=log2(max(coarser*cell,.00001)*float(N));
  vec3 offset=heave(pos,length(pos),cell,lod);
  if(boatEnabled)offset.y+=wakeSurface(pos+boat+offset.xz,cell).x;
  // Keep a closed perimeter off screen even with the lens just above
  // the crests. Only the extra rows and columns outside the view taper.
  offset*=1.-(1.-skim)*smoothstep(.90,1.,abs(uv.x*2.-1.));
  offset*=1.-(1.-skim)*smoothstep(.84,1.,uv.y);
  if(top>=315.)offset*=smoothstep(0.,.055,uv.y);
  offset.y=min(offset.y,mix(.91*height,1e4,skim));
  vec3 v=vec3(pos.x,-height,pos.y)+offset;
  if(motorBoat&&debugView==0.&&length(v.xz+boat-yacht.xy)<4.5){
    // Deflect overtopping peaks just outside the gunwale. The dry hull
    // cut in sea.glsl can then meet the side below the rubbing strip.
    vec3 local=skiffLocal(v);
    vec3 shape=skiffAt(local.z);
    float end=texelFetch(skiffShape,ivec2(0),0).x;
    float gap=max(abs(local.x)-shape.x,abs(local.z)+end);
    v.y-=max(0.,local.y-shape.z+.075)*(1.-smoothstep(.06,.47,gap));
  }
  corner=vec4(v,lod);
}
