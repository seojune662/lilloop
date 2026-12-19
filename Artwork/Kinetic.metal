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
// A model made elsewhere and bound whole (SkinBinding.swift): each of its
// points follows up to four bones. Its `point.w` is this plus the index
// of its influence; every other point carries its one bone there.
constant float boundModel = 1000.0f;
struct Influence {
    uint4 bones;
    float4 weights;
};
// How a bone sees the bound model: rows into its own axes, the shift in w.
struct BindFrame {
    float4 x, y, z;
};
struct Placed {
    float3 p;
    float3 normal;  // in the scene, not yet of unit length
    float3 local;   // in the main bone's own axes
    uint bone;      // the main bone
    float gain;
};
Placed place(SurfacePoint v, constant Joint *joints, const device Influence *influences,
             const device BindFrame *binds) {
    Placed out;
    if (v.point.w < boundModel) {
        uint b = uint(v.point.w);
        Joint bone = joints[b];
        float3x3 basis = float3x3(bone.x.xyz, bone.y.xyz, bone.z.xyz);
        // The inverse transpose of an orthogonal frame with per-axis scale.
        float3 len2 = float3(dot(basis[0], basis[0]), dot(basis[1], basis[1]), dot(basis[2], basis[2]));
        out.p = bone.origin.xyz + basis * v.point.xyz;
        out.normal = basis * (v.normal.xyz / max(float3(1e-12f), len2));
        out.local = v.point.xyz;
        out.bone = b;
        out.gain = bone.origin.w;
        return out;
    }
    Influence f = influences[uint(v.point.w - boundModel)];
    out.p = float3(0.0f);
    out.normal = float3(0.0f);
    out.local = float3(0.0f);
    out.gain = 0.0f;
    out.bone = f.bones.x;
    for (int k = 0; k < 4; k++) {
        float w = f.weights[k];
        if (w <= 0.0f) continue;
        BindFrame m = binds[f.bones[k]];
        float3 q = v.point.xyz, n = v.normal.xyz;
        float3 local = float3(dot(m.x.xyz, q) + m.x.w, dot(m.y.xyz, q) + m.y.w, dot(m.z.xyz, q) + m.z.w);
        float3 lengths = max(float3(1e-12f), float3(dot(m.x.xyz, m.x.xyz), dot(m.y.xyz, m.y.xyz), dot(m.z.xyz, m.z.xyz)));
        float3 facing = float3(dot(m.x.xyz, n), dot(m.y.xyz, n), dot(m.z.xyz, n)) / lengths;
        Joint bone = joints[f.bones[k]];
        float3x3 basis = float3x3(bone.x.xyz, bone.y.xyz, bone.z.xyz);
        float3 len2 = float3(dot(basis[0], basis[0]), dot(basis[1], basis[1]), dot(basis[2], basis[2]));
        out.p += w * (bone.origin.xyz + basis * local);
        out.normal += w * (basis * (facing / max(float3(1e-12f), len2)));
        out.gain += w * bone.origin.w;
        if (k == 0) out.local = local;
    }
    return out;
}
// A directional softbox over the left shoulder of the viewer. Keep its
// texel grid fixed in scene space as the pose changes. Texture y points
// down, while clip and character y point up.
constexpr sampler linearMap(filter::linear, mip_filter::linear, address::clamp_to_edge);
constant float3 keyDirection = float3(-0.432f, 0.760f, 0.485f);
constant float3 horizontal = float3(0.747f, 0.0f, 0.665f);
constant float3 vertical = float3(0.505f, 0.649f, -0.568f);
constant float field = 2.25f;
constant float depthScale = 0.22f;

float3 fromLight(float3 p) {
    float2 plane = float2(dot(p, horizontal), dot(p, vertical) - 0.19f);
    return float3(plane * (2.0f / field), 0.5f - depthScale * dot(p, keyDirection));
}
struct Occluder {
    float4 clip [[position]];
    float2 uv;
    float emission;
};
// Unlike a screen-space effect tied to the moving output crop, both
// shadow views stay still as an arm or a prop enters the composition.
constant float nearField = 2.0f;
constant float nearDepthScale = 0.32f;
float3 fromCamera(float3 p) {
    return float3((p.xy - float2(0.0f, 0.30f)) * (2.0f / nearField), 0.5f - p.z * nearDepthScale);
}
vertex Occluder lightVertex(uint id [[vertex_id]],
    const device SurfacePoint *mesh [[buffer(0)]], constant Joint *joints [[buffer(1)]],
    constant uint &camera [[buffer(2)]], const device Influence *influences [[buffer(5)]],
    const device BindFrame *binds [[buffer(6)]]) {
    SurfacePoint v = mesh[id];
    float3 p = place(v, joints, influences, binds).p;
    return {float4(camera ? fromCamera(p) : fromLight(p), 1.0f), v.uv.xy, v.uv.w};
}
fragment void lightFragment(Occluder in [[stage_in]], texture2d<float> textile [[texture(0)]]) {
    if (in.emission > 2.5f || textile.sample(linearMap, in.uv).a < 0.16f) discard_fragment();
}

