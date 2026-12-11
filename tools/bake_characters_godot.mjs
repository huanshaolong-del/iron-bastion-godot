import fs from 'node:fs';
import path from 'node:path';
import * as THREE from 'three';
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { weld, compactPrimitive, dedup, prune } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';
import sharp from 'sharp';

const WEB_ROOT = '/home/antigravity/citadel-bastion-3d';
const RAW_MODELS = path.join(WEB_ROOT, 'raw_models');
const ANIM_JSON = path.join(WEB_ROOT, 'public/models/studio_anims.json');
const ANIM_BIN = path.join(WEB_ROOT, 'public/models/studio_anims.bin');
const OUT_DIR = '/home/antigravity/iron-bastion-godot/assets/models/characters';
fs.mkdirSync(OUT_DIR, { recursive: true });

await MeshoptSimplifier.ready;

const manifest = JSON.parse(fs.readFileSync(ANIM_JSON, 'utf8'));
const animBuf = fs.readFileSync(ANIM_BIN);
const animI16 = new Int16Array(animBuf.buffer, animBuf.byteOffset, animBuf.byteLength / 2);

const MODELS = [
  { file: 'viking.glb',                out: 'viking.glb',                targetTris: 5200 },
  { file: 'armored-knight.glb',        out: 'armored-knight.glb',        targetTris: 5400 },
  { file: 'armored-knight.glb',        out: 'armored-knight-red.glb',    targetTris: 5400, tintRed: true },
  { file: 'female-knight.glb',         out: 'female-knight.glb',         targetTris: 5400 },
  { file: 'king.glb',                  out: 'king.glb',                  targetTris: 5600 },
  { file: 'barbarian.glb',             out: 'barbarian.glb',             targetTris: 4800 },
  { file: 'medieval-villager.glb',     out: 'medieval-villager.glb',     targetTris: 4600 },
  { file: 'hooded-rogue.glb',          out: 'hooded-rogue.glb',          targetTris: 4800 },
  { file: 'leather-armor-warrior.glb', out: 'leather-armor-warrior.glb', targetTris: 4800 },
];

function buildThreeHierarchy(doc) {
  const scene = doc.getRoot().listScenes()[0];
  const nodeMap = new Map();
  const objMap = new Map();
  const root = new THREE.Group();
  function walk(node, parentObj) {
    const o = new THREE.Object3D();
    o.name = node.getName();
    o.position.fromArray(node.getTranslation());
    o.quaternion.fromArray(node.getRotation());
    o.scale.fromArray(node.getScale());
    parentObj.add(o);
    if (o.name) {
      nodeMap.set(o.name, node);
      objMap.set(o.name, o);
    }
    for (const c of node.listChildren()) walk(c, o);
  }
  for (const r of scene.listChildren()) walk(r, root);
  root.updateMatrixWorld(true);
  return { root, nodeMap, objMap };
}

function computeAnatSocketQ(foreObj, handObj) {
  const pF = new THREE.Vector3();
  const pH = new THREE.Vector3();
  foreObj.getWorldPosition(pF);
  handObj.getWorldPosition(pH);
  const bz = pH.sub(pF).normalize();
  const by = new THREE.Vector3(0, 0, 1).addScaledVector(bz, -bz.z).normalize();
  const bx = new THREE.Vector3().crossVectors(by, bz).normalize();
  by.crossVectors(bz, bx).normalize();
  const qAnat = new THREE.Quaternion().setFromRotationMatrix(new THREE.Matrix4().makeBasis(bx, by, bz));
  const qHand = new THREE.Quaternion();
  handObj.getWorldQuaternion(qHand);
  return qHand.invert().multiply(qAnat).normalize();
}

