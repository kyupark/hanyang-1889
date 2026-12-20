@group(1) @binding(0) var image:texture_2d<f32>;
@group(1) @binding(1) var linear:sampler;
@group(1) @binding(2) var depthTex:texture_depth_2d;

fn exposed(c:vec3f)->vec3f {
  let k=max(vec3f(.0),c*w.sky.x);
  // A bounded filmic shoulder with just enough headroom for sunlit plaster.
  let x=k*vec3f(1.+w.film.z,1.,1.-w.film.z);
  let a=(x*(2.51*x+.03))/(x*(2.43*x+.59)+.14);
  let b=pow(clamp(a,vec3f(.0),vec3f(1.)),vec3f(.454545));
  let grey=dot(b,vec3f(.2126,.7152,.0722));
  let satColor=mix(vec3f(grey),b,w.film.y);
  return (satColor-.43)*w.film.w+.43;
}
fn sampleHDR(uv:vec2f)->vec3f{return textureSampleLevel(image,linear,uv,0.).rgb;}
fn luma(c:vec3f)->f32{return dot(c,vec3f(.299,.587,.114));}
fn smoothEdge(uv:vec2f,c:vec3f)->vec3f {
  let step=w.size.zw;
  let nw=sampleHDR(uv-step*vec2f(.64,.64));
  let ne=sampleHDR(uv+step*vec2f(.64,-.64));
  let sw=sampleHDR(uv+step*vec2f(-.64,.64));
  let se=sampleHDR(uv+step*vec2f(.64,.64));
  let a=luma(nw);let b=luma(ne);let d=luma(sw);let e=luma(se);
  let lo=min(min(a,b),min(d,e));let hi=max(max(a,b),max(d,e));
  let blur=(nw+ne+sw+se)*.25;
  if(hi-lo<max(.014,hi*.16)){return max(c+(c-blur)*w.effects.w,vec3f(0.));}
  var v=vec2f(-(a+b-d-e),a+d-b-e);
  v=clamp(v/(min(abs(v.x),abs(v.y))+.033*(a+b+d+e)+.007),vec2f(-4.),vec2f(4.))*step;
  let inner=.5*(sampleHDR(uv+v*.167)+sampleHDR(uv-v*.167));
  let outer=.5*inner+.25*(sampleHDR(uv+v*.5)+sampleHDR(uv-v*.5));
  let l=luma(outer);
  return mix(c,select(outer,inner,l<lo||l>hi),.77);
}
@fragment fn finish(i:FullOut)->@location(0) vec4f{
  let uv=i.uv;
  let p=uv-.5;
  let core=sampleHDR(uv);
  var col=smoothEdge(uv,core);
  let strength=w.effects.x;
  if(strength>.001) {
    var halo=vec3f(0.);
    var d=vec2f(.8,.6);
    for(var k=0;k<9;k++) {
      let q=uv+w.size.zw*d*(1.7+f32(k)*1.7);
      let a=sampleHDR(q);
      halo+=min(vec3f(1.7),max(a-.78,vec3f(.0)));
      d=vec2f(-.73737*d.x-.67549*d.y,.67549*d.x-.73737*d.y);
    }
    col+=halo*strength*.078;
  }
  if(w.gobo.y>.0 && w.sun.w>.0 && dot(w.sun.xyz,w.front.xyz)>.48) {
    let s=uvProject(w.sun.xyz);
    let delta=s-uv;
    let range=length(delta);
    var amount=0.;
    let jitter=hash12(i.position.xy);
    let dt=delta/(.26+range)*.017;
    var q=uv+dt*jitter;
    for(var k=0;k<15;k++) {
      q+=dt;
      let z=textureLoad(depthTex,vec2i(clamp(q,vec2f(.001),vec2f(.999))*w.size.xy),0);
      amount+=select(0.,1.,z<.000004);
    }
    col+=w.light.rgb*(w.gobo.y*amount*.018*exp(-range*5.2)*w.sun.w);
  }
  col*=1.-w.effects.y*dot(p,p)*1.4;
  let color=exposed(col);
  let grain=hash12(i.position.xy+fract(w.eye.w)*81.)-.5;
  return vec4f(color+grain*w.effects.z*.023,1.);
}