// Samples on a disk, in physical units. Bias each tap onto the plane
// receiving the shadow to avoid dark stippling on shallow slopes.
constant float2 disk[12] = {
    float2(-0.12f, -0.10f), float2(0.26f, 0.08f), float2(-0.12f, 0.38f),
    float2(0.27f, -0.40f), float2(-0.55f, 0.10f), float2(0.49f, 0.46f),
    float2(-0.34f, -0.58f), float2(0.75f, -0.20f), float2(-0.58f, 0.62f),
    float2(0.01f, -0.87f), float2(0.09f, 0.94f), float2(-0.92f, -0.22f)
};
float softShadow(depth2d<float> map, float3 p, float3 n, float incidence) {
    constexpr sampler compare(filter::linear, address::clamp_to_edge, compare_func::less_equal);
    float3 q = fromLight(p);
    float coverage = 1.0f - smoothstep(0.92f, 0.99f, max(abs(q.x), abs(q.y)));
    if (coverage <= 0.0f || incidence <= 0.0f) return 0.0f;
    float2 uv = q.xy * float2(0.5f, -0.5f) + 0.5f;
    float2 slope = float2(dot(n, horizontal), dot(n, vertical)) * (depthScale / max(0.25f, incidence));
    float depth = q.z - (0.00058f + 0.00125f * (1.0f - incidence));
    float lit = 0;
    for (int i = 0; i < 12; ++i) {
        float2 offset = disk[i] * 0.012f;
        float2 texel = uv + offset * float2(1.0f, -1.0f) / field;
        lit += map.sample_compare(compare, texel, depth + dot(slope, offset));
    }
    return (1.0f - lit * (1.0f / 12.0f)) * coverage * smoothstep(0.02f, 0.35f, incidence);
}

// Integrate the solid angles of neighbouring surfaces. Reconstruct
// each tap at its own texel centre so a tilted plane never occludes itself.
// Reject the rear wall of an empty pixel and separated limbs at large depth.
float occlusion(depth2d<float> camera, float3 p, float3 n) {
    float3 q = fromCamera(p);
    float feather = 1.0f - smoothstep(0.86f, 0.98f, max(abs(q.x), abs(q.y)));
    if (feather <= 0.0f) return 0.0f;
    float dim = float(camera.get_width());
    float2 center = (q.xy * float2(0.5f, -0.5f) + 0.5f) * dim;
    float sum = 0.0f;
    for (int tap = 0; tap < 12; ++tap) {
        for (int ring = 0; ring < 2; ++ring) {
            float2 v = disk[tap];
            float2 delta = ring ? float2(-v.y, v.x) * 0.064f : v * 0.022f;
            float2 pixel = clamp(floor(center + delta * (dim / nearField)), 0.0f, dim - 1.0f);
            float d = camera.read(uint2(pixel));
            float3 to = float3((pixel + 0.5f - center) * float2(1,-1) * (nearField / dim),
                               (q.z - d) / nearDepthScale);
            float squared = max(1.0e-7f, dot(to, to));
            float angle = saturate((dot(to, n) - 0.0006f) * rsqrt(squared) - 0.075f);
            float attenuation = 1.0f / (1.0f + 155.0f * squared);
            sum += angle * attenuation * (1.0f - smoothstep(0.012f, 0.036f, squared));
        }
    }
    return feather * saturate(sum * (2.9f / 24.0f));
}