function buildProceduralExtraClips(bindBones, armWorldQ, armWorldQInv, hipsBindWorldP, hipsHeightWorld, hipsParent) {
  // Helper: build an AnimationClip by applying character-space Euler deltas OR exact world-vector bone aiming!
  const boneNames = manifest.bones.filter((b) => Boolean(bindBones[b]));
  const bindWorldQ = {};
  const bindWorldP = {};
  for (const b of boneNames) {
    bindWorldQ[b] = new THREE.Quaternion();
    bindWorldP[b] = new THREE.Vector3();
    bindBones[b].getWorldQuaternion(bindWorldQ[b]);
    bindBones[b].getWorldPosition(bindWorldP[b]);
  }

  // Precompute each bone's exact bind-pose world direction vector (bone -> primary child)
  const CHILD_HINT = {
    LeftArm: 'LeftForeArm',
    LeftForeArm: 'LeftHand',
    RightArm: 'RightForeArm',
    RightForeArm: 'RightHand',
    LeftUpLeg: 'LeftLeg',
    LeftLeg: 'LeftFoot',
    RightUpLeg: 'RightLeg',
    RightLeg: 'RightFoot',
  };
  const bindAxisW = {};
  for (const [b, ch] of Object.entries(CHILD_HINT)) {
    if (bindWorldP[b] && bindWorldP[ch]) {
      const v = bindWorldP[ch].clone().sub(bindWorldP[b]);
      if (v.lengthSq() > 1e-8) bindAxisW[b] = v.normalize();
    }
  }

  function makeCharDeltaClip(name, duration, fps, poseFn) {
    const fc = Math.max(2, Math.round(duration * fps) + 1);
    const times = new Float32Array(fc);
    const hipsPos = new Float32Array(fc * 3);
    const rotMap = {};
    const prevQ = {};
    for (const b of boneNames) {
      rotMap[b] = new Float32Array(fc * 4);
      prevQ[b] = null;
    }
    const euler = new THREE.Euler(0, 0, 0, 'YXZ');
    const qDelta = new THREE.Quaternion();
    const qAlign = new THREE.Quaternion();
    const qTwist = new THREE.Quaternion();
    const pInv = new THREE.Quaternion();
    const localQ = new THREE.Quaternion();
    const worldP = new THREE.Vector3();
    const localP = new THREE.Vector3();
    const curAxis = new THREE.Vector3();
    const tgtAxis = new THREE.Vector3();

    for (let f = 0; f < fc; f++) {
      const u = fc > 1 ? f / (fc - 1) : 0;
      times[f] = u * duration;
      const spec = poseFn(u);
      const hOff = spec.hipsOffset || [0, 0, 0];
      worldP.set(
        hipsBindWorldP.x + hOff[0] * hipsHeightWorld,
        hipsBindWorldP.y + hOff[1] * hipsHeightWorld,
        hipsBindWorldP.z + hOff[2] * hipsHeightWorld
      );
      if (hipsParent) {
        localP.copy(worldP);
        hipsParent.worldToLocal(localP);
      } else {
        localP.copy(worldP);
      }
      hipsPos[f * 3] = localP.x;
      hipsPos[f * 3 + 1] = localP.y;
      hipsPos[f * 3 + 2] = localP.z;

      const frameWQ = {};
      for (const b of boneNames) {
        const pName = bindBones[b].parent?.name;
        const parentW = b === 'Hips' ? armWorldQ : (frameWQ[pName] || armWorldQ);
        const parentBindW = b === 'Hips' ? armWorldQ : (bindWorldQ[pName] || armWorldQ);
        const parentDelta = parentW.clone().multiply(parentBindW.clone().invert());
        const baseW = parentDelta.clone().multiply(bindWorldQ[b]);

        const aim = spec.aim?.[b];
        const r = spec.rot?.[b];
        if (aim && bindAxisW[b]) {
          // Exact character-space direction aiming (zero Euler sign / gimbal errors!)
          curAxis.copy(bindAxisW[b]).applyQuaternion(parentDelta).normalize();
          tgtAxis.set(aim[0], aim[1], aim[2]).normalize();
          qAlign.setFromUnitVectors(curAxis, tgtAxis);
          if (aim[3]) {
            qTwist.setFromAxisAngle(tgtAxis, aim[3]);
            frameWQ[b] = qTwist.clone().multiply(qAlign).multiply(baseW).normalize();
          } else {
            frameWQ[b] = qAlign.clone().multiply(baseW).normalize();
          }
        } else if (r) {
          euler.set(r[0], r[1], r[2], 'YXZ');
          qDelta.setFromEuler(euler);
          frameWQ[b] = qDelta.clone().multiply(baseW).normalize();
        } else {
          frameWQ[b] = baseW.normalize();
        }
        pInv.copy(parentW).invert();
        localQ.copy(pInv).multiply(frameWQ[b]).normalize();
        if (prevQ[b] && prevQ[b].dot(localQ) < 0) {
          localQ.set(-localQ.x, -localQ.y, -localQ.z, -localQ.w);
        }
        prevQ[b] = localQ.clone();
        const arr = rotMap[b];
        arr[f * 4] = localQ.x;
        arr[f * 4 + 1] = localQ.y;
        arr[f * 4 + 2] = localQ.z;
        arr[f * 4 + 3] = localQ.w;
      }
    }
    return { name, times, hipsPos, rotMap, boneNames };
  }

  // 1. Authentic alternating knee-over-knee & hand-on-rung Ladder Climbing Loop!
  const climbClip = makeCharDeltaClip('climb_loop', 0.95, 20, (u) => {
    const ph = u * Math.PI * 2;
    const c = Math.sin(ph);
    const lLift = Math.max(0, c);
    const rLift = Math.max(0, -c);
    return {
      hipsOffset: [c * 0.03, -0.05 + Math.abs(c) * 0.035, 0],
      rot: {
        Hips: [0.08, -c * 0.14, -c * 0.06],
        Spine02: [0.10, -c * 0.08, 0],
        Spine01: [0.10, -c * 0.08, 0],
        neck: [-0.15, 0, 0],
        Head: [-0.30, c * 0.08, 0],
        LeftUpLeg: [-0.35 - lLift * 0.85, 0.05, 0.10],
        LeftLeg: [0.42 + lLift * 0.95, 0, 0],
        RightUpLeg: [-0.35 - rLift * 0.85, -0.05, -0.10],
        RightLeg: [0.42 + rLift * 0.95, 0, 0],
      },
      aim: {
        LeftArm:      [0.24, 0.30 + rLift * 0.65, 0.78, 0],
        LeftForeArm:  [0.08, 0.75 + rLift * 0.35, 0.58, 0],
        RightArm:     [-0.24, 0.30 + lLift * 0.65, 0.78, 0],
        RightForeArm: [-0.08, 0.75 + lLift * 0.35, 0.58, 0],
      },
    };
  });

  // 2. Authentic Mount & Blade Sideways Recurve Warbow Aim & Full-Draw Cycle!
  // Left shoulder faces target (+Z), left bow arm locked straight toward enemy (+Z),
  // right draw elbow high & back while right fingers anchor at archer's cheekbone!
  const bowClip = makeCharDeltaClip('bow_draw', 1.45, 20, (u) => {
    const draw = u < 0.58
      ? Math.sin((u / 0.58) * Math.PI * 0.5)
      : (u < 0.84 ? 1.0 : Math.max(0, 1 - (u - 0.84) / 0.16));
    return {
      hipsOffset: [0, -0.04, 0],
      rot: {
        Hips: [0.04, -0.68, 0],
        Spine02: [0.04, -0.14, 0],
        Spine01: [0.04, -0.16, -0.03 * draw],
        neck: [0.04, 0.44, 0],
        Head: [0.06, 0.52, 0.02 * draw],
        LeftUpLeg: [-0.18, 0.12, 0.12],
        LeftLeg: [0.22, 0, 0],
        RightUpLeg: [0.16, -0.10, -0.12],
        RightLeg: [0.18, 0, 0],
      },
      aim: {
        // Left bow arm straight forward toward enemy (+Z, slight downward rampart aim), wrist vertical!
        LeftArm:      [0.08, -0.10, 1.0, 0.0],
        LeftForeArm:  [0.03, -0.10, 1.0, 0.0],
        // Right draw arm pulls back along -Z at shoulder height; forearm folds cleanly to cheek!
        RightArm: [
          0.18 - 0.66 * draw,
          -0.22 + 0.30 * draw,
          0.86 - 1.68 * draw,
          0.0,
        ],
        RightForeArm: [
          0.20 + 0.38 * draw,
          -0.02 + 0.16 * draw,
          0.95 - 0.12 * draw,
          0.0,
        ],
      },
    };
  });

  // 3. Authentic Shouldered Siege Crossbow Aim Loop!
  // Both hands cleanly in front of chest supporting tiller stock & steel prod aimed at enemy (+Z)!
  const xbowClip = makeCharDeltaClip('crossbow_aim', 1.6, 16, (u) => {
    const breath = Math.sin(u * Math.PI * 2) * 0.018;
    return {
      hipsOffset: [0, -0.045, 0],
      rot: {
        Hips: [0.05, -0.34, 0],
        Spine02: [0.07, -0.08, 0],
        Spine01: [0.06 + breath, -0.08, 0],
        neck: [0.04, 0.22, 0],
        Head: [0.06, 0.28, -0.04],
        LeftUpLeg: [-0.20, 0.08, 0.10],
        LeftLeg: [0.24, 0, 0],
        RightUpLeg: [0.16, -0.08, -0.10],
        RightLeg: [0.20, 0, 0],
      },
      aim: {
        // Left support arm cradles wooden fore-stock in front of chest (+Z)
        LeftArm:      [-0.22, -0.44, 0.86, 0.0],
        LeftForeArm:  [-0.28,  0.10, 0.94, 0.0],
        // Right trigger arm tucked into right shoulder holding grip & trigger!
        RightArm:     [-0.18, -0.58, 0.78, 0.0],
        RightForeArm: [ 0.28,  0.22, 0.92, 0.0],
      },
    };
  });

  return [climbClip, bowClip, xbowClip];
}

