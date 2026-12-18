// Draws the body. A port of the app's renderer (LoopArt: Kinetic and its
// Metal shader) to WebGL 2. The mesh is the one the app builds from its own
// photographs; at display time the only input is one set of joints.

import { BONES } from "./skeleton.js";

// A directional softbox over the left shoulder of the viewer. Its texel grid
// is fixed in scene space as the pose changes.
const LIGHT = `
const vec3 keyDirection = vec3(-0.432, 0.760, 0.485);
const vec3 horizontal = vec3(0.747, 0.0, 0.665);
const vec3 vertical = vec3(0.505, 0.649, -0.568);
const float field = 2.25;
const float depthScale = 0.22;
vec3 fromLight(vec3 p) {
    vec2 plane = vec2(dot(p, horizontal), dot(p, vertical) - 0.19);
    return vec3(plane * (2.0 / field), 0.5 - depthScale * dot(p, keyDirection));
}`;

// What both passes read of a vertex. The second pair of numbers is another
// place on the photographs, or how a painted surface shines.
const SURFACE = `
layout(location = 0) in vec3 aPoint;
layout(location = 1) in vec2 aCloth;
layout(location = 2) in vec2 aSecond;
layout(location = 3) in vec3 aNormal;
layout(location = 4) in float aBone;
layout(location = 5) in float aKind;
layout(location = 6) in float aGain;
uniform sampler2D uJoints;
uniform float uUnit;
mat3 basis;
vec4 origin;
vec3 posed() {
    int bone = int(aBone + 0.5);
    basis = mat3(texelFetch(uJoints, ivec2(0, bone), 0).xyz, texelFetch(uJoints, ivec2(1, bone), 0).xyz,
        texelFetch(uJoints, ivec2(2, bone), 0).xyz);
    origin = texelFetch(uJoints, ivec2(3, bone), 0);
    return origin.xyz + basis * (aPoint * uUnit);
}
// As the app keeps them: below zero a material and its shine, otherwise the
// place of the second photograph.
vec2 second() {
    if (aKind < 0.5) return vec2(-1.0);
    if (aKind < 2.5) return aSecond + vec2(aKind > 1.5 ? 2.0 : 0.0, 0.0);
    return vec2(16.0 - aKind, aSecond.x * 4.0);
}`;

const LIGHT_VERTEX = `#version 300 es
precision highp float;
${SURFACE}
${LIGHT}
out vec2 vCloth;
out float vEmission;
void main() {
    vec3 q = fromLight(posed());
    // Depth runs from 0 to 1 in the app and from -1 to 1 here.
    gl_Position = vec4(q.xy, 2.0 * q.z - 1.0, 1.0);
    vCloth = aCloth;
    vEmission = second().y;
}`;

// Transparent margins of a photograph and lamps cast no shadow.
const LIGHT_FRAGMENT = `#version 300 es
precision highp float;
uniform sampler2D uTextile;
in vec2 vCloth;
in float vEmission;
void main() {
    if (vEmission > 2.5 || texture(uTextile, vCloth).a < 0.16) discard;
}`;

