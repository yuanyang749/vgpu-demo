// 用 vgpu/node 的 Dawn 后端把示例离屏渲染成 PNG。
//
// Node 侧没有打包器，`.wgsl` 的 import 图要在渲染前用 resolveShader 手工展开；
// 几何生成器则靠 Node 的类型剥离直接吃 .ts。
// 运行：node --experimental-strip-types scripts/render.mjs [--example knot] [--time 12]

import { fileURLToPath } from "node:url";
import { mkdirSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { resolveShader } from "@vgpu/wgsl/runtime";
import {
  compute,
  draw,
  effect,
  frame,
  geometry,
  init,
  storage,
  target,
} from "vgpu/node";
import { mat4 } from "wgpu-matrix";
import { PNG } from "pngjs";
import { torusKnotMesh } from "../src/examples/knot/mesh.ts";
import { cubeMesh, mengerInstances } from "../src/examples/menger/mesh.ts";
import { birdMesh } from "../src/examples/boids/mesh.ts";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");

function arg(name, fallback) {
  const i = process.argv.indexOf(`--${name}`);
  return i > -1 ? process.argv[i + 1] : fallback;
}

const WIDTH = Number(arg("width", 1400));
const HEIGHT = Number(arg("height", 900));
const TIME = Number(arg("time", 9));
const ONLY = arg("example", null);

async function wgsl(relative) {
  const r = await resolveShader({
    entry: resolve(root, "src", relative),
    rootDir: resolve(root, "src"),
    validate: "auto",
  });
  if (r.diagnostics.length > 0) {
    throw new Error(`${relative}: ${JSON.stringify(r.diagnostics)}`);
  }
  return r.wgsl;
}

/** 与 src/lib/view.ts 中的 orbitCamera 保持一致 */
function cameraFrame(aspect, time, distance, height, focus, model) {
  const view = mat4.create();
  const projection = mat4.create();
  const viewProjection = mat4.create();
  const angle = time * 0.15;
  const eye = [Math.cos(angle) * distance, height, Math.sin(angle) * distance];

  mat4.lookAt(eye, focus, [0, 1, 0], view);
  mat4.perspective((40 * Math.PI) / 180, aspect, 0.1, 200, projection);
  mat4.multiply(projection, view, viewProjection);

  return { viewProjection, model, cameraPos: eye, time };
}

// ---------- aurora ----------
async function buildAurora(gpu, w, h) {
  const fx = effect(gpu, await wgsl("examples/aurora/aurora.wgsl"), {
    label: "aurora",
    set: {
      params: { time: TIME, aspect: w / h, mouse: [0.18, -0.12], intensity: 1.15 },
    },
  });
  return (f, t) => f.pass({ target: t }, (p) => p.draw(fx));
}

// ---------- lorenz ----------
async function buildLorenz(gpu, w, h) {
  const COUNT = 30_000;
  const DT = 0.006;
  const CENTER_Z = 24;

  const particles = storage(gpu, COUNT * 16, "read-write");
  const seed = new Float32Array(COUNT * 4);
  for (let i = 0; i < COUNT; i += 1) {
    const o = i * 4;
    seed[o + 0] = (Math.random() * 2 - 1) * 6;
    seed[o + 1] = (Math.random() * 2 - 1) * 6;
    seed[o + 2] = CENTER_Z + (Math.random() * 2 - 1) * 6;
    seed[o + 3] = Math.random() * 6;
  }
  particles.write(seed);

  const sim = compute(gpu, await wgsl("examples/lorenz/simulate.wgsl"), {
    label: "lorenz-sim",
    set: { particles, sim: { dt: DT, time: 0, count: COUNT, spread: 7 } },
  });

  // 预热：静态图看不到吸引子，得先让粒子沿轨迹铺开
  const steps = 700;
  for (let i = 0; i < steps; i += 1) {
    sim.set({ sim: { dt: DT, time: i * DT, count: COUNT, spread: 7 } });
    sim.dispatch(Math.ceil(COUNT / 64));
  }

  const model = mat4.identity();
  const points = draw(gpu, {
    shader: await wgsl("examples/lorenz/lorenz.wgsl"),
    label: "lorenz-points",
    vertices: 6,
    instances: COUNT,
    blend: "additive",
    depth: false,
    set: {
      frame: cameraFrame(w / h, TIME, 78, 6, [0, 0, CENTER_Z], model),
      particles,
    },
  });

  return (f, t) =>
    f.pass({ target: t, clear: [0.012, 0.017, 0.04, 1] }, (p) => p.draw(points));
}

// ---------- knot ----------
async function buildKnot(gpu, w, h) {
  const mesh = torusKnotMesh({ p: 3, q: 5, radius: 2, tube: 0.44 });
  const knotGeometry = geometry(gpu, {
    buffers: [
      {
        attributes: {
          position: { format: "float32x3", location: 0 },
          normal: { format: "float32x3", location: 1 },
        },
        data: mesh.vertices,
      },
    ],
    indices: mesh.indices,
    topology: "triangle-list",
  });

  const model = mat4.identity();
  mat4.rotateX(model, 0.45, model);
  mat4.rotateY(model, TIME * 0.3, model);

  const crystal = draw(gpu, {
    shader: await wgsl("examples/knot/knot.wgsl"),
    geometry: knotGeometry,
    label: "crystal-knot",
    cull: "back",
    depth: { write: true, compare: "less" },
    set: { frame: cameraFrame(w / h, TIME, 8.5, 2.2, [0, 0, 0], model) },
  });

  return (f, t) =>
    f.pass({ target: t, clear: [0.008, 0.012, 0.026, 1] }, (p) => p.draw(crystal));
}

// ---------- menger ----------
async function buildMenger(gpu, w, h) {
  const cube = cubeMesh();
  const instances = mengerInstances(3);

  const spongeGeometry = geometry(gpu, {
    buffers: [
      {
        attributes: {
          position: { format: "float32x3", location: 0 },
          normal: { format: "float32x3", location: 1 },
        },
        data: cube.vertices,
      },
      {
        attributes: {
          offset: { format: "float32x3", location: 2 },
          scale: { format: "float32", location: 3 },
        },
        data: instances.data,
        stepMode: "instance",
      },
    ],
    indices: cube.indices,
    instanceCount: instances.count,
    topology: "triangle-list",
  });

  const model = mat4.identity();
  mat4.rotateX(model, 0.28, model);
  mat4.rotateY(model, TIME * 0.16, model);

  const sponge = draw(gpu, {
    shader: await wgsl("examples/menger/menger.wgsl"),
    geometry: spongeGeometry,
    label: "menger",
    cull: "back",
    depth: { write: true, compare: "less" },
    set: { frame: cameraFrame(w / h, TIME, 6.4, 0.2, [0, 0, 0], model) },
  });

  return (f, t) =>
    f.pass({ target: t, clear: [0.01, 0.013, 0.03, 1] }, (p) => p.draw(sponge));
}

// ---------- boids ----------
async function buildBoids(gpu, w, h) {
  const COUNT = 4096;
  const DT = 0.016;

  const bufA = storage(gpu, COUNT * 32, "read-write");
  const bufB = storage(gpu, COUNT * 32, "read-write");

  const seed = new Float32Array(COUNT * 8);
  for (let i = 0; i < COUNT; i += 1) {
    const o = i * 8;
    const u = Math.random();
    const v = Math.random();
    const theta = u * 2.0 * Math.PI;
    const phi = Math.acos(2.0 * v - 1.0);
    const r = Math.cbrt(Math.random()) * 18.0;

    const px = r * Math.sin(phi) * Math.cos(theta);
    const py = (r * Math.sin(phi) * Math.sin(theta)) * 0.5;
    const pz = r * Math.cos(phi);

    seed[o + 0] = px;
    seed[o + 1] = py;
    seed[o + 2] = pz;
    seed[o + 3] = Math.random() * Math.PI * 2;

    const speed = 7.0 + Math.random() * 4.0;
    seed[o + 4] = -pz * 0.4 + (Math.random() - 0.5) * 2.0;
    seed[o + 5] = (Math.random() - 0.5) * 1.5;
    seed[o + 6] = px * 0.4 + (Math.random() - 0.5) * 2.0;
    seed[o + 7] = speed;
  }
  bufA.write(seed);
  bufB.write(seed);

  const mesh = birdMesh();
  const birdGeometry = geometry(gpu, {
    buffers: [
      {
        attributes: {
          position: { format: "float32x3", location: 0 },
          normal: { format: "float32x3", location: 1 },
          wingWeight: { format: "float32", location: 2 },
        },
        data: mesh.vertices,
      },
    ],
    indices: mesh.indices,
    instanceCount: COUNT,
    topology: "triangle-list",
  });

  const sim = compute(gpu, await wgsl("examples/boids/simulate.wgsl"), {
    label: "boids-sim",
    set: {
      boidsIn: bufA,
      boidsOut: bufB,
      params: {
        dt: DT,
        time: 0,
        count: COUNT,
        targetWeight: 1.2,
        pointerPos: [0, 0, 0],
        pointerActive: 0,
        maxSpeed: 14.0,
        minSpeed: 4.5,
        sepDist: 1.8,
        alignDist: 4.5,
        cohDist: 7.0,
        boundaryRadius: 30.0,
      },
    },
  });

  // 预热模拟步
  for (let i = 0; i < 200; i += 1) {
    sim.set({
      params: {
        dt: DT,
        time: i * DT,
        count: COUNT,
        targetWeight: 1.2,
        pointerPos: [0, 0, 0],
        pointerActive: 0,
        maxSpeed: 14.0,
        minSpeed: 4.5,
        sepDist: 1.8,
        alignDist: 4.5,
        cohDist: 7.0,
        boundaryRadius: 30.0,
      },
    });
    sim.dispatch(Math.ceil(COUNT / 64));
  }

  const model = mat4.identity();
  const birds = draw(gpu, {
    shader: await wgsl("examples/boids/boids.wgsl"),
    geometry: birdGeometry,
    label: "boids",
    cull: "back",
    depth: { write: true, compare: "less" },
    set: {
      frame: cameraFrame(w / h, TIME, 52, 12, [0, 0, 0], model),
      boids: bufB,
    },
  });

  return (f, t) =>
    f.pass({ target: t, clear: [0.012, 0.018, 0.038, 1] }, (p) => p.draw(birds));
}

// ---------- blackhole ----------
async function buildBlackHole(gpu, w, h) {
  const fx = effect(gpu, await wgsl("examples/blackhole/blackhole.wgsl"), {
    label: "blackhole",
    set: {
      params: { time: TIME, aspect: w / h, mouse: [0.15, -0.08], intensity: 1.1 },
    },
  });
  return (f, t) => f.pass({ target: t }, (p) => p.draw(fx));
}

// ---------- ink ----------
async function buildInk(gpu, w, h) {
  const fx = effect(gpu, await wgsl("examples/ink/ink.wgsl"), {
    label: "chinese-ink",
    set: {
      params: { time: TIME, aspect: w / h, mouse: [0.1, -0.05], intensity: 1.05 },
    },
  });
  return (f, t) => f.pass({ target: t }, (p) => p.draw(fx));
}

const BUILDERS = {
  aurora: buildAurora,
  lorenz: buildLorenz,
  knot: buildKnot,
  menger: buildMenger,
  boids: buildBoids,
  blackhole: buildBlackHole,
  ink: buildInk,
};

const ids = ONLY ? [ONLY] : Object.keys(BUILDERS);
const outDir = resolve(root, "output");
mkdirSync(outDir, { recursive: true });

const gpu = await init();

for (const id of ids) {
  const build = BUILDERS[id];
  if (!build) throw new Error(`未知示例：${id}`);

  const offscreen = target(gpu, {
    size: [WIDTH, HEIGHT],
    format: "rgba8unorm",
    depth: true,
    label: id,
  });

  const renderPass = await build(gpu, WIDTH, HEIGHT);
  frame(gpu, (f) => renderPass(f, offscreen));

  const pixels = await offscreen.read();
  const expected = WIDTH * HEIGHT * 4;
  if (pixels.length !== expected) {
    throw new Error(`${id}: 回读字节数不符，期望 ${expected}，实际 ${pixels.length}`);
  }

  const png = new PNG({ width: WIDTH, height: HEIGHT });
  png.data.set(pixels);

  const outFile = resolve(outDir, `${id}.png`);
  writeFileSync(outFile, PNG.sync.write(png));
  console.log(`已写出 ${outFile}（${WIDTH}x${HEIGHT}，t=${TIME}）`);
}

gpu.dispose();
