import { mat4 } from "wgpu-matrix";

// 三个立体示例共用的一套矩阵约定。
//
// WGSL 侧的 uniform 布局固定为：
//   struct Frame { viewProjection: mat4x4f, model: mat4x4f, cameraPos: vec3f, time: f32 }
// 也就是 offset 0 / 64 / 128 / 140，总长 144 字节（16 对齐）。
// 这里返回的字段名必须和它对得上，vgpu 按名字打包，不会帮你推导。

export interface FrameUniforms {
  viewProjection: Float32Array;
  model: Float32Array;
  cameraPos: [number, number, number];
  time: number;
}

export interface OrbitCameraOptions {
  /** 垂直视场角，单位为度 */
  readonly fov?: number;
  readonly distance?: number;
  readonly height?: number;
  /** 每秒公转的弧度 */
  readonly orbitSpeed?: number;
  readonly target?: readonly [number, number, number];
  readonly near?: number;
  readonly far?: number;
}

export interface PointerLook {
  readonly x: number;
  readonly y: number;
}

export interface OrbitCamera {
  frame(
    aspect: number,
    time: number,
    model: Float32Array,
    pointer?: PointerLook,
  ): FrameUniforms;
}

export function orbitCamera(options: OrbitCameraOptions = {}): OrbitCamera {
  const {
    fov = 45,
    distance = 9,
    height = 3,
    orbitSpeed = 0.15,
    target = [0, 0, 0],
    near = 0.1,
    far = 200,
  } = options;

  const view = mat4.create();
  const projection = mat4.create();
  const viewProjection = mat4.create();

  return {
    frame(
      aspect: number,
      time: number,
      model: Float32Array,
      pointer: PointerLook = { x: 0, y: 0 },
    ): FrameUniforms {
      const yaw = time * orbitSpeed + pointer.x * 1.15;
      const maxElev = distance * 0.82;
      const eyeY = Math.min(
        maxElev,
        Math.max(-maxElev, height - pointer.y * distance * 0.42),
      );
      const horiz = Math.sqrt(Math.max(0.35, distance * distance - eyeY * eyeY));
      const eye: [number, number, number] = [
        Math.cos(yaw) * horiz,
        eyeY,
        Math.sin(yaw) * horiz,
      ];

      mat4.lookAt(eye, target as [number, number, number], [0, 1, 0], view);
      mat4.perspective((fov * Math.PI) / 180, aspect, near, far, projection);
      mat4.multiply(projection, view, viewProjection);

      return {
        viewProjection: viewProjection as Float32Array,
        model,
        cameraPos: eye,
        time,
      };
    },
  };
}

/** 绕 Y 轴自转，叠加一个固定倾角，让物体不是正对着镜头转。 */
export function spin(time: number, speed = 0.25, tilt = 0.32): Float32Array {
  const model = mat4.identity();
  mat4.rotateX(model, tilt, model);
  mat4.rotateY(model, time * speed, model);
  return model as Float32Array;
}

/** 单位矩阵，用于不需要自转的示例。 */
export function still(): Float32Array {
  return mat4.identity() as Float32Array;
}