const VERTEX = `#version 300 es
precision highp float;
${SURFACE}
uniform vec4 uLens;
// A tiny triangle may cover just one sample. Reading at the pixel centre
// would run outside its patch of the photographs.
centroid out vec4 vCloth;
out vec3 vNormal;
out vec3 vLocation;
out float vGain;
out float vFront;
out vec3 vLocal;
void main() {
    vec3 p = posed();
    // Depth runs from 0 to 1 in the app and from -1 to 1 here.
    gl_Position = vec4((p.xy - uLens.xy) * uLens.zw, -0.64 * p.z, 1.0);
    vec2 extra = second();
    vLocation = p;
    vLocal = aPoint * uUnit;
    // The inverse transpose of an orthogonal frame with per-axis scale.
    vec3 len2 = vec3(dot(basis[0], basis[0]), dot(basis[1], basis[1]), dot(basis[2], basis[2]));
    vNormal = normalize(basis * (aNormal / max(vec3(1e-12), len2)));
    // The mesh stores the gain in two hundredths.
    vGain = aGain * 0.005 * origin.w;
    // The second photograph is a projection onto the forward-facing
    // surface. Stop it at the temples, even when looking straight ahead.
    float direction = normalize(basis[0]).z;
    if (extra.x >= 2.0) {
        extra.x -= 2.0;
        float forward = aNormal.x / max(0.0001, length(aNormal.xz));
        vFront = smoothstep(0.26, 0.56, direction) * smoothstep(-0.045, 0.25, forward);
    } else {
        vFront = smoothstep(0.535, 0.795, direction) * smoothstep(-0.09, 0.12, aNormal.x);
    }
    vCloth = vec4(aCloth, extra);
}`;

