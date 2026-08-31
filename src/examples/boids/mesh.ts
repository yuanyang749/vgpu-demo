// 3D 飞禽网格（带机身、双翼、尾羽）
// 顶点包含 position (xyz) 与 normal (xyz) 以及 wingWeight (w)，用于在顶点着色器中做动态振翅变形。

export interface BirdMeshData {
  readonly vertices: Float32Array;
  readonly indices: Uint32Array;
}

export function birdMesh(): BirdMeshData {
  // 关键控制点：
  // 0: 鸟喙 (0, 0, 1.2)
  // 1: 脊背最高点 (0, 0.22, 0.3)
  // 2: 腹部最低点 (0, -0.18, 0.3)
  // 3: 左翼尖 (-1.5, 0.05, -0.1)
  // 4: 右翼尖 (1.5, 0.05, -0.1)
  // 5: 左翼根 (-0.25, 0.05, 0.1)
  // 6: 右翼根 (0.25, 0.05, 0.1)
  // 7: 尾根 (0, 0.02, -0.8)
  // 8: 左尾梢 (-0.35, 0.0, -1.3)
  // 9: 右尾梢 (0.35, 0.0, -1.3)

  // 每个面 3 个顶点，独立法线以获得清脆的低多边形（Low-Poly）硬表面折射感
  type V3 = [number, number, number];
  interface Tri {
    a: V3;
    b: V3;
    c: V3;
    wingA: number;
    wingB: number;
    wingC: number;
  }

  const pBeak: V3 = [0, 0, 1.3];
  const pBack: V3 = [0, 0.22, 0.2];
  const pBelly: V3 = [0, -0.2, 0.2];
  const pWingL: V3 = [-1.6, 0.06, -0.15];
  const pWingR: V3 = [1.6, 0.06, -0.15];
  const pWingRootL: V3 = [-0.22, 0.06, 0.1];
  const pWingRootR: V3 = [0.22, 0.06, 0.1];
  const pWingBackL: V3 = [-0.3, 0.04, -0.45];
  const pWingBackR: V3 = [0.3, 0.04, -0.45];
  const pTailRoot: V3 = [0, 0.03, -0.7];
  const pTailL: V3 = [-0.36, 0.06, -1.25];
  const pTailR: V3 = [0.36, 0.06, -1.25];

  const triangles: Tri[] = [
    // 头部上侧
    { a: pBeak, b: pWingRootL, c: pBack, wingA: 0, wingB: 0.1, wingC: 0 },
    { a: pBeak, b: pBack, c: pWingRootR, wingA: 0, wingB: 0, wingC: 0.1 },
    // 头部下侧
    { a: pBeak, b: pBelly, c: pWingRootL, wingA: 0, wingB: 0, wingC: 0.1 },
    { a: pBeak, b: pWingRootR, c: pBelly, wingA: 0, wingB: 0.1, wingC: 0 },
    // 躯干上侧
    { a: pBack, b: pWingBackL, c: pTailRoot, wingA: 0, wingB: 0.15, wingC: 0 },
    { a: pBack, b: pTailRoot, c: pWingBackR, wingA: 0, wingB: 0, wingC: 0.15 },
    // 躯干下侧
    { a: pBelly, b: pTailRoot, c: pWingBackL, wingA: 0, wingB: 0, wingC: 0.15 },
    { a: pBelly, b: pWingBackR, c: pTailRoot, wingA: 0, wingB: 0.15, wingC: 0 },
    // 左翼正面
    { a: pWingRootL, b: pWingL, c: pWingBackL, wingA: 0.1, wingB: 1.0, wingC: 0.2 },
    // 左翼反面
    { a: pWingRootL, b: pWingBackL, c: pWingL, wingA: 0.1, wingB: 0.2, wingC: 1.0 },
    // 右翼正面
    { a: pWingRootR, b: pWingBackR, c: pWingR, wingA: 0.1, wingB: 0.2, wingC: 1.0 },
    // 右翼反面
    { a: pWingRootR, b: pWingR, c: pWingBackR, wingA: 0.1, wingB: 1.0, wingC: 0.2 },
    // 尾翼
    { a: pTailRoot, b: pTailL, c: pTailR, wingA: 0, wingB: 0.35, wingC: 0.35 },
    { a: pTailRoot, b: pTailR, c: pTailL, wingA: 0, wingB: 0.35, wingC: 0.35 },
  ];

  const sub = (a: V3, b: V3): V3 => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
  const cross = (a: V3, b: V3): V3 => [
    a[1] * b[2] - a[2] * b[1],
    a[2] * b[0] - a[0] * b[2],
    a[0] * b[1] - a[1] * b[0],
  ];
  const normalize = (a: V3): V3 => {
    const l = Math.hypot(a[0], a[1], a[2]) || 1;
    return [a[0] / l, a[1] / l, a[2] / l];
  };

  const vertexCount = triangles.length * 3;
  // position (3) + normal (3) + wingWeight (1) = 7 floats
  const vertices = new Float32Array(vertexCount * 7);
  const indices = new Uint32Array(vertexCount);

  let v = 0;
  let idx = 0;

  triangles.forEach((t) => {
    const n = normalize(cross(sub(t.b, t.a), sub(t.c, t.a)));
    const pts = [t.a, t.b, t.c];
    const ws = [t.wingA, t.wingB, t.wingC];

    for (let k = 0; k < 3; k += 1) {
      const p = pts[k];
      const w = ws[k];
      vertices[v++] = p[0];
      vertices[v++] = p[1];
      vertices[v++] = p[2];
      vertices[v++] = n[0];
      vertices[v++] = n[1];
      vertices[v++] = n[2];
      vertices[v++] = w;
      indices[idx] = idx;
      idx += 1;
    }
  });

  return { vertices, indices };
}
