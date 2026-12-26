// Whether a model can be drawn on one of the app's bodies, said before it is
// given to anyone. The app reads the same file in RiggedModel.swift and asks
// for the same joints (QuadrupedFigure, BirdFigure, CastFigure); its tests
// hold bodies.json to what it asks for, and to the codes it answers itself.

import { readFileSync } from 'node:fs';

const table = JSON.parse(readFileSync(new URL('./bodies.json', import.meta.url), 'utf8'));
export const FAMILIES = table.families;
export const BODIES = table.bodies;
/// The codes of characters that are in the app (`DesktopActor.code`).
export const APP_CODES = table.codes;

const WIDTH = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4, MAT4: 16 };
const KIND = {
  5120: [1, 'readInt8'], 5121: [1, 'readUInt8'], 5122: [2, 'readInt16LE'], 5123: [2, 'readUInt16LE'],
  5125: [4, 'readUInt32LE'], 5126: [4, 'readFloatLE'],
};

/// More than this is slow to draw on a desktop all day. The app's own
/// models have 37,000 to 57,000.
const TRIANGLES = 120_000;

/// The size of a PNG or a JPEG, or nil.
function pictureSize(bytes) {
  if (bytes.length > 24 && bytes.readUInt32BE(0) === 0x89504e47) return { type: 'PNG', width: bytes.readUInt32BE(16), height: bytes.readUInt32BE(20) };
  if (bytes.length < 4 || bytes.readUInt16BE(0) !== 0xffd8) return null;
  let at = 2;
  while (at + 9 < bytes.length && bytes[at] === 0xff) {
    const marker = bytes[at + 1];
    if (marker >= 0xc0 && marker <= 0xcf && ![0xc4, 0xc8, 0xcc].includes(marker)) {
      return { type: 'JPEG', width: bytes.readUInt16BE(at + 7), height: bytes.readUInt16BE(at + 5) };
    }
    at += marker === 0xff ? 1 : 2 + bytes.readUInt16BE(at + 2);
  }
  return null;
}