const FRAGMENT = `#version 300 es
precision highp float;
precision highp sampler2DShadow;
uniform sampler2D uTextile;
uniform sampler2DShadow uShadow;
// How one character is lit and toned: the colour of the rim light and how
// much of it; gains on the key light, self shading, undersides and ground
// contact; contrast, saturation, warmth and exposure.
uniform vec4 uRim;
uniform vec4 uLight;
uniform vec4 uTone;
centroid in vec4 vCloth;
in vec3 vNormal;
in vec3 vLocation;
in float vGain;
in float vFront;
in vec3 vLocal;
out vec4 paint;
${LIGHT}

// Samples on a disk, in physical units. Each tap is biased onto the plane
// receiving the shadow, so shallow slopes are not stippled dark.
const vec2 disk[12] = vec2[12](
    vec2(-0.12, -0.10), vec2(0.26, 0.08), vec2(-0.12, 0.38), vec2(0.27, -0.40), vec2(-0.55, 0.10),
    vec2(0.49, 0.46), vec2(-0.34, -0.58), vec2(0.75, -0.20), vec2(-0.58, 0.62), vec2(0.01, -0.87),
    vec2(0.09, 0.94), vec2(-0.92, -0.22));
float softShadow(vec3 p, vec3 n, float incidence) {
    vec3 q = fromLight(p);
    float coverage = 1.0 - smoothstep(0.92, 0.99, max(abs(q.x), abs(q.y)));
    if (coverage <= 0.0 || incidence <= 0.0) return 0.0;
    vec2 uv = q.xy * 0.5 + 0.5;
    vec2 slope = vec2(dot(n, horizontal), dot(n, vertical)) * (depthScale / max(0.25, incidence));
    float depth = q.z - (0.00058 + 0.00125 * (1.0 - incidence));
    float lit = 0.0;
    for (int i = 0; i < 12; ++i) {
        vec2 offset = disk[i] * 0.012;
        lit += texture(uShadow, vec3(uv + offset / field, depth + dot(slope, offset)));
    }
    return (1.0 - lit * (1.0 / 12.0)) * coverage * smoothstep(0.02, 0.35, incidence);
}

// Grain follows the joint in all three dimensions, filtered against pixel
// size so that it does not sparkle in motion.
float fiberHash(vec3 cell) {
    vec3 a = fract(cell * vec3(0.1031, 0.11369, 0.13787));
    a += dot(a, a.yzx + 19.19);
    return fract((a.x + a.y) * a.z);
}
float grain(vec3 p) {
    vec3 u = fract(p);
    float h = fiberHash(floor(p));
    // Two interleaved cells, to avoid a regular checkerboard.
    float weight = dot(abs(u - 0.5), vec3(0.45));
    return mix(h, fiberHash(floor(p + 0.5)), weight) - 0.5;
}

vec3 facingNormal(vec3 n, vec3 p) {
    // A thin two-sided surface may turn past the eye before its normals
    // do. Match the hemisphere of the triangle, keeping the shading
    // continuous as the viewing direction changes.
    vec3 face = cross(dFdx(p), dFdy(p));
    face *= inversesqrt(max(dot(face, face), 1.0e-20));
    float d = dot(face, n);
    n = d < 0.0 ? -n : n;
    return normalize(mix(face, n, smoothstep(0.06, 0.42, abs(d))));
}

void main() {
    vec4 base = texture(uTextile, vCloth.xy);
    if (base.a < 0.16) discard;
    vec3 color = base.rgb / max(0.07, base.a);
    if (vCloth.z >= 0.0 && vFront > 0.001) {
        vec4 face = texture(uTextile, vCloth.zw);
        color = mix(color, face.rgb / max(0.07, face.a), vFront * smoothstep(0.4, 0.88, face.a));
    }
    vec3 normal = facingNormal(normalize(vNormal), vLocation);
    bool painted = vCloth.z < -0.5 && vCloth.w >= 0.0;
    float emission = painted ? clamp(vCloth.w - 2.0, 0.0, 1.0) : 0.0;
    float gloss = painted && vCloth.w < 2.0 ? clamp(vCloth.w, 0.0, 1.0) : 0.0;
    float ndl = dot(normal, keyDirection);
    float shadowing = softShadow(vLocation, normal, ndl);
    float sky = normal.y * 0.5 + 0.5;
    float top = clamp(ndl * 0.88 + 0.12, 0.0, 1.0);
    float falloff = 1.0 - uLight.y * 0.12 * smoothstep(0.008, 0.20, -vLocation.z);
    float floorShade = 1.0 - uLight.w * 0.21 * (1.0 - smoothstep(0.0, 0.056, vLocation.y));
    float under = smoothstep(0.12, 0.96, -normal.y);
    vec3 ambient = mix(vec3(0.435, 0.403, 0.386), vec3(0.68, 0.728, 0.808), sky);
    vec3 direct = vec3(0.865, 0.816, 0.743) * top * (1.0 - shadowing * 0.89);
    float strength = (painted ? 0.93 : 0.54) * min(1.28, 0.84 + 0.15 * uLight.x);
    vec3 light = mix(vec3(0.98), ambient + direct, strength);
    light *= (1.0 - 0.085 * uLight.z * under) * (1.0 - shadowing * 0.135);
    vec3 baseColor = color * vGain;
    vec3 radiance = baseColor * baseColor * light * falloff * floorShade;
    // Gloss controls both the footprint of the softbox and its reflection
    // in the clear coat. Photographs keep their own highlights.
    float edge = clamp(1.0 - normal.z, 0.0, 1.0);
    if (painted) {
        vec3 halfVector = normalize(keyDirection + vec3(0.0, 0.0, 1.0));
        float ndh = clamp(dot(normal, halfVector), 0.0, 1.0);
        float rough = mix(0.79, 0.195, gloss);
        float a2 = rough * rough;
        float den = ndh * ndh * (a2 - 1.0) + 1.0;
        float lobe = a2 / max(0.001, den * den);
        float specular = (0.003 + 0.047 * gloss) * lobe * top * (1.0 - shadowing);
        vec3 re = reflect(vec3(0.0, 0.0, -1.0), normal);
        float strip = smoothstep(0.76, 0.98, dot(re, vec3(0.870, 0.33, 0.369)));
        float fresnel = edge * edge * edge * edge;
        float reflection = gloss * (strip * (0.055 + 0.12 * gloss) + fresnel * (0.03 + 0.12 * sky));
        radiance += specular * vec3(1.0, 0.968, 0.925) + reflection * vec3(0.77, 0.88, 1.0);
        // The material is independent of gloss. A brushed plate reflects
        // its surroundings, a lacquered panel carries a clear-coat glint,
        // and a lamp shines through the curved glass in front of it.
        int kind = int(round(-vCloth.z));
        if (kind >= 2) {
            vec3 p = vLocal;
            float scale = max(length(dFdx(p)), length(dFdy(p)));
            float fine = 1.0 - smoothstep(0.0010, 0.0055, scale);
            float coarse = grain(p * 40.0);
            float speckle = grain(p * 179.0) * fine;
            float visible = (1.0 - 0.68 * shadowing) * floorShade;
            if (kind == 2) {
                float horizon = smoothstep(-0.22, 0.06, re.y);
                float panel = smoothstep(0.48, 0.96, abs(re.x)) * smoothstep(-0.9, -0.34, re.y);
                float narrow = smoothstep(0.956, 0.997, dot(re, vec3(0.53, 0.84, -0.12)));
                vec3 room = mix(vec3(0.24, 0.19, 0.16), vec3(0.48, 0.57, 0.71), horizon);
                room += panel * 0.48 + narrow * 1.1;
                vec3 sheen = room * (0.09 + baseColor * baseColor) * visible;
                radiance = mix(radiance, sheen, 0.22 + 0.28 * gloss);
                radiance *= 1.0 + 0.045 * coarse + 0.086 * speckle;
            } else if (kind == 3) {
                float strand = sin(670.0 * (p.y - p.x * 0.55 + p.z * 0.33));
                radiance *= 1.0 + 0.083 * coarse + 0.16 * speckle + 0.036 * strand * fine;
                radiance += 0.008 * edge * edge * sky * visible;
            } else if (kind == 4 || kind == 5) {
                float topStrip = smoothstep(0.66, 0.84, re.y) * (1.0 - smoothstep(0.86, 0.94, re.y));
                float window = smoothstep(0.76, 0.95, -re.x) * smoothstep(-0.2, 0.3, re.y);
                float glass = kind == 5 ? 1.0 : 0.33;
                float glint = (topStrip * 0.10 + window * 0.18 + 0.038 * sky * sky) * glass;
                radiance += glint * vec3(0.81, 0.93, 1.0) * visible;
                radiance *= 1.0 + 0.016 * coarse + 0.042 * speckle;
            } else if (kind == 6) {
                radiance *= 0.91 + 0.09 * coarse + 0.22 * speckle;
                radiance += edge * edge * 0.008 * visible;
            }
        }
        radiance = mix(radiance, baseColor * baseColor, emission);
    }
    float rim = edge * edge * edge * clamp(normal.y * 0.75 - normal.x * 0.46, 0.0, 1.0);
    vec3 lit = sqrt(max(radiance, vec3(0.0))) + rim * uRim.rgb * uRim.a * 0.74;
    float grey = dot(lit, vec3(0.299, 0.587, 0.114));
    lit = mix(vec3(grey), lit, uTone.y);
    lit = (lit - 0.5) * uTone.x + 0.5;
    lit = lit * uTone.w + uTone.z * vec3(0.03, 0.004, -0.03);
    // Keep texture detail in white fur and feathers as they face the light.
    vec3 high = max(lit - 0.88, vec3(0.0));
    lit = min(lit, vec3(0.88)) + high * 0.14 / (high + 0.14);
    paint = vec4(clamp(lit, 0.0, 1.0), 1.0);
}`;

