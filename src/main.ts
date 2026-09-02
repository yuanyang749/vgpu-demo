import { effect, frame, init, sampler, surface, target } from "vgpu";
import type { Effect, Gpu, Surface, Target } from "vgpu";
import copyShader from "./lib/copy.wgsl";
import type { ExampleInstance, ExampleModule } from "./lib/example";
import { aurora } from "./examples/aurora/index";
import { lorenz } from "./examples/lorenz/index";
import { knot } from "./examples/knot/index";
import { menger } from "./examples/menger/index";
import { boids } from "./examples/boids/index";
import { blackhole } from "./examples/blackhole/index";
import { ink } from "./examples/ink/index";
import { initPickerGl } from "./lib/picker-gl";

const MODULES: readonly ExampleModule[] = [
  ink,
  boids,
  aurora,
  lorenz,
  knot,
  menger,
  blackhole,
];

const canvas = document.querySelector<HTMLCanvasElement>("#stage")!;
const picker = document.querySelector<HTMLElement>("#picker")!;
const statusBox = document.querySelector<HTMLElement>("#status")!;

// ---------- 指针：事件只写目标值，每帧缓动过去 ----------
const pointer = { x: 0, y: 0 };
const eased = { x: 0, y: 0 };
let lastPointerAt = 0;

canvas.addEventListener(
  "pointermove",
  (event) => {
    const rect = canvas.getBoundingClientRect();
    pointer.x = ((event.clientX - rect.left) / rect.width) * 2 - 1;
    pointer.y = ((event.clientY - rect.top) / rect.height) * 2 - 1;
    lastPointerAt = performance.now();
  },
  { passive: true },
);

// ---------- 当前场景 ----------
interface Scene {
  readonly gpu: Gpu;
  readonly canvasSurface: Surface;
  readonly sceneTarget: Target;
  readonly blit: Effect;
  readonly instance: ExampleInstance;
}

let scene: Scene | null = null;
let raf = 0;
const startedAt = performance.now();

function pixelSize(): [number, number] {
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  return [
    Math.max(1, Math.round(canvas.clientWidth * dpr)),
    Math.max(1, Math.round(canvas.clientHeight * dpr)),
  ];
}

function showStatus(title: string, body: string): void {
  statusBox.replaceChildren();
  const h = document.createElement("strong");
  h.textContent = title;
  const p = document.createElement("span");
  p.textContent = body;
  statusBox.append(h, p);
  statusBox.hidden = false;
}

function yieldToPaint(): Promise<void> {
  return new Promise((resolve) => {
    requestAnimationFrame(() => {
      setTimeout(resolve, 0);
    });
  });
}

function stop(): void {
  cancelAnimationFrame(raf);
  raf = 0;
  if (scene) {
    // 整个 device 一起释放，切换示例不会残留 GPU 资源
    scene.instance.dispose?.();
    scene.gpu.dispose();
    scene = null;
  }
}

function loop(): void {
  raf = requestAnimationFrame(loop);
  const s = scene;
  if (!s) return;

  const now = performance.now();
  const time = (now - startedAt) / 1000;

  // 停手一会儿就交还给自动漂移，画面不会僵在正中
  const idle = now - lastPointerAt > 4000;
  const wantX = idle ? Math.sin(time * 0.11) * 0.4 : pointer.x;
  const wantY = idle ? 0 : pointer.y;
  eased.x += (wantX - eased.x) * 0.045;
  eased.y += (wantY - eased.y) * 0.045;

  const [w, h] = pixelSize();
  if (s.sceneTarget.size[0] !== w || s.sceneTarget.size[1] !== h) {
    s.sceneTarget.resize([w, h]);
    // resize 换掉了附件，blit 的纹理要重新绑
    s.blit.set({ src: s.sceneTarget.color, samp: sampler(s.gpu) });
  }

  frame(s.gpu, (f) => {
    s.instance.render(f, {
      width: w,
      height: h,
      time,
      target: s.sceneTarget,
      pointer: eased,
    });
    f.pass(s.canvasSurface, s.blit);
  });
}

let activeIndex = -1;

// ---------- 选择器与 WebGL 导航栏 ----------
const pickerTrack = document.createElement("div");
pickerTrack.className = "picker-track";
picker.append(pickerTrack);

MODULES.forEach((module, index) => {
  const btn = document.createElement("button");
  btn.type = "button";
  btn.textContent = module.title;
  btn.addEventListener("click", () => {
    void load(index);
  });
  pickerTrack.append(btn);
});

const pickerGl = initPickerGl(picker);

async function load(index: number): Promise<void> {
  if (index === activeIndex && scene) return;
  const module = MODULES[index];
  if (!module) return;

  stop();
  activeIndex = index;
  picker.querySelectorAll("button").forEach((btn, i) => {
    btn.classList.toggle("is-active", i === index);
  });
  const activeBtn = picker.querySelectorAll("button")[index];
  if (activeBtn instanceof HTMLElement) {
    const track = activeBtn.parentElement;
    if (track) {
      const left = activeBtn.offsetLeft - (track.clientWidth - activeBtn.offsetWidth) / 2;
      const max = Math.max(0, track.scrollWidth - track.clientWidth);
      const next = Math.max(0, Math.min(max, left));
      // 两端项居中会把轨道弹到边界，WebGL 滑块每帧追滚动位置就会抖
      if (Math.abs(track.scrollLeft - next) > 2) {
        track.scrollTo({ left: next, behavior: "smooth" });
      }
    }
  }
  pickerGl.setActive(index);

  const heading = document.querySelector<HTMLElement>("#title")!;
  const sub = document.querySelector<HTMLElement>("#subtitle")!;
  heading.textContent = module.title;
  sub.textContent = module.subtitle;
  document.body.classList.toggle("is-light-theme", module.id === "ink");

  // 先让滑块和主题样式画完一帧，再编译新场景管线
  await yieldToPaint();

  if (!navigator.gpu) {
    showStatus(
      "这个浏览器没有 WebGPU",
      "请用较新版本的 Chrome、Edge 或 Safari 打开。WebGPU 在 Firefox 中默认仍不可用。",
    );
    return;
  }

  try {
    const gpu = await init();
    const canvasSurface = surface(gpu, canvas, { dpr: [1, 2] });
    const [w, h] = pixelSize();

    // surface() 不提供深度附件，真 3D 几何必须先画在离屏 target 上，
    // 再整块贴回 canvas。顺带按设备像素比渲染，等效于超采样抗锯齿。
    const sceneTarget = target(gpu, {
      size: [w, h],
      format: "rgba8unorm",
      depth: true,
      label: "scene",
    });

    const blit = effect(gpu, copyShader, {
      label: "blit",
      set: { src: sceneTarget.color, samp: sampler(gpu) },
    });

    scene = { gpu, canvasSurface, sceneTarget, blit, instance: module.create(gpu) };
    statusBox.hidden = true;
    loop();
  } catch (error) {
    showStatus("初始化失败", error instanceof Error ? error.message : String(error));
    console.error(error);
  }
}

void load(0);
