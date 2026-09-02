import { draw as createDraw, geometry } from "vgpu";
import type { Frame, Gpu } from "vgpu";
import type { ExampleInstance, ExampleModule, RenderContext } from "../../lib/example";
import { orbitCamera, spin, still } from "../../lib/view";
import { torusKnotMesh } from "./mesh";
import knotShader from "./knot.wgsl";

export const knot: ExampleModule = {
  id: "knot",
  title: "Crystal Knot",
  subtitle: "参数化环面结 · 菲涅尔与色散",

  create(gpu: Gpu): ExampleInstance {
    const mesh = torusKnotMesh({ p: 3, q: 5, radius: 2, tube: 0.44 });

    const knotGeometry = geometry(gpu, {
      buffers: [
        {
          attributes: {
            position: { format: "float32x3", location: 0 },
            normal: { format: "float32x3", location: 1 },
          },
          data: mesh.vertices as unknown as ArrayBufferView<ArrayBuffer>,
        },
      ],
      indices: mesh.indices,
      topology: "triangle-list",
      label: "torus-knot",
    });

    const camera = orbitCamera({
      fov: 40,
      distance: 8.5,
      height: 2.2,
      orbitSpeed: 0.22,
    });

    const crystal = createDraw(gpu, {
      shader: knotShader,
      geometry: knotGeometry,
      label: "crystal-knot",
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
        crystal.set({
          frame: camera.frame(
            ctx.width / ctx.height,
            ctx.time,
            spin(ctx.time, 0.3, 0.45),
            ctx.pointer,
          ),
        });

        current.pass({ target: ctx.target, clear: [0.008, 0.012, 0.026, 1] }, (p) => {
          p.draw(crystal);
        });
      },

      dispose(): void {
        gpu.dispose();
      },
    };
  },
};
