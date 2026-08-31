// `.wgsl` 经 @vgpu/wgsl 的 Vite 插件转换后，导出的是一个 ShaderSource v1 对象。
declare module "*.wgsl" {
  const source: import("vgpu").ShaderSource;
  export default source;
}
