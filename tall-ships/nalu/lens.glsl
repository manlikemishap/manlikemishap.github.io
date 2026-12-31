uniform sampler2D source,prior,radiusMap;
uniform bool horizontal;
uniform float blur, exposure, sensorWidth, lensBlur, vignette;
uniform float displayHlg,falloff;
uniform sampler2D displayLut;
uniform sampler2D bloomMap;
uniform float vivid; // saturation, relative to what the sky was made with
uniform float bloom,rods; // how much of the spread light to add; how far night has taken colour from the eye
// Keep the beam on the GPU. Reading it back to tint bloom forced the
// browser to finish drawing the sky before it could submit the water.
vec3 bloomTint(){
  vec3 beam=simSun();
  float grey=dot(beam,LUMA);
  return grey>1.e-9?.35+.65*beam/grey:vec3(1.);
}
// The HLG recordings are stored converted to SDR. Send the rendered
// camera code values through the same conversion (analysis/sdr.py),
// stored as a 33-cube with blue slices side by side.
vec3 shown(vec3 c){
  c=clamp(c,0.,1.)*32.;
  float b=floor(min(c.b,31.));
  vec2 p=vec2((b*33.+c.r+.5)/1089.,(c.g+.5)/33.);
  return mix(textureLod(displayLut,p,0.).rgb,textureLod(displayLut,p+vec2(33./1089.,0.),0.).rgb,c.b-b);
}
in vec2 uv;
out vec4 frag;

uniform bool useFocus;
uniform float stop;
// Spread light, not code values: a glint brighter than the sensor's limit
// then stays white over the width of the blur.
vec4 light4(vec2 p){
  vec4 c=texture(source,p);
  return response>.5?vec4(decode(c.rgb),c.a):c;
}
float defocus(vec2 p){
  return textureLod(radiusMap,p,0.).r;
}
vec4 lensSample(vec2 axis){
  vec4 center=light4(uv);
  if(!useFocus && lensBlur==0.)return center;
  float reduction=clamp(1080./size.y-.5,0.,1.5);
  float sigma=mix(sensorWidth,.305,smoothstep(0.,.55,reduction));
  // lensBlur 0 leaves every pixel as drawn, 1 is the softness of the recording.
  float sensor=max(.001,lensBlur*sqrt(max(0.,sigma*sigma+dusk*(.055*reduction-.005)))*size.y/540.);
  float coc=useFocus?defocus(uv):0.;
  float width=sqrt(sensor*sensor+coc*coc);
  vec2 dp=axis/size;
  float spread=width;
  if(useFocus){
    // Look for a closer, blurred silhouette covering this pixel. The
    // radius tapers to zero beyond three sigmas from its own contour.
    for(int i=0;i<5;i++){
      float d=exp2(float(i))*size.y/540.;
      float nearCoc=max(defocus(uv+dp*d),defocus(uv-d*dp));
      spread=max(spread,min(nearCoc,1.5*nearCoc-.5*d));
    }
  }
  if(!useFocus || (spread<.72 && abs(coc)<.32)){
    // Same sensor response with the aperture closed or in focus.
    vec4 sum=center*.24;
    for(int i=1;i<=4;i++){
      float w=i==1?.20:i==2?.12:i==3?.05:.01;
      vec2 o=float(i)*dp*width*.6;
      sum+=w*(light4(uv+o)+light4(uv-o));
    }
    return sum;
  }
  // Gather in two axes. Weight foreground coverage with its own footprint,
  // keeping distant light out of in-focus rigging. Expand the integration
  // steps away from the centre for large kernels and thin foreground edges.

  float outer=max(1.,spread*3.);
  float step0=min(1.,outer/10.);
  float curve=(outer-10.*step0)/100.;
  float centerWeight=min(1.,(step0+curve)*.39894228/width);
  vec4 sum=center*centerWeight;
  float norm=centerWeight;
  for(int i=1;i<=10;i++){
    float k=float(i);
    float dist=k*(step0+k*curve);
    float stepWidth=step0+2.*k*curve;
    for(int j=-1;j<=1;j+=2){
      vec2 pos=uv+dp*float(j)*dist;
      float z=defocus(pos);
      // A nearer surface covers only the area illuminated by its own
      // point spread function. A sharp foreground masks the far field.
      float w0=max(coc,z);
      float sigma=sqrt(sensor*sensor+w0*w0);
      float w=exp(-.5*sq(dist/sigma))*stepWidth*.39894228/sigma;
      sum+=w*light4(pos);
      norm+=w;
    }
  }
  return sum/norm;
}
void main(){
  vec2 p=film(uv);
  vec2 axis=horizontal?vec2(1.,0.):vec2(0.,1.);
  vec4 color=lensSample(axis);
  // The camera changed its exposure during some flights: `stop` is the light
  // it let in against the exposure the scene is rendered at.
  if(!horizontal&&response>.5){
    float night=rods;
    if(bloom>0.)color.rgb+=bloom*bloomTint()*textureLod(bloomMap,uv,0.).r;
    if(night>0.)color.rgb=mix(color.rgb,dot(color.rgb,vec3(.11,.62,.27))*vec3(.94,1.,1.12),.93*night);
    color.rgb*=stop;
  }
  if(!horizontal&&vivid!=1.){
    float grey=dot(color.rgb,LUMA);
    color.rgb=inGamut(grey+(color.rgb-grey)*vivid);
  }
  vec3 linearLight=color.rgb;
  if(response>.5)color.rgb=encode(linearLight);
  if(horizontal){frag=vec4(color.rgb,0.);return;}
  vec3 col=min(color.rgb,vec3(1.));
  // A picture wider than 16:9 spreads the same shade over its width.
  vec2 off=p*vec2(min(1.,16.*size.y/(9.*size.x)),1.)/vec2(530.,475.);
  float corner=vignette*dot(off,off);
  col*=exposure*max(.42,1.-falloff*corner);
  if(displayHlg>0.)col=mix(col,shown(col),displayHlg);
  // Stable sub-LSB dither rather than animated grain.
  col+=(noise(gl_FragCoord.xy)-.5)*.0039;
  if(blur>0.)col=mix(col,texture(prior,uv).rgb,blur);
  frag=vec4(col,1.);
}
