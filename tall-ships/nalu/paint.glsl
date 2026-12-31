in vec3 pWorld;
in vec3 normalWorld;
in vec4 pigment;
in vec3 local;
in float cover;
layout(location=0) out vec4 frag;
#ifdef GEOMETRY
layout(location=1) out vec4 relief;
#endif
uniform float mirrorBoat;
uniform sampler2D decals;
float thread(float u,float w){
  float px=max(.0002,fwidth(u));
  return (1.-smoothstep(w,w+px,abs(fract(u+.5)-.5)))*(1.-smoothstep(.16,.52,px));
}
// Surface gradient bump in world space, independent of seam orientation.
vec3 bump(vec3 n,float heightSample){
  vec3 dp=dFdx(pWorld),dq=dFdy(pWorld);
  vec3 a=cross(dq,n),b=cross(n,dp);
  float det=dot(dp,a);
  vec3 g=dFdx(heightSample)*a+dFdy(heightSample)*b;
  return normalize(n-clamp(sign(det)/max(1.e-8,abs(det)),-1.e6,1.e6)*g);
}
float smith(float d,float a2){return 2.*d/(d+sqrt(d*d*(1.-a2)+a2));}
void main(){
#ifdef GEOMETRY
  relief=vec4(0.);
#endif
  if(mirrorBoat>1.5){frag=vec4(0.);return;}
  if(mirrorBoat>.5&&pWorld.y<0.)discard;
  vec3 viewer=vec3(boat.x,mirrorBoat>.5?-height:height,boat.y);
  vec3 v=normalize(viewer-pWorld);
  vec3 n=normalize(normalWorld);
  // Of a widened wire only the near side counts, or it would cover the picture twice.
  if(cover<.999&&!gl_FrontFacing)discard;
  if(dot(n,v)<0.)n=-n;
  int finish=int(pigment.a+.5);
  vec3 albedo=pigment.rgb;
  vec2 st=vec2(local.z+.32*local.x,local.y+.69*local.x);
  float scale=max(length(dFdx(local)),length(dFdy(local)));
  float micro=(noise(st*116.)-.5)*(1.-smoothstep(.002,.018,scale));
  float grain=fbm(st*vec2(2.,39.));
  float stain=fbm(st*2.2);
  float rough=.29,metalness=0.,spec=.041,transmission=0.,bumpH=.00041*micro;
  float seam=thread(1.11*local.y+.183*local.z,.006);
  float weft=thread(152.*st.x,.14)+thread(145.*st.y,.14);
  float plank=thread(local.x*8.,.022);
  float cells=thread(local.x*10.8,.028)+thread(local.z*12.,.038)+.35*thread(local.z*36.,.014);
  float wet=1.-smoothstep(-.08,.185,pWorld.y+.038*stain);
  float sail=finish==2?1.:0.;
  if(finish==12){
    vec4 decal=texture(decals,pigment.xy);
    if(decal.a<.45)discard;
    albedo=decal.rgb;
    rough=.28;
  }else if(finish==13){
    // Satin glass inside the open skiff, dark at the feet of the frames.
    float rib=abs(fract((local.z+.29)/1.02+.5)-.5);
    float cove=(1.-smoothstep(.055,.17,rib))*(1.-smoothstep(.04,.18,local.y));
    albedo*=1.-.17*cove+.037*stain;
    rough=.48;
    bumpH+=.0006*grain;
  }else if(finish==0||finish==5||finish==15){
    // A clear coat over aged GRP. The wet band follows the actual sea.
    rough=mix(.272+.034*stain,.125,wet);
    albedo*=1.-.081*wet+.024*stain;
    if(local.y<.241 && finish==0)albedo=mix(albedo,vec3(.16,.214,.254),smoothstep(0.,.054,.241-local.y));
    bumpH+=.00062*grain;
  }else if(finish==1){
    albedo*=1.+.31*grain+.13*stain;
    rough=.372+.068*grain;spec=.056;bumpH=.00088*grain;
  }else if(finish==2||finish==9){
    float fabric=finish==2?1.:0.;
    rough=mix(.78,.64,fabric);spec=.024;
    transmission=mix(.075,.62,fabric);
    float crease=sin(7.04*local.y+1.14*local.z+.59*stain);
    float stitch=fabric*seam;
    if(finish==2)albedo*=.943+.065*stain;
    bumpH=.0027*stitch+.00035*weft+.0064*crease+.002*grain;
    albedo*=1.-.128*stitch-.062*weft+.039*crease+.082*stain;
    if(finish==9)albedo=mix(albedo,vec3(.89,.86,.766),.16*smoothstep(1.48,2.12,local.y));
  }else if(finish==3){
    rough=.735;
    albedo*=1.-.061*plank+.032*grain;
    bumpH=.0013*(micro-.33*plank);
  }else if(finish==7){
    rough=.216+.061*grain;metalness=.97;
    albedo*=.94+.054*stain;
  }else if(finish==10||finish==11){
    rough=.133;spec=.078;
    if(finish==11)albedo+=vec3(.31,.316,.327)*cells;
  }else{
    rough=finish==6?.4:.72;albedo*=1.+.14*grain;
    bumpH+=.0009*grain;
  }
  n=bump(n,bumpH);
  if(finish==14){
    // A rail fixing is often smaller than a pixel. Light it diffusely,
    // without a mirror lobe or a subpixel flash from a polished dome.
    vec3 light=skyIrradiance()+directLight()*.32*max(0.,dot(n,sun()));
    vec3 paint=albedo*sqrt(light);
    frag=vec4(mirrorBoat>.5?paint:fromPaint(paint),cover);
    return;
  }
  vec3 l=sun(),h=normalize(l+v),r=reflect(-v,n);
  float nv=max(.001,dot(n,v)),nl=dot(n,l),nh=max(0.,dot(n,h)),lh=max(0.,dot(l,h));
  float lit=sailLight(pWorld+n*.009,nl);
  float direct=max(.0,nl);
  float a2=max(.001,sq(sq(rough)));
  vec3 base=pow(max(vec3(.001),albedo),vec3(2.2));
  vec3 f0=mix(vec3(spec),base,metalness);
  vec3 f=f0+(1.-f0)*pow(1.-sat(lh),5.);
  float D=a2/(PI*sq(1.-(1.-a2)*nh*nh));
  float G=smith(nv,a2)*smith(direct,a2);
  vec3 gloss=f*min(16.,D*G/(4.*nv));
  vec3 diffuse=base*(1.-metalness);
  vec3 env=sky(az(r),asin(clamp(r.y,.01,1.)),rough*4.);
  env=mix(mix(vec3(.115,.184,.278),vec3(.036,.049,.084),dusk),env,smoothstep(-.18,.12,r.y));
  vec3 grazing=f0+(max(vec3(1.-rough),f0)-f0)*pow(1.-sat(nv),5.);
  vec3 reflectance=env*env*grazing*(1.-.49*rough);
  float low=1.-smoothstep(1.23,1.67,local.y);
  float ao=1.-low*(.13+.28*(1.-smoothstep(.43,1.12,abs(local.x))));
  ao*=1.-.26*wet;
  vec3 bounce=skyIrradiance()*mix(.44,1.08,.5+.5*n.y);
  // Thin sailcloth transmits diffuse skylight from the other side too.
  if(sail>0.)bounce+=transmission*skyIrradiance()*mix(1.08,.44,.5+.5*n.y);
  bounce+=vec3(.048,.077,.105)*smoothstep(-.04,.55,sunH)*low;
  if(finish==15){
    // The outside of the skiff sees open water down to the chine.
    // Reserve the dark cockpit occlusion for the liner and frames.
    ao=1.-.13*wet;
    // Indirect sun from the surrounding white water fills the shaded side.
    float fill=.26*max(0.,l.y)*(.97-.23*n.y)*(1.-smoothstep(0.,.65,direct*lit));
    bounce+=skyIrradiance()*vec3(.16,.14,.105)+fill*directLight();
  }
  float thin=transmission*max(-nl,0.);
  vec3 color=(diffuse*bounce+reflectance)*ao;
  color+=directLight()*lit*(diffuse*(direct+thin)+gloss);
  color+=sail*vec3(.084,.072,.052)*directLight()*pow(max(dot(-v,l),0.),6.);
  vec3 result=pow(max(color,vec3(0.)),vec3(1./2.2));
  frag=vec4(mirrorBoat>.5?result:fromPaint(result),cover);
}
