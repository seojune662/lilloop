// Draws the body. A port of the app's renderer (LoopArt: Kinetic and its
// Metal shader) to WebGL 2. The mesh is the one the app builds from its own
// photographs; at display time the only input is one set of joints.

import { BONES } from "./rig.js";

const VERTEX = `#version 300 es
precision highp float;
layout(location = 0) in vec3 aPoint;
layout(location = 1) in vec4 aCloth;
layout(location = 2) in vec3 aNormal;
layout(location = 3) in float aBone;
layout(location = 4) in float aFace;
layout(location = 5) in float aGain;
uniform vec4 uJoints[${BONES * 4}];
uniform vec4 uLens;
uniform float uUnit;
out vec4 vCloth;
out vec3 vNormal;
out vec3 vLocation;
out float vGain;
out float vFront;
void main() {
    int k = int(aBone + 0.5) * 4;
    mat3 basis = mat3(uJoints[k].xyz, uJoints[k + 1].xyz, uJoints[k + 2].xyz);
    vec4 origin = uJoints[k + 3];
    vec3 p = origin.xyz + basis * (aPoint * uUnit);
    // Depth runs from 0 to 1 in the app and from -1 to 1 here.
    gl_Position = vec4((p.xy - uLens.xy) * uLens.zw, -0.64 * p.z, 1.0);
    vCloth = vec4(aCloth.xy, aFace > 0.5 ? aCloth.zw : vec2(-1.0));
    vLocation = p;
    vNormal = normalize(basis * aNormal);
    // The mesh stores the gain in two hundredths.
    vGain = aGain * 0.005 * origin.w;
    // The second photograph is a projection onto the forward-facing
    // surface. Stop it at the temples, even when looking straight ahead.
    float direction = normalize(uJoints[k].xyz).z;
    vFront = smoothstep(0.535, 0.795, direction) * smoothstep(-0.09, 0.12, aNormal.x);
}`;

const FRAGMENT = `#version 300 es
precision highp float;
uniform sampler2D uTextile;
in vec4 vCloth;
in vec3 vNormal;
in vec3 vLocation;
in float vGain;
in float vFront;
out vec4 paint;
void main() {
    vec4 base = texture(uTextile, vCloth.xy);
    vec4 face = texture(uTextile, vCloth.zw);
    if (base.a < 0.16) discard;
    vec3 color = base.rgb / max(0.07, base.a);
    if (vCloth.z >= 0.0 && vFront > 0.001) {
        color = mix(color, face.rgb / max(0.07, face.a), vFront * smoothstep(0.4, 0.88, face.a));
    }
    vec3 normal = normalize(vNormal);
    if (normal.z < 0.0) normal *= -1.0;
    // Preserve the softbox lighting in the measured albedo. Add live side
    // light, a cool rim, floor bounce and distance-dependent self shading.
    float key = dot(normal, normalize(vec3(-0.29, 0.79, 0.56)));
    float rim = pow(max(0.0, 1.0 - normal.z), 3.0) * max(0.0, normal.y * 0.7 - normal.x * 0.42);
    // Light comes from above, as the shadow under the figure says. The
    // undersides of a belly, a chin and a limb receive less of it.
    float under = smoothstep(0.12, 0.96, -normal.y);
    float indirect = 0.952 + 0.088 * key + 0.048 * normal.z - 0.085 * under;
    float shade = 1.0 - 0.088 * smoothstep(0.012, 0.148, -vLocation.z);
    float contact = 0.87 + 0.13 * smoothstep(0.0, 0.055, vLocation.y);
    color *= vGain * indirect * shade * contact;
    color += rim * vec3(0.031, 0.041, 0.052);
    paint = vec4(clamp(color, 0.0, 1.0), 1.0);
}`;

const pad = (x) => (x + 3) & ~3;

/// The packed mesh: a header, the box each bone's surface fits in, then one
/// block for each attribute and the triangles.
function unpack(buffer) {
    const view = new DataView(buffer);
    if (view.getUint32(0, true) !== 0x32504c4c) throw new Error("not a mesh");
    const n = view.getUint32(4, true), m = view.getUint32(8, true), unit = view.getFloat32(12, true);
    const bones = view.getUint32(16, true);
    if (bones !== BONES) throw new Error("a mesh for another skeleton");
    let at = 24;
    const take = (size) => {
        const start = at;
        at += size;
        return start;
    };
    const regions = new Float32Array(buffer, take(bones * 24), bones * 6);
    const layout = {
        point: take(pad(n * 6)), cloth: take(n * 8), normal: take(pad(n * 3)), bone: take(pad(n)),
        face: take(pad(n)), gain: take(pad(n)),
    };
    const indices = new Uint16Array(buffer, take(pad(m * 2)), m);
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
    return { n, m, unit, layout, indices, boxes, bytes: new Uint8Array(buffer) };
}

function compile(gl, kind, source) {
    const shader = gl.createShader(kind);
    gl.shaderSource(shader, source);
    gl.compileShader(shader);
    if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) {
        throw new Error(gl.getShaderInfoLog(shader) || "shader");
    }
    return shader;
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
        if (gl.getParameter(gl.MAX_VERTEX_UNIFORM_VECTORS) < BONES * 4 + 4) throw new Error("too few uniforms");
        const program = gl.createProgram();
        gl.attachShader(program, compile(gl, gl.VERTEX_SHADER, VERTEX));
        gl.attachShader(program, compile(gl, gl.FRAGMENT_SHADER, FRAGMENT));
        gl.linkProgram(program);
        if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(program) || "link");
        gl.useProgram(program);
        this.joints = gl.getUniformLocation(program, "uJoints");
        this.lensAt = gl.getUniformLocation(program, "uLens");
        gl.uniform1f(gl.getUniformLocation(program, "uUnit"), mesh.unit);
        gl.uniform1i(gl.getUniformLocation(program, "uTextile"), 0);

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
        attribute(1, 4, gl.UNSIGNED_SHORT, true, l.cloth);
        attribute(2, 3, gl.BYTE, true, l.normal);
        attribute(3, 1, gl.UNSIGNED_BYTE, false, l.bone);
        attribute(4, 1, gl.UNSIGNED_BYTE, false, l.face);
        attribute(5, 1, gl.UNSIGNED_BYTE, false, l.gain);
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
        const w = canvas.width, h = canvas.height;
        gl.viewport(0, 0, w, h);
        gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
        const lens = this.lens;
        lens[0] = centre.x;
        lens[1] = centre.y;
        lens[2] = 2 * unit / w;
        lens[3] = 2 * unit / h;
        gl.uniform4fv(this.lensAt, lens);
        gl.uniform4fv(this.joints, joints);
        gl.drawElements(gl.TRIANGLES, this.mesh.m, gl.UNSIGNED_SHORT, 0);
        return true;
    }
}
