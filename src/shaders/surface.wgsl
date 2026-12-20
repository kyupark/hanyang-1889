@group(1) @binding(0) var surfaces:texture_2d_array<f32>;
@group(1) @binding(1) var filtering:sampler;
struct VertexIn {
  @location(0) pos:vec3f,
  @location(1) n:vec4f,
  @location(2) color:vec4f,
  @location(3) tex:vec2f,
  @location(4) rx:vec4f,
  @location(5) ry:vec4f,
  @location(6) rz:vec4f,
  @location(7) tint:vec4f,
};
struct Surface {
  @builtin(position) clip:vec4f,
  @location(0) world:vec3f,
  @location(1) normal:vec3f,
  @location(2) col:vec3f,
  @location(3) uv:vec2f,
  @location(4) @interpolate(flat) mat:u32,
  @location(5) @interpolate(flat) variation:f32
};
fn worldAt(v:VertexIn,id:u32)->vec3f {
  let p=vec4f(v.pos,1.);
  var q=vec3f(dot(v.rx,p),dot(v.ry,p),dot(v.rz,p));
  if(id>=36u && id<=43u) {
    let s=sin(w.eye.w*1.27+q.x*.57+q.z*.48);
    q.x+=s*(v.tex.y*.045+.02)*w.weather.x;
    q.z+=cos(q.x*.87-w.eye.w)*.031*v.tex.y*w.weather.x;
  }
  return q;
}
struct ShadeCoord {
  @builtin(position) clip:vec4f,
  @location(0) uv:vec2f,
  @location(1) @interpolate(flat) mat:u32
};
override CASCADE:u32=0u;
@vertex fn depthVertex(v:VertexIn)->ShadeCoord {
  var o:ShadeCoord;
  o.mat=u32(round(v.n.w*127.));
  o.clip=vec4f(shadowProject(worldAt(v,o.mat),CASCADE),1.);
  o.uv=v.tex;
  return o;
}
@fragment fn depthFragment(v:ShadeCoord) {
  if (v.mat==8u || (v.mat>=36u && leafMask(v.uv,v.mat)<.5)){discard;}
}
@vertex fn modelVertex(v:VertexIn)->Surface {
  let id=u32(round(v.n.w*127.));
  let q=worldAt(v,id);
  let p=q-w.eye.xyz;
  let z=dot(w.front.xyz,p);
  var o:Surface;
  var bias=0.;
  if(id==10u){bias=.000036;}
  o.clip=vec4f(vec2f(dot(w.right.xyz,p)/w.right.w,dot(w.up.xyz,p)/w.up.w)+w.offset.xy*z,w.front.w*(1.+bias),z);
  o.world=q;
  let scale=1./max(v.rx.xyz*v.rx.xyz+v.ry.xyz*v.ry.xyz+v.rz.xyz*v.rz.xyz,vec3f(.000000001));
  let n=v.n.xyz*scale;
  let N=vec3f(dot(v.rx.xyz,n),dot(v.ry.xyz,n),dot(v.rz.xyz,n));
  o.normal=N*inverseSqrt(max(.0000000001,dot(N,N)));
  o.col=v.color.rgb*v.tint.rgb;
  o.variation=hash12(vec2f(v.rx.w,v.rz.w)*.733+v.tint.rg*33.);
  o.mat=id;
  if(v.color.a>.5){o.uv=v.tex;}
  else{
    let measures=array<f32,16>(3.55,1.52,5.8,4.7,5.8,3.1,2.28,2.42,3.8,5.22,4.4,1.08,1.18,4.7,6.,3.55);
    let nm=abs(o.normal);
    let top=nm.y>=max(nm.x,nm.z);
    var plane=select(vec2f(q.x,-q.y),vec2f(q.z,-q.y),nm.x>nm.z);
    if(top){plane=q.xz;}
    if(id==6u && abs(v.n.y)>.23){
      let ax=abs(v.n.x)>abs(v.n.z);
      let local=select(v.pos.xz,v.pos.zx,ax);
      plane=vec2f(local.x,local.y*1.12);
    }
    o.uv=plane/measures[min(id,15u)];
  }
  return o;
}
struct GBuffer {
  @location(0) albedo:vec4f,
  @location(1) normal:vec4f,
};
@fragment fn modelFragment(i:Surface)->GBuffer {
  var o:GBuffer;
  let id=select(i.mat,i.mat-20u,i.mat>=36u && i.mat<=43u);
  let leaf=id==16u||id==17u||id==22u||id==23u;
  let idx=select(select(min(id,15u),5u,leaf),1u,id==25u);
  let uv=select(i.uv,i.world.xz*.31+i.world.y*.21,leaf);
  let tex=textureSample(surfaces,filtering,uv,i32(idx)).rgb;
  let stain=textureSample(surfaces,filtering,i.world.xz*.045+vec2f(i.world.y*.074,.01),15).r-.5;
  let dx=dpdx(i.world);let dy=dpdy(i.world);let du=dpdx(uv);let dv=dpdy(uv);
  if(i.mat>=36u&&leafMask(i.uv,i.mat)<.5){discard;}
  var n=normalize(i.normal+vec3f(0.,.00001,0.));
  if(!leaf&&dot(n,w.eye.xyz-i.world)<0.){n=-n;}
  let norig=n;
  var c=i.col;
  let dist=length(i.world-w.eye.xyz);
  let d=w.material.x;
  let rough=select(select(.8,1.32,id==6u||id==7u||id==9u),.5,id==21u||id==11u||id==12u);
  let patina=select(.105,.39,id==0u||id==2u||id==3u||id==4u||id==9u||id==10u);
  c*=max(.18,1.+((tex.r-.5)*rough+stain*patina)*d);
  var basis=vec3f(1.,0.,0.);
  if(abs(n.x)>.69){basis=vec3f(0.,0.,1.);}
  var u=normalize(basis-dot(basis,n)*n);
  var v=cross(n,u);
  let det=du.x*dv.y-dv.x*du.y;
  let tx=(dx*dv.y-dy*du.y)*sign(det);
  let ty=(dy*du.x-dx*dv.x)*sign(det);
  if(dot(tx,tx)>.00000000000001 && dot(ty,ty)>.00000000000001 && !leaf){
    u=normalize(tx);v=normalize(ty);
  }
  let gradient=tex.gb*2.-1.;
  let strength=select(.22,.48,id==6u||id==7u||id==3u||id==4u||id==9u);
  n=normalize(n+(u*gradient.x+v*gradient.y)*strength*d);
  if(id==4u) {
    // Unequal scales, oblique coordinates and elevation-following fractures break
    // the repeat on broad slopes without changing surveyed terrain boundaries.
    let st=i.world.xz;
    let band=mat2x2f(.844,.536,-.536,.844)*st;
    let level=clamp(log2(max(dist,.2)*.0025),0.,7.);
    let landmark=textureSampleLevel(surfaces,filtering,band*.0037+vec2f(i.world.y*.006,0.),5,level);
    let detail=textureSampleLevel(surfaces,filtering,(st.yx+vec2f(i.world.y*1.73,i.world.y*.67))*.0183,9,level+1.13);
    let relief=smoothstep(.018,.195,1.-abs(norig.y)+(detail.r-.4)*.16);
    let old=landmark.r-.5;
    let field=detail.r-.5;
    let steep=smoothstep(24.,112.,i.world.y);
    c*=max(vec3f(.45),vec3f(1.)+d*(old*vec3f(.58,.46,.35)+field*vec3f(.37,.39,.31)));
    let shade=1.-smoothstep(.24,.48,landmark.r+.08*field);
    c*=vec3f(1.)-shade*steep*d*vec3f(.30,.20,.23);
    let outcrop=smoothstep(.48,.77,detail.r+.24*old)*relief*steep;
    c=mix(c,vec3f(.56,.521,.463)*(.80+.60*field),min(.85,outcrop*d));
    let drift=mix(landmark.gb,detail.gb,relief)*2.-1.;
    n=normalize(n+vec3f(drift.x,0.,drift.y)*(.12+relief*.33)*d);
  }

  let season=w.sky.z;
  let autumn=smoothstep(1.16,2.,season);
  let cold=smoothstep(2.25,3.,season);
  let spring=1.-smoothstep(0.,.88,season);
  if(leaf){
    let k=i.variation;
    let lum=dot(c,vec3f(.24,.65,.11));
    var fall=mix(vec3f(1.42,1.06,.44),vec3f(1.64,.69,.32),k)*lum;
    if(id==22u){fall=mix(vec3f(2.02,.43,.18),vec3f(2.12,1.03,.2),k)*lum;}
    if(id==17u){fall=c*vec3f(1.13,1.,.89);}
    if(id==16u){fall=mix(vec3f(1.26,1.08,.56),vec3f(1.51,.85,.44),k)*lum;}
    let f=select(.95,.32+.42*k,id==16u);
    c=mix(c,fall,autumn*f);
    if(id==23u){
      let flowers=smoothstep(.19,.55,lum+stain*.17);
      c=mix(c,vec3f(1.,.965,.894)*(.49+lum),spring*(.49+.51*flowers));
    }
    else {c=mix(c,c*vec3f(1.05,1.14,1.02),spring);}
    c=mix(c,select(vec3f(.33,.29,.225)*(.48+lum),c*vec3f(.72,.9,.96),id==17u),cold);
  }
  if(id==4u){c=mix(c,c*vec3f(1.096,1.0,.91),autumn);c=mix(c,c*vec3f(.92,1.17,1.04),spring);}
  if(id==8u){
    let t=w.eye.w*w.weather.x;
    let q=i.world.xz*vec2f(.13,.29);
    let w1=textureSampleLevel(surfaces,filtering,q+vec2f(.036,.014)*t,8,clamp(log2(max(dist,.2)*.09),0.,7.)).gb-.5;
    let w2=textureSampleLevel(surfaces,filtering,q.yx*1.81+vec2f(.023,-.03)*t,8,clamp(log2(max(dist,.2)*.17),0.,7.)).gb-.5;
    let grad=(w1+w2*.58)*w.material.z;
    n=normalize(vec3f(grad.x*.104,1.,grad.y*.165));
    c=i.col;
  }
  if(cold>.001&&id!=8u&&id!=11u&&id!=21u&&id!=26u&&id!=30u){
    let settled=smoothstep(.18,.78,norig.y+(tex.r-.5)*.62+stain*.33);
    c=mix(c,vec3f(.90,.93,.96)*(1.+stain*.11),settled*cold*.94);
  }
  let wet=w.material.y*max(0.,norig.y);
  c*=1.-wet*.24;
  o.albedo=vec4f(c,f32(id)/255.);
  o.normal=vec4f(n*.5+.5,i.variation);
  return o;
}

