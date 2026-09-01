import { defineConfig } from "vite";
import wgslVitePlugin from "@vgpu/wgsl/loader-vite";

// 注意：这个插件只做解析与转换，从不校验 WGSL。
// 无效着色器会被 vite build 原样打包通过，唯一的正确性门禁是
// `npm run check`（vgpu check --require-validation）。
export default defineConfig({
  base: "./",
  plugins: [wgslVitePlugin({ minify: { whitespace: true, identifiers: "none" } })],
  server: { port: 5173, open: false },
});