function addGltfAnimToDoc(doc, buffer, nodeMap, clipName, times, hipsPos, rotMap, boneNames) {
  const anim = doc.createAnimation(clipName);
  const timeAcc = doc.createAccessor(`${clipName}_t`).setType('SCALAR').setArray(times).setBuffer(buffer);

  if (nodeMap.has('Hips') && hipsPos) {
    const posAcc = doc.createAccessor(`${clipName}_hips_p`).setType('VEC3').setArray(hipsPos).setBuffer(buffer);
    const samp = doc.createAnimationSampler().setInput(timeAcc).setOutput(posAcc).setInterpolation('LINEAR');
    const ch = doc.createAnimationChannel().setTargetNode(nodeMap.get('Hips')).setTargetPath('translation').setSampler(samp);
    anim.addSampler(samp).addChannel(ch);
  }

  for (const b of boneNames) {
    if (!nodeMap.has(b) || !rotMap[b]) continue;
    const rotAcc = doc.createAccessor(`${clipName}_${b}_r`).setType('VEC4').setArray(rotMap[b]).setBuffer(buffer);
    const samp = doc.createAnimationSampler().setInput(timeAcc).setOutput(rotAcc).setInterpolation('LINEAR');
    const ch = doc.createAnimationChannel().setTargetNode(nodeMap.get(b)).setTargetPath('rotation').setSampler(samp);
    anim.addSampler(samp).addChannel(ch);
  }
}

