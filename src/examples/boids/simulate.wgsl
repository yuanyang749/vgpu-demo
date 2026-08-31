// 3D 鸟群集群动力学仿真（Boids Flocking Model）
// Compute Shader 执行群体智能规则：分离、对齐、凝聚、目标引导与交互躲避。

struct Boid {
  pos: vec3f,
  phase: f32,
  vel: vec3f,
  speed: f32,
}

struct SimParams {
  dt: f32,
  time: f32,
  count: u32,
  targetWeight: f32,
  pointerPos: vec3f,
  pointerActive: f32,
  maxSpeed: f32,
  minSpeed: f32,
  sepDist: f32,
  alignDist: f32,
  cohDist: f32,
  boundaryRadius: f32,
}

@group(0) @binding(0) var<storage, read> boidsIn: array<Boid>;
@group(0) @binding(1) var<storage, read_write> boidsOut: array<Boid>;
@group(0) @binding(2) var<uniform> params: SimParams;

@compute @workgroup_size(64)
fn cs_main(@builtin(global_invocation_id) gid: vec3u) {
  let index = gid.x;
  if (index >= params.count) {
    return;
  }

  let me = boidsIn[index];
  var pos = me.pos;
  var vel = me.vel;

  var sepForce = vec3f(0.0);
  var alignHeading = vec3f(0.0);
  var cohCenter = vec3f(0.0);

  var sepCount = 0.0;
  var alignCount = 0.0;
  var cohCount = 0.0;

  // 采样邻域个体：对每个 boid 采样步长窗口，保证 O(1) 恒定开销且模拟极为平滑
  let sampleCount = 96u;
  let stride = max(1u, params.count / sampleCount);
  let offset = (index * 7u) % stride;

  for (var i = 0u; i < sampleCount; i = i + 1u) {
    let otherIdx = (i * stride + offset) % params.count;
    if (otherIdx == index) {
      continue;
    }

    let other = boidsIn[otherIdx];
    let diff = pos - other.pos;
    let dist = length(diff);

    if (dist < 0.0001) {
      continue;
    }

    // 1. 分离 (Separation)：反比于距离的强斥力
    if (dist < params.sepDist) {
      sepForce = sepForce + (diff / (dist * dist));
      sepCount = sepCount + 1.0;
    }

    // 2. 对齐 (Alignment)：速度方向匹配
    if (dist < params.alignDist) {
      alignHeading = alignHeading + other.vel;
      alignCount = alignCount + 1.0;
    }

    // 3. 凝聚 (Cohesion)：质心吸引
    if (dist < params.cohDist) {
      cohCenter = cohCenter + other.pos;
      cohCount = cohCount + 1.0;
    }
  }

  var steer = vec3f(0.0);

  if (sepCount > 0.0) {
    steer = steer + (sepForce / sepCount) * 1.85;
  }

  if (alignCount > 0.0) {
    let avgVel = alignHeading / alignCount;
    let steerAlign = avgVel - vel;
    steer = steer + steerAlign * 0.95;
  }

  if (cohCount > 0.0) {
    let center = cohCenter / cohCount;
    let steerCoh = (center - pos) - vel;
    steer = steer + steerCoh * 0.45;
  }

  // 4. 环形空间引导点与引力中心
  let orbitAngle = params.time * 0.22;
  let destPos = vec3f(
    cos(orbitAngle) * 18.0,
    sin(params.time * 0.35) * 6.0,
    sin(orbitAngle) * 18.0
  );
  let targetDir = destPos - pos;
  steer = steer + normalize(targetDir) * params.targetWeight;

  // 5. 交互躲避 (Mouse / Pointer Obstacle Repulsion)
  if (params.pointerActive > 0.1) {
    let pDiff = pos - params.pointerPos;
    let pDist = length(pDiff);
    if (pDist < 16.0 && pDist > 0.01) {
      let repel = (pDiff / pDist) * (16.0 - pDist) * 3.5;
      steer = steer + repel;
    }
  }

  // 6. 球形软边界约束
  let centerDist = length(pos);
  if (centerDist > params.boundaryRadius) {
    let backDir = -pos / centerDist;
    let penetration = centerDist - params.boundaryRadius;
    steer = steer + backDir * penetration * 1.5;
  }

  // 积分推进速度与位置
  vel = vel + steer * params.dt;

  let speed = length(vel);
  let clampedSpeed = clamp(speed, params.minSpeed, params.maxSpeed);
  if (speed > 0.0001) {
    vel = (vel / speed) * clampedSpeed;
  } else {
    vel = vec3f(0.0, 0.0, params.minSpeed);
  }

  pos = pos + vel * params.dt;

  // 振翅相位：飞行速度越快振翅频率越高
  let newPhase = me.phase + clampedSpeed * params.dt * 6.5;

  var out: Boid;
  out.pos = pos;
  out.phase = fract(newPhase / 6.2831853) * 6.2831853;
  out.vel = vel;
  out.speed = clampedSpeed;

  boidsOut[index] = out;
}
