import { effect } from "vgpu";
import type { Frame, Gpu } from "vgpu";
import type { ExampleInstance, ExampleModule, RenderContext } from "../../lib/example";
import inkShader from "./ink.wgsl";

export const ink: ExampleModule = {
  id: "ink",
  title: "Winter Plum & Snow",
  subtitle: "踏雪寻梅 · 寒梅次第绽放 · 漫天飞雪与暗香题跋",

  create(gpu: Gpu): ExampleInstance {
    const inkEffect = effect(gpu, inkShader, {
      label: "chinese-ink",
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
        inkEffect.set({
          params: {
            time: ctx.time,
            aspect: ctx.width / ctx.height,
            mouse: [ctx.pointer.x, ctx.pointer.y],
            intensity: 1.05 - ctx.pointer.y * 0.15,
          },
        });

        current.pass({ target: ctx.target }, (p) => {
          p.draw(inkEffect);
        });
      },

      dispose(): void {
        gpu.dispose();
      },
    };
  },
};
