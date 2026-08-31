// 远山轮廓。

import { simplex2d } from "@vgpu/wgsl-std/noise/simplex";

// 山脊而不是丘陵：把每一层噪声取 1-|n| 再平方，
// 折叠出的尖锐棱线才像被雪线切过的山脊；直接叠加 FBM 只会得到圆滚滚的土包。
export fn ridgedHeight(x: f32, seed: f32) -> f32 {
  var h = 0.0;
  var amp = 0.5;
  var freq = 1.0;
  var total = 0.0;

  for (var i = 0; i < 6; i = i + 1) {
    let n = simplex2d(vec2f(x * freq + seed, seed * 0.41 + f32(i) * 21.7));
    let ridge = 1.0 - abs(n);
    h = h + ridge * ridge * amp;
    total = total + amp;
    amp = amp * 0.52;
    freq = freq * 2.07;
  }

  return h / total;
}
