import { effect } from "vgpu";
import type { Frame, Gpu } from "vgpu";
import type { ExampleInstance, ExampleModule, RenderContext } from "../../lib/example";
import auroraShader from "./aurora.wgsl";

export const aurora: ExampleModule = {
  id: "aurora",
  title: "Aurora Borealis",
  subtitle: "三层极光帘幕 · 山脊剪影 · 水面倒影",

  create(gpu: Gpu): ExampleInstance {
    // 第一次 set() 锁定所有权：之后每帧的 set() 原地更新同一块 uniform
    const auroraEffect = effect(gpu, auroraShader, {
      label: "aurora",
      set: { params: { time: 0, aspect: 1, mouse: [0, 0], intensity: 1 } },
    });

    return {
      render(current: Frame, ctx: RenderContext): void {
        auroraEffect.set({
          params: {
            time: ctx.time,
            aspect: ctx.width / ctx.height,
            mouse: [ctx.pointer.x, ctx.pointer.y],
            intensity: 1.15 - ctx.pointer.y * 0.45,
          },
        });

        current.pass({ target: ctx.target }, (p) => {
          p.draw(auroraEffect);
        });
      },
    };
  },
};
