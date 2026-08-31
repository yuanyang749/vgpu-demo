import { effect } from "vgpu";
import type { Frame, Gpu } from "vgpu";
import type { ExampleInstance, ExampleModule, RenderContext } from "../../lib/example";
import blackholeShader from "./blackhole.wgsl";

export const blackhole: ExampleModule = {
  id: "blackhole",
  title: "Black Hole",
  subtitle: "广义相对论引力透镜 · 弯曲时空光线追踪 · 相对论多普勒吸积盘",

  create(gpu: Gpu): ExampleInstance {
    const bhEffect = effect(gpu, blackholeShader, {
      label: "blackhole",
      set: {
        params: {
          time: 0,
          aspect: 1,
          mouse: [0, 0],
          intensity: 1.0,
        },
      },
    });

    return {
      render(current: Frame, ctx: RenderContext): void {
        bhEffect.set({
          params: {
            time: ctx.time,
            aspect: ctx.width / ctx.height,
            mouse: [ctx.pointer.x, ctx.pointer.y],
            intensity: 1.1,
          },
        });

        current.pass({ target: ctx.target }, (p) => {
          p.draw(bhEffect);
        });
      },

      dispose(): void {
        gpu.dispose();
      },
    };
  },
};