// Placement is measured in the joint's own axes. A separate per-joint
// palette keeps the original model and its UVs unchanged for other views.
struct Projection {
    float4 placement;
    float4 fabric;
};
struct Fragment {
    float4 clip [[position]];
    // A tiny triangle may cover just one MSAA sample. Reading at the
    // pixel centre would extrapolate outside its atlas patch.
    float4 uv [[centroid_perspective]];
    float3 normal;
    float3 location;
    float gain;
    float front;
    float3 local;
    float3 swatch;
    float3 blend;
    float fiber;
    uint layer [[flat]];
};
vertex Fragment jointVertex(uint id [[vertex_id]],
    const device SurfacePoint *mesh [[buffer(0)]], constant Joint *joints [[buffer(1)]],
    constant float4 &lens [[buffer(2)]], constant Projection *finish [[buffer(3)]],
    const device Influence *influences [[buffer(5)]], const device BindFrame *binds [[buffer(6)]]) {
    SurfacePoint v = mesh[id];
    Placed placed = place(v, joints, influences, binds);
    Joint bone = joints[placed.bone];
    float3 p = placed.p;
    Fragment out;
    out.clip = float4((p.xy - lens.xy) * lens.zw,0.5 - p.z * 0.32,1);
    out.uv = v.uv;
    out.location = p;
    out.local = placed.local;
    Projection f = finish[placed.bone];
    if (v.uv.z == -10.0f) {
        f.placement = float4(11.0f, 7.6f, 1.0f, -0.30f);
        f.fabric = float4(9.0f, 1.0f, -4.0f, 0.0f);
    }
    const float3 a = out.local;
    float2 plane = float2(a.x, -a.y);
    float lean = f.placement.w;
    plane = (plane + lean * float2(plane.y,-plane.x)) * rsqrt(1.0f + lean * lean);
    out.swatch = float3(0.5f + f.placement.x * plane.x, f.placement.z + f.placement.y * plane.y,
                         0.5f + f.placement.x * a.z);
    float3 b = v.normal.xyz * v.normal.xyz;
    b *= b;
    out.blend = b / max(1e-7f, b.x + b.y + b.z);
    out.layer = uint(f.fabric.x);
    // A bound model's own texture already has its weave.
    out.fiber = v.point.w >= boundModel ? 0.0f : f.fabric.y * smoothstep(0.0f, 0.008f, a.y - f.fabric.z);
    out.normal = normalize(placed.normal);
    out.gain = v.normal.w * placed.gain;
    // The second photograph is a projection onto the forward-facing
    // surface. Stop it at the temples, even when looking straight ahead.
    float direction = normalize(bone.x.xyz).z;
    if (v.uv.z >= 2.0f) {
        out.uv.z -= 2.0f;
        float forward = v.normal.x / max(0.0001f, length(v.normal.xz));
        out.front = smoothstep(0.26f, 0.56f, direction) * smoothstep(-0.045f, 0.25f, forward);
    } else {
        out.front = smoothstep(0.535f,0.795f,direction) * smoothstep(-0.09f,0.12f,v.normal.x);
    }
    return out;
}
// How one character is lit and toned. The defaults leave it as measured.
// See Grade in Cast/Cast.swift, which this mirrors.
struct Grade {
    float4 rim;    // colour of the rim light, and how much of it
    float4 light;  // gains: key, self shading, undersides, ground contact
    float4 tone;   // contrast, saturation, warmth, exposure
};
// Grain follows the joint in all three dimensions. Filter the weave
// against pixel size so the desktop version does not sparkle in motion.
float fiberHash(float3 cell) {
    float3 a = fract(cell * float3(0.1031f, 0.11369f, 0.13787f));
    a += dot(a, a.yzx + 19.19f);
    return fract((a.x + a.y) * a.z);
}
float grain(float3 p) {
    float3 u = fract(p);
    float h = fiberHash(floor(p));
    // Blend two interleaved cells to avoid a regular checkerboard.
    float weight = dot(abs(u - 0.5f), float3(0.45f));
    return mix(h, fiberHash(floor(p + 0.5f)), weight) - 0.5f;
}

float3 facingNormal(float3 n, float3 p) {
    // A thin two-sided surface may turn past the eye before the
    // interpolated normals do. Match the hemisphere of the triangle,
    // keeping the shading continuous as the viewing direction changes.
    float3 face = cross(dfdy(p), dfdx(p));
    face *= rsqrt(max(dot(face, face), 1.0e-20f));
    float d = dot(face, n);
    n = d < 0.0f ? -n : n;
    return normalize(mix(face, n, smoothstep(0.06f, 0.42f, abs(d))));
}

// Reflections sampled at the roughness of each material. The average
// energy of the photographic room is low and its windows are clipped.
// Expand the highlights before adding reflected light in linear space.
float3 roomLight(texture2d<float> room, float3 r, float blur) {
    constexpr sampler panorama(filter::linear, mip_filter::linear, s_address::repeat, t_address::clamp_to_edge);
    float2 p = float2(0.5f + atan2(r.x, r.z) / (2.0f * M_PI_F),
                       acos(clamp(r.y, -1.0f, 1.0f)) / M_PI_F);
    float3 v = room.sample(panorama, p, level(blur)).rgb;
    return v * (1.0f + 1.65f * smoothstep(0.60f, 0.98f, v));
}

// Sample independent layers with their own mip chains. Project from
// three directions to prevent smearing on the top of a rounded shoulder.
float fiberHeight(texture2d_array<float> tiles, Fragment in) {
    constexpr sampler cloth(filter::linear, mip_filter::linear, address::mirrored_repeat);
    float3 q = in.swatch;
    float side = tiles.sample(cloth, q.xy, in.layer, bias(-0.28f)).r;
    float top = tiles.sample(cloth, q.zx, in.layer, bias(-0.28f)).r;
    float front = tiles.sample(cloth, q.zy, in.layer, bias(-0.28f)).r;
    return dot(float3(front, top, side) - (128.0f / 255.0f), in.blend);
}

