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

    let overlay: HTMLElement | null = null;
    const chars: HTMLElement[] = [];
    let sealWrapper: HTMLElement | null = null;

    if (typeof document !== "undefined") {
      overlay = document.createElement("div");
      overlay.className = "ink-poem-overlay";
      overlay.setAttribute("aria-hidden", "true");

      // 第一列（右）：遙知不是雪（每字自上而下独立成行）
      const col1 = document.createElement("div");
      col1.className = "ink-poem-col";
      const text1 = "遙知不是雪";
      for (const ch of text1) {
        const span = document.createElement("span");
        span.className = "ink-char";
        span.textContent = ch;
        col1.append(span);
        chars.push(span);
      }

      // 第二列（左）：為有暗香來（每字自上而下） + 底部钤印
      const col2 = document.createElement("div");
      col2.className = "ink-poem-col";
      const text2 = "為有暗香來";
      for (const ch of text2) {
        const span = document.createElement("span");
        span.className = "ink-char";
        span.textContent = ch;
        col2.append(span);
        chars.push(span);
      }

      // 朱砂金石篆刻印章「傲雪」
      sealWrapper = document.createElement("div");
      sealWrapper.className = "ink-seal-wrapper";
      const sealStamp = document.createElement("div");
      sealStamp.className = "ink-seal-stamp";

      const charAo = document.createElement("span");
      charAo.className = "seal-char";
      charAo.textContent = "傲";

      const charXue = document.createElement("span");
      charXue.className = "seal-char";
      charXue.textContent = "雪";

      sealStamp.append(charAo, charXue);
      sealWrapper.append(sealStamp);
      col2.append(sealWrapper);

      overlay.append(col1, col2);
      document.body.append(overlay);
    }

    // 诗文字符与印章出现的时间节点（与 18s 梅花绽放周期深度同步）
    const CHAR_TIMES = [
      1.0, 1.8, 2.6, 3.4, 4.2,  // 遙 知 不 是 雪 (随着第一、二朵花蕾初绽)
      5.2, 6.0, 6.8, 7.6, 8.4,  // 為 有 暗 香 來 (随着中程主干繁花盛开)
    ];
    const SEAL_TIME = 9.4;      // 傲雪印章在盛花期沉稳盖下
    const FADE_OUT_TIME = 16.6; // 周期末尾优雅水墨渐隐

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

        if (overlay) {
          const loopPeriod = 18.0;
          const cycleTime = ((ctx.time % loopPeriod) + loopPeriod) % loopPeriod;
          const isFadeOut = cycleTime >= FADE_OUT_TIME;

          chars.forEach((span, idx) => {
            const isVisible = !isFadeOut && cycleTime >= CHAR_TIMES[idx];
            span.classList.toggle("is-visible", isVisible);
          });

          if (sealWrapper) {
            const isSealVisible = !isFadeOut && cycleTime >= SEAL_TIME;
            sealWrapper.classList.toggle("is-visible", isSealVisible);
          }
        }

        current.pass({ target: ctx.target }, (p) => {
          p.draw(inkEffect);
        });
      },

      dispose(): void {
        if (overlay) {
          overlay.remove();
          overlay = null;
        }
        gpu.dispose();
      },
    };
  },
};
