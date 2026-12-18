#include <metal_stdlib>
using namespace metal;

// The irregular surfaces of a miniature are built in local coordinates. A
// shared grid is instanced for every sculpted part, including each fingertip.
struct Shape {
    float4 center, X, Y, Z;
    float4 paint;     // sRGB, finish
    float4 form;      // profile, taper, arc, cap
    float4 accent;
};
struct Camera {
    float4 projection;
    uint4 info;
};
struct Varying {
    float4 position [[position]];
    float3 normal;
    float3 world;
    float3 local;
    uint shape [[flat]];
};
vertex Varying figureVertex(uint i [[vertex_id]],uint part [[instance_id]],
                            constant Shape *b [[buffer(0)]],
                            constant Camera &c [[buffer(1)]],
                            constant float4 *grid [[buffer(2)]]) {
    Shape s=b[part];
    float3 p=grid[i].xyz;
    float y=p.y;
    float lat=max(1.e-5f,1-y*y);
    float taper=max(0.01f,1+y*s.form.y);
    float radial=pow(lat,0.5f*s.form.x)*taper;
    float dr=radial*(s.form.y/taper - s.form.x*y/lat);
    float3 v=float3(p.x*radial,y,p.z*radial+s.form.z*lat);
    float3 dn=float3(p.x,-dr+2*y*s.form.z*p.z,p.z);
    if (abs(y)>0.99999f) {
        dn=float3(0,sign(y),0);
        v.xz=float2(0);
    }
    float3 world=s.center.xyz + s.X.xyz*v.x + s.Y.xyz*v.y + s.Z.xyz*v.z;
    float3 n=normalize(s.X.xyz*(dn.x*s.X.w)+s.Y.xyz*(dn.y*s.Y.w)+s.Z.xyz*(dn.z*s.Z.w));
    Varying out;
    out.position=float4((world.xy-c.projection.xy)*c.projection.zw,0.5f-world.z/640.f,1.f);
    out.normal=n;
    out.local=v;
    out.world=world;
    out.shape=part;
    return out;
}

float randomGrain(float3 p) {
    float3 a=fract(p*float3(0.1031f,0.1030f,0.0973f));
    a+=dot(a,a.yzx+33.33f);
    return fract((a.x+a.y)*a.z)-0.5f;
}

