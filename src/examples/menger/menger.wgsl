// Menger 海绵的高级分形着色：深邃几何空腔 AO、三向多轴色散、微倒角金石高光与量子脉冲核心。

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
  @location(2) objPos: vec3f,
  @location(3) localPos: vec3f,
  @location(4) rawNormal: vec3f,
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

  var out: VSOut;
  out.clip = frame.viewProjection * world;
  out.worldPos = world.xyz;
  out.normal = normalize((frame.model * vec4f(normal, 0.0)).xyz);
  out.objPos = local;
  out.localPos = position;
  out.rawNormal = normal;
  return out;
}

@fragment
fn fs_main(in: VSOut) -> @location(0) vec4f {
  let N = normalize(in.normal);
  let V = normalize(frame.cameraPos - in.worldPos);
  let obj = in.objPos;
  let absObj = abs(obj);

  // 1. 深度空腔环境遮蔽（Cavity Ambient Occlusion）
  // 外部边界明亮，深入隧道内部越深则受遮蔽越明显，形成深邃的几何体积感
  let outerBound = max(absObj.x, max(absObj.y, absObj.z));
  let coreDist = length(obj);
  let depthFade = saturate(pow(outerBound * 0.96, 2.2));
  let ao = mix(0.06, 1.0, depthFade);

  // 2. 三向正交法线色彩分层（Tri-Axial Chromatic Faceting）
  // X 面：电光冷钛青；Y 面：赛博霓虹紫；Z 面：深邃皇家钴蓝
  let absNorm = abs(in.rawNormal);
  let colorX = vec3f(0.06, 0.78, 0.95);  // 电光青
  let colorY = vec3f(0.82, 0.16, 0.90);  // 霓虹紫
  let colorZ = vec3f(0.22, 0.48, 1.00);  // 钴蓝
  let baseTint = colorX * absNorm.x + colorY * absNorm.y + colorZ * absNorm.z;

  // 3. 多光源硬朗布光（主光 + 辅助冷光）
  let L1 = normalize(vec3f(0.75, 0.85, 0.55));
  let diff1 = max(0.0, dot(N, L1));
  let L2 = normalize(vec3f(-0.7, -0.3, -0.6));
  let diff2 = max(0.0, dot(N, L2)) * 0.28;
  let lit = diff1 * 0.88 + diff2 + 0.05;

  // 4. 镜面高光 (Sharp Specular Highlight)
  let H = normalize(L1 + V);
  let spec = pow(max(0.0, dot(N, H)), 48.0) * 0.85;

  // 5. 微倒角晶体边缘亮线 (Sub-Cube Bevel Edge Wire)
  let localUvw = abs(in.localPos);
  let edgeDist = max(localUvw.x, max(localUvw.y, localUvw.z));
  let bevel = smoothstep(0.44, 0.495, edgeDist);
  let edgeColor = mix(vec3f(0.6, 0.9, 1.0), vec3f(1.0, 1.0, 1.0), bevel);

  // 6. 菲涅尔边缘掠射辉光 (Fresnel Rim)
  let fresnel = pow(1.0 - max(0.0, dot(N, V)), 4.0);
  let rimColor = mix(vec3f(0.2, 0.6, 1.0), vec3f(0.9, 0.4, 1.0), absNorm.y);

  // 7. 核心量子能量脉冲 (Pulsing Energy Core)
  let pulse = sin(frame.time * 2.2 - coreDist * 6.0) * 0.5 + 0.5;
  let coreGlow = vec3f(1.0, 0.42, 0.12) * pow(1.0 - saturate(coreDist * 0.75), 3.5) * (0.8 + 0.5 * pulse);

  // 颜色合成
  var col = baseTint * lit * ao;
  col = col + coreGlow;
  col = col + vec3f(1.0, 0.98, 0.94) * spec * (ao * 0.75 + 0.25);
  col = col + edgeColor * bevel * 0.75 * (ao * 0.5 + 0.5);
  col = col + rimColor * fresnel * 0.45 * ao;

  return vec4f(linearToSrgb3(tonemapAces(col * 1.35)), 1.0);
}
