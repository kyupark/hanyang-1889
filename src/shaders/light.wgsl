// All lighting is evaluated in linear, scene-referred RGB. The camera never
// clips the sky into the 8-bit albedo buffer.
@group(1) @binding(0) var albedo:texture_2d<f32>;
@group(1) @binding(1) var normals:texture_2d<f32>;
@group(1) @binding(2) var zbuffer:texture_depth_2d;
@group(1) @binding(3) var shadowMap:texture_depth_2d_array;
@group(1) @binding(4) var comparison:sampler_comparison;
@group(1) @binding(5) var clouds:texture_2d_array<f32>;
@group(1) @binding(6) var filtering:sampler;
@group(1) @binding(7) var detail:texture_2d_array<f32>;

@group(1) @binding(8) var lookingGlass:texture_2d<f32>;
@group(1) @binding(9) var smoothGlass:sampler;

@group(1) @binding(10) var horizons:texture_2d_array<f32>;
fn skyColor(dir:vec3f,detailLevel:f32)->vec3f {
  let h=max(.0,dir.y);
  let s=clamp(dot(dir,w.sun.xyz),0.,1.);
  let height=sqrt(h);
  let arc=1.-exp(-height*3.25);
  let day=w.bounce.w;
  let sunset=day*(1.-smoothstep(.02,.48,w.light.w));
  let layer=smoothstep(0.,.09,h);
  let haze=mix(w.horizon.rgb,w.horizon.rgb*vec3f(1.,.61,.33),sunset*layer);
  let space=w.zenith.rgb*mix(vec3f(.67,.84,1.),vec3f(.75,.58,.71),sunset);
  let rayleigh=mix(haze,space,arc);
  let solar=w.light.rgb*mix(vec3f(1.),vec3f(1.0,.56,.29),sunset);
  let rim=solar*w.sun.w*(pow(s,7.)*.22+pow(s,32.)*.36+pow(s,460.)*.78);
  var col=rayleigh+rim;
  if(h>0. && w.sky.w>.002) {
    let uv=dir.xz*(.204/sqrt(h*h+.019))+w.eye.xz*.000086+w.eye.w*w.weather.x*vec2f(-.00051,.00011);
    let c=hanyangCloud(clouds,filtering,uv,dir,w.sun.xyz,detailLevel+max(0.,log2(.135/(h+.028)))*1.38);
    let shadow=w.bounce.rgb*mix(vec3f(.72,.77,.81),vec3f(.58,.43,.55),sunset)*(.43+.32*day);
    let bright=solar*(.33+.84*w.sun.w);
    let opacity=smoothstep(.012,.21,h)*min(1.,w.sky.w);
    let density=clamp(c.x*w.sky.w,.0,1.);
    let light=c.y*(1.+pow(s,9.)*.66);
    col=mix(col,shadow,opacity*density)+(bright-shadow)*light*opacity*day;
    col+=w.bounce.rgb*(c.z-.5*c.x)*opacity*.27;
  }
  let disc=smoothstep(.99992,.999956,s);
  col+=w.light.rgb*(disc*19.+pow(s,1700.)*1.05)*smoothstep(-.03,.08,w.light.w);
  if(day<.75 && h>.0){
    let q=dir.xz/(h+.6)*820.;
    let a=hash12(floor(q));
    let star=max(0.,1.-length(fract(q)-.5)*2.5);
    col+=vec3f(.58,.71,.94)*step(.997,a)*star*(1.-day)*smoothstep(0.,.17,h);
    let moon=normalize(vec3f(-.55,.37,-.64));
    col+=vec3f(.72,.85,1.)*pow(max(0.,dot(moon,dir)),1580.)*.23*(1.-day);
    col+=vec3f(1.25,1.34,1.48)*smoothstep(.999896,.999927,dot(moon,dir))*(1.-day);
  }
  return col;
}
fn sunShadow(p:vec3f,n:vec3f)->f32 {
  if(w.gobo.x==0.||w.sun.w<=.002){return 1.;}
  let inv=1./w.shadowX.w;
  for(var k=0u;k<3u;k++){
    let rad=w.cascades[k].w;
    let t=2.*inv*rad;
    let normalBias=t*(.38+1.06*(1.-max(.0,dot(n,w.sun.xyz))));
    let proj=shadowProject(p+n*normalBias+w.sun.xyz*t*.38,k);
    let uv=vec2f(.5,-.5)*proj.xy+.5;
    let edge=max(abs(proj.x),abs(proj.y));
    if(edge>.988||proj.z<=0.||proj.z>=1.){continue;}
    let dz=proj.z-.0000015;
    let d=vec2f(.40,.69)*inv;
    let a=textureSampleCompareLevel(shadowMap,comparison,uv+d,i32(k),dz);
    let b=textureSampleCompareLevel(shadowMap,comparison,uv-d,i32(k),dz);
    let c=textureSampleCompareLevel(shadowMap,comparison,uv+vec2f(d.y,-d.x),i32(k),dz);
    let e=textureSampleCompareLevel(shadowMap,comparison,uv+vec2f(-d.y,d.x),i32(k),dz);
    let q=(a+b+c+e)*.25;
    return mix(q,1.,select(.0,smoothstep(.78,.988,edge),k==2u));
  }
  return 1.;
}
fn readZ(ix:vec2i)->f32 {
  let v=textureLoad(zbuffer,clamp(ix,vec2i(0),vec2i(w.size.xy)-1),0);
  return w.front.w/max(v,.0000001);
}
// Horizon-based short-range ambient occlusion. Reconstruct actual world-space
// offsets instead of darkening every object outline.
fn contact(coord:vec2i,p:vec3f,n:vec3f,depth:f32)->f32 {
  if(w.weather.z<.01||depth>2500.){return 1.;}
  let radius=clamp(.07+depth*.082,.08,6.);
  let pixels=clamp(radius*w.size.y*.5/(w.up.w*depth),2.,56.);
  let uv=(vec2f(coord)+.5)*w.size.zw;
  let rot=6.2831853*fract(52.982*fract(dot(vec2f(coord),vec2f(.06711056,.00583715))));
  var r=vec2f(cos(rot),sin(rot));
  var occ=0.;
  for(var k=0;k<10;k++){
    let step=(f32(k)+1.)*.1;
    let offset=round(r*(1.+pixels*step*step));
    let z=readZ(coord+vec2i(offset));
    let delta=ray(uv+offset*w.size.zw)*z-p;
    let l2=dot(delta,delta);
    let diffuse=max(0.,dot(delta,n)*inverseSqrt(l2+.000001)-.087);
    occ+=diffuse*max(0.,1.-l2/(radius*radius));
    r=vec2f(-.73737*r.x-.67549*r.y,.67549*r.x-.73737*r.y);
  }
  return clamp(1.-occ*.236*w.weather.z,.18,1.);
}
fn reflection(p:vec3f,rd:vec3f,n:vec3f)->vec3f {
  let r=reflect(rd,n);
  let sky=skyColor(r,2.17);
  if(w.grade.y<.001){return sky;}
  let edge=1.-smoothstep(.5,2.3,abs(w.eye.y+p.y-w.grade.x));
  let off=vec2f(n.x*w.right.x+n.z*w.right.z,-n.x*w.front.x-n.z*w.front.z);
  let dist=length(p);
  let uv=uvProject(p)+off*vec2f(.063,.173)*clamp(.36+25./(dist+20.),.36,1.);
  let reflected=textureSampleLevel(lookingGlass,smoothGlass,uv,0.);
  let fall=1.-smoothstep(.44,.51,max(abs(uv.x-.5),abs(uv.y-.5)));
  let reflectedColor=reflected.rgb+sky*(1.-reflected.a);
  return mix(sky,reflectedColor,fall*edge*w.grade.y*w.material.w);
}
@fragment fn illuminate(f:FullOut)->@location(0) vec4f {
  let coord=vec2i(f.position.xy);
  let raw=textureLoad(zbuffer,coord,0);
  let beam=ray(f.uv);
  let rd=normalize(beam);
  if(raw<.000000001){return vec4f(skyColor(rd,.0),1.);}
  let depth=w.front.w/raw;
  let rel=beam*depth;
  let p=rel+w.eye.xyz;
  let dist=length(rel);
  let pixel=textureLoad(albedo,coord,0);
  let id=u32(round(pixel.w*255.));
  let gn=textureLoad(normals,coord,0);
  let n=normalize(gn.rgb*2.-1.);
  let sunlight=w.sun.xyz;
  let halfv=normalize(sunlight-rd);
  let ndl=dot(n,sunlight);
  let facing=sat(dot(n,-rd));
  let terrainVis=hanyangHorizon(horizons,filtering,p,vec3f(w.sun.x,max(0.,w.light.w),w.sun.z));
  let vis=min(sunShadow(p,n),mix(1.,terrainVis,w.gobo.x));
  let ao=contact(coord,rel,n,depth);
  let ndh=max(0.,dot(n,halfv));
  let leaf=id==16u||id==17u||id==22u||id==23u;
  let cloth=id==11u||id==26u;
  let feather=id==21u;
  let smoothSurface=id==20u||id==24u||id==27u||id==30u;
  let wet=select(w.material.y*.78,.75,smoothSurface);
  let ambient=mix(vec3f(.36,.291,.222)*(.20+.80*w.bounce.w),w.bounce.xyz,sat(.55+.45*n.y))*w.weather.y;
  let bounce=w.light.rgb*(.026+.063*(1.-sat(n.y)))*w.sun.w;
  let cuv=p.xz*.000086+sunlight.xz*((.14-p.y*.000086)/(.055+max(.05,sunlight.y)))+w.eye.w*w.weather.x*vec2f(-.00051,.00011);
  let cloudShade=textureSampleLevel(clouds,filtering,cuv,0,4.2).r;
  let direct=w.light.rgb*w.sun.w*vis*(1.-cloudShade*min(.36,w.sky.w*.285)*smoothstep(.08,.26,sunlight.y));
  let wrap=select(max(0.,ndl),sat(.39+.61*ndl),leaf||cloth);
  var base=pow(pixel.rgb,vec3f(2.16));
  let fresnel=pow(1.-facing,4.);
  let specF=select(.02,.075,id==6u)+wet*.20;
  let specP=select(27.,60.,id==6u)+wet*88.;
  var color=base*((ambient+bounce)*ao+direct*wrap*mix(.52,1.,ao));
  color+=direct*pow(ndh,specP)*(specF+fresnel*.28)*sat(ndl*4.);
  color+=w.zenith.rgb*specF*fresnel*ao;
  if(leaf){color+=base*direct*max(-ndl,.0)*.64+base*w.light.rgb*pow(sat(dot(rd,sunlight)),4.)*.19;}
  if(feather) {
    let glint=pow(max(.0,dot(n,halfv)),13.);
    let pearly=mix(vec3f(.008,.028,.061),vec3f(.021,.083,.078),smoothstep(.12,.92,facing));
    color+=(direct*.66+w.bounce.rgb)*pearly*(.27+glint+.36*fresnel)*ao;
  }
  if(id==24u){color+=vec3f(.72,.37,.086)*(direct*pow(ndh,50.)+w.bounce.rgb*fresnel)*.82;}
  if(id==18u||id==19u||id==29u) {
    let night=1.-smoothstep(-.07,.38,w.light.w);
    let lit=select(.1+.45*night, .25+2.15*night,id==19u);
    let glow=select(lit,2.6+.3*sin(w.eye.w*11.),id==29u);
    color+=vec3f(1.,.42,.103)*w.weather.w*glow*(.73+.27*gn.a);
  }
  if(id==8u){
    let reflected=reflection(rel,rd,n);
    let glitter=pow(ndh,395.)*direct*2.15;
    let fr=.067+.89*pow(1.-facing,3.6);
    color=mix(base*(ambient*.78+direct*.48),reflected,clamp(fr,.13,.88))+glitter;
    // Even a fully shaded pier returns a nearly uniform colour. Mix a
    // travelling capillary pattern into the diffuse water and skylight lobe.
    let nearby=1.-smoothstep(16.,68.,dist);
    let flow=p.xz*vec2f(.193,.73)+w.eye.w*vec2f(-.118,.023);
    let ripple=textureSampleLevel(detail,filtering,flow,8,clamp(log2(max(.1,dist)*.16),0.,5.));
    let wave=sin(dot(p.xz,vec2f(23.3,3.8))+ripple.r*6.4-w.eye.w*2.65)*.67+sin(dot(p.xz,vec2f(32.7,-5.1))+4.1*ripple.x-w.eye.w*3.48)*.33;
    let crest=smoothstep(.49,.78,ripple.x+.091*wave);
    let skyFill=w.bounce.rgb*(.023+.078*crest)*(.61+.39*facing);
    color=mix(color,color*(.94+.16*wave+.17*(ripple.r-.5))+skyFill,sat(nearby*(.84-.35*vis)*w.material.z*.87));
    color*=mix(.77,1.,ao);
  }
  let airNoise=textureSampleLevel(detail,filtering,p.xz*.00063+vec2f(.000071*w.eye.w,0.),15,1.4).r;
  let fog=clamp(fogAmount(dist,p.y)*(1.+(airNoise-.5)*.34*smoothstep(50.,360.,dist)),0.,1.);
  color=mix(color,mistColor(rd),fog);
  return vec4f(max(color,vec3f(0.)),1.);
}