fragment half4 jointFragment(Fragment in [[stage_in]], texture2d<float> textile [[texture(0)]],
    depth2d<float> shadow [[texture(1)]], texture2d_array<float> relief [[texture(2)]],
    texture2d<float> room [[texture(3)]], depth2d<float> camera [[texture(4)]],
    constant Grade &grade [[buffer(0)]], constant uint &overhead [[buffer(1)]], constant float4 *lamps [[buffer(2)]]) {
    float4 base = textile.sample(linearMap,in.uv.xy);
    if (base.a < 0.16f) discard_fragment();
    float3 color = base.rgb / max(0.07f,base.a);
    if (in.uv.z >= 0 && in.front > 0.001f) {
        float4 face = textile.sample(linearMap,in.uv.zw);
        color = mix(color,face.rgb/max(0.07f,face.a),in.front*smoothstep(0.4f,0.88f,face.a));
    }
    // A bound model (SkinBinding.swift: uv.z is -0.25) is one closed
    // surface whose normals were smoothed when it was prepared: its fur
    // stands out of it in thin spikes, lit as the coat under them.
    const bool boundModel = in.uv.z == -0.25f;
    float3 normal = boundModel ? normalize(in.normal) : facingNormal(normalize(in.normal), in.location);
    const bool painted = in.uv.z < -0.5f && in.uv.w >= 0.0f;
    float emission = painted ? saturate(in.uv.w - 2.0f) : 0.0f;
    float gloss = painted && in.uv.w < 2.0f ? saturate(in.uv.w) : 0.0f;
    int kind = painted ? int(round(-in.uv.z)) : 0;
    float3 geometric = normal;
    bool textileLayer = kind == 0 || kind == 1 || kind == 3 || kind == 10;
    float fiber = textileLayer && emission == 0.0f && gloss < 0.32f ? in.fiber : 0.0f;
    float height = fiber > 0.0f ? fiberHeight(relief, in) : 0.0f;
    // Evaluate derivatives outside the branch across adjacent materials.
    float2 slope = clamp(float2(dfdx(height), -dfdy(height)), -0.22f, 0.22f);
    if (fiber > 0.0f) {
        float3 bend = float3(slope, 0.0f);
        float bump = (in.layer < 4 ? 0.80f : 0.55f) * fiber;
        normal = normalize(normal - bump * (bend - normal * dot(bend, normal)));
        color *= max(0.55f, 1.0f + fiber * height * (in.layer < 4 ? 0.71f : 0.90f));
    }
    float ndl = dot(normal, keyDirection);
    float shadowing = softShadow(shadow, in.location, geometric, dot(geometric, keyDirection));
    float occluded = occlusion(camera, in.location, geometric);
    float sky = normal.y * 0.5f + 0.5f;
    bool skin = kind == 9 || in.uv.z == -7.0f;
    float wrap = skin ? 0.28f : 0.085f;
    float top = saturate(ndl * (1.0f - wrap) + wrap);
    float falloff = 1.0f - grade.light.y * 0.12f * smoothstep(0.008f, 0.20f, -in.location.z);
    float altitude = overhead ? in.location.z : in.location.y;
    float floorShade = 1.0f - grade.light.w * 0.33f * (1.0f - smoothstep(0.0f, 0.065f, altitude));
    float under = smoothstep(0.12f, 0.96f, -normal.y);
    float3 ambient = mix(float3(0.31f, 0.271f, 0.239f), float3(0.52f, 0.63f, 0.77f), sky);
    float3 direct = float3(1.16f, 1.085f, 0.982f) * top * (1.0f - shadowing * 0.91f);
    // Skylight wraps around wool, soft fur and skin. A small cool kicker
    // catches the opposite shoulder without painting a line at the edge.
    float edgeKey = saturate(dot(normal, float3(0.88f, 0.36f, -0.31f)));
    float3 bounce = float3(0.35f, 0.43f, 0.56f) * pow(edgeKey, 3.0f);
    if (skin) {
        ambient += float3(0.082f, 0.034f, 0.018f) * (0.35f + under);
        direct *= float3(0.91f, 0.90f, 0.87f);
    }
    float strength = (painted ? 0.99f : 0.80f) * min(1.12f, 0.84f + 0.15f * grade.light.x);
    float3 light = mix(float3(0.98f), ambient + direct + bounce, strength);
    light *= (1.0f - 0.085f * grade.light.z * under) * (1.0f - shadowing * 0.105f);
    float3 baseColor = color * in.gain;
    float3 radiance = baseColor * baseColor * light * falloff * floorShade;
    // Gloss controls both the footprint of the softbox and its reflection
    // in the clear coat. Face photographs retain their original highlights.
    float edge = saturate(1.0f - normal.z);
    if (painted) {
        float3 halfVector = normalize(keyDirection + float3(0,0,1));
        float ndh = saturate(dot(normal, halfVector));
        float rough = mix(0.79f, 0.195f, gloss);
        float a2 = rough * rough;
        float den = ndh * ndh * (a2 - 1.0f) + 1.0f;
        float lobe = a2 / max(0.001f, den * den);
        float specular = (0.003f + 0.047f * gloss) * lobe * top * (1.0f - shadowing);
        float3 re = reflect(float3(0, 0, -1), normal);
        float strip = smoothstep(0.76f, 0.98f, dot(re, float3(0.870f, 0.33f, 0.369f)));
        float fresnel = edge * edge * edge * edge;
        float reflection = gloss * (strip * (0.055f + 0.12f * gloss) + fresnel * (0.03f + 0.12f * sky));
        radiance += specular * float3(1.0f, 0.968f, 0.925f) + reflection * float3(0.77f, 0.88f, 1.0f);
        // The material is independent of gloss. A brushed plate reflects
        // its surroundings, a lacquered panel carries a clear-coat glint,
        // and a lamp shines through the curved glass in front of it.
        if (kind >= 2) {
            float3 p = in.local;
            float scale = max(length(dfdx(p)), length(dfdy(p)));
            float fine = 1.0f - smoothstep(0.0010f, 0.0055f, scale);
            float coarse = grain(p * 40.0f);
            float speckle = grain(p * 179.0f) * fine;
            float visible = (1.0f - 0.68f * shadowing) * floorShade;
            if (kind == 2) {
                float3 surroundings = roomLight(room, re, mix(6.7f, 3.25f, gloss));
                float3 polish = (0.035f + 0.95f * baseColor * baseColor) * visible;
                float3 sheen = (0.28f + 2.35f * surroundings) * polish;
                radiance = mix(radiance, sheen, 0.46f + 0.30f * gloss);
                radiance *= 1.0f + 0.045f * coarse + 0.086f * speckle;
            } else if (kind == 3) {
                float strand = sin(670.0f * (p.y - p.x * 0.55f + p.z * 0.33f));
                radiance *= 1.0f + 0.083f * coarse + 0.16f * speckle + 0.036f * strand * fine;
                radiance += 0.008f * edge * edge * sky * visible;
            } else if (kind == 4 || kind == 5) {
                float3 surroundings = roomLight(room, re, mix(6.0f, kind == 5 ? 2.9f : 4.4f, gloss));
                float iris = kind == 5 ? 1.0f : 0.0f;
                float3 glint = surroundings * (0.055f + 0.13f * iris + 0.45f * fresnel);
                radiance = radiance * (1.0f - 0.12f * iris) + glint * visible;
                radiance *= 1.0f + 0.016f * coarse + 0.042f * speckle;
            } else if (kind == 6) {
                radiance *= 0.91f + 0.09f * coarse + 0.22f * speckle;
                radiance += edge * edge * 0.008f * visible;
            } else if (kind == 11) {
                // A thin gold coating over a dark liner. The moving reflection
                // on the convex window follows its normal in camera space.
                float3 surroundings = roomLight(room, re, 1.9f + 1.8f * fine * edge);
                float3 gold = mix(float3(1.0f, 0.56f, 0.14f), float3(1.0f, 0.89f, 0.54f), fresnel);
                float3 lining = float3(0.046f, 0.019f, 0.004f) * (0.67f + 0.33f * top);
                float3 window = gold * surroundings * 1.92f + specular * gold * 0.28f;
                radiance = (lining + window) * visible + 0.034f * fresnel;
            } else if (kind == 8) {
                // Dark inclusions and pale fractures fixed in the rock's local frame.
                float band = dot(p, float3(74.0f, -119.0f, 41.0f)) + coarse * 0.58f;
                float vein = 1.0f - smoothstep(0.05f, 0.31f, abs(sin(band)));
                float chips = smoothstep(0.20f, 0.39f, speckle);
                float detail = 1.0f - smoothstep(0.005f, 0.015f, scale);
                radiance *= 1.0f + (0.67f * coarse - 0.42f * chips + 0.45f * vein) * detail;
                radiance += float3(0.062f, 0.053f, 0.046f) * vein * visible * fine;
            }
        }
        radiance = mix(radiance, baseColor * baseColor, emission);
    }
    if (boundModel) {
        // A bound model keeps its gloss in the texture's alpha: 1 is matt,
        // 0.5 the wettest (TabbyModel: the eyes, the nose). A small sharp
        // highlight and the room in it, as on an eye.
        float shine = saturate((1.0f - base.a) * 2.0f);
        if (shine > 0.02f) {
            float3 halfVector = normalize(keyDirection + float3(0,0,1));
            float ndh = saturate(dot(normal, halfVector));
            float rough = mix(0.4f, 0.05f, shine);
            float a2 = rough * rough;
            float den = ndh * ndh * (a2 - 1.0f) + 1.0f;
            float lobe = a2 / max(0.001f, den * den);
            float specular = 0.09f * shine * lobe * top * (1.0f - shadowing);
            float3 re = reflect(float3(0, 0, -1), normal);
            float strip = smoothstep(0.86f, 0.99f, dot(re, float3(0.870f, 0.33f, 0.369f)));
            float3 surroundings = roomLight(room, re, 2.6f);
            float visible = (1.0f - 0.6f * shadowing) * floorShade;
            radiance += specular * float3(1.0f, 0.968f, 0.925f)
                + shine * shine * (0.16f * strip + 0.012f * surroundings) * visible;
        }
    }
    float fur = in.layer >= 4 && in.layer <= 8 ? fiber : 0.0f;
    float grazing = edge * edge * (0.14f + 0.86f * sky);
    radiance += fur * (0.006f + 0.042f * baseColor) * grazing * (1.0f - 0.6f * shadowing);
    float contact = occluded * (skin ? 0.53f : 0.78f) * (1.0f - emission);
    radiance *= 1.0f - contact * (1.0f - 0.32f * top * (1.0f - shadowing));
    for (uint i = 0; i < 2; ++i) {
        float4 lamp = lamps[i];
        if (abs(lamp.w) <= 0.001f) break;
        // Warm light from a floor fire or cool light from each jet mouth.
        float3 ray = lamp.xyz - in.location;
        float light = abs(lamp.w) * saturate(dot(normal, normalize(ray)) + 0.20f)
            / (1.0f + (lamp.w > 0 ? 110.0f : 345.0f) * dot(ray,ray));
        float3 tint = lamp.w > 0 ? float3(1,0.266f,0.042f) : float3(0.078f,0.395f,0.86f);
        radiance += tint * (baseColor * baseColor + 0.068f) * 2.35f * light;
    }
    float rim = edge * edge * edge * saturate(normal.y * 0.75f - normal.x * 0.46f);
    float3 lit = sqrt(max(radiance, float3(0))) + rim * grade.rim.rgb * grade.rim.a * 0.74f;
    float grey = dot(lit,float3(0.299,0.587,0.114));
    lit = mix(float3(grey),lit,grade.tone.y);
    lit = (lit - 0.5f)*grade.tone.x + 0.5f;
    lit = lit*grade.tone.w + grade.tone.z*float3(0.03,0.004,-0.03);
    // Keep texture detail in white suits and feathers as they face the light.
    float3 high = max(lit - 0.807f, float3(0));
    lit = min(lit, float3(0.807f)) + high * 0.209f / (high + 0.209f);
    return half4(half3(saturate(lit)),1);
}

