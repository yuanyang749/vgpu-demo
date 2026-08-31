// Menger 海绵的着色：硬朗的块面 + 一盏主光 + 一个廉价的遮蔽近似。
//
// 真 AO 要额外的通道，这里用一个更省的办法：越靠近结构中心的方块，
// 被邻居挡住的概率越高，就按到中心的距离压暗。分形的自相似性让这个
// 近似看着出奇地合理。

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
  @location(2) tint: vec3f,
  @location(3) shade: f32,
}

@vertex
fn vs_main(
  @location(0) position: vec3f,
  @location(1) normal: vec3f,
  @location(2) offset: vec3f,
  @location(3) scale: f32,
) -> VSOut {
  let local = position * scale + offset;
  let world = frame.model * vec4f(local, 1.0);

  // 立方的层级：越深处的方块尺寸越小，用它做色调与压暗的依据
  let depth01 = saturate(1.0 - log2(2.0 / scale) / 4.0);

  var out: VSOut;
  out.clip = frame.viewProjection * world;
  out.worldPos = world.xyz;
  out.normal = normalize((frame.model * vec4f(normal, 0.0)).xyz);

  // 由内而外：饱和的紫 → 青
  out.tint = mix(vec3f(0.62, 0.18, 0.78), vec3f(0.1, 0.82, 0.9), depth01);

  // 越靠中心越暗 —— 廉价 AO。指数曲线让中心更黑，压出深度感
  out.shade = mix(0.08, 1.0, pow(saturate(length(offset) * 1.2), 0.45));
  return out;
}

@fragment
fn fs_main(in: VSOut) -> @location(0) vec4f {
  let N = normalize(in.normal);
  let V = normalize(frame.cameraPos - in.worldPos);

  // 光从侧上方、相机对面打过来，镂空内部的投影就朝向镜头，结构才出得来
  let L = normalize(vec3f(-0.75, 0.55, 0.5));
  let diffuse = saturate(dot(N, L));

  // 硬 Lambert 做主光，半兰伯特只补一点点背光
  let wrapped = pow(diffuse * 0.5 + 0.5, 1.2);
  let lit = diffuse * 0.95 + wrapped * 0.25;

  // 天空环境 + 地面暖反弹
  let skyAmbient = mix(vec3f(0.04, 0.06, 0.12), vec3f(0.18, 0.26, 0.42), N.y * 0.5 + 0.5);
  let bounce = vec3f(0.08, 0.055, 0.045) * saturate(-N.y) * 0.8;

  let H = normalize(L + V);
  let spec = pow(saturate(dot(N, H)), 40.0) * 0.55;

  let fresnel = pow(1.0 - saturate(dot(N, V)), 4.0);

  var col = in.tint * (lit + 0.12) * in.shade;
  col = col + skyAmbient * in.shade;
  col = col + bounce;
  col = col + vec3f(1.0, 0.96, 0.9) * spec;
  col = col + vec3f(0.25, 0.48, 1.0) * fresnel * 0.3;

  return vec4f(linearToSrgb3(tonemapAces(col * 1.25)), 1.0);
}
