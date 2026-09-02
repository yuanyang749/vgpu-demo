import { compute, draw as createDraw, geometry, storage } from "vgpu";
import type { Frame, Gpu } from "vgpu";
import type { ExampleInstance, ExampleModule, RenderContext } from "../../lib/example";
import { orbitCamera, still } from "../../lib/view";
import { birdMesh } from "./mesh";
import boidsShader from "./boids.wgsl";
import simulateShader from "./simulate.wgsl";

const COUNT = 4096;
const WORKGROUP = 64;
const DT = 0.016;

export const boids: ExampleModule = {
  id: "boids",
  title: "Boids Flocking",
  subtitle: "群体智能模拟 · 四千实例化飞禽 · 3D 动力学与振翅",

  create(gpu: Gpu): ExampleInstance {
    // 双缓冲 Storage：避免 Compute Shader 读写竞争
    const bufA = storage(gpu, COUNT * 32, "read-write");
    const bufB = storage(gpu, COUNT * 32, "read-write");

    // 初始群落状态播撒：分布在半径 20 的球体内，初速度沿切线环绕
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
      seed[o + 3] = Math.random() * Math.PI * 2; // 初始振翅相位

      // 切向环绕速度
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
          data: mesh.vertices as unknown as ArrayBufferView<ArrayBuffer>,
        },
      ],
      indices: mesh.indices,
      instanceCount: COUNT,
      topology: "triangle-list",
      label: "boid-birds",
    });

    const camera = orbitCamera({
      fov: 44,
      distance: 52,
      height: 12,
      orbitSpeed: 0.08,
      target: [0, 0, 0],
      far: 300,
    });

    // 两个 compute 实例分别绑定 A->B 和 B->A
    const simAtoB = compute(gpu, simulateShader, {
      label: "boids-sim-a-b",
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

    const simBtoA = compute(gpu, simulateShader, {
      label: "boids-sim-b-a",
      set: {
        boidsIn: bufB,
        boidsOut: bufA,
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

    const birdsA = createDraw(gpu, {
      shader: boidsShader,
      geometry: birdGeometry,
      label: "boids-render-a",
      cull: "back",
      depth: { write: true, compare: "less" },
      set: {
        frame: {
          viewProjection: still(),
          model: still(),
          cameraPos: [0, 0, 0],
          time: 0,
        },
        boids: bufA,
      },
    });

    const birdsB = createDraw(gpu, {
      shader: boidsShader,
      geometry: birdGeometry,
      label: "boids-render-b",
      cull: "back",
      depth: { write: true, compare: "less" },
      set: {
        frame: {
          viewProjection: still(),
          model: still(),
          cameraPos: [0, 0, 0],
          time: 0,
        },
        boids: bufB,
      },
    });

    let pingPong = 0;

    return {
      render(current: Frame, ctx: RenderContext): void {
        const pX = ctx.pointer.x * 22;
        const pY = -ctx.pointer.y * 18;
        const pActive = Math.abs(ctx.pointer.x) > 0.01 || Math.abs(ctx.pointer.y) > 0.01 ? 1 : 0;

        const simParams = {
          dt: DT,
          time: ctx.time,
          count: COUNT,
          targetWeight: 1.2,
          pointerPos: [pX, pY, 0] as [number, number, number],
          pointerActive: pActive,
          maxSpeed: 14.0,
          minSpeed: 4.5,
          sepDist: 1.8,
          alignDist: 4.5,
          cohDist: 7.0,
          boundaryRadius: 30.0,
        };

        const frameData = camera.frame(
          ctx.width / ctx.height,
          ctx.time,
          still(),
          ctx.pointer,
        );

        if (pingPong === 0) {
          simAtoB.set({ params: simParams });
          simAtoB.dispatch(Math.ceil(COUNT / WORKGROUP));
          birdsB.set({ frame: frameData });
          current.pass({ target: ctx.target, clear: [0.012, 0.018, 0.038, 1] }, (p) => {
            p.draw(birdsB);
          });
          pingPong = 1;
        } else {
          simBtoA.set({ params: simParams });
          simBtoA.dispatch(Math.ceil(COUNT / WORKGROUP));
          birdsA.set({ frame: frameData });
          current.pass({ target: ctx.target, clear: [0.012, 0.018, 0.038, 1] }, (p) => {
            p.draw(birdsA);
          });
          pingPong = 0;
        }
      },

      dispose(): void {
        gpu.dispose();
      },
    };
  },
};
