// 把 storage buffer 里的粒子画成朝向相机的发光片。
// 顶点阶段直接读 storage，CPU 全程不参与，粒子位置一次都不回读。

struct Frame {
  viewProjection: mat4x4f,
  model: mat4x4f,
  cameraPos: vec3f,
  time: f32,
}

struct Particle {
  pos: vec3f,
  life: f32,
}

@group(0) @binding(0) var<uniform> frame: Frame;
@group(0) @binding(1) var<storage, read> particles: array<Particle>;

// 两个三角形拼一个四边形。长度必须是字面量——
// vgpu 的反射不认命名 const 作为数组长度。
const CORNERS = array<vec2f, 6>(
  vec2f(-1.0, -1.0), vec2f(1.0, -1.0), vec2f(-1.0, 1.0),
  vec2f(-1.0, 1.0), vec2f(1.0, -1.0), vec2f(1.0, 1.0),
);

struct VSOut {
  @builtin(position) clip: vec4f,
  @location(0) local: vec2f,
  @location(1) tint: vec3f,
  @location(2) glow: f32,
}

@vertex
fn vs_main(@builtin(vertex_index) vi: u32, @builtin(instance_index) ii: u32) -> VSOut {
  let p = particles[ii];
  let world = (frame.model * vec4f(p.pos, 1.0)).xyz;

  // 视图空间 billboard：让每个粒子都正对相机
  let forward = normalize(frame.cameraPos - world);
  let right = normalize(cross(vec3f(0.0, 1.0, 0.0), forward));
  let up = cross(forward, right);

  let corner = CORNERS[vi];
  let size = 0.055 + p.life * 0.02;
  let pos = world + right * corner.x * size + up * corner.y * size;

  // 高度决定色相：低处冷青，高处品红
  let phase = saturate(p.pos.y / 46.0 + 0.5);
  let tint = mix(vec3f(0.14, 0.82, 1.0), vec3f(0.98, 0.26, 0.72), phase);

  // 只在临终前淡出，避免整批粒子同步闪烁
  let fade = smoothstep(0.0, 0.9, p.life);

  var out: VSOut;
  out.clip = frame.viewProjection * vec4f(pos, 1.0);
  out.local = corner;
  out.tint = tint;
  // 整体亮度压低一点，避免高密度区域过曝成白块
  out.glow = 0.22 + fade * 0.65;
  return out;
}

@fragment
fn fs_main(in: VSOut) -> @location(0) vec4f {
  let d = length(in.local);
  if (d > 1.0) {
    discard;
  }

  // 柔和光晕 + 一个更紧的高光核，叠加起来才像发光的尘埃
  let halo = exp(-d * d * 3.0);
  let core = pow(1.0 - d, 5.0);
  let intensity = (halo * 0.5 + core * 1.6) * in.glow;

  return vec4f(in.tint * intensity, halo * 0.7);
}
