// Reads a .unit file. docs/DESIGN.md has the contract. Works in a browser and in Node.
export function readUnit(buffer) {
  const bytes = buffer instanceof ArrayBuffer ? buffer : buffer.buffer.slice(buffer.byteOffset, buffer.byteOffset + buffer.byteLength);
  const view = new DataView(bytes);
  if (new TextDecoder().decode(new Uint8Array(bytes, 0, 4)) !== 'UNT1') throw new Error('not a .unit file');
  const size = view.getUint32(4, true);
  const info = JSON.parse(new TextDecoder().decode(new Uint8Array(bytes, 8, size)));
  const start = Math.ceil((8 + size) / 16) * 16;
  const last = Math.max(...info.lods.map(l => l.first + l.count));
  const unit = {
    info,
    // 32 bytes each: position f32x3, normal snorm16x2, tangent snorm16x2, uv f16x2, bones u8x4, weights unorm8x4
    vertices: new Uint8Array(bytes, start + info.vertexOffset, info.vertexCount * 32),
    indices: new (info.indexSize === 2 ? Uint16Array : Uint32Array)(bytes, start + info.indexOffset, last),
    skin: null, skinWidth: info.bones.length * 3, skinHeight: 0,
  };
  if (info.bones.length) {
    unit.skinHeight = Math.max(...Object.values(info.clips).map(c => c.first + c.count));
    // For texImage2D(RGBA16F, skinWidth, skinHeight, RGBA, HALF_FLOAT)
    unit.skin = new Uint16Array(bytes, start + info.skinOffset, unit.skinWidth * unit.skinHeight * 4);
  }
  return unit;
}
