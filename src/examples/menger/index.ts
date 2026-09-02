import { draw as createDraw, geometry } from "vgpu";
import type { Frame, Gpu } from "vgpu";
import type { ExampleInstance, ExampleModule, RenderContext } from "../../lib/example";
import { orbitCamera, spin, still } from "../../lib/view";
import { cubeMesh, mengerInstances } from "./mesh";
import mengerShader from "./menger.wgsl";

/** 3 层 = 20³ 个立方体。再深一层到 16 万，示例就没必要了。 */
const LEVEL = 3;

export const menger: ExampleModule = {
  id: "menger",
  title: "Menger Sponge",
  subtitle: "分形海绵 · 八千个实例化立方体",

  create(gpu: Gpu): ExampleInstance {
    const cube = cubeMesh();
    const instances = mengerInstances(LEVEL);

    const spongeGeometry = geometry(gpu, {
      buffers: [
        {
          attributes: {
            position: { format: "float32x3", location: 0 },
            normal: { format: "float32x3", location: 1 },
          },
          data: cube.vertices as unknown as ArrayBufferView<ArrayBuffer>,
        },
        {
          // 每实例一个中心点与边长，步长标记为 instance
          attributes: {
            offset: { format: "float32x3", location: 2 },
            scale: { format: "float32", location: 3 },
          },
          data: instances.data as unknown as ArrayBufferView<ArrayBuffer>,
          stepMode: "instance",
        },
      ],
      indices: cube.indices,
      instanceCount: instances.count,
      topology: "triangle-list",
      label: "menger-sponge",
    });

    const camera = orbitCamera({
      fov: 38,
      distance: 6.4,
      height: 0.2,
      orbitSpeed: 0.18,
    });

    const sponge = createDraw(gpu, {
      shader: mengerShader,
      geometry: spongeGeometry,
      label: "menger",
      cull: "back",
      depth: { write: true, compare: "less" },
      set: {
        frame: {
          viewProjection: still(),
          model: still(),
          cameraPos: [0, 0, 0],
          time: 0,
        },
      },
    });

    return {
      render(current: Frame, ctx: RenderContext): void {
        sponge.set({
          frame: camera.frame(
            ctx.width / ctx.height,
            ctx.time,
            spin(ctx.time, 0.16, 0.28),
            ctx.pointer,
          ),
        });

        current.pass({ target: ctx.target, clear: [0.01, 0.013, 0.03, 1] }, (p) => {
          p.draw(sponge);
        });
      },

      dispose(): void {
        gpu.dispose();
      },
    };
  },
};
