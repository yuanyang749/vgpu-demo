// 3D 飞禽实例渲染与光照着色器
// 包含姿态变换、动态振翅骨骼变形与薄膜色散羽毛材质。

import { tonemapAces, linearToSrgb3 } from "@vgpu/wgsl-std/color";

struct Frame {
  viewProjection: mat4x4f,
  model: mat4x4f,
  cameraPos: vec3f,
  time: f32,
}

struct Boid {
  pos: vec3f,
  phase: f32,
  vel: vec3f,
  speed: f32,
}

@group(0) @binding(0) var<uniform> frame: Frame;
@group(0) @binding(1) var<storage, read> boids: array<Boid>;

struct VSOut {
  @builtin(position) clip: vec4f,
  @location(0) worldPos: vec3f,
  @location(1) normal: vec3f,
  @location(2) speed: f32,
  @location(3) wingWeight: f32,
}

@vertex
fn vs_main(
  @builtin(instance_index) instanceIdx: u32,
  @location(0) position: vec3f,
  @location(1) normal: vec3f,
  @location(2) wingWeight: f32,
) -> VSOut {
  let b = boids[instanceIdx];
  let vel = b.vel;
  let speed = max(0.001, length(vel));
  let forward = vel / speed;

  // 构建局部朝向正交基 (F, R, U)
  let worldUp = vec3f(0.0, 1.0, 0.0);
  var right = cross(worldUp, forward);
  if (length(right) < 0.001) {
    right = vec3f(1.0, 0.0, 0.0);
  } else {
    right = normalize(right);
  }
  let up = cross(forward, right);

  // 动态振翅变形：两翼尖端根据当前振翅相位做垂直摆动
  var localPos = position;
  var localNormal = normal;

  let flapAngle = sin(b.phase) * 0.48 * wingWeight;
  let flapCos = cos(flapAngle);
  let flapSin = sin(flapAngle);

  // 翼尖沿 Y/X 轴摆动
  let dy = localPos.x * flapSin * wingWeight;
  localPos.y = localPos.y + dy;
  localNormal.y = localNormal.y + flapSin * wingWeight;
  localNormal = normalize(localNormal);

  // 缩放尺寸
  let scale = 0.35;
  let p = localPos * scale;

  // 局部空间 -> 世界空间坐标变换
  let worldOffset = right * p.x + up * p.y + forward * p.z;
  let worldPos = b.pos + worldOffset;
  let worldNormal = normalize(right * localNormal.x + up * localNormal.y + forward * localNormal.z);

  var out: VSOut;
  out.clip = frame.viewProjection * vec4f(worldPos, 1.0);
  out.worldPos = worldPos;
  out.normal = worldNormal;
  out.speed = speed;
  out.wingWeight = wingWeight;
  return out;
}

@fragment
fn fs_main(in: VSOut) -> @location(0) vec4f {
  let N = normalize(in.normal);
  let V = normalize(frame.cameraPos - in.worldPos);

  // 主光（暖金夕阳）
  let L = normalize(vec3f(0.65, 0.75, 0.2));
  let NdotL = saturate(dot(N, L));

  // 菲涅尔效应 (Fresnel)
  let fresnel = pow(1.0 - saturate(dot(N, V)), 3.5);

  // 速度与朝向相关的幻彩羽毛基底色（青蓝 -> 亮紫 -> 暖金）
  let speedFactor = saturate((in.speed - 6.0) / 14.0);
  let baseColor = mix(
    vec3f(0.08, 0.58, 0.85),
    vec3f(0.72, 0.18, 0.88),
    speedFactor
  );
  let wingTint = mix(baseColor, vec3f(0.12, 0.95, 0.75), in.wingWeight * 0.6);

  // 漫反射与半兰伯特环绕光
  let diffuse = NdotL * 0.8 + 0.2;
  let ambient = mix(vec3f(0.02, 0.04, 0.08), vec3f(0.12, 0.18, 0.28), N.y * 0.5 + 0.5);

  // 高光与虹彩反光
  let H = normalize(L + V);
  let spec = pow(saturate(dot(N, H)), 32.0) * 1.2;
  let iridescent = vec3f(
    sin(fresnel * 3.14 + 0.0) * 0.5 + 0.5,
    sin(fresnel * 3.14 + 2.0) * 0.5 + 0.5,
    sin(fresnel * 3.14 + 4.0) * 0.5 + 0.5
  );

  var color = wingTint * diffuse * ambient * 3.5;
  color = color + vec3f(1.0, 0.92, 0.75) * spec * NdotL;
  color = color + iridescent * fresnel * 0.9;

  // 边缘光晕（发光效果）
  let rim = pow(fresnel, 2.0) * vec3f(0.4, 0.8, 1.0) * 0.5;
  color = color + rim;

  // 距离雾化
  let dist = length(frame.cameraPos - in.worldPos);
  let fog = saturate((dist - 15.0) / 120.0);
  let fogColor = vec3f(0.015, 0.02, 0.045);
  color = mix(color, fogColor, fog * 0.85);

  return vec4f(linearToSrgb3(tonemapAces(color * 1.2)), 1.0);
}
