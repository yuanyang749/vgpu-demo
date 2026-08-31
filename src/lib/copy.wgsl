// 把离屏 target 的结果贴到 canvas 上。
//
// 之所以需要这一层：surface() 不提供深度附件，真 3D 几何必须先在
// 带 depth 的离屏 target 里画完，再整块搬过来。副作用是离屏可以按
// 更高分辨率渲染，等效于超采样抗锯齿。

@group(0) @binding(0) var src: texture_2d<f32>;
@group(0) @binding(1) var samp: sampler;

@fragment
fn fs_main(@location(0) uv: vec2f) -> @location(0) vec4f {
  return textureSample(src, samp, uv);
}
