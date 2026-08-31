// 北极光 —— 一个 vgpu 全屏 effect。
//
// 画面自上而下：星野与银河 → 三层极光帘幕 → 山脊剪影 → 倒映着这一切的水面。
// 天空被抽成一个纯函数 skyColor()，水面只是用镜像坐标再调它一次，
// 所以倒影不需要额外的渲染通道，也永远不会和天空"对不上"。

import { starField, auroraCurtain } from "./shaders/sky.wgsl";
import { ridgedHeight } from "./shaders/terrain.wgsl";
import { fbmSimplex2d } from "@vgpu/wgsl-std/noise/simplex";
import { tonemapAces, linearToSrgb3 } from "@vgpu/wgsl-std/color";

struct Params {
  time: f32,
  aspect: f32,
  mouse: vec2f,
  intensity: f32,
}

@group(0) @binding(0) var<uniform> params: Params;

// 地平线在归一化屏幕坐标里的高度。uv 是 top-origin：0 在顶部，1 在底部。
const HORIZON: f32 = 0.615;

// 天空。h 为归一化高度：0 在天顶，1 在地平线。
fn skyColor(p: vec2f, h: f32, t: f32, parallax: f32) -> vec3f {
  let zenith = vec3f(0.014, 0.024, 0.07);
  let haze = vec3f(0.05, 0.08, 0.125);
  var col = mix(zenith, haze, pow(h, 2.0));

  // 银河：一条斜穿天顶的柔和亮带
  let milky = exp(-pow((p.x * 0.75 + p.y * 0.95 - 0.52) * 3.2, 2.0));
  col = col + vec3f(0.045, 0.05, 0.08) * milky * (1.0 - h * 0.55);

  // 星野。靠近地平线时被大气削弱。
  let star = starField(vec2f(p.x * params.aspect, p.y) + vec2f(parallax, 0.0), t, 220.0);
  col = col + vec3f(0.85, 0.92, 1.0) * star * saturate(1.2 - h * 0.5);

  // ---- 三层极光帘幕 ----
  // 每层有各自的下缘高度、流速与衰减。下缘越低的层越亮越厚，
  // 这样叠出来的纵向层次才对应真实极光里氧的绿在下、氮的紫在上。
  var aurora = vec3f(0.0);

  // 低层：557.7nm 氧线，绿
  let base1 = 0.72 + 0.06 * fbmSimplex2d(vec2f(p.x * 1.8 + parallax * 40.0, t * 0.045), 3, 2.0, 0.5);
  let c1 = auroraCurtain(vec2f(p.x * 1.7 + parallax * 48.0, p.y * 2.2), t, 0.0);
  let env1 = smoothstep(-0.05, 0.05, base1 - h) * exp(-max(0.0, base1 - h) * 3.2);
  aurora = aurora + vec3f(0.18, 1.0, 0.55) * c1 * env1 * 1.55;

  // 中层：青
  let base2 = 0.58 + 0.06 * fbmSimplex2d(vec2f(p.x * 2.3 - parallax * 20.0, t * 0.06 + 5.0), 3, 2.0, 0.5);
  let c2 = auroraCurtain(vec2f(p.x * 2.6 - parallax * 32.0, p.y * 2.9 + 0.4), t * 0.78, 4.7);
  let env2 = smoothstep(-0.06, 0.06, base2 - h) * exp(-max(0.0, base2 - h) * 4.6);
  aurora = aurora + vec3f(0.22, 0.78, 0.98) * c2 * env2 * 1.15;

  // 高层：氮的品红，在更高、更暗的天顶处
  let base3 = 0.36 + 0.08 * fbmSimplex2d(vec2f(p.x * 1.2 + parallax * 60.0, t * 0.03 + 12.0), 3, 2.0, 0.5);
  let c3 = auroraCurtain(vec2f(p.x * 1.1 + parallax * 68.0, p.y * 1.7 - 0.2), t * 1.3, 9.1);
  let env3 = smoothstep(-0.12, 0.12, base3 - h) * exp(-max(0.0, base3 - h) * 4.8);
  aurora = aurora + vec3f(0.75, 0.22, 0.98) * c3 * env3 * 0.8;

  return col + aurora * params.intensity;
}

@fragment
fn fs_main(@location(0) uv: vec2f) -> @location(0) vec4f {
  let t = params.time;
  let parallax = params.mouse.x * 0.05;

  var col: vec3f;

  if (uv.y < HORIZON) {
    // ---- 天空 ----
    let p = vec2f(uv.x + parallax * 0.6, uv.y);
    col = skyColor(p, saturate(uv.y / HORIZON), t, parallax);

    // 山脊剪影。只遮挡，不参与光照，只在棱线上留一道被极光打亮的轮廓。
    let ridge = ridgedHeight((uv.x + parallax * 1.2) * 2.1, 11.3) * 0.135 + 0.008;
    let ridgeY = HORIZON - ridge;
    let mountain = smoothstep(ridgeY + 0.0035, ridgeY - 0.0035, uv.y);
    let rim = smoothstep(0.022, 0.0, abs(uv.y - ridgeY)) * 0.5;
    col = mix(col, col * 0.055 + vec3f(0.05, 0.17, 0.15) * rim, mountain);
  } else {
    // ---- 水面 ----
    let depth = uv.y - HORIZON;
    let mirrored = HORIZON - depth * 0.92;   // 略微压扁，像低角度看过去的水面

    // 波纹：越靠近观察者，波长越长、振幅越大
    let choppiness = saturate(depth * 3.2);
    let ripple = fbmSimplex2d(vec2f(uv.x * 26.0, depth * 90.0 - t * 1.6), 3, 2.0, 0.5);
    let wobble = ripple * 0.014 * (0.25 + choppiness);

    let src = vec2f(uv.x + parallax * 0.6 + wobble, mirrored + wobble * 0.35);
    var reflected = skyColor(src, saturate(mirrored / HORIZON), t, parallax);

    // 山体在水中的倒影：深色，但不能黑死，要保留纹理
    let ridge = ridgedHeight((src.x + parallax * 0.6) * 2.1, 11.3) * 0.135 + 0.008;
    let ridgeY = HORIZON - ridge;
    let mountain = smoothstep(ridgeY + 0.004, ridgeY - 0.004, src.y);
    reflected = mix(reflected, reflected * 0.22, mountain);

    // 水体吸收：远处亮而清晰，近处只轻微压暗；色调略偏青
    col = reflected * mix(1.0, 0.58, choppiness) * vec3f(0.76, 0.94, 1.0);

    // 极光在水面拉出的竖直光柱
    let glint = pow(saturate(1.0 - abs(ripple) * 1.4), 6.0) * saturate(reflected.g * 1.6);
    col = col + vec3f(0.35, 0.95, 0.7) * glint * 0.3 * (1.0 - choppiness);
  }

  // 暗角
  let v = uv - 0.5;
  col = col * (1.0 - dot(v, v) * 0.42);

  // ACES 色调映射输出线性值，收尾交给标准库做 sRGB 编码
  return vec4f(linearToSrgb3(tonemapAces(col * 1.2)), 1.0);
}
