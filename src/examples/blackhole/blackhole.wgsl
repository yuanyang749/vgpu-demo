// 广义相对论黑洞与相对论吸积盘（Relativistic Black Hole & Accretion Disk）
// 全屏测地线光线弯曲追踪 (Curved Geodesic Raymarching)
// 包含事件视界、光子球、多普勒集束效应 (Doppler Beaming) 与引力红移。

import { simplex3d, fbmSimplex2d } from "@vgpu/wgsl-std/noise/simplex";
import { tonemapAces, linearToSrgb3 } from "@vgpu/wgsl-std/color";
import { hash2 } from "@vgpu/wgsl-std/hash";

struct Params {
  time: f32,
  aspect: f32,
  mouse: vec2f,
  intensity: f32,
}

@group(0) @binding(0) var<uniform> params: Params;

// 施瓦西黑洞参数
const RS: f32 = 1.0;          // 史瓦西半径 (Schwarzschild Radius)
const R_ISCO: f32 = 3.0 * RS; // 最内稳定圆形轨道 (ISCO)
const R_OUT: f32 = 9.5 * RS;  // 吸积盘外边界
const MAX_STEPS: i32 = 52;
const STEP_SIZE: f32 = 0.18;

// 程序化银河深空背景
fn backgroundStars(dir: vec3f) -> vec3f {
  let u = dir.x / (abs(dir.y) + abs(dir.z) + 1.0);
  let v = dir.z / (abs(dir.x) + abs(dir.y) + 1.0);
  let uv = vec2f(u, v) * 80.0;

  let cell = floor(uv);
  let h = hash2(cell);
  var stars = 0.0;
  if (h.x > 0.94) {
    let diff = fract(uv) - vec2f(h.x, h.y);
    let d = length(diff);
    stars = exp(-d * d * 220.0) * (0.4 + 0.6 * h.y);
  }

  // 绚丽星云背景云雾 (轻量 3 阶 FBM)
  let neb1 = fbmSimplex2d(dir.xy * 2.0 + vec2f(0.5, -0.3), 3, 2.0, 0.5);
  let neb2 = fbmSimplex2d(dir.yz * 2.5 + vec2f(-1.2, 0.8), 3, 2.0, 0.5);
  let nebulaColor = mix(
    vec3f(0.015, 0.03, 0.08),
    vec3f(0.12, 0.04, 0.18),
    saturate(neb1 * 0.5 + 0.5)
  ) + vec3f(0.04, 0.09, 0.16) * saturate(neb2 * 0.5 + 0.5);

  return nebulaColor + vec3f(1.0, 0.98, 0.95) * stars * 1.8;
}

// 吸积盘物质密度与等离子体辐射
fn diskDensity(p: vec3f, r: f32) -> f32 {
  if (r < R_ISCO || r > R_OUT) {
    return 0.0;
  }

  // 垂直高斯厚度：越往外越厚（几何厚吸积盘几何外扩）
  let diskHeight = 0.06 + (r - R_ISCO) * 0.025;
  if (abs(p.y) > diskHeight * 2.8) {
    return 0.0;
  }
  let vertFalloff = exp(-0.5 * (p.y * p.y) / (diskHeight * diskHeight));

  // 径向平滑截断
  let radialMask = smoothstep(R_ISCO, R_ISCO + 0.8, r) * (1.0 - smoothstep(R_OUT - 1.2, R_OUT, r));

  // 旋转等离子体湍流丝状结构（随开普勒角速度差异化旋转）
  let omega = 1.6 / (r * sqrt(r)); // 轨道角速度
  let angle = atan2(p.z, p.x) - params.time * omega;
  let noiseCoord = vec3f(
    cos(angle) * r * 1.2,
    p.y * 5.0,
    sin(angle) * r * 1.2
  );
  let turb = simplex3d(noiseCoord + vec3f(0.0, params.time * 0.3, 0.0));
  let turb2 = simplex3d(noiseCoord * 2.2 - vec3f(params.time * 0.5, 0.0, 0.0));

  let density = (turb * 0.5 + 0.5) * 0.7 + (turb2 * 0.5 + 0.5) * 0.3;
  return vertFalloff * radialMask * density;
}