fragment float4 figureFragment(Varying in [[stage_in]],
                               constant Shape *b [[buffer(0)]],
                               constant Camera &c [[buffer(1)]],
                               constant float4 *occluders [[buffer(2)]]) {
    const Shape s=b[in.shape];
    int finish=int(s.paint.w);
    float3 paint=s.paint.xyz;
    float3 n=normalize(in.normal);
    float3 p=in.local;
    const float3 light=normalize(float3(-0.64f,0.90f,0.62f));
    if (finish == 10) {
        const float line= -0.061f + 0.79f*p.z + 0.018f*sin(21.f*p.x+3*p.y);
        if (p.y < line) discard_fragment();
    }
    if(finish==9) return float4(paint,1);
    bool skin=finish==1||finish==2;
    float gloss=0.0f;
    if(finish==2){
        // Creamy reflected colour on cheeks, nose and ears.
        float2 cheek=(abs(p.xy*float2(1,0))+float2(-0.48f,p.y+0.23f))*float2(4.4f,5.3f);
        float blush=exp2(-dot(cheek,cheek)*1.65f)*smoothstep(0.1f,0.65f,p.z);
        paint=mix(paint,s.accent.rgb,0.64f*blush);
        float2 orbit=float2((abs(p.x)-0.345f)*5.1f,(p.y+0.065f)*7.4f);
        paint*=1-0.14f*exp2(-dot(orbit,orbit))*smoothstep(0.3f,0.7f,p.z);
        float fleck=0;
        for(int j=0;j<3;j++) {
            float2 spot=float2((abs(p.x)-0.425f-0.064f*j)*60,(p.y+0.225f+0.035f*(j%2))*75);
            fleck+=exp2(-dot(spot,spot));
        }
        paint*=1-0.16f*fleck*smoothstep(0.4f,0.8f,p.z);
    }
    if(finish==4) {
        // Layered enamel eye with a dark limbal ring and translucent iris.
        float r=length(p.xy);
        float3 iris=paint*(1.06f-0.42f*p.y);
        float rays=0.94f+0.065f*sin(atan2(p.y,p.x)*39.f+3.f*r);
        paint=mix(float3(0.065f,0.047f,0.067f),iris*rays,smoothstep(0.5f,0.58f,r));
        paint=mix(paint,float3(0.09f,0.06f,0.08f),smoothstep(0.82f,0.99f,r));
        paint+=float3(0.05f,0.057f,0.079f)*smoothstep(0.18f,0.38f,p.y);
        gloss=0.23f;
    }
    if(finish==3){ gloss=0.09f; }
    if(finish==5 || finish==10) {
        float stroke=sin(p.x*53 + p.y*0.72f + sin(p.y*4.f)*1.3f + p.z*3.f);
        paint=paint*(1+0.015f*stroke)+float3(0.006f)*stroke;
        gloss=0.018f;
    }
    if(finish==6) {
        float weave=sin(in.world.x*8.5f)*sin(in.world.y*9.f);
        paint*=1+0.024f*weave;
    }
    if(finish==7) gloss=0.07f;
    if(finish==8) gloss=0.13f;
    float occ=0,shade=0;
    for(uint j=0;j<c.info.x;j++) {
        if(int(j)==int(s.center.w)) continue;
        float4 obj=occluders[j];
        float3 d=obj.xyz-in.world;
        float inv=rsqrt(max(0.03f,dot(d,d)));
        float3 D=d*inv;
        float solid=min(1.1f,obj.w*inv);
        float a=saturate((dot(n,D)+0.6f*solid)/(1.f+0.6f*solid));
        occ+=a*(solid*solid)*saturate(solid*2.f);
        float facing=dot(D,light);
        float slip=sqrt(max(0.f,1-facing*facing));
        shade+=saturate(facing*2.f)*smoothstep(-0.52f,0.48f,solid-slip)*solid*solid;
    }
    float occlusion=exp2(-occ*(skin?0.52f:0.69f));
    float shadows=exp2(-shade*1.75f);
    float falloff=dot(n,light);
    float direct=saturate((falloff+0.38f)/1.38f);
    float sky=0.52f+0.48f*n.y;
    float3 ambient=mix(float3(0.43f,0.31f,0.27f),float3(0.52f,0.56f,0.62f),sky);
    float3 key=float3(0.78f,0.73f,0.66f)*shadows*direct;
    float3 silk=float3(1.05f,0.88f,0.71f)*pow(saturate(dot(n,normalize(float3(0.71f,0.56f,-0.32f)))),3.f)*0.43f;
    float3 diffuse=pow(max(paint,0.f),float3(2.2f));
    float3 color=diffuse*(ambient+key+silk)*occlusion;
    float3 halfVec=normalize(light+float3(0,0,1));
    float spec=pow(saturate(dot(n,halfVec)),finish==4?46.f:13.f);
    if(skin) {
        color+=float3(0.018f,0.011f,0.008f)*spec*shadows;
        color+=float3(0.092f,0.014f,0.006f)*saturate(1-abs(falloff)*2.5f)*paint.r*occlusion;
    }
    color+=gloss*spec*shadows;
    float rim=pow(1.f-saturate(n.z),3.2f)*saturate((0.33f+n.y+n.x)*0.82f);
    color+=float3(0.17f,0.15f,0.13f)*rim*occlusion;
    if(finish==4) color+=float3(0.046f,0.052f,0.062f)*pow(saturate(n.y),3.f);
    float noise=randomGrain(floor(in.world*7.f));
    color=pow(max(0.f,color),float3(1/2.2f))+noise*(finish==6?0.042f:0.015f);
    return float4(saturate(color),1.0);
}
