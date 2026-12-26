import CoreGraphics
import Foundation
import ImageIO
import simd

/// A skinned figure made outside the app (a glTF binary, for example from
/// Tripo), read as it was bound: one mesh, one skin, one colour texture.
/// Positions are in the file's own axes and units. Nothing is posed here;
/// see `Skin.bind` for how it follows our own rig.
struct RiggedModel {
    var positions: [V] = []
    var normals: [V] = []
    var uvs: [UV] = []
    /// Up to four joints of the skin for each vertex, and their weights.
    var joints: [SIMD4<Int>] = []
    var weights: [V4] = []
    var indices: [UInt32] = []
    /// The skin's joints: their names and where each was when bound.
    var names: [String] = []
    var bound: [simd_float4x4] = []
    var texture: CGImage?

    func joint(_ name: String) -> Int? { names.firstIndex(of: name) }
    func position(_ joint: Int) -> V {
        let c = bound[joint].columns.3
        return V(c.x, c.y, c.z)
    }

    enum Failure: Error { case format(String) }

    /// Only the largest connected piece of the surface, counting points
    /// that share a place (texture seams) as one, and only its points.
    func largestPiece() -> RiggedModel {
        var parent = Array(positions.indices)
        func find(_ x: Int) -> Int {
            var x = x
            while parent[x] != x { parent[x] = parent[parent[x]]; x = parent[x] }
            return x
        }
        func join(_ a: Int, _ b: Int) { let a = find(a), b = find(b); if a != b { parent[a] = b } }
        var seen = [SIMD3<Int32>: Int]()
        for (i, p) in positions.enumerated() {
            let key = SIMD3<Int32>((p * 10000).rounded(.toNearestOrAwayFromZero))
            if let first = seen[key] { join(i, first) } else { seen[key] = i }
        }
        for t in stride(from: 0, to: indices.count - 2, by: 3) {
            join(Int(indices[t]), Int(indices[t + 1])); join(Int(indices[t]), Int(indices[t + 2]))
        }
        var size = [Int: Int]()
        for t in stride(from: 0, to: indices.count - 2, by: 3) { size[find(Int(indices[t])), default: 0] += 1 }
        guard let body = size.max(by: { $0.value < $1.value })?.key else { return self }
        var result = self
        result.indices = []
        result.positions = []; result.normals = []; result.uvs = []; result.joints = []; result.weights = []
        var remap = [Int: UInt32]()
        for t in stride(from: 0, to: indices.count - 2, by: 3) where find(Int(indices[t])) == body {
            for k in 0..<3 {
                let old = Int(indices[t + k])
                if let new = remap[old] { result.indices.append(new); continue }
                let new = UInt32(result.positions.count)
                remap[old] = new
                result.positions.append(positions[old]); result.normals.append(normals[old])
                result.uvs.append(uvs[old]); result.joints.append(joints[old]); result.weights.append(weights[old])
                result.indices.append(new)
            }
        }
        return result
    }