const pad = (x) => (x + 3) & ~3;
const SHADOW = 512;

/// The packed mesh: a header with how the character is lit, the box each
/// bone's surface fits in, then one block for each attribute and the
/// triangles.
function unpack(buffer) {
    const view = new DataView(buffer);
    if (view.getUint32(0, true) !== 0x33504c4c) throw new Error("not a mesh");
    const n = view.getUint32(4, true), m = view.getUint32(8, true), unit = view.getFloat32(12, true);
    const bones = view.getUint32(16, true);
    if (bones !== BONES) throw new Error("a mesh for another skeleton");
    const grade = new Float32Array(buffer, 24, 12);
    let at = 72;
    const take = (size) => {
        const start = at;
        at += size;
        return start;
    };
    const regions = new Float32Array(buffer, take(bones * 24), bones * 6);
    const layout = {
        point: take(pad(n * 6)), cloth: take(n * 4), second: take(n * 4), normal: take(pad(n * 3)),
        bone: take(pad(n)), kind: take(pad(n)), gain: take(pad(n)),
    };
    const indices = new Uint32Array(buffer, take(m * 4), m);
    if (at !== buffer.byteLength) throw new Error("a damaged mesh");
    const boxes = [];
    for (let id = 0; id < bones; id++) {
        const r = regions.subarray(id * 6, id * 6 + 6);
        if (!Number.isFinite(r[0])) continue;
        boxes.push({
            id, p: [(r[0] + r[3]) / 2, (r[1] + r[4]) / 2, (r[2] + r[5]) / 2],
            r: [(r[3] - r[0]) / 2, (r[4] - r[1]) / 2, (r[5] - r[2]) / 2],
        });
    }
    return { n, m, unit, grade, layout, indices, boxes, bytes: new Uint8Array(buffer) };
}