// 相对论多普勒红移与光行差发射光谱
fn diskEmission(p: vec3f, r: f32, rayDir: vec3f, density: f32) -> vec3f {
  // 开普勒切向速度向量 v = (-z, 0, x) / r * v_mag
  let vMag = sqrt(RS / (2.0 * r)); // 轨道速度 beta = v/c
  let tangent = normalize(vec3f(-p.z, 0.0, p.x));

  // 多普勒因子: delta = sqrt(1 - beta^2) / (1 - beta * cosTheta)
  let cosTheta = dot(tangent, -rayDir);
  let gamma = 1.0 / sqrt(max(0.01, 1.0 - vMag * vMag));
  let doppler = 1.0 / (gamma * (1.0 - vMag * cosTheta));

  // 引力红移因子: sqrt(1 - RS / r)
  let gravRedshift = sqrt(max(0.01, 1.0 - RS / r));
  let totalShift = doppler * gravRedshift;

  // 黑体辐射基础色温随半径衰减：内圈极热（白蓝），外圈较冷（金橙 -> 暗红）
  let tempFactor = pow(R_ISCO / r, 0.75) * totalShift;

  var baseColor: vec3f;
  if (tempFactor > 1.3) {
    // 强多普勒蓝移迎面区：炽白与高能电离蓝
    baseColor = mix(vec3f(0.65, 0.85, 1.4), vec3f(1.4, 1.6, 2.0), saturate((tempFactor - 1.3) * 1.2));
  } else if (tempFactor > 0.8) {
    // 中温区：暖金与耀眼琥珀
    baseColor = mix(vec3f(1.4, 0.7, 0.15), vec3f(1.2, 0.95, 0.7), saturate((tempFactor - 0.8) / 0.5));
  } else {
    // 引力红移与后退区：暗红与深绯
    baseColor = mix(vec3f(0.4, 0.05, 0.02), vec3f(1.1, 0.35, 0.08), saturate(tempFactor / 0.8));
  }

  // 相对论多普勒集束强度提升 (I ~ delta^3)
  let beaming = pow(max(0.05, totalShift), 3.2);

  return baseColor * density * beaming * 2.2;
}

@fragment
fn fs_main(@location(0) uv: vec2f) -> @location(0) vec4f {
  let aspectUv = vec2f((uv.x - 0.5) * params.aspect, 0.5 - uv.y) * 2.0;

  // 相机轨迹与鼠标交互
  let mouseRotX = params.mouse.x * 2.5;
  let mouseRotY = clamp(params.mouse.y * 1.2, -0.75, 0.75);

  let camAngle = params.time * 0.12 + mouseRotX;
  let camElev = 0.35 + mouseRotY;
  let camDist = 16.0;

  let ro = vec3f(
    cos(camAngle) * cos(camElev) * camDist,
    sin(camElev) * camDist,
    sin(camAngle) * cos(camElev) * camDist
  );

  let lookAt = vec3f(0.0, 0.0, 0.0);
  let camFwd = normalize(lookAt - ro);
  let camRight = normalize(cross(vec3f(0.0, 1.0, 0.0), camFwd));
  let camUp = cross(camFwd, camRight);

  let fov = 1.35;
  var rd = normalize(camFwd * fov + camRight * aspectUv.x + camUp * aspectUv.y);

  // 测地线光线步进
  var p = ro;
  var diskAccum = vec3f(0.0);
  var transmittance = 1.0;
  var hitHorizon = false;

  for (var i = 0; i < MAX_STEPS; i = i + 1) {
    let r = length(p);

    // 1. 掉入事件视界 (Event Horizon)
    if (r < RS * 1.05) {
      hitHorizon = true;
      break;
    }

    // 2. 飞向无穷远深空
    if (r > 26.0) {
      break;
    }

    // 3. 广义相对论光线偏折（测地线加速度方程 a = - 1.5 * RS * (p x v) x v / r^3）
    // 紧凑步进法：使光线在强引力场附近自然弯曲
    let hVector = cross(p, rd);
    let h2 = dot(hVector, hVector);
    let bendForce = -1.5 * RS * h2 / (r * r * r * r * r);
    let stepLen = max(0.09, min(0.38, r * 0.085));

    rd = normalize(rd + p * bendForce * stepLen);
    p = p + rd * stepLen;

    // 4. 采样吸积盘密度与辐射（仅在吸积盘空间盒内采样 3D 噪声）
    if (r >= R_ISCO && r <= R_OUT && abs(p.y) < 0.32) {
      let dens = diskDensity(p, r);
      if (dens > 0.001) {
        let emit = diskEmission(p, r, rd, dens);
        let stepAbsorption = exp(-dens * stepLen * 3.5);
        diskAccum = diskAccum + emit * transmittance * (1.0 - stepAbsorption);
        transmittance = transmittance * stepAbsorption;
        if (transmittance < 0.01) {
          break;
        }
      }
    }
  }

  // 最终颜色合成：背景星空与黑洞阴影
  var finalColor = diskAccum;
  if (!hitHorizon) {
    let bg = backgroundStars(rd);
    finalColor = finalColor + bg * transmittance;
  }

  // 光子球与极端边缘辉光 (Photon Ring)
  let minR = length(p);
  if (minR > RS && minR < RS * 1.9) {
    let ringGlow = exp(-(minR - 1.5 * RS) * (minR - 1.5 * RS) * 12.0);
    finalColor = finalColor + vec3f(0.95, 0.8, 0.5) * ringGlow * 0.45;
  }

  finalColor = finalColor * params.intensity;

  return vec4f(linearToSrgb3(tonemapAces(finalColor * 1.25)), 1.0);
}