// Render nearby shore geometry from below the waterline. The reflection
// uses a less expensive diffuse model at half resolution and clips the bed.
@vertex fn mirrorVertex(v:VertexIn)->Surface {
  let id=u32(round(v.n.w*127.));
  let q=worldAt(v,id);
  let p=vec3f(q.x,2.*w.grade.x-q.y,q.z)-w.eye.xyz;
  let z=dot(w.front.xyz,p);
  var o:Surface;
  o.clip=vec4f(dot(w.right.xyz,p)/w.right.w,dot(w.up.xyz,p)/w.up.w,w.front.w,z);
  o.world=q;
  let n=v.n.xyz/max(v.rx.xyz*v.rx.xyz+v.ry.xyz*v.ry.xyz+v.rz.xyz*v.rz.xyz,vec3f(.000000001));
  o.normal=normalize(vec3f(dot(v.rx.xyz,n),dot(v.ry.xyz,n),dot(v.rz.xyz,n))+vec3f(.0,.0000001,.0));
  o.col=v.color.rgb*v.tint.rgb;o.uv=v.tex;o.mat=id;o.variation=0.;
  return o;
}
@fragment fn mirrorFragment(i:Surface)->@location(0) vec4f {
  if(i.mat==8u || i.world.y<w.grade.x-.045 || (i.mat>=36u&&leafMask(i.uv,i.mat)<.5)){discard;}
  var base=i.col*i.col;
  if(i.mat==16u||i.mat==22u||i.mat==23u||i.mat>=36u){
    base=mix(base,base*vec3f(1.88,.85,.51),smoothstep(1.25,2.,w.sky.z));
  }
  let lit=w.bounce.rgb*w.weather.y*.62+w.light.rgb*w.sun.w*max(.0,dot(i.normal,w.sun.xyz))*.68;
  let d=i.world-w.eye.xyz;
  let color=mix(lit*base,mistColor(normalize(d)),fogAmount(length(d),i.world.y));
  return vec4f(color,1.);
}
