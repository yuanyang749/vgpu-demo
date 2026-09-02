import { compute, draw as createDraw, storage } from "vgpu";
import type { Frame, Gpu } from "vgpu";
import type { ExampleInstance, ExampleModule, RenderContext } from "../../lib/example";
import { orbitCamera, still } from "../../lib/view";
import lorenzShader from "./lorenz.wgsl";
import simulateShader from "./simulate.wgsl";

const COUNT = 30_000;
const WORKGROUP = 64;
/** 吸引子的重心大致在 z=24，相机与粒子都围绕这个点布置 */
const CENTER_Z = 24;
const DT = 0.006;

export const lorenz: ExampleModule = {
  id: "lorenz",
  title: "Lorenz Attractor",
  subtitle: "混沌吸引子 · 三万粒子 · compute 驱动",

  create(gpu: Gpu): ExampleInstance {
    const particles = storage(gpu, COUNT * 16, "read-write");

    // 初始播撒：在吸引子中心附近的一小团，之后由 compute 接管
    const seed = new Float32Array(COUNT * 4);
    for (let i = 0; i < COUNT; i += 1) {
      const o = i * 4;
      seed[o + 0] = (Math.random() * 2 - 1) * 6;
      seed[o + 1] = (Math.random() * 2 - 1) * 6;
      seed[o + 2] = CENTER_Z + (Math.random() * 2 - 1) * 6;
      seed[o + 3] = Math.random() * 6;
    }
    particles.write(seed);

    const camera = orbitCamera({
      fov: 42,
      distance: 78,
      height: 6,
      orbitSpeed: 0.09,
      target: [0, 0, CENTER_Z],
      far: 400,
    });

    const simulate = compute(gpu, simulateShader, {
      label: "lorenz-sim",
      set: { particles, sim: { dt: DT, time: 0, count: COUNT, spread: 7 } },
    });

    const points = createDraw(gpu, {
      shader: lorenzShader,
      label: "lorenz-points",
      vertices: 6,
      instances: COUNT,
      blend: "additive",
      depth: false,
      set: {
        frame: {
          viewProjection: still(),
          model: still(),
          cameraPos: [0, 0, 0],
          time: 0,
        },
        particles,
      },
    });

    return {
      render(current: Frame, ctx: RenderContext): void {
        // 先推进模拟，再画这一帧的状态
        simulate.set({ sim: { dt: DT, time: ctx.time, count: COUNT, spread: 7 } });
        simulate.dispatch(Math.ceil(COUNT / WORKGROUP));

        points.set({
          frame: camera.frame(ctx.width / ctx.height, ctx.time, still(), ctx.pointer),
        });

        current.pass({ target: ctx.target, clear: [0.012, 0.017, 0.04, 1] }, (p) => {
          p.draw(points);
        });
      },

      dispose(): void {
        gpu.dispose();
      },
    };
  },
};
