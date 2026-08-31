// 水晶质感的环面结。
//
// 没有用真实的多 pass 折射，而是让 RGB 三通道各按略微不同的折射率
// 去采样同一个程序化环境 —— 通道之间的那点错位，就是边缘的彩虹色散。

import { tonemapAces, linearToSrgb3 } from "@vgpu/wgsl-std/color";

struct Frame {
  viewProjection: mat4x4f,
  model: mat4x4f,
  cameraPos: vec3f,
  time: f32,
}

@group(0) @binding(0) var<uniform> frame: Frame;

struct VSOut {
  @builtin(position) clip: vec4f,
  @location(0) worldPos: vec3f,
  @location(1) normal: vec3f,
}

// 程序化环境：一个冷色天穹 + 三盏虚拟灯。没有贴图，也就没有资源依赖。
fn environment(dir: vec3f) -> vec3f {
  let h = dir.y * 0.5 + 0.5;
  let sky = mix(vec3f(0.015, 0.022, 0.05), vec3f(0.09, 0.13, 0.24), h);
  let bounce = vec3f(0.05, 0.035, 0.03) * (1.0 - h);

  let key = pow(saturate(dot(dir, normalize(vec3f(0.55, 0.75, 0.4)))), 22.0);
  let fill = pow(saturate(dot(dir, normalize(vec3f(-0.7, 0.18, -0.5)))), 10.0);
  let rim = pow(saturate(dot(dir, normalize(vec3f(0.15, -0.45, 0.88)))), 7.0);

  return sky + bounce
    + vec3f(1.0, 0.95, 0.86) * key * 2.6
    + vec3f(0.32, 0.58, 1.0) * fill * 0.85
    + vec3f(1.0, 0.34, 0.68) * rim * 0.55;
}

@vertex
fn vs_main(@location(0) position: vec3f, @location(1) normal: vec3f) -> VSOut {
  let world = frame.model * vec4f(position, 1.0);

  var out: VSOut;
  out.clip = frame.viewProjection * world;
  out.worldPos = world.xyz;
  // model 这里只有旋转，没有非均匀缩放，直接变换法线即可
  out.normal = normalize((frame.model * vec4f(normal, 0.0)).xyz);
  return out;
}

@fragment
fn fs_main(in: VSOut) -> @location(0) vec4f {
  let N = normalize(in.normal);
  let V = normalize(frame.cameraPos - in.worldPos);

  // 色散：红绿蓝各走一条略微不同的折射路径
  let refractedR = refract(-V, N, 1.0 / 1.42);
  let refractedG = refract(-V, N, 1.0 / 1.45);
  let refractedB = refract(-V, N, 1.0 / 1.49);
  let dispersed = vec3f(
    environment(refractedR).r,
    environment(refractedG).g,
    environment(refractedB).b,
  );

  let R = reflect(-V, N);
  let reflected = environment(R);

  // Schlick 近似。掠射角几乎全反射，正对时只剩 4%。
  let f = pow(1.0 - saturate(dot(N, V)), 5.0);
  let fresnel = mix(0.04, 1.0, f);

  var col = mix(dispersed * 0.92, reflected, fresnel);

  // 一盏硬高光，给晶体一点"脆"的质感
  let L = normalize(vec3f(0.55, 0.75, 0.4));
  let H = normalize(L + V);
  col = col + vec3f(1.0, 0.97, 0.9) * pow(saturate(dot(N, H)), 200.0) * 1.6;

  // 轮廓上的冷色辉光，让形体从暗背景里浮出来
  col = col + vec3f(0.28, 0.55, 1.0) * pow(f, 2.2) * 0.35;

  // 一点点随时间游走的彩虹，避免静止画面太"死"
  let shimmer = 0.5 + 0.5 * sin(frame.time * 0.6 + in.worldPos.y * 2.5);
  col = col * (0.94 + 0.06 * shimmer);

  return vec4f(linearToSrgb3(tonemapAces(col * 1.15)), 1.0);
}