function program(gl, vertex, fragment) {
    const made = gl.createProgram();
    for (const [kind, source] of [[gl.VERTEX_SHADER, vertex], [gl.FRAGMENT_SHADER, fragment]]) {
        const shader = gl.createShader(kind);
        gl.shaderSource(shader, source);
        gl.compileShader(shader);
        if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) {
            throw new Error(gl.getShaderInfoLog(shader) || "shader");
        }
        gl.attachShader(made, shader);
    }
    gl.linkProgram(made);
    if (!gl.getProgramParameter(made, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(made) || "link");
    return made;
}

export class Body {
    /// The mesh and the photographs it is cut from. Both are this site's
    /// own files.
    static async load(base, actor) {
        const picture = new Image();
        picture.decoding = "async";
        picture.src = new URL(`${actor}.webp`, base).href;
        // The same mesh twice: packed small for browsers that can unpack
        // it themselves, and plain for the rest.
        const small = typeof DecompressionStream === "function";
        const [reply] = await Promise.all([
            fetch(new URL(small ? `${actor}.mesh.gz` : `${actor}.mesh`, base)), picture.decode(),
        ]);
        if (!reply.ok) throw new Error(`mesh ${reply.status}`);
        let data = await reply.arrayBuffer();
        const head = new Uint8Array(data, 0, 2);
        if (small && head[0] === 0x1f && head[1] === 0x8b) {
            const stream = new Blob([data]).stream().pipeThrough(new DecompressionStream("gzip"));
            data = await new Response(stream).arrayBuffer();
        }
        return { mesh: unpack(data), picture };
    }

    constructor(canvas, { mesh, picture }) {
        this.canvas = canvas;
        this.mesh = mesh;
        this.picture = picture;
        this.lens = new Float32Array(4);
        this.lost = false;
        canvas.addEventListener("webglcontextlost", (event) => {
            event.preventDefault();
            this.lost = true;
        });
        canvas.addEventListener("webglcontextrestored", () => {
            try {
                this.prepare();
                this.lost = false;
            } catch {
                this.lost = true;
            }
        });
        this.gl = canvas.getContext("webgl2", {
            alpha: true, antialias: true, depth: true, stencil: false, premultipliedAlpha: true,
            preserveDrawingBuffer: false,
        });
        if (!this.gl) throw new Error("no WebGL 2");
        this.prepare();
    }