// Translucent effects use the same joint palette and depth buffer as the
// solid figure. This quad is only a tight bounding box. All shading runs on
// the actual view ray through a posed ellipsoid, including in overhead view.
enum MediumKind : uint {
    kWater, kFoam, kVapor, kFlame, kEmber, kSpray, kScanner, kSpark, kExhaust, kDust, kMist
};
struct Medium {
    float4 center, radii;
};
struct Stream {
    float4 clip [[position]];
    float3 ray, location;
    float3 dx [[flat]], dy [[flat]], dz [[flat]];
    float seed [[flat]];
    float gain [[flat]];
    uint kind [[flat]];
};
vertex Stream airVertex(uint v [[vertex_id]], uint i [[instance_id]],
    constant Joint *joints [[buffer(1)]], constant float4 &lens [[buffer(2)]],
    constant Medium *areas [[buffer(4)]]) {
    Medium m = areas[i];
    Joint b = joints[uint(m.center.w)];
    float3x3 basis(b.x.xyz, b.y.xyz, b.z.xyz);
    float3 center = b.origin.xyz + basis * m.center.xyz;
    float3x3 transposed = transpose(basis);
    float3 x = transposed[0] * m.radii.xyz;
    float3 y = transposed[1] * m.radii.xyz;
    float3 z = transposed[2] * m.radii.xyz;
    float2 extent = float2(length(x), length(y));
    if (uint(m.radii.w) == kScanner) extent = float2(dot(abs(x),float3(1)), dot(abs(y),float3(1)));
    float2 offset = extent * float2(v & 1 ? 1.0f : -1.0f, v & 2 ? 1.0f : -1.0f);
    float3 inv = 1.0f / max(float3(1e-15f), x*x + y*y + z*z);
    Stream o;
    o.location = center + float3(offset, 0.0f);
    o.clip = float4((o.location.xy - lens.xy) * lens.zw, 0.5f, 1);
    o.dx = x * inv;
    o.dy = y * inv;
    o.dz = z * inv;
    o.ray = offset.x * o.dx + offset.y * o.dy;
    o.gain = b.origin.w;
    o.seed = m.center.w + m.center.x * 87.0f;
    o.kind = uint(m.radii.w);
    return o;
}

