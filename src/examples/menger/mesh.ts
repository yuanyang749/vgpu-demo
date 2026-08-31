// Menger 海绵的几何：一个单位立方体模板 + 递归挖出来的实例变换表。
//
// 立方体每面单独出顶点，法线是面法线 —— 分形要的就是这种硬朗的块面感。

export interface InstancedMesh {
  readonly vertices: Float32Array;
  readonly indices: Uint32Array;
}

interface Face {
  readonly n: readonly [number, number, number];
  /** 逆时针四个角 */
  readonly c: readonly (readonly [number, number, number])[];
}

const FACES: readonly Face[] = [
  { n: [0, 0, 1], c: [[-0.5, -0.5, 0.5], [0.5, -0.5, 0.5], [0.5, 0.5, 0.5], [-0.5, 0.5, 0.5]] },
  { n: [0, 0, -1], c: [[0.5, -0.5, -0.5], [-0.5, -0.5, -0.5], [-0.5, 0.5, -0.5], [0.5, 0.5, -0.5]] },
  { n: [1, 0, 0], c: [[0.5, -0.5, 0.5], [0.5, -0.5, -0.5], [0.5, 0.5, -0.5], [0.5, 0.5, 0.5]] },
  { n: [-1, 0, 0], c: [[-0.5, -0.5, -0.5], [-0.5, -0.5, 0.5], [-0.5, 0.5, 0.5], [-0.5, 0.5, -0.5]] },
  { n: [0, 1, 0], c: [[-0.5, 0.5, 0.5], [0.5, 0.5, 0.5], [0.5, 0.5, -0.5], [-0.5, 0.5, -0.5]] },
  { n: [0, -1, 0], c: [[-0.5, -0.5, -0.5], [0.5, -0.5, -0.5], [0.5, -0.5, 0.5], [-0.5, -0.5, 0.5]] },
];

/** 单位立方体，24 顶点 / 36 索引 */
export function cubeMesh(): InstancedMesh {
  const vertices = new Float32Array(FACES.length * 4 * 6);
  const indices = new Uint32Array(FACES.length * 6);

  let v = 0;
  let i = 0;
  FACES.forEach((face, f) => {
    for (let k = 0; k < 4; k += 1) {
      vertices[v++] = face.c[k][0];
      vertices[v++] = face.c[k][1];
      vertices[v++] = face.c[k][2];
      vertices[v++] = face.n[0];
      vertices[v++] = face.n[1];
      vertices[v++] = face.n[2];
    }
    const base = f * 4;
    indices[i++] = base;
    indices[i++] = base + 1;
    indices[i++] = base + 2;
    indices[i++] = base;
    indices[i++] = base + 2;
    indices[i++] = base + 3;
  });

  return { vertices, indices };
}

export interface InstanceData {
  /** 每实例 4 个 float：xyz 中心 + 边长 */
  readonly data: Float32Array;
  readonly count: number;
}

/**
 * 递归生成 Menger 海绵。
 * 每一层把一个立方体切成 3×3×3，挖掉 6 个面心与 1 个体心，
 * 也就是丢掉"三个坐标里有两个以上居中"的子块，留下 20 个。
 */
export function mengerInstances(level: number, size = 2): InstanceData {
  const out: number[] = [];

  const recurse = (cx: number, cy: number, cz: number, s: number, depth: number): void => {
    if (depth === 0) {
      out.push(cx, cy, cz, s);
      return;
    }
    const third = s / 3;
    for (let ix = -1; ix <= 1; ix += 1) {
      for (let iy = -1; iy <= 1; iy += 1) {
        for (let iz = -1; iz <= 1; iz += 1) {
          const centered = (ix === 0 ? 1 : 0) + (iy === 0 ? 1 : 0) + (iz === 0 ? 1 : 0);
          if (centered >= 2) continue;
          recurse(cx + ix * third, cy + iy * third, cz + iz * third, third, depth - 1);
        }
      }
    }
  };

  recurse(0, 0, 0, size, level);

  return { data: new Float32Array(out), count: out.length / 4 };
}