    prepare() {
        const gl = this.gl, mesh = this.mesh;
        if (gl.getParameter(gl.MAX_TEXTURE_SIZE) < Math.max(this.picture.naturalWidth, this.picture.naturalHeight)) {
            throw new Error("photographs too large for this device");
        }
        const made = (vertex, fragment) => {
            const p = program(gl, vertex, fragment);
            gl.useProgram(p);
            gl.uniform1f(gl.getUniformLocation(p, "uUnit"), mesh.unit);
            gl.uniform1i(gl.getUniformLocation(p, "uTextile"), 0);
            gl.uniform1i(gl.getUniformLocation(p, "uJoints"), 1);
            return p;
        };
        this.caster = made(LIGHT_VERTEX, LIGHT_FRAGMENT);
        this.painter = made(VERTEX, FRAGMENT);
        gl.uniform1i(gl.getUniformLocation(this.painter, "uShadow"), 2);
        gl.uniform4fv(gl.getUniformLocation(this.painter, "uRim"), mesh.grade.subarray(0, 4));
        gl.uniform4fv(gl.getUniformLocation(this.painter, "uLight"), mesh.grade.subarray(4, 8));
        gl.uniform4fv(gl.getUniformLocation(this.painter, "uTone"), mesh.grade.subarray(8, 12));
        this.lensAt = gl.getUniformLocation(this.painter, "uLens");

        const array = gl.createVertexArray();
        gl.bindVertexArray(array);
        gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
        gl.bufferData(gl.ARRAY_BUFFER, mesh.bytes, gl.STATIC_DRAW);
        const attribute = (index, size, type, normalized, offset) => {
            gl.enableVertexAttribArray(index);
            gl.vertexAttribPointer(index, size, type, normalized, 0, offset);
        };
        const l = mesh.layout;
        attribute(0, 3, gl.SHORT, false, l.point);
        attribute(1, 2, gl.UNSIGNED_SHORT, true, l.cloth);
        attribute(2, 2, gl.UNSIGNED_SHORT, true, l.second);
        attribute(3, 3, gl.BYTE, true, l.normal);
        attribute(4, 1, gl.UNSIGNED_BYTE, false, l.bone);
        attribute(5, 1, gl.UNSIGNED_BYTE, false, l.kind);
        attribute(6, 1, gl.UNSIGNED_BYTE, false, l.gain);
        gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, gl.createBuffer());
        gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, mesh.indices, gl.STATIC_DRAW);

        // The photographs keep their own colours and are filtered with the
        // alpha already multiplied in, as in the app.
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, gl.createTexture());
        gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true);
        gl.pixelStorei(gl.UNPACK_COLORSPACE_CONVERSION_WEBGL, gl.NONE);
        gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false);
        gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, this.picture);
        // Prefilter high-frequency fur once. Subpixel movement should not
        // resample a different unfiltered stripe every refresh.
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAX_LEVEL, 3);
        gl.generateMipmap(gl.TEXTURE_2D);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
        gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, false);

        // One palette of joints, four numbers by four for each bone.
        gl.activeTexture(gl.TEXTURE1);
        gl.bindTexture(gl.TEXTURE_2D, gl.createTexture());
        gl.texStorage2D(gl.TEXTURE_2D, 1, gl.RGBA32F, 4, BONES);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);

        // What the light sees: the very same pose, for one part of the
        // body to darken another.
        gl.activeTexture(gl.TEXTURE2);
        const depth = gl.createTexture();
        gl.bindTexture(gl.TEXTURE_2D, depth);
        gl.texStorage2D(gl.TEXTURE_2D, 1, gl.DEPTH_COMPONENT24, SHADOW, SHADOW);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_COMPARE_MODE, gl.COMPARE_REF_TO_TEXTURE);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_COMPARE_FUNC, gl.LEQUAL);
        this.shadow = gl.createFramebuffer();
        gl.bindFramebuffer(gl.FRAMEBUFFER, this.shadow);
        gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, depth, 0);
        gl.drawBuffers([gl.NONE]);
        gl.readBuffer(gl.NONE);
        if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) throw new Error("no shadow map");
        gl.bindFramebuffer(gl.FRAMEBUFFER, null);

        gl.enable(gl.DEPTH_TEST);
        gl.depthFunc(gl.LESS);
        gl.disable(gl.CULL_FACE);
        gl.disable(gl.BLEND);
        gl.clearColor(0, 0, 0, 0);
        gl.clearDepth(1);
    }

    /// The box the posed surface fits in, in body lengths from the foot.
    bounds(joints) {
        let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
        for (const box of this.mesh.boxes) {
            const k = box.id * 16, p = box.p, r = box.r;
            const x = joints[k + 12] + joints[k] * p[0] + joints[k + 4] * p[1] + joints[k + 8] * p[2];
            const y = joints[k + 13] + joints[k + 1] * p[0] + joints[k + 5] * p[1] + joints[k + 9] * p[2];
            const ex = Math.abs(joints[k]) * r[0] + Math.abs(joints[k + 4]) * r[1] + Math.abs(joints[k + 8]) * r[2];
            const ey = Math.abs(joints[k + 1]) * r[0] + Math.abs(joints[k + 5]) * r[1] + Math.abs(joints[k + 9]) * r[2];
            if (x - ex < minX) minX = x - ex;
            if (x + ex > maxX) maxX = x + ex;
            if (y - ey < minY) minY = y - ey;
            if (y + ey > maxY) maxY = y + ey;
        }
        return { minX, minY, maxX, maxY };
    }

    /// One frame. `centre` is where the middle of the canvas is, in body
    /// lengths from the foot; `unit` is one body length in canvas pixels.
    draw(joints, centre, unit) {
        const gl = this.gl, canvas = this.canvas;
        if (this.lost || gl.isContextLost()) return false;
        gl.activeTexture(gl.TEXTURE1);
        gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, 4, BONES, gl.RGBA, gl.FLOAT, joints);

        gl.useProgram(this.caster);
        gl.bindFramebuffer(gl.FRAMEBUFFER, this.shadow);
        gl.viewport(0, 0, SHADOW, SHADOW);
        gl.clear(gl.DEPTH_BUFFER_BIT);
        gl.drawElements(gl.TRIANGLES, this.mesh.m, gl.UNSIGNED_INT, 0);

        gl.useProgram(this.painter);
        gl.bindFramebuffer(gl.FRAMEBUFFER, null);
        const w = canvas.width, h = canvas.height;
        gl.viewport(0, 0, w, h);
        gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
        const lens = this.lens;
        lens[0] = centre.x;
        lens[1] = centre.y;
        lens[2] = 2 * unit / w;
        lens[3] = 2 * unit / h;
        gl.uniform4fv(this.lensAt, lens);
        gl.drawElements(gl.TRIANGLES, this.mesh.m, gl.UNSIGNED_INT, 0);
        return true;
    }

    /// How solid the frame just drawn is around one canvas pixel, 0...255:
    /// the most opaque of the pixels within `reach` of it. Only right after
    /// `draw`, before the browser takes the picture away.
    solid(x, y, reach = 0) {
        const gl = this.gl, canvas = this.canvas;
        if (this.lost || gl.isContextLost()) return 0;
        const r = Math.max(0, Math.min(24, Math.round(reach)));
        const left = Math.max(0, Math.round(x) - r), right = Math.min(canvas.width - 1, Math.round(x) + r);
        const low = Math.max(0, canvas.height - 1 - Math.round(y) - r);
        const high = Math.min(canvas.height - 1, canvas.height - 1 - Math.round(y) + r);
        if (left > right || low > high) return 0;
        const w = right - left + 1, h = high - low + 1;
        const pixels = this.pixels ??= new Uint8Array(49 * 49 * 4);
        gl.readPixels(left, low, w, h, gl.RGBA, gl.UNSIGNED_BYTE, pixels);
        let most = 0;
        for (let i = 3; i < w * h * 4; i += 4) if (pixels[i] > most) most = pixels[i];
        return most;
    }

    /// Gives the graphics memory back. The canvas is of no use afterwards.
    dispose() {
        this.lost = true;
        this.gl.getExtension("WEBGL_lose_context")?.loseContext();
    }
}
