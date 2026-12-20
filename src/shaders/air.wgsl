// The depth texture contains near/z. Soft particles fade into a roof or a
// passer-by instead of leaving a sharp billboard intersection across it.
@group(1) @binding(0) var sceneDepth:texture_depth_2d;
@group(1) @binding(1) var airNoise:texture_2d_array<f32>;
@group(1) @binding(2) var airFilter:sampler;
struct Drift {
  @builtin(position) clip:vec4f,
  @location(0) xy:vec2f,
  @location(1) paint:vec4f,
  @location(2) param:vec4f,
  @location(3) @interpolate(flat) kind:u32
};
fn turn(a:f32,p:vec2f)->vec2f {
  return vec2f(p.x*cos(a)-p.y*sin(a),p.x*sin(a)+p.y*cos(a));
}
@vertex fn airVertex(@builtin(vertex_index) vertex:u32,@location(0) source:vec4f,@location(1) info:vec4f)->Drift {
  let quad=array<vec2f,6>(vec2f(-1.,-1.),vec2f(1.,-1.),vec2f(-1.,1.),vec2f(-1.,1.),vec2f(1.,-1.),vec2f(1.,1.));
  let uv=quad[vertex%6u];
  let index=f32(vertex/6u);
  let kind=u32(info.x);
  let seed=info.w;
  let key=vec2f(index+seed*719.,seed+1.782);
  let a=hash12(key);
  let b=hash12(key+17.36);
  let c=hash12(key+93.1);
  let t=w.eye.w;
  let wind=w.weather.x;
  let day=w.bounce.w;
  let thermal=w.sun.w;
  var at=source.xyz;
  var size=vec2f(.01);
  var angle=0.;
  var alpha=1.;
  var shade=vec3f(1.);
  var softness=.07;
  var phase=0.;
  var cut=vec2f(0.);
  var extra=0.;
  if(kind==0u){
    // The fast, tight core frays into wind-driven ribbons. Successive puffs
    // share a moving centreline but they never advance in lockstep.
    let hearth=source.w;
    let steam=info.y>.5;
    let life=select(5.8+5.1*hearth+2.45*seed,2.6+.55*seed,steam);
    let flow=select(wind,wind*.22,steam);
    let age=fract((index+a*.39)/24.+seed+t/life);
    let elapsed=life*age;
    let head=age*(.39+.61*age);
    let rise=select((3.5+10.*hearth)*(1.+(seed-.5)*.52),1.22+.26*seed,steam)*head;
    let wav=sin(2.23*elapsed-1.11*t+seed*19.);
    let gust=.76+.26*sin(.72*elapsed-.28*t+seed*5.1);
    let eddy=(.028+.115*rise)*(.28+.22*wind);
    at+=vec3f(
      flow*(.12*elapsed+head*life*.75*gust)+eddy*(wav+(a-.5)*1.2),
      rise+.065+.06*age*sin(elapsed*2.+a*5.),
      -.23*flow*elapsed+eddy*(sin(1.26*elapsed-.80*t+seed*7.7)+(b-.5)));
    let r=select(.143+rise*(.177+.077*a+.08*wind)+age*.37,.095+age*(.23+.12*c),steam);
    size=vec2f(r*(.92+.21*b),select(.32,.05,steam)+r*(.76+.56*c));
    let along=vec3f(flow*(.25+.72*age),1.,-.23*flow);
    angle=-atan2(dot(along,w.right.xyz),dot(along,w.up.xyz)+.000001)+(.20+.28*age)*(c-.5);
    softness=.53*r;
    let dist=length(at-w.eye.xyz);
    let facing=sat(dot(w.sun.xyz,(at-w.eye.xyz)/max(.001,dist)));
    let sunlit=.19+.37*pow(facing,4.)+.18*seed;
    let vapor=w.bounce.rgb*vec3f(.84,.82,.75)+w.light.rgb*sunlit*thermal;
    shade=mix(vapor,mistColor((at-w.eye.xyz)/max(.001,dist)),fogAmount(dist,at.y));
    let breakUp=.64+.27*sin(elapsed*1.4-t*1.34+seed*27.)+.13*b;
    let density=(.19+hearth*.148)*mix(1.,.42,age)*breakUp;
    let cold=smoothstep(2.41,3.,w.sky.z);
    alpha=density*w.gobo.z*(1.+.4*cold)*smoothstep(.0,.075,age)*(1.-smoothstep(.39,1.,age));
    alpha*=smoothstep(.52,2.2,dist)*(1.-smoothstep(740.,1830.,dist));
    if(steam) {
      alpha*=.73*(1.-smoothstep(70.,146.,dist));
      shade+=w.bounce.rgb*.43;
    }
    cut=vec2f(seed,t*.014-seed)+vec2f(a,c)*.37;
    extra=clamp(log2(max(.001,dist*w.up.w/(w.size.y*r))*.21*512.),0.,7.);
    if(index>=24.) {
      // Above dispersed households the top of the plume stretches along
      // the roof line and pools in the cool air. Its tail moves with the
      // same wind as the plume and fades before the viewer reaches it.
      let lift=sin(.36*t+seed*86.);
      let altitude=5.+5.*hearth+1.5*lift;
      at=source.xyz+vec3f((10.+1.23*sin(.25*t+seed*16.)+3.*b)*wind,altitude,-2.4*wind);
      let range=length(at-w.eye.xyz);
      let lowSun=1.-smoothstep(.04,.51,w.light.w);
      size=vec2f(11.+7.*a+wind*1.2,2.45+1.15*b+abs(w.front.y)*3.);
      softness=5.2;
      angle=.035*lift-.03-atan2(w.right.y,w.up.y+.00001);
      alpha=(.019+.048*lowSun+.022*cold)*w.gobo.z*day*hearth*(1.+.12*lift);
      alpha*=smoothstep(22.,88.,range)*(1.-smoothstep(540.,1470.,range));
      if(steam){alpha=0.;}
      cut=vec2f(3.*seed-.008*wind*t,.003*t+2.*b);
      extra=clamp(log2(max(.001,range*w.up.w/(w.size.y*4.))*103.),0.,7.);
      shade=mix(w.horizon.rgb,vapor,.63);
    }
  } else if(kind<3u) {
    let blossom=kind==1u;
    let rate=select(.92,1.24,blossom);
    let stage=fract(t/(rate*(4.9+4.1*b))+a);
    let h=info.y;let r=info.z;
    let theta=6.2831853*c;
    let release=(.56+.26*b)*h;
    let fall=stage*release;
    let sway=t*(1.4+c*.81)+a*43.;
    let offset=vec2f(cos(theta),sin(theta))*(.52+a*.68)*r;
    at+=vec3f(offset.x+.51*sin(sway)+wind*stage*(3.3+1.7*b),
        release-fall+.17*sin(sway*2.7),
        offset.y+.42*cos(sway*.83)-wind*stage*.86);
    let dist=length(at-w.eye.xyz);
    let spring=1.-smoothstep(.02,.68,w.sky.z);
    let autumn=smoothstep(1.44,1.98,w.sky.z)*(1.-smoothstep(2.1,2.68,w.sky.z));
    let radial=select(.029+.033*a,.020+.017*c,blossom);
    let flutter=abs(cos(t*(1.23+b*2.15)+15.*a));
    size=vec2f(.22+.53*flutter,1.)*radial;
    angle=sway*.57+sin(sway)*1.02;
    let lit=w.bounce.rgb*.86+w.light.rgb*thermal*(.24+.48*flutter);
    let pigment=select(mix(vec3f(.93,.258,.024),vec3f(1.,.65,.081),b),vec3f(1.1,.78,.84),blossom);
    shade=pigment*lit;
    alpha=select(autumn*source.w,spring,blossom)*smoothstep(.015,.17,stage)*(1.-smoothstep(.79,.99,stage));
    alpha*=smoothstep(.27,1.15,dist)*(1.-smoothstep(16.,36.,dist));
    phase=c;
  } else {
    // Wrap a world-fixed population beyond its visibility shell. Nothing
    // slides with the camera when the bird banks or changes altitude.
    let snow=kind==3u;
    let span=select(16.,48.,snow);
    let k=select(.34,1.,snow);
    let drift=vec3f((.35+.27*a)*wind*t+.45*sin(t*.95+53.*a),select(.06,-.71-b*.76,snow)*t+.23*sin(t*1.51+17.*c),-.16*wind*t+.46*cos(t*.71+43.*c))*k;
    let rel=span*(fract(vec3f(a,b,c)+(drift-w.eye.xyz)/span+.5)-.5);
    at=w.eye.xyz+rel;
    let dist=length(rel);
    let life=(1.-smoothstep(.31,.49,dist/span))*smoothstep(.54,2.,dist);
    let pixel=dist*w.up.w*2./w.size.y;
    let scale=select(.003+.004*a,.009+.014*a,snow);
    let rad=max(scale,pixel*1.48);
    size=vec2f(rad,rad*select(1.,1.24+.38*b,snow));
    angle=wind*.34*w.right.x-.035+.11*(a-.5);
    let light=pow(sat(dot(normalize(rel),w.sun.xyz)),3.);
    let flicker=.59+.4*sin(t*(.9+a)+b*62.);
    let sun=w.sun.w*w.light.rgb;
    shade=select(sun*vec3f(1.5,1.13,.68)+w.bounce.rgb,w.bounce.rgb*1.69+sun*.66,snow);
    let amount=select((.19+.56*light)*flicker*source.w*sat(w.sun.w),.62+.35*b,snow);
    alpha=life*amount*clamp(scale/rad,.25,1.);
    phase=b;
  }
  let p=at-w.eye.xyz;
  let z=dot(w.front.xyz,p);
  let offset=turn(angle,uv*size);
  var o:Drift;
  o.clip=vec4f(vec2f((dot(w.right.xyz,p)+offset.x)/w.right.w,(dot(w.up.xyz,p)+offset.y)/w.up.w)+w.offset.xy*z,w.front.w,z);
  if(kind==0u){alpha*=smoothstep(.09,.81,z);}
  if(alpha<.001||z<.06){o.clip=vec4f(-2.,0.,0.,1.);}
  o.xy=uv;o.paint=vec4f(shade,alpha);
  o.param=vec4f(softness,phase,cut);o.kind=kind;
  if(kind==0u){o.param.y=extra;}
  return o;
}
@fragment fn airFragment(i:Drift)->@location(0) vec4f {
  let z=1./i.clip.w;
  let opaque=w.front.w/max(textureLoad(sceneDepth,vec2i(i.clip.xy),0),.0000001);
  if(opaque<=z){discard;}
  let uv=i.xy;
  let r2=dot(uv,uv);
  var a=i.paint.a*smoothstep(0.,i.param.x,opaque-z);
  if(i.kind==0u){
    if(r2>1.07){discard;}
    let q=i.param.zw;
    let coarse=textureSampleLevel(airNoise,airFilter,q+uv*.092,14,i.param.y).r;
    let fuzz=textureSampleLevel(airNoise,airFilter,q.yx+uv*.18,15,i.param.y+.36).r;
    let density=.53+.83*coarse+(fuzz-.5)*.95;
    let core=sat(1.-r2+(coarse-.5)*.26);
    a*=core*core*max(.08,density)*(1.-smoothstep(.72,1.,r2));
  }else if(i.kind<=2u){
    let t=uv.y*.5+.5;
    let taper=sin(3.14159265*t);
    var width=.92*pow(max(0.,taper),.77);
    if(i.kind==1u){width*=1.-.39*t;}
    else{width*=.9+.10*sin(t*21.);}
    a*=1.-smoothstep(width-.18,width+.01,abs(uv.x+.09*sin(uv.y*3.+i.param.y)));
    a*=1.-smoothstep(.89,.995,abs(uv.y));
  } else {
    a*=1.-smoothstep(.016,.95,r2);
  }
  a=sat(a);
  return vec4f(i.paint.rgb*a,a);
}