// Smoothly interpolated turbulent density. Advecting samples in the
// ellipsoid's own frame keeps the pattern attached through turns.
float current(float3 point) {
    float3 c = floor(point);
    float3 s = fract(point);
    s = s * s * (3.0f - 2.0f * s);
    float4 n = c.x + c.y * 53.0f + c.z * 173.0f + float4(0, 53, 173, 226);
    float4 a = fract(n * 0.1031f), b = fract((n + 1.0f) * 0.1031f);
    a *= a + 33.33f; b *= b + 33.33f;
    float4 v = mix(fract(a * (a + a)), fract(b * (b + b)), s.x);
    float2 rows = mix(v.xy, v.zw, s.z);
    return mix(rows.x, rows.y, s.y);
}
struct Atmosphere {
    half4 paint [[color(0)]];
    float z [[depth(any)]];
};
// Clip a line to the five faces of a thin triangular prism, in the
// scanner's coordinates. This remains a stripe when seen edge-on.
void throughPlane(float3 ray, float3 dir, float3 n, thread float2 &interval) {
    float d = dot(dir,n);
    float p = 1.0f - dot(ray,n);
    if (abs(d) < 1e-6f) {
        if (p < 0.0f) interval = float2(1,-1);
    } else if (d < 0.0f) interval.x = max(interval.x,p/d);
    else interval.y = min(interval.y,p/d);
}

