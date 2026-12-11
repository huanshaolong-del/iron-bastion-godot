import fs from 'node:fs';
import path from 'node:path';
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { dedup, weld, compactPrimitive, prune } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';
import sharp from 'sharp';

await MeshoptSimplifier.ready;
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const PROP_DIR = '/home/antigravity/iron-bastion-godot/assets/models/props';

const TARGETS = [
  { file: 'coastal_cliff_01.glb',  tris: 9500 },
  { file: 'boulder_01.glb',        tris: 3200 },
  { file: 'rock_moss_set_01.glb',  tris: 4200 },
  { file: 'wooden_barrels_01.glb', tris: 4200 },
];

for (const { file, tris } of TARGETS) {
  const p = path.join(PROP_DIR, file);
  const doc = await io.read(p);
  await doc.transform(dedup(), weld());
  let before = 0, after = 0;
  for (const mesh of doc.getRoot().listMeshes()) {
    for (const prim of mesh.listPrimitives()) {
      const idx = prim.getIndices();
      const pos = prim.getAttribute('POSITION');
      const uv = prim.getAttribute('TEXCOORD_0');
      if (!idx || !pos) continue;
      const cur = idx.getCount() / 3;
      before += cur;
      if (cur > tris) {
        const srcIdx = new Uint32Array(idx.getArray());
        const srcPos = new Float32Array(pos.getArray());
        let simp;
        if (uv) {
          [simp] = MeshoptSimplifier.simplifyWithAttributes(srcIdx, srcPos, 3, new Float32Array(uv.getArray()), 2, [2.0, 2.0], null, tris * 3, 0.12, []);
        } else {
          [simp] = MeshoptSimplifier.simplify(srcIdx, srcPos, 3, tris * 3, 0.12, []);
        }
        idx.setArray(simp);
        compactPrimitive(prim);
        const vc = prim.getAttribute('POSITION').getCount();
        if (vc < 65535) prim.getIndices().setArray(new Uint16Array(prim.getIndices().getArray()));
        after += simp.length / 3;
      } else {
        after += cur;
      }
    }
  }
  for (const tex of doc.getRoot().listTextures()) {
    const imgBuf = Buffer.from(tex.getImage());
    const meta = await sharp(imgBuf).metadata();
    const dim = Math.min(1024, Math.max(meta.width || 1024, meta.height || 1024));
    const jpg = await sharp(imgBuf).resize(dim, dim, { fit: 'inside' }).jpeg({ quality: 86, mozjpeg: true }).toBuffer();
    tex.setImage(new Uint8Array(jpg)).setMimeType('image/jpeg');
  }
  await doc.transform(prune());
  await io.write(p, doc);
  console.log(`  Optimized ${file.padEnd(24)} ${Math.round(before)} -> ${Math.round(after)} tris (${(fs.statSync(p).size/1024).toFixed(0)} KB)`);
}
