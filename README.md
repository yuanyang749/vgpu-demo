# vgpu 示例集（WebGPU Showcase）

> 🌐 **在线体验 / Live Demo**：[https://yuanyang749.github.io/vgpu-demo/](https://yuanyang749.github.io/vgpu-demo/)

一个基于 **vgpu**（Vercel Labs WebGPU 薄类型层）的**原创立体图形与着色器示例集**。全面涵盖全屏特效、Compute 粒子动力学、参数化三维曲面、实例化分形网格、群体智能仿真、广义相对论光线追踪以及 WebGL 硬件加速拟物交互。

---

## 示例画廊

| 示例 | 类别 | 技术要点 | 离屏渲染预览 |
| :--- | :--- | :--- | :--- |
| **Winter Plum & Snow** | 踏雪寻梅动效 | 冬日生宣雪景、苍劲铁骨老梅枝、红梅依次绽放舒展、金蕊吐芳、漫天飞雪与落英纷飞 | ![Ink](./output/ink.png) |
| **Boids Flocking** | 群体智能仿真 | 4,096 实例化飞禽、分离/对齐/凝聚动力学、动态骨骼振翅与薄膜羽毛材质 | ![Boids](./output/boids.png) |
| **Aurora Borealis** | 全屏特效 | 三层域扭曲 FBM 极光帘幕、星野银河、山脊剪影、水面菲涅尔镜像 | ![Aurora](./output/aurora.png) |
| **Lorenz Attractor** | Compute 仿真 | 30,000 粒子 RK2 中点法演化、Storage Buffer 零回读、视口加色粒子光晕 | ![Lorenz](./output/lorenz.png) |
| **Crystal Knot** | 参数化 3D 网格 | Parallel Transport 环面结几何流形、三通道色散折射与菲涅尔全反射 | ![Knot](./output/knot.png) |
| **Menger Sponge** | 分形几何实例化 | 8,000 立方体实例化渲染、递归自相似镂空结构、程序化深度遮蔽 | ![Menger](./output/menger.png) |
| **Black Hole** | 弯曲时空光线追踪 | 施瓦西测地线弯曲步进、相对论多普勒集束/红移、开普勒旋转等离子体吸积盘 | ![BlackHole](./output/blackhole.png) |

---

## 交互与特性

- **立体空间漫游**：移动鼠标或触控拖拽可实时调整摄像机视角、光照朝向与交互避障力场。
- **自动巡视巡航**：停止操作 4 秒后，系统自动平滑切入平缓的缓动漂移巡视状态。
- **WebGL 2 晶体流光导航栏**：底部切换栏由独立的 WebGL 2 片元着色器实时驱动，包含 SDF 胶囊滑块、量子彩虹棱镜色散、点击光波扩散、悬停探照光晕与弹簧惯性缓动。
- **无泄漏生命周期**：切换示例时自动释放上一场景的 `Gpu` 与 `Device` 资源，杜绝 GPU 内存与缓冲区残留。

---

## 运行与开发

```bash
npm install
npm run dev          # 启动 Vite 开发服务器：http://localhost:5173
```

---

## 质量验证链

```bash
npm run check        # vgpu check --require-validation：WGSL 着色器深度语法与设备级校验
npm run typecheck    # TypeScript 类型检查
npm run build        # Vite 生产环境打包
npm run render       # Node.js + Dawn 无头离屏渲染生成 output/*.png
npm run verify       # 串行执行全量验证流程
```

> ⚠️ `vite build` 本身不校验 WGSL 着色器。着色器正确性门禁通过 `npm run check` 驱动，在设备级运行 `createShaderModule` 并完成反射验证。

---

## 项目结构

```
src/
  lib/
    example.ts               # 示例通用接口协议 (ExampleModule / ExampleInstance)
    view.ts                  # 轨道摄像机与模型变换矩阵工具
    copy.wgsl                # 离屏 Target 到 Surface 的超采样拷贝着色器
    picker-gl.ts             # WebGL 2 超通透晶体流光导航栏着色器与惯性控制器
  examples/
    aurora/                  # 北极光示例（主 shader + sky/terrain 子模块）
    lorenz/                  # 洛伦兹吸引子（simulate compute + points draw）
    knot/                    # 水晶环面结（mesh generator + chromatic dispersion）
    menger/                  # 门格分形海绵（instanced cube hierarchy + procedural AO）
    boids/                   # 鸟群动力学（double-buffered compute + 3D winged instancing）
    blackhole/               # 相对论黑洞（geodesic raymarching + relativistic accretion disk）
    ink/                     # 踏雪寻梅（冬日雪景 + 苍劲老梅枝 + 动态红梅逐朵绽放 + 漫天飞雪）
  main.ts                    # 浏览器端应用入口与示例切换器
  styles.css                 # 沉浸式 HUD 与响应式晶体切换栏样式
scripts/
  render.mjs                 # vgpu/node 离屏无头渲染管道（输出至 output/*.png）
```