Atmosphere laserLight(Stream in, float time) {
    float2 hit = float2(-2.0f,2.0f);
    throughPlane(in.ray,in.dz,float3(0,1,0),hit);
    throughPlane(in.ray,in.dz,float3(0,-1,0),hit);
    throughPlane(in.ray,in.dz,float3(1,0,0),hit);
    throughPlane(in.ray,in.dz,float3(-1,0,2),hit);
    throughPlane(in.ray,in.dz,float3(-1,0,-2),hit);
    if (hit.x >= hit.y) discard_fragment();
    float3 p = in.ray + in.dz * ((hit.y + hit.x) * 0.5f);
    float run = (p.x + 1.0f) * 0.5f;
    float angle = p.z / max(0.001f,run);
    float dust = current(p * 29.0f + time * 0.8f);
    float focus = sin(time * 8.4f);
    float shaft = exp2(-240.0f * (angle-focus) * (angle-focus));
    float edge = smoothstep(0.97f,0.999f,abs(angle));
    float end = smoothstep(0.976f,1.0f,run);
    float bright = 0.70f * exp(-run * 16.0f) + end;
    float thickness = 1.0f - p.y * p.y;
    float haze = 0.016f + dust * 0.016f + 0.038f * edge + 0.065f * shaft;
    float depth = max(0.0f, thickness) * (hit.y - hit.x);
    float alpha = 1.0f - exp(-depth * (haze * (6.0f - 4.6f * run) + 6.0f * bright) * 15.0f);
    alpha *= saturate(in.gain);
    float3 color = float3(1.0f,0.048f,0.027f) + bright * float3(0.0f,0.14f,0.105f);
    Atmosphere out;
    out.paint = half4(float4(color * alpha,alpha));
    out.z = 0.5f - (in.location.z + hit.y) * nearDepthScale;
    return out;
}