    /// Reads plain accessors only. Compressed files (meshopt, Draco)
    /// should be decoded once before they are added to the app.
    ///
    /// A character received with a code comes from outside the app, and a
    /// file that is not right must fail here: everything after this counts
    /// on every joint and corner being there and every number being one.
    init(glb data: Data) throws {
        func u32(_ at: Int) -> Int {
            Int(data[data.startIndex + at]) | Int(data[data.startIndex + at + 1]) << 8
                | Int(data[data.startIndex + at + 2]) << 16 | Int(data[data.startIndex + at + 3]) << 24
        }
        guard data.count > 20, u32(0) == 0x4654_6C67 else { throw Failure.format("not a glTF binary") }
        let jsonLength = u32(12)
        guard u32(16) == 0x4E4F_534A, data.count >= 20 + jsonLength else { throw Failure.format("no JSON chunk") }
        let json = data.subdata(in: data.startIndex + 20..<data.startIndex + 20 + jsonLength)
        var binary = Data()
        let next = 20 + jsonLength
        if data.count >= next + 8, u32(next + 4) == 0x004E_4942 {
            guard data.count >= next + 8 + u32(next) else { throw Failure.format("cut short") }
            binary = data.subdata(in: data.startIndex + next + 8..<data.startIndex + next + 8 + u32(next))
        }
        guard let doc = try JSONSerialization.jsonObject(with: json) as? [String: Any] else {
            throw Failure.format("bad JSON")
        }
        let accessors = doc["accessors"] as? [[String: Any]] ?? []
        let views = doc["bufferViews"] as? [[String: Any]] ?? []
        if let required = doc["extensionsRequired"] as? [String], !required.isEmpty {
            throw Failure.format("needs \(required.joined(separator: ", "))")
        }

        /// Every element of one accessor as floats, normalised integers
        /// mapped the way glTF says: `width` of them each, `whole` numbers
        /// only for what counts joints or corners.
        func read(_ index: Int, _ width: Int, whole: Bool = false) throws -> (count: Int, values: [Float]) {
            guard accessors.indices.contains(index) else { throw Failure.format("accessor \(index)") }
            let a = accessors[index]
            guard let count = a["count"] as? Int, let kind = a["type"] as? String,
                let component = a["componentType"] as? Int, let viewIndex = a["bufferView"] as? Int,
                views.indices.contains(viewIndex)
            else { throw Failure.format("accessor \(index)") }
            let size = [5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4][component] ?? 0
            guard size > 0, ["SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16][kind] == width,
                !whole || [5121, 5123, 5125].contains(component)
            else { throw Failure.format("accessor \(index) type") }
            let view = views[viewIndex]
            let offsets = [view["byteOffset"] as? Int ?? 0, a["byteOffset"] as? Int ?? 0]
            let stride = view["byteStride"] as? Int ?? width * size
            let normalized = a["normalized"] as? Bool ?? false
            let room = 0...binary.count
            guard count > 0, room.contains(count), offsets.allSatisfy(room.contains), room.contains(stride),
                stride >= width * size, offsets[0] + offsets[1] + (count - 1) * stride + width * size <= binary.count
            else { throw Failure.format("accessor \(index) range") }
            let start = offsets[0] + offsets[1]
            var values = [Float](repeating: 0, count: count * width)
            binary.withUnsafeBytes { raw in
                for i in 0..<count {
                    for k in 0..<width {
                        let at = start + i * stride + k * size
                        let v: Float
                        switch component {
                        case 5126: v = raw.loadUnaligned(fromByteOffset: at, as: Float.self)
                        case 5121:
                            let b = Float(raw.loadUnaligned(fromByteOffset: at, as: UInt8.self))
                            v = normalized ? b / 255 : b
                        case 5120:
                            let b = Float(raw.loadUnaligned(fromByteOffset: at, as: Int8.self))
                            v = normalized ? max(-1, b / 127) : b
                        case 5123:
                            let b = Float(raw.loadUnaligned(fromByteOffset: at, as: UInt16.self))
                            v = normalized ? b / 65535 : b
                        case 5122:
                            let b = Float(raw.loadUnaligned(fromByteOffset: at, as: Int16.self))
                            v = normalized ? max(-1, b / 32767) : b
                        default: v = Float(raw.loadUnaligned(fromByteOffset: at, as: UInt32.self))
                        }
                        values[i * width + k] = v
                    }
                }
            }
            guard values.allSatisfy(\.isFinite) else { throw Failure.format("accessor \(index) numbers") }
            return (count, values)
        }

        guard let meshes = doc["meshes"] as? [[String: Any]], meshes.count == 1,
            let primitives = meshes[0]["primitives"] as? [[String: Any]], primitives.count == 1,
            let attributes = primitives[0]["attributes"] as? [String: Int],
            let p = attributes["POSITION"], let n = attributes["NORMAL"], let t = attributes["TEXCOORD_0"],
            let j = attributes["JOINTS_0"], let w = attributes["WEIGHTS_0"], let ix = primitives[0]["indices"] as? Int
        else { throw Failure.format("expected one skinned primitive") }
        let position = try read(p, 3), normal = try read(n, 3), uv = try read(t, 2)
        let joint = try read(j, 4, whole: true), weight = try read(w, 4), index = try read(ix, 1, whole: true)
        let count = position.count
        guard normal.count == count, uv.count == count, joint.count == count, weight.count == count else {
            throw Failure.format("attribute counts differ")
        }
        guard index.values.allSatisfy({ $0 < Float(count) }) else { throw Failure.format("a corner without a point") }
        guard weight.values.allSatisfy({ $0 > -0.001 }) else { throw Failure.format("weights") }
        guard position.values.allSatisfy({ abs($0) < 1000 }), uv.values.allSatisfy({ abs($0) < 1000 }) else {
            throw Failure.format("a point out of all bounds")
        }
        for i in 0..<count {
            positions.append(V(position.values[3 * i], position.values[3 * i + 1], position.values[3 * i + 2]))
            let facing = V(normal.values[3 * i], normal.values[3 * i + 1], normal.values[3 * i + 2])
            normals.append(simd_length_squared(facing) > 0 ? simd_normalize(facing) : V(0, 1, 0))
            uvs.append(UV(uv.values[2 * i], uv.values[2 * i + 1]))
            joints.append(SIMD4(Int(joint.values[4 * i]), Int(joint.values[4 * i + 1]),
                                Int(joint.values[4 * i + 2]), Int(joint.values[4 * i + 3])))
            let v = V4(weight.values[4 * i], weight.values[4 * i + 1], weight.values[4 * i + 2], weight.values[4 * i + 3])
            weights.append(v / max(1e-6, v.x + v.y + v.z + v.w))
        }
        indices = index.values.map { UInt32($0) }

        guard let skins = doc["skins"] as? [[String: Any]], skins.count == 1,
            let skinJoints = skins[0]["joints"] as? [Int], let inverse = skins[0]["inverseBindMatrices"] as? Int,
            let nodes = doc["nodes"] as? [[String: Any]]
        else { throw Failure.format("expected one skin") }
        let matrices = try read(inverse, 16)
        guard matrices.count == skinJoints.count else { throw Failure.format("bind matrices") }
        guard joint.values.allSatisfy({ $0 < Float(skinJoints.count) }) else { throw Failure.format("a point on no joint") }
        for (k, node) in skinJoints.enumerated() {
            names.append(nodes.indices.contains(node) ? nodes[node]["name"] as? String ?? "" : "")
            let m = matrices.values[(16 * k)..<(16 * k + 16)].map { $0 }
            let inv = simd_float4x4(columns: (
                V4(m[0], m[1], m[2], m[3]), V4(m[4], m[5], m[6], m[7]),
                V4(m[8], m[9], m[10], m[11]), V4(m[12], m[13], m[14], m[15])))
            let place = inv.inverse
            guard [place.columns.0, place.columns.1, place.columns.2, place.columns.3].allSatisfy({ $0.x.isFinite
                && $0.y.isFinite && $0.z.isFinite && $0.w.isFinite && simd_length_squared($0) > 0 })
            else { throw Failure.format("bind matrices") }
            bound.append(place)
        }

        // The colour of its material. A file may bring other pictures (how
        // rough or how bumpy it is), and in any order; one that does not say
        // which is the colour has it first.
        let images = doc["images"] as? [[String: Any]] ?? []
        func indexed(_ list: Any?, _ index: Any?) -> [String: Any]? {
            guard let list = list as? [[String: Any]], let index = index as? Int, list.indices.contains(index) else {
                return nil
            }
            return list[index]
        }
        let material = indexed(doc["materials"], primitives[0]["material"])
        let surface = material?["pbrMetallicRoughness"] as? [String: Any]
        let colour = indexed(doc["textures"], (surface?["baseColorTexture"] as? [String: Any])?["index"])
        if let image = indexed(images, colour?["source"]) ?? images.first,
            let viewIndex = image["bufferView"] as? Int, views.indices.contains(viewIndex) {
            let view = views[viewIndex]
            let start = view["byteOffset"] as? Int ?? 0, length = view["byteLength"] as? Int ?? 0
            let room = 0...binary.count
            if room.contains(start), room.contains(length), start + length <= binary.count,
                let source = CGImageSourceCreateWithData(binary.subdata(in: binary.startIndex + start..<binary.startIndex + start + length) as CFData, nil) {
                texture = CGImageSourceCreateImageAtIndex(source, 0, nil)
            }
        }
    }
}
