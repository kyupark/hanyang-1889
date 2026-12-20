struct Frame {
  eye:vec4f, right:vec4f, up:vec4f, front:vec4f,
  sun:vec4f, light:vec4f, zenith:vec4f, horizon:vec4f,
  bounce:vec4f, sky:vec4f, weather:vec4f, film:vec4f,
  effects:vec4f, material:vec4f, size:vec4f, gobo:vec4f,
  shadowX:vec4f, shadowY:vec4f, shadowZ:vec4f,
  cascades:array<vec4f,3>,
  grade:vec4f, clock:vec4f, offset:vec4f, previous:array<vec4f,4>,
};
@group(0) @binding(0) var<uniform> w:Frame;
fn sat(x:f32)->f32 {return clamp(x,0.,1.);}
fn sq(x:f32)->f32 {return x*x;}
fn hash12(a:vec2f)->f32 {
  var p=fract(vec3f(a.xyx)*.1031);
  p+=dot(p,p.yzx+33.33);
  return fract((p.x+p.y)*p.z);
}
fn ray(uv:vec2f)->vec3f {
  let clip=vec2f(uv.x*2.-1.,1.-2.*uv.y)-w.offset.xy;
  return w.front.xyz+w.right.xyz*(clip.x*w.right.w)+w.up.xyz*(clip.y*w.up.w);
}
fn uvProject(p:vec3f)->vec2f {
  let xy=vec2f(dot(w.right.xyz,p)/w.right.w,dot(w.up.xyz,p)/w.up.w);
  return .5+vec2f(.5,-.5)*(xy/max(.001,dot(p,w.front.xyz))+w.offset.xy);
}
fn shadowProject(p:vec3f,k:u32)->vec3f {
  let c=w.cascades[k]; let d=p-c.xyz;
  let r=c.w;
  return vec3f(dot(w.shadowX.xyz,d)/r,dot(w.shadowY.xyz,d)/r,.5-dot(w.shadowZ.xyz,d)*.5/max(r*1.8,400.));
}
fn fogAmount(distance:f32, elevation:f32)->f32 {
  let fall=exp(-max(0.,(elevation+w.eye.y)*.5-28.)*.0028);
  let tau=distance*w.sky.y*(.00021+.00034*fall);
  return 1.-exp(-tau);
}
fn mistColor(rd:vec3f)->vec3f {
  let warm=pow(max(dot(w.sun.xyz,rd),0.),5.);
  let dusk=1.-smoothstep(.07,.62,w.light.w);
  let blue=vec3f(.46,.60,.71)*w.horizon.rgb;
  return mix(mix(blue,w.horizon.rgb,.15),w.horizon.rgb*(.97+.26*dusk),warm)+w.light.rgb*warm*.085*w.sun.w;
}
struct FullOut {
  @builtin(position) position:vec4f,
  @location(0) uv:vec2f,
};
@vertex fn fullscreen(@builtin(vertex_index) i:u32)->FullOut {
  var o:FullOut;
  let p=vec2f(f32((i<<1u)&2u),f32(i&2u));o.uv=p;
  o.position=vec4f(p*vec2f(2.,-2.)+vec2f(-1.,1.),0.,1.);
  return o;
}
