// 参数化生成 (p,q) 环面结的三角网格，输出交错的 position + normal。
//
// 用的是 parallel transport frame（把法线沿切线逐步投影），
// 而不是 Frenet frame —— 后者在曲率反转处会突然翻转，管体会扭曲。

type V3 = [number, number, number];

export interface MeshData {
  /** 每个顶点 6 个 float：xyz 位置 + xyz 法线 */
  readonly vertices: Float32Array;
  readonly indices: Uint32Array;
  readonly vertexCount: number;
}

export interface TorusKnotOptions {
  readonly p?: number;
  readonly q?: number;
  readonly radius?: number;
  readonly tube?: number;
  readonly tubularSegments?: number;
  readonly radialSegments?: number;
}

const sub = (a: V3, b: V3): V3 => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
const dot = (a: V3, b: V3): number => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const scale = (a: V3, s: number): V3 => [a[0] * s, a[1] * s, a[2] * s];

const cross = (a: V3, b: V3): V3 => [
  a[1] * b[2] - a[2] * b[1],
  a[2] * b[0] - a[0] * b[2],
  a[0] * b[1] - a[1] * b[0],
];

function normalize(a: V3): V3 {
  const len = Math.hypot(a[0], a[1], a[2]) || 1;
  return [a[0] / len, a[1] / len, a[2] / len];
}

/** 任取一个与 v 垂直的单位向量，作为 frame 的起点 */
function seedNormal(v: V3): V3 {
  const ref: V3 = Math.abs(v[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
  return normalize(cross(v, ref));
}

export function torusKnotMesh(options: TorusKnotOptions = {}): MeshData {
  const {
    p = 3,
    q = 5,
    radius = 2,
    tube = 0.44,
    tubularSegments = 720,
    radialSegments = 44,
  } = options;

  // 中心线：绕主轴 p 圈的同时，在管截面上打 q 个结
  const center: V3[] = [];
  for (let i = 0; i <= tubularSegments; i += 1) {
    const t = (i / tubularSegments) * Math.PI * 2 * p;
    const r = radius + Math.cos((q * t) / p);
    center.push([r * Math.cos(t), Math.sin((q * t) / p) * 1.6, r * Math.sin(t)]);
  }

  // 中心差分求切线
  const tangents: V3[] = [];
  for (let i = 0; i <= tubularSegments; i += 1) {
    const a = center[Math.max(0, i - 1)];
    const b = center[Math.min(tubularSegments, i + 1)];
    tangents.push(normalize(sub(b, a)));
  }

  // 沿曲线推进法线，每步重新投影回垂直于切线的平面
  const normals: V3[] = [];
  let running = seedNormal(tangents[0]);
  for (let i = 0; i <= tubularSegments; i += 1) {
    const t = tangents[i];
    running = normalize(sub(running, scale(t, dot(running, t))));
    normals.push(running);
  }

  const ring = radialSegments + 1;
  const vertexCount = (tubularSegments + 1) * ring;
  const vertices = new Float32Array(vertexCount * 6);

  for (let i = 0; i <= tubularSegments; i += 1) {
    const T = tangents[i];
    const N = normals[i];
    const B = cross(T, N);
    const c = center[i];

    for (let j = 0; j <= radialSegments; j += 1) {
      const v = (j / radialSegments) * Math.PI * 2;
      const cs = Math.cos(v);
      const sn = Math.sin(v);

      // 从管心指向表面的方向，同时也是这一点的法线
      const nx = cs * N[0] + sn * B[0];
      const ny = cs * N[1] + sn * B[1];
      const nz = cs * N[2] + sn * B[2];

      const o = (i * ring + j) * 6;
      vertices[o + 0] = c[0] + nx * tube;
      vertices[o + 1] = c[1] + ny * tube;
      vertices[o + 2] = c[2] + nz * tube;
      vertices[o + 3] = nx;
      vertices[o + 4] = ny;
      vertices[o + 5] = nz;
    }
  }

  const indices = new Uint32Array(tubularSegments * radialSegments * 6);
  let k = 0;
  for (let i = 0; i < tubularSegments; i += 1) {
    for (let j = 0; j < radialSegments; j += 1) {
      const a = i * ring + j;
      const b = a + ring;
      indices[k++] = a;
      indices[k++] = b;
      indices[k++] = a + 1;
      indices[k++] = b;
      indices[k++] = b + 1;
      indices[k++] = a + 1;
    }
  }

  return { vertices, indices, vertexCount };
}
