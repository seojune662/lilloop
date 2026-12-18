#include <metal_stdlib>
using namespace metal;

struct SurfacePoint {
    float4 point;   // xyz relative to joint, bone
    float4 normal;  // xyz outward, local albedo gain
    float4 uv;      // photographic material on the side and front
};
struct Joint {
    float4 x, y, z, origin;
};
struct Fragment {
    float4 clip [[position]];
    float4 uv;
    float3 normal;
    float3 location;
    float gain;
    float front;
};
vertex Fragment jointVertex(uint id [[vertex_id]],
    const device SurfacePoint *mesh [[buffer(0)]], constant Joint *joints [[buffer(1)]],
    constant float4 &lens [[buffer(2)]]) {
    SurfacePoint v = mesh[id];
    Joint bone = joints[uint(v.point.w)];
    float3x3 basis = float3x3(bone.x.xyz,bone.y.xyz,bone.z.xyz);
    float3 p = bone.origin.xyz + basis * v.point.xyz;
    Fragment out;
    out.clip = float4((p.xy - lens.xy) * lens.zw,0.5 - p.z * 0.32,1);
    out.uv = v.uv;
    out.location = p;
    out.normal = normalize(basis * v.normal.xyz);
    out.gain = v.normal.w * bone.origin.w;
    // The second photograph is a projection onto the forward-facing
    // surface. Stop it at the temples, even when looking straight ahead.
    float direction = normalize(bone.x.xyz).z;
    out.front = smoothstep(0.535f,0.795f,direction) * smoothstep(-0.09f,0.12f,v.normal.x);
    return out;
}
fragment half4 jointFragment(Fragment in [[stage_in]], texture2d<float> textile [[texture(0)]]) {
    constexpr sampler linearMap(filter::linear,mip_filter::linear, address::clamp_to_edge);
    float4 base = textile.sample(linearMap,in.uv.xy);
    if (base.a < 0.16f) discard_fragment();
    float3 color = base.rgb / max(0.07f,base.a);
    if (in.uv.z >= 0 && in.front > 0.001f) {
        float4 face = textile.sample(linearMap,in.uv.zw);
        color = mix(color,face.rgb/max(0.07f,face.a),in.front*smoothstep(0.4f,0.88f,face.a));
    }
    float3 normal = normalize(in.normal);
    if (normal.z<0) normal *= -1.0f;
    // Preserve the softbox lighting in the measured albedo. Add live side
    // light, a cool rim, floor bounce and distance-dependent self shading.
    float key = dot(normal,normalize(float3(-0.29,0.79,0.56)));
    float rim = pow(max(0.0f,1.0f-normal.z),3.0f) * max(0.0f,normal.y*0.7f-normal.x*0.42f);
    // Light comes from above, as the shadow under the figure says. The
    // undersides of a belly, a chin and a limb receive less of it.
    float under = smoothstep(0.12f,0.96f,-normal.y);
    float indirect = 0.952f + 0.088f*key + 0.048f*normal.z - 0.085f*under;
    float shade = 1.0f - 0.088f * smoothstep(0.012f,0.148f,-in.location.z);
    float contact = 0.87f + 0.13f*smoothstep(0.0f,0.055f,in.location.y);
    color *= in.gain * indirect * shade * contact;
    color += rim * float3(0.031,0.041,0.052);
    return half4(half3(saturate(color)),1);
}
