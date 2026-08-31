// Lorenz 系统的积分。每个粒子独立演化，跑不动了就在吸引子中心附近重生。

struct Particle {
  pos: vec3f,
  life: f32,
}

struct Sim {
  dt: f32,
  time: f32,
  count: u32,
  spread: f32,
}

@group(0) @binding(0) var<storage, read_write> particles: array<Particle>;
@group(0) @binding(1) var<uniform> sim: Sim;

// 经典参数；ρ=28 是那个著名的双叶蝴蝶开始成形的取值
const SIGMA: f32 = 10.0;
const RHO: f32 = 28.0;
const BETA: f32 = 2.6666667;

fn lorenz(p: vec3f) -> vec3f {
  return vec3f(
    SIGMA * (p.y - p.x),
    p.x * (RHO - p.z) - p.y,
    p.x * p.y - BETA * p.z,
  );
}

// 整数哈希 → [0,1)。PCG 变体，避免 sin() 带来的驱动差异。
fn rand3(seed: u32) -> vec3f {
  var h = seed * 747796405u + 2891336453u;
  h = ((h >> ((h >> 28u) + 4u)) ^ h) * 277803737u;
  h = (h >> 22u) ^ h;
  return vec3f(
    f32(h & 0xffffu) / 65535.0,
    f32((h >> 8u) & 0xffffu) / 65535.0,
    f32((h >> 16u) & 0xffffu) / 65535.0,
  );
}

fn respawn(index: u32, salt: u32) -> vec3f {
  // WGSL 要求 '*' 与 '^' 混用时显式加括号，否则 naga 直接报错
  let hashed = (index * 2654435761u) ^ (salt * 40503u);
  let r = rand3(hashed) * 2.0 - 1.0;
  return vec3f(0.0, 0.0, 24.0) + r * sim.spread;
}

@compute @workgroup_size(64)
fn cs_main(@builtin(global_invocation_id) gid: vec3u) {
  let i = gid.x;
  if (i >= sim.count) {
    return;
  }

  var p = particles[i];

  // 中点法（RK2）。Lorenz 在显式欧拉下会明显失真，
  // 两步多花一次求值，换来的轨迹形状是对的。
  let k1 = lorenz(p.pos);
  let mid = p.pos + k1 * (sim.dt * 0.5);
  let k2 = lorenz(mid);
  p.pos = p.pos + k2 * sim.dt;
  p.life = p.life - sim.dt;

  // 生命耗尽或数值发散则重生。时间步也要跟着换，
  // 否则同一批粒子会永远同步闪灭。
  let salt = u32(sim.time * 60.0) + i;
  if (p.life <= 0.0 || length(p.pos) > 140.0) {
    p.pos = respawn(i, salt);
    p.life = 2.5 + rand3(salt).x * 3.5;
  }

  particles[i] = p;
}