/// What is wrong with a model for a body, in words for the owner (none when
/// it can be used), and what is in it.
export function checkModel(bytes, body) {
  const wrong = [];
  const bad = (text) => ({ problems: [...wrong, text] });
  const kind = BODIES[body];
  if (!kind) return bad('앱에 없는 몸입니다.');
  const family = FAMILIES[kind.family];
  if (bytes.length < 28 || bytes.readUInt32LE(0) !== 0x46546c67) return bad('GLB 파일이 아닙니다.');
  const length = bytes.readUInt32LE(12);
  if (bytes.readUInt32LE(16) !== 0x4e4f534a || bytes.length < 28 + length) return bad('GLB 파일이 잘려 있습니다.');
  let file;
  try {
    file = JSON.parse(bytes.subarray(20, 20 + length).toString('utf8'));
  } catch {
    return bad('GLB 파일의 내용을 읽을 수 없습니다.');
  }
  const start = 28 + length;
  const size = bytes.readUInt32LE(20 + length);
  if (bytes.readUInt32LE(24 + length) !== 0x004e4942 || start + size > bytes.length) return bad('GLB 파일이 잘려 있습니다.');
  const binary = bytes.subarray(start, start + size);

  if (file.extensionsRequired?.length) return bad(`압축을 푼 GLB가 필요합니다 (${file.extensionsRequired.join(', ')}). 푸는 방법은 Docs/Codes.md에 있습니다.`);
  if (file.meshes?.length !== 1 || file.meshes[0].primitives?.length !== 1) return bad('메시와 재질이 하나씩인 GLB가 필요합니다.');
  if (file.skins?.length !== 1) return bad('뼈대가 들어 있지 않습니다. 리깅한 모델을 올리십시오.');
  const primitive = file.meshes[0].primitives[0];
  if (primitive.mode != null && primitive.mode !== 4) return bad('삼각형으로 된 메시가 아닙니다.');

  /// Every value of an accessor, or nil when it is not all there.
  function read(index) {
    const accessor = file.accessors?.[index];
    const view = file.bufferViews?.[accessor?.bufferView];
    const [bytesEach, reader] = KIND[accessor?.componentType] ?? [];
    const width = WIDTH[accessor?.type];
    if (!accessor || !view || !bytesEach || !width || !(accessor.count > 0)) return null;
    const first = (view.byteOffset ?? 0) + (accessor.byteOffset ?? 0);
    const stride = view.byteStride ?? bytesEach * width;
    if (first + (accessor.count - 1) * stride + bytesEach * width > binary.length) return null;
    const values = new Float64Array(accessor.count * width);
    for (let i = 0; i < accessor.count; i++) {
      for (let k = 0; k < width; k++) values[i * width + k] = binary[reader](first + i * stride + k * bytesEach);
    }
    return { count: accessor.count, width, values };
  }
  const names = file.skins[0].joints.map((node) => file.nodes?.[node]?.name ?? '');
  const parts = {};
  for (const [name, width] of [['POSITION', 3], ['NORMAL', 3], ['TEXCOORD_0', 2], ['JOINTS_0', 4], ['WEIGHTS_0', 4]]) {
    const part = read(primitive.attributes?.[name]);
    if (!part || part.width !== width) return bad(`메시에 ${name} 값이 없거나 잘려 있습니다.`);
    parts[name] = part;
  }
  const triangles = read(primitive.indices);
  const count = parts.POSITION.count;
  if (!triangles || Object.values(parts).some((part) => part.count !== count)) return bad('메시의 점과 삼각형 수가 맞지 않습니다.');
  if (triangles.values.some((index) => index >= count)) return bad('메시의 삼각형이 없는 점을 가리킵니다.');
  if (parts.JOINTS_0.values.some((index) => index >= names.length)) return bad('메시가 없는 뼈를 가리킵니다.');
  if (parts.POSITION.values.some((value) => !Number.isFinite(value) || Math.abs(value) > 100)) return bad('점의 위치가 잘못되어 있습니다.');
  const frames = read(file.skins[0].inverseBindMatrices);
  if (!frames || frames.width !== 16 || frames.count !== names.length) return bad('뼈대의 바인드 행렬이 없습니다.');

  const has = new Set(names);
  const asked = [...family.joints];
  for (const [when, more] of Object.entries(family.with ?? {})) if (has.has(when)) asked.push(...more);
  const missing = asked.filter((name) => !has.has(name));
  if (missing.length) {
    wrong.push(`${kind.title} 몸에 필요한 관절이 없습니다: ${missing.slice(0, 6).join(', ')}${missing.length > 6 ? ` 외 ${missing.length - 6}개` : ''}`);
    // An animal as it was exported, which nothing in the app knows how to move.
    if (asked.some((name) => name.startsWith('mark.')) && !names.some((name) => name.startsWith('mark.'))) {
      return bad('동물 모델은 앱에 맞게 한 번 바꿔서 올립니다. 방법은 Scripts/PetModel/README.md에 있습니다.');
    }
  }
  if (family.only) {
    const strange = names.filter((name) => !name.startsWith('mark.') && !family.only.includes(name));
    if (strange.length) wrong.push(`${family.title} 몸이 모르는 관절이 있습니다: ${strange.slice(0, 6).join(', ')}`);
  }
  let low = Infinity;
  let high = -Infinity;
  for (let i = 1; i < parts.POSITION.values.length; i += 3) {
    low = Math.min(low, parts.POSITION.values[i]);
    high = Math.max(high, parts.POSITION.values[i]);
  }
  if (Math.abs(low) > 0.05) wrong.push(`발이 바닥(y = 0)에 있지 않습니다 (${low.toFixed(2)}).`);
  if (high - low < family.height[0] || high - low > family.height[1]) {
    wrong.push(`키가 ${family.height.join('–')} 사이여야 하는데 ${(high - low).toFixed(2)}입니다.`);
  }

  if (triangles.count / 3 > TRIANGLES) {
    wrong.push(`삼각형이 너무 많습니다 (${Math.round(triangles.count / 3).toLocaleString('ko-KR')}개). ${TRIANGLES.toLocaleString('ko-KR')}개 이하로 줄이십시오.`);
  }

  // The colour of its material, as RiggedModel picks it.
  const colour = file.materials?.[primitive.material]?.pbrMetallicRoughness?.baseColorTexture?.index;
  const image = file.images?.[file.textures?.[colour]?.source ?? 0];
  const view = file.bufferViews?.[image?.bufferView];
  const picture = view ? pictureSize(binary.subarray(view.byteOffset ?? 0, (view.byteOffset ?? 0) + view.byteLength)) : null;
  if (!picture) wrong.push('GLB 안에 JPEG나 PNG 텍스처가 없습니다.');
  else if (Math.min(picture.width, picture.height) < 128 || Math.max(picture.width, picture.height) > 4096) {
    wrong.push(`텍스처 크기가 128–4096 픽셀 사이여야 합니다 (${picture.width}×${picture.height}).`);
  }
  return { problems: wrong, points: count, triangles: triangles.count / 3, picture };
}
