import type { Frame, Gpu, Surface, Target } from "vgpu";

// 所有示例共用的一套契约：切换器只负责创建 surface、跑 frameLoop、
// 然后把每一帧交给当前示例。示例自己决定画什么、用几个 pass。

export interface RenderContext {
  readonly width: number;
  readonly height: number;
  readonly time: number;
  readonly target: Surface | Target;
  /** 已经过缓动的指针位置，范围 [-1, 1]，y 向下为正 */
  readonly pointer: { readonly x: number; readonly y: number };
}

export interface ExampleInstance {
  /** 每帧调用。target 由切换器给，浏览器里是 Surface，Node 里是离屏 Target。 */
  render(current: Frame, ctx: RenderContext): void;
  dispose?(): void;
}

export interface ExampleModule {
  readonly id: string;
  readonly title: string;
  readonly subtitle: string;
  create(gpu: Gpu): ExampleInstance;
}
