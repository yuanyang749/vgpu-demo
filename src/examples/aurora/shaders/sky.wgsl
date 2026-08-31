// 夜空的两个构件：星野与极光帘幕。
// 这两者被主着色器直接调用一次，又被水面倒影用镜像坐标再调用一次。

import { fbmSimplex2d } from "@vgpu/wgsl-std/noise/simplex";
import { hash2 } from "@vgpu/wgsl-std/hash";

// 稀疏星野。每个格子先用哈希决定"这里有没有星"，
// 只有少数格子通过筛选，再按到抖动中心的距离画出一个柔核。
export fn starField(p: vec2f, time: f32, density: f32) -> f32 {
  let scaled = p * density;
  let cell = floor(scaled);
  let rnd = hash2(cell);

  if (rnd.x < 0.88) {
    return 0.0;
  }

  let local = fract(scaled) - 0.5;
  let jitter = (rnd - 0.5) * 0.7;
  let d = length(local - jitter);

  let twinkle = 0.6 + 0.4 * sin(time * 1.6 + rnd.y * 62.8);
  let core = smoothstep(0.2, 0.0, d);

  return core * pow(rnd.y, 2.5) * twinkle * 2.4;
}

// 一层极光帘幕。
// 先用低频 FBM 扭曲采样坐标（域扭曲），让整片帘幕缓慢地横向涌动；
// 再用一层各向异性的高频 FBM 叠出垂直丝状射线——那是极光最像极光的部分。
export fn auroraCurtain(p: vec2f, time: f32, seed: f32) -> f32 {
  let warpX = fbmSimplex2d(p * 1.25 + vec2f(time * 0.05, seed * 7.3), 4, 2.0, 0.5);
  let warpY = fbmSimplex2d(p * 0.8 + vec2f(seed * 3.1, time * 0.032), 3, 2.0, 0.5);

  var q = p;
  q.x = q.x + warpX * 0.8;
  q.y = q.y + warpY * 0.4;

  // y 方向频率更高，让团块被拉成竖向的帘
  let body = fbmSimplex2d(q * vec2f(1.15, 2.6) + vec2f(time * 0.07, 0.0), 5, 2.1, 0.55);
  let mass = saturate(body * 0.5 + 0.55);

  let rays = fbmSimplex2d(vec2f(q.x * 7.5, q.y * 0.32) + vec2f(time * 0.13, seed * 11.0), 3, 2.0, 0.5);
  let filaments = 0.4 + 0.6 * saturate(rays * 0.5 + 0.5);

  return mass * filaments;
}