async function processCharacter(spec) {
  const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
  const doc = await io.read(path.join(RAW_MODELS, spec.file));
  const root = doc.getRoot();

  // Strip original generic run/walk clips (replaced by our 16 retargeted studio combat clips!)
  for (const oldAnim of root.listAnimations()) oldAnim.dispose();

  // Warband-authentic albedo color grading (Royal Blue Nordic Viking, Crimson Imperial Knight & Levy, Brushed Steel!)
  for (const mat of root.listMaterials()) {
    const bc = mat.getBaseColorTexture();
    const mr = mat.getMetallicRoughnessTexture();
    if (!bc) continue;
    const imgBuf = Buffer.from(bc.getImage());
    const { data, info } = await sharp(imgBuf).resize(768, 768).removeAlpha().raw().toBuffer({ resolveWithObject: true });
    let mrData = null;
    if (mr) {
      mrData = await sharp(Buffer.from(mr.getImage())).resize(768, 768).removeAlpha().raw().toBuffer();
    }
    for (let i = 0; i < data.length; i += 3) {
      let r = data[i], g = data[i + 1], b = data[i + 2];
      const metal = mrData ? mrData[i + 2] / 255 : 0;
      if (spec.tintRed) {
        if (b > r * 1.32 && b > 50 && metal < 0.45) {
          const lum = b;
          r = Math.min(255, Math.round(lum * 0.82));
          g = Math.round(lum * 0.16);
          b = Math.round(lum * 0.15);
        }
      } else if (spec.out === 'viking.glb') {
        if (g > r + 10 && g > b + 8 && g > 32 && metal < 0.4) {
          const lum = g;
          r = Math.round(lum * 0.34);
          g = Math.round(lum * 0.56);
          b = Math.min(255, Math.round(lum * 1.15));
        }
      } else if (spec.out === 'medieval-villager.glb') {
        if (((g > r + 4 && g > b + 12) || (g >= r * 0.88 && g > b * 1.48 && r < 128)) && g > 42 && metal < 0.35) {
          const lum = Math.max(r, g);
          r = Math.min(255, Math.round(lum * 1.06));
          g = Math.round(lum * 0.32);
          b = Math.round(lum * 0.26);
        }
      }
      data[i] = r; data[i + 1] = g; data[i + 2] = b;
    }
    const jpgOut = await sharp(data, { raw: { width: info.width, height: info.height, channels: 3 } })
      .jpeg({ quality: 85, mozjpeg: true })
      .toBuffer();
    bc.setImage(new Uint8Array(jpgOut)).setMimeType('image/jpeg');
  }

  // UV-seam-safe mesh simplification distributed proportionally across primitives (compact BEFORE Uint16 downcast!)
  await doc.transform(dedup(), weld());
  let totalModelTris = 0;
  for (const mesh of root.listMeshes()) {
    for (const prim of mesh.listPrimitives()) {
      const idx = prim.getIndices();
      if (idx) totalModelTris += idx.getCount() / 3;
    }
  }
  const scaleRatio = totalModelTris > spec.targetTris ? (spec.targetTris / totalModelTris) : 1.0;

  for (const mesh of root.listMeshes()) {
    for (const prim of mesh.listPrimitives()) {
      const pos = prim.getAttribute('POSITION');
      const uv = prim.getAttribute('TEXCOORD_0');
      const idx = prim.getIndices();
      if (!pos || !idx) continue;
      const curTris = idx.getCount() / 3;
      const primTarget = Math.max(300, Math.floor(curTris * scaleRatio));
      if (curTris <= primTarget) continue;
      const targetIdx = primTarget * 3;
      const srcIndices = new Uint32Array(idx.getArray());
      const srcPos = new Float32Array(pos.getArray());
      let simp;
      if (uv) {
        const srcUv = new Float32Array(uv.getArray());
        [simp] = MeshoptSimplifier.simplifyWithAttributes(
          srcIndices, srcPos, 3, srcUv, 2, [2.5, 2.5], null, targetIdx, 0.22, []
        );
      } else {
        [simp] = MeshoptSimplifier.simplify(srcIndices, srcPos, 3, targetIdx, 0.22, []);
      }
      // CRITICAL: keep Uint32Array while compactPrimitive remaps vertex indices to 0..vCount-1!
      idx.setArray(simp);
      compactPrimitive(prim);
      const vCount = prim.getAttribute('POSITION').getCount();
      if (vCount < 65535) {
        prim.getIndices().setArray(new Uint16Array(prim.getIndices().getArray()));
      }
    }
  }

  // Resize remaining PBR maps (normal / metallicRoughness) cleanly to 768px JPEG
  for (const tex of root.listTextures()) {
    if (tex.getMimeType() === 'image/jpeg') continue;
    const imgBuf = Buffer.from(tex.getImage());
    const meta = await sharp(imgBuf).metadata();
    const outDim = Math.min(768, Math.max(meta.width || 768, meta.height || 768));
    const outBuf = await sharp(imgBuf)
      .resize(outDim, outDim, { fit: 'inside' })
      .jpeg({ quality: 85, mozjpeg: true })
      .toBuffer();
    tex.setImage(new Uint8Array(outBuf)).setMimeType('image/jpeg');
  }

  // Build Three.js bind-pose tree to compute exact retargeted tracks AND anatomical grip sockets!
  const { nodeMap, objMap } = buildThreeHierarchy(doc);
  const buffer = root.listBuffers()[0] || doc.createBuffer();

  // Embed anatomical palm-center sockets directly in glTF hierarchy (auto-corrects 180-deg roll across ALL models!)
  // NOTE: Grab3D bone translations are in centimeters (Armature scale 0.01), so palm offset = 7.5cm & socket scale = 100 -> meters!
  if (objMap.has('RightForeArm') && objMap.has('RightHand')) {
    const qR = computeAnatSocketQ(objMap.get('RightForeArm'), objMap.get('RightHand'));
    const sockR = doc.createNode('RightGripSocket')
      .setTranslation([0, 7.5, 0])
      .setRotation([qR.x, qR.y, qR.z, qR.w])
      .setScale([100, 100, 100]);
    nodeMap.get('RightHand').addChild(sockR);
  }
  if (objMap.has('LeftForeArm') && objMap.has('LeftHand')) {
    const qL = computeAnatSocketQ(objMap.get('LeftForeArm'), objMap.get('LeftHand'));
    const sockL = doc.createNode('LeftGripSocket')
      .setTranslation([0, 7.5, 0])
      .setRotation([qL.x, qL.y, qL.z, qL.w])
      .setScale([100, 100, 100]);
    nodeMap.get('LeftHand').addChild(sockL);
  }
  if (objMap.has('Spine02')) {
    const qS = new THREE.Quaternion();
    objMap.get('Spine02').getWorldQuaternion(qS);
    qS.invert();
    const sockBack = doc.createNode('BackSocket')
      .setTranslation([0, 0, 0])
      .setRotation([qS.x, qS.y, qS.z, qS.w])
      .setScale([100, 100, 100]);
    nodeMap.get('Spine02').addChild(sockBack);
  }

  // Retarget ALL 13 CC0 studio combat animations from studio_anims.bin onto THIS skeleton!
  const boneNames = manifest.bones.filter((b) => objMap.has(b));
  const bindWorldQ = {};
  const bindWorldP = {};
  const bindS = {};
  for (const b of boneNames) {
    bindWorldQ[b] = new THREE.Quaternion();
    bindWorldP[b] = new THREE.Vector3();
    objMap.get(b).getWorldQuaternion(bindWorldQ[b]);
    objMap.get(b).getWorldPosition(bindWorldP[b]);
    bindS[b] = new THREE.Quaternion();
  }
  for (const [b, child] of Object.entries(manifest.limbChild || {})) {
    if (!bindWorldP[b] || !bindWorldP[child] || !manifest.srcBindDir?.[b]) continue;
    const tgtDir = bindWorldP[child].clone().sub(bindWorldP[b]).normalize();
    const srcDir = new THREE.Vector3(...manifest.srcBindDir[b]).normalize();
    bindS[b] = new THREE.Quaternion().setFromUnitVectors(tgtDir, srcDir);
  }
  if (bindS.LeftForeArm) bindS.LeftHand = bindS.LeftForeArm.clone();
  if (bindS.RightForeArm) bindS.RightHand = bindS.RightForeArm.clone();

  const alignedBindQ = {};
  for (const b of boneNames) {
    alignedBindQ[b] = bindS[b].clone().multiply(bindWorldQ[b]).normalize();
  }

  const hipsObj = objMap.get('Hips');
  const hipsParent = hipsObj.parent;
  const armWorldQ = new THREE.Quaternion();
  if (hipsParent) hipsParent.getWorldQuaternion(armWorldQ);
  const armWorldQInv = armWorldQ.clone().invert();
  const hipsHeightWorld = Math.max(0.3, bindWorldP.Hips.y);
  const hipsBindWorldP = bindWorldP.Hips.clone();

  const qScaleInv = 1 / (manifest.quatScale || 32767);
  const hScaleInv = 1 / (manifest.hipsScale || 4096);
  const stride = manifest.strideI16;

  for (const meta of manifest.clips) {
    const fc = meta.frames;
    const times = new Float32Array(fc);
    for (let f = 0; f < fc; f++) times[f] = fc > 1 ? (f / (fc - 1)) * meta.duration : 0;

    const hipsPos = new Float32Array(fc * 3);
    const rotMap = {};
    const prevQ = {};
    for (const b of boneNames) {
      rotMap[b] = new Float32Array(fc * 4);
      prevQ[b] = null;
    }

    const _dQ = new THREE.Quaternion();
    const _pInv = new THREE.Quaternion();
    const _localQ = new THREE.Quaternion();
    const _worldP = new THREE.Vector3();
    const _localP = new THREE.Vector3();

    for (let f = 0; f < fc; f++) {
      const off = meta.i16Offset + f * stride;
      const dx = animI16[off] * hScaleInv * hipsHeightWorld;
      const dy = animI16[off + 1] * hScaleInv * hipsHeightWorld;
      const dz = animI16[off + 2] * hScaleInv * hipsHeightWorld;
      _worldP.set(hipsBindWorldP.x + dx, hipsBindWorldP.y + dy, hipsBindWorldP.z + dz);
      if (hipsParent) {
        _localP.copy(_worldP);
        hipsParent.worldToLocal(_localP);
      } else {
        _localP.copy(_worldP);
      }
      hipsPos[f * 3] = _localP.x;
      hipsPos[f * 3 + 1] = _localP.y;
      hipsPos[f * 3 + 2] = _localP.z;

      const frameWQ = {};
      for (let bi = 0; bi < manifest.bones.length; bi++) {
        const b = manifest.bones[bi];
        if (!objMap.has(b)) continue;
        const o = off + 3 + bi * 4;
        _dQ.set(
          animI16[o] * qScaleInv,
          animI16[o + 1] * qScaleInv,
          animI16[o + 2] * qScaleInv,
          animI16[o + 3] * qScaleInv
        ).normalize();
        const wQ = _dQ.clone().multiply(alignedBindQ[b]).normalize();
        frameWQ[b] = wQ;
        if (b === 'Hips') {
          _localQ.copy(armWorldQInv).multiply(wQ).normalize();
        } else {
          const pName = objMap.get(b).parent?.name;
          _pInv.copy(frameWQ[pName] || armWorldQ).invert();
          _localQ.copy(_pInv).multiply(wQ).normalize();
        }
        if (prevQ[b] && prevQ[b].dot(_localQ) < 0) {
          _localQ.set(-_localQ.x, -_localQ.y, -_localQ.z, -_localQ.w);
        }
        prevQ[b] = _localQ.clone();
        const arr = rotMap[b];
        arr[f * 4] = _localQ.x;
        arr[f * 4 + 1] = _localQ.y;
        arr[f * 4 + 2] = _localQ.z;
        arr[f * 4 + 3] = _localQ.w;
      }
    }
    addGltfAnimToDoc(doc, buffer, nodeMap, meta.id, times, hipsPos, rotMap, boneNames);
  }

  // Add climb_loop, bow_draw, and crossbow_aim directly as native glTF animations!
  const bindObjs = Object.fromEntries(boneNames.map((b) => [b, objMap.get(b)]));
  const extras = buildProceduralExtraClips(bindObjs, armWorldQ, armWorldQInv, hipsBindWorldP, hipsHeightWorld, hipsParent);
  for (const ex of extras) {
    addGltfAnimToDoc(doc, buffer, nodeMap, ex.name, ex.times, ex.hipsPos, ex.rotMap, ex.boneNames);
  }

  await doc.transform(dedup(), prune({ keepLeaves: true }));
  const outPath = path.join(OUT_DIR, spec.out);
  await io.write(outPath, doc);
  const mb = (fs.statSync(outPath).size / 1024 / 1024).toFixed(2);
  console.log(`  Baked ${spec.out.padEnd(28)} -> ${mb} MB (16 native clips + GripSockets + Full PBR!)`);
}

console.log('=== Baking 9 Desktop High-Poly Full-PBR Warriors with 16 Native Studio Animations ===');
for (const spec of MODELS) {
  await processCharacter(spec);
}
console.log('All 9 Godot 4 character GLBs ready!');