fragment Atmosphere airFragment(Stream in [[stage_in]], constant float &time [[buffer(2)]],
    texture2d<float> room [[texture(3)]], depth2d<float> camera [[texture(4)]]) {
    if (in.kind == kScanner) return laserLight(in,time);
    float norm = length(in.dz);
    float3 passage = in.dz / norm;
    float midpoint = -dot(in.ray, passage);
    float3 central = in.ray + midpoint * passage;
    float chord2 = 1.0f - dot(central, central);
    if (chord2 <= 0.0f) discard_fragment();
    float span = sqrt(chord2);
    float front = midpoint + span;
    float z = in.location.z + front / norm;
    float3 color;
    float alpha;
    if (in.kind == kWater || in.kind == kFoam) {
        // The stretched surface normal gives a narrow reflected window on
        // the stream and a broad highlight on the separated round droplets.
        float3 p = central + span * passage;
        float shift = in.seed + time * 2.0f;
        float3 ripple = sin(p.yzx * 10.0f + shift + 4.0f * sin(p.zxy * 5.7f + shift));
        float3 q = p + ripple * 0.145f;
        float3 n = normalize(float3(dot(q, in.dx), dot(q, in.dy), dot(q, in.dz)));
        float fresnel = pow(1.0f - saturate(n.z), 3.5f);
        float3 spec = roomLight(room, reflect(float3(0,0,-1), n), 2.6f);
        float3 through = roomLight(room, refract(float3(0,0,-1), n, 0.75f), 4.5f);
        float glint = pow(saturate(dot(n, normalize(keyDirection + float3(0,0,1)))), 47.0f);
        float white = in.kind == kFoam ? 0.53f : 0.0f;
        float3 water = float3(0.13f, 0.37f, 0.53f) * (0.38f + span) + through * 0.35f;
        color = sqrt(mix(water, float3(0.8f,0.93f,1.0f), white) +
                     spec * (0.53f + fresnel * 1.3f) + glint);
        alpha = (0.49f + fresnel * 0.45f + glint + white * 0.33f) * smoothstep(0.0f,0.26f,span);
    } else if (in.kind == kSpark) {
        float heat = pow(chord2, 5.0f);
        alpha = min(1.0f, 0.55f * chord2 + 2.8f * heat);
        color = mix(float3(1.0f,0.27f,0.04f), float3(1.0f,1.0f,0.82f), heat);
    } else if (in.kind == kEmber) {
        color = float3(1.0f, 0.315f + chord2 * 0.29f, 0.05f);
        alpha = chord2 * chord2 * 0.75f;
    } else {
        // Clip the back of a plume against the opaque pose, e.g. the sole
        // passing through the flame. The final MSAA depth test clips its front.
        float2 uv = fromCamera(in.location).xy * float2(0.5f,-0.5f) + 0.5f;
        float behind = -span;
        if (all(uv >= 0.0f) && all(uv < 1.0f)) {
            float wall = camera.read(uint2(uv * float(camera.get_width())));
            behind = max(behind, ((0.5f-wall)/nearDepthScale - in.location.z) * norm - midpoint);
        }
        if (span <= behind) discard_fragment();
        float depth = 0.0f;
        float core = 0.0f;
        bool fire = in.kind == kFlame;
        bool jet = in.kind == kExhaust;
        int steps = (fire || jet) ? 13 : 8;
        float stride = (span - behind) / float(steps);
        for (int i = 0; i < steps; i++) {
            float3 p = central + passage * (behind + (float(i) + 0.5f) * stride);
            if (jet) {
                float t = 0.43f - 0.59f * p.y;
                // A bright pressure column gives way to alternating
                // expansion cells and then a less coherent, cooler plume.
                float3 cell = p * float3(4.1f,6.4f,4.1f) + float3(in.seed, time*16.0f,0.0f);
                float noise = current(cell) - 0.5f;
                float pulse = cos(t * 34.0f + 0.53f * sin(time * 17.0f + in.seed));
                float r = length(p.xz + (0.033f + 0.15f * t) * noise);
                float radius = 0.45f - t * 0.25f + 0.067f * pulse + noise * (0.04f + t*0.28f);
                float hot = smoothstep(-0.01f,0.02f,t) * (1.0f - smoothstep(0.055f,0.99f,t));
                float haze = 1.0f - smoothstep(0.08f,radius+0.21f,r);
                float inside = 1.0f - smoothstep(0.0f,max(0.01f,radius),r);
                float thickness = stride * hot * (0.97f+noise*0.42f);
                core += thickness * inside * (1.0f - t) * (1.8f - 0.87f * pulse);
                depth += thickness * haze;
                continue;
            }
            float3 stream = p * float3(2.6f, 3.0f, 2.6f) + float3(in.seed, -time * (fire ? 4.2f : 1.7f), 0);
            float coarse = current(stream);
            float fine = current(stream * 2.55f + coarse + float3(0.0f, -time, 0.0f));
            float curl = 0.66f * coarse + 0.34f * fine - 0.5f;
            float density = 1.0f - dot(p,p);
            if (fire) {
                float y = 0.5f * (p.y + 1.0f);
                float radius = length(p.xz + (coarse - 0.5f) * float2(0.72f,-0.25f) * y);
                float envelope = 0.83f - y * 0.87f - radius + (0.62f + y * 0.74f) * curl;
                density = smoothstep(0.0f, 0.22f, density) * saturate(envelope * 2.0f);
            } else {
                density = smoothstep(0.0f, 0.62f, density + curl * 1.2f) * density;
            }
            depth += stride * density;
        }
        if (jet) {
            float hot = smoothstep(0.015f,0.52f,core);
            color = mix(float3(0.19f,0.40f,0.96f),float3(0.42f,0.88f,1.0f),smoothstep(0.03f,0.53f,depth));
            color = mix(color,float3(0.97f,1.0f,1.0f),hot);
            alpha = 1.0f - exp(-depth * 3.85f - core);
        } else if (fire) {
            float hot = smoothstep(0.07f,1.02f,depth);
            color = float3(1,0.20f + hot * 0.795f,0.015f + hot * hot * 0.66f);
            alpha = 1.0f - exp(-depth * 5.6f);
        } else if (in.kind == kDust) {
            color = mix(float3(0.47f,0.42f,0.34f),float3(0.93f,0.90f,0.85f),0.57f+0.40f*central.y);
            alpha = 1.0f - exp(-depth * 0.62f);
        } else if (in.kind == kMist) {
            color = mix(float3(0.45f,0.53f,0.65f),float3(0.80f,0.92f,1.0f),0.59f+0.38f*central.y);
            alpha = 1.0f - exp(-depth * 0.42f);
        } else if (in.kind == kSpray) {
            color = mix(float3(0.37f,0.64f,0.82f), float3(0.98f), saturate(depth * 0.77f));
            alpha = 1.0f - exp(-depth * 0.96f);
        } else {
            color = mix(float3(0.53f,0.565f,0.61f), float3(0.97f), saturate(central.y * 0.5f + 0.52f));
            alpha = 1.0f - exp(-depth * 0.74f);
        }
    }
    alpha = saturate(alpha);
    if (alpha < 0.002f) discard_fragment();
    Atmosphere out;
    out.paint = half4(float4(saturate(color)*alpha, alpha));
    out.z = 0.5f - z * nearDepthScale;
    return out;
}
