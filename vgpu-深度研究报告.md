# vgpu 深度研究报告

> 研究对象：[vercel-labs/vgpu](https://github.com/vercel-labs/vgpu)
> 官网：[vgpu.sh](https://vgpu.sh)
> 数据截止：2026-08-30（所有量化数据均取自 GitHub REST API v3、npm registry API 与 vgpu.sh 官方接口）

---

## 0. 研究摘要

vgpu 是 Vercel Labs 于 2026 年 5 月启动的 **TypeScript WebGPU 库**，定位是"WebGPU 之上的薄类型层"——它不构建渲染引擎，而是把 WGSL 着色器、GPU 资源和帧调度包装成一套可摇树、可跨运行时、可离线验证的类型化 API。

**一句话判断**：这是一个**工程质量显著高于其知名度**的项目。它在体积门禁、结构化错误、跨运行时同构、CLI/MCP 工具链上的投入，达到了通常只有成熟库才有的水准；但它的 API 仍处在高频重构期（0.1.0 到 0.3.1 已发生多次 Breaking Change，vNext 重构仍在设计中），且**开发高度依赖单一贡献者**。

**最值得关注的差异化**不是渲染能力，而是 **Agent-native**：它把文档、示例库、着色器校验全部做成了可被编码智能体直接调用的 CLI 与 MCP 接口，并提供 `llms.txt` / `agents.md` / OpenAPI。这是目前 WebGPU 生态里唯一系统性做这件事的库。

---

## 1. 项目画像（数据快照）

### 1.1 仓库基础

| 指标 | 数值 |
| --- | --- |
| Stars | 977 |
| Forks | 40 |
| 开放 Issues | 45 |
| 许可证 | MIT |
| 主语言 | TypeScript |
| 默认分支 | `main` |
| 创建时间 | 2026-05-05 |
| 最后推送 | 2026-08-29 |
| 仓库体积 | 约 90 MB |
| 官网 | https://vgpu.sh |

### 1.2 代码构成

| 语言 | 字节数 | 占比 |
| --- | --- | --- |
| TypeScript | 6,208,551 | 83.4% |
| JavaScript | 671,999 | 9.0% |
| **WGSL** | **435,287** | **5.8%** |
| Python | 55,958 | 0.8% |
| Shell | 47,799 | 0.6% |
| MDX | 21,600 | 0.3% |
| CSS | 19,982 | 0.3% |
| Dockerfile | 5,941 | 0.1% |
| HTML | 670 | 0.01% |

值得注意：WGSL 是第三大语言，占 5.8%。这说明着色器是**一等源码资产**，而非模板字符串里的附属物。Python 与 Shell 主要用于 ONNX 模型转换与验证脚本。

### 1.3 npm 采用情况

| 指标 | 数值 |
| --- | --- |
| 包名 | `vgpu`（当前 0.3.1） |
| 首次发布 | 2026-05-26 |
| 累计版本 | 20 个 |
| 近 30 天下载量 | 32,746 |
| 日均增长 | 7/31 的 611 → 8/29 的 4,724（**7.7 倍**） |
| 解包体积 | 6.19 MB |

**增长曲线解读**：一个月内日下载量增长 7.7 倍，对一个未满 4 个月、还停留在 0.x 的库来说相当陡峭。结合 8 月下旬集中合并的文档与 MCP 相关 PR（#359、#362、#363、#367），这条曲线与"Agent 可用性"投入的时间点高度吻合——很可能是被编码智能体生态带动的。

### 1.4 发布节奏

```
v0.1.2  ─ 2026-07-21  ┐
v0.1.3  ─ 2026-07-21  │ 首周密集迭代
v0.1.4  ─ 2026-07-21  │
v0.1.5  ─ 2026-07-21  ┘
v0.1.6  ─ 2026-07-23     软件渲染器 + 安全加固
v0.2.0  ─ 2026-07-30     外部 device 采用（Breaking）
v0.3.0  ─ 2026-08-05
v0.3.1  ─ 2026-08-26     当前版本
```

另有独立的 GitHub Release 资产 `lavapipe-v25.0.7-vgpu.1`（Mesa 软件渲染器便携构建），**不随 npm 分发**。

### 1.5 提交强度

近 52 周共 **813 次提交**，全部发生在 2026 年 5 月之后（此前为零，即仓库创建后才开始）：

| 月份 | 提交数 | 说明 |
| --- | --- | --- |
| 2026-05 | 59 | 起步期 |
| 2026-06 | 29 | 放缓 |
| 2026-07 | **504** | 爆发期，单周峰值 171 |
| 2026-08 | 221 | 高位维持，转向文档与 Agent 能力 |

7 月中旬的爆发（连续三周 150+）对应 v0.1.x 到 v0.2.0 的核心重构；8 月的投入明显转向文档站、示例、MCP 与 CLI——这是**从"造库"转向"让人和智能体都能用上"**的信号。

---

## 2. 它到底解决什么问题

WebGPU 原生 API 有三个公认痛点：

1. **样板代码极重**——创建 device、配置 pipeline、推导 bind group layout、管理 buffer 对齐，写一个三角形要上百行。
2. **WGSL 与宿主语言割裂**——WGSL 字符串里的 binding 名字、类型、布局无法被 TypeScript 检查，改了 shader 忘记改 JS 是常态。
3. **运行环境单一**——WebGPU 主要面向浏览器，服务端无头渲染与 CI 测试长期缺乏可靠路径。

vgpu 的对应解法：

| 痛点 | 解法 |
| --- | --- |
| 样板代码 | `gpu-first` 自由函数，`effect()` / `draw()` / `frame()` 一行成型 |
| 类型割裂 | `.wgsl` 文件像 TS 模块一样 import/export，**构建期反射**自动推导绑定布局 |
| 环境单一 | 同一 API 跑在浏览器、`vgpu/node`（Dawn 无头）、`vgpu/mock`（纯软件确定性替身） |

它还顺手解决了第四个问题——**着色器代码无法在无 GPU 环境回归测试**。这是很多 WebGPU 项目的盲区。

---

## 3. 架构解剖

### 3.1 Monorepo 结构

```
vgpu/
├── packages/
│   ├── vgpu-api/        → 公开主 API（发布为 npm 包 vgpu）
│   ├── vgpu/            → CLI 二进制（私有，打包进 vgpu）
│   ├── core/            → 底层 WebGPU 包装：Device / Buffer / Texture / bind group
│   ├── wgsl/            → .wgsl → JS 模块，解析 WGSL-to-WGSL import
│   ├── wgsl-std/        → 标准 WGSL 模块：hash / noise / color / sampling
│   ├── adapter-node/    → Dawn 支撑的 Node 适配器
│   ├── adapter-mock/    → 确定性 mock 适配器
│   └── render/          → 编辑 / 检查 / 性能辅助工具
├── apps/
│   ├── docs/            → vgpu.sh 文档站（Next.js）
│   └── agent-evals/     → 智能体评测
├── examples/            → 示例源码
├── experiments/         → 实验（如 ort-init-device）
├── docs/、infra/、scripts/、skills/、tools/
└── .changeset/          → 版本发布管理
```

### 3.2 公开导出面

```
.         浏览器主入口
./node    Dawn 无头运行时
./mock    确定性测试替身
./scene   几何 / 相机 / 色彩 / 轨道辅助（可摇树）
./client  客户端类型面
./core    底层逃生舱：原生 WebGPU 句柄
```

运行时依赖仅 6 个外部包：`@modelcontextprotocol/server`（2.0.0）、`@webgpu/types`、pixelmatch、pngjs、wgpu-matrix、zod，加上 5 个同版本 `@vgpu/*` 兄弟包。依赖面克制。

### 3.3 核心 API 形态

```ts
const gpu = await init();
const canvasSurface = surface(gpu, canvas, { dpr: [1, 2] });
const wave = effect(gpu, waveShader, { set: { speed: 2 } });
const time = clock(gpu);

frameLoop(gpu, (frame) => {
  wave.set({ time: time.time });
  frame.pass(canvasSurface, wave);
});
```

`Gpu` 接口本身只有五个成员：

```ts
interface Gpu {
  readonly device: Device;
  readonly gpu: GPUDevice;
  readonly disposed: boolean;
  dispose(): void;
  onError(cb: GpuErrorListener): () => void;
  settled(): Promise<void>;
}
```

所有资源创建都是自由函数：`surface` / `effect` / `draw` / `target` / `frame` / `frameLoop` / `compute` / `storage` / `geometry` / `sampler` / `uniforms` / `bundle` / `clock` / `pingPong` / `timer` / `visibility`。

---

## 4. 五个关键设计决策

### 4.1 gpu-first 自由函数，而非方法门面

`Gpu` 对象**故意不携带任何创建方法**。这不是疏漏，README 与 issue #320 明确写为"pay-for-what-you-import"：方法门面无法摇树，自由函数可以。代价是调用稍显啰嗦，收益是 `init-only` 客户端入口实测仅 **1007 字节 gzip**。

同理，它没有隐式默认 target、没有隐式场景图。`frame(gpu, (f) => f.pass(target, effect))` 中每一个 pass、clear、draw 都是显式调用。

### 4.2 WGSL 保持 WGSL

这是 vgpu 与最大竞品 **typegpu** 的分水岭：

- **typegpu**（3,136 stars）：用 **TypeScript 写 shader**，靠类型推导生成 WGSL。
- **vgpu**：**WGSL 仍是 WGSL**，通过构建期反射为它补上类型。

vgpu 的做法：

```wgsl
// grain.wgsl
import { hash2 } from "@vgpu/wgsl-std/hash";

export fn grain(uv: vec2f, time: f32) -> f32 {
  return hash2(uv * time).x;
}
```

`.wgsl` 文件可以 import 与 export，跟 TypeScript 模块一样。Imports 在**构建期**通过类型化 WGSL 反射解析——没有 codegen 步骤，也不需要手写 binding 声明去和 shader 保持同步。

这一步的选择有明确取舍：typegpu 的类型安全更强（shader 就是 TS，享受完整类型检查），但引入了一层 DSL；vgpu 保留了 WGSL 的原生表达力和可移植性（复制粘贴到任何 WebGPU 项目都能跑），类型安全来自反射而非重写。

已知限制：反射目前**拒绝命名 const 的数组长度**，数组长度必须在 binding 上写字面量（错误码 `VGPU-WGSL-REFLECT-ARRAY-LENGTH`）。

### 4.3 三运行时同构

同一份代码，三种后端：

| 入口 | 后端 | 用途 |
| --- | --- | --- |
| `vgpu` | 浏览器 WebGPU | Canvas 渲染 |
| `vgpu/node` | Dawn 原生二进制 | 无头渲染、服务端、脚本 |
| `vgpu/mock` | 纯软件确定性适配器 | 测试与 CI，**完全不需要 GPU** |

Node 侧还支持 `init({ adapter: "auto" | "hardware" | "software" })` 与 `VGPU_ADAPTER` 环境变量。软件渲染走 Mesa lavapipe，但**必须显式同意** `npx vgpu install-software-renderer` 才会下载——npm install、`vgpu doctor`、`init()` 都不会自动拉。这个信任边界做了加固：32 MiB 下载上限、精确双文件 tar 白名单、固定归档与提取文件哈希、强制 Vulkan 临界区。

`vgpu doctor` 提供机器可读的环境诊断，输出 JSON + 稳定退出码，会真实执行一次 init → render → readback → dispose 后给出 `healthy` / `unhealthy` / `unverified` 判定，并附带可分发的修复命令（按 Debian/Ubuntu、Fedora/RHEL/Amazon Linux 分别给）。

**这是 vgpu 最被低估的能力**：让 WebGPU 着色器可以在 CI 里做回归测试。

### 4.4 结构化错误

所有错误继承 `VGPUError`，携带稳定的机器可读 `code`、`severity`、可选的 `fix` 与 `where`。已观察到的错误码族：

- `VGPU-GPU-DISPOSED`、`VGPU-GPU-FOREIGN`
- `VGPU-SURFACE-*`、`VGPU-TARGET-REQUIRED`、`VGPU-TARGET-SIZE-REQUIRED`
- `VGPU-R1-*`（所有权/绑定）、`VGPU-R3-*`、`VGPU-R4-*`
- `VGPU-INIT-DEVICE-INVALID`、`VGPU-DEVICE-DISPOSED`
- `VGPU-PIPELINE-LAYOUT-GAP`、`VGPU-SHADER-SOURCE-INVALID`
- `VGPU-NODE-NO-ADAPTER`、`VGPU-WGSL-REFLECT-ARRAY-LENGTH`

异步错误通过 `gpu.onError(cb)` 投递，`gpu.settled()` 保证测试与 teardown 的确定性——且 `settled()` **永不 reject**。

对智能体特别友好：错误码本身带着 `fix` 字段，可直接执行。

### 4.5 体积硬门禁

`pnpm bundle-check` 分级执行：

| 受众 | 门禁强度 |
| --- | --- |
| `client`（浏览器入口） | **硬门禁：超 1 字节即失败** |
| `tooling`（加载器、Node 运行时、CLI、tarball） | 软门禁：超限警告，超过 `vgpuBundleBudgetGrowthThreshold`（默认 5%）才失败 |

已记录的 per-experience 预算（gzip 字节）：

| 入口 | 预算 | 实测 |
| --- | --- | --- |
| `init-only` | 1,024 | 1,007 |
| `effect-only` | 25,600 | 25,330 |
| `triangle-low-level` | 28,672 | 28,487 |
| `draw-recipe-box` | 29,696 | 29,604 |
| `full-root` | 38,912 | 38,497 |

README 宣称一个完整全屏 effect 为 **25 KB gzip**。

一个细节能看出纪律强度：为了让 `init-only` 回到 1,024 B 预算，团队**删掉了 `init({ device })` 的运行时守卫与 option 快照**，只保留编译期的 `device?: never` 提示——因为后者零字节成本。这种"为 17 个字节重构 API"的做法在开源项目里不多见。

tarball 预算还排除了 `*.docs.md`、sourcemap `sourcesContent` 和预算元数据本身——**写文档永远不会和体积门禁抢空间**。

---

## 5. Agent-native：最大的差异化

这是 vgpu 真正独特的部分。它不是"顺便支持"智能体，而是把智能体当作一等用户来设计产品。

### 5.1 CLI 工具链

```bash
npx vgpu docs cat getting-started.md     # 离线读文档
npx vgpu docs find effect                # 搜索 API
npx vgpu examples search "raymarching"   # 搜索示例
npx vgpu examples pull <id> --out ./example   # 拉取完整源码
npx vgpu check                           # 着色器校验
npx vgpu doctor                          # 环境诊断（JSON 输出 + 退出码）
npx vgpu mcp --project-from-cwd          # 本地 stdio MCP
```

文档与示例**随包发布、完全离线可用**，不需要联网抓取。

### 5.2 机器可读接口

| 资源 | 地址 |
| --- | --- |
| 智能体就绪清单 | https://vgpu.sh/agents.md |
| 文档索引 | https://vgpu.sh/llms.txt |
| 完整导出 | https://vgpu.sh/llms-full.txt |
| OpenAPI 3.1 | https://vgpu.sh/openapi.json |
| RFC 9727 发现 | https://vgpu.sh/.well-known/api-catalog |
| Markdown 站点地图 | https://vgpu.sh/sitemap.md |
| 公共 MCP 端点 | https://vgpu.sh/api/mcp（公开只读） |

### 5.3 示例发现 API

无 token、只读、带版本修订与 SHA-256 校验：

```
GET /api/examples/v1/latest.json
  → { revision, indexUrl, indexSha256 }
GET /api/examples/v1/revisions/{revision}/index.json
GET /api/examples/v1/revisions/{revision}/examples/{id}/manifest.json
```

当前 revision 下收录 **22 个示例**，每个带 capabilities 标签与 `aggregateSha256`，可验证完整性。

**示例清单**：

| 类别 | 示例 |
| --- | --- |
| 入门 | Simple Gradient、Triangle LED Hero、Anti-Aliasing |
| 光线步进 | Black Hole、Optimized Black Hole、Raymarched fractal、Radiance Cascades、Agent Radiance Cascades |
| 渲染 | Earth、Environment Map、Transmission、Glass Fractal、Clipping、Next.js Flare |
| 计算 | Interactive Fluid（Navier-Stokes）、FFT ocean surface、Particles ocean、Instanced Rendering、Batch Rendering |
| 机器学习 | Depth Estimation、MNIST Classifier、Air Painting |

注意最后三个——vgpu 把 **ONNX 模型推理也纳入了示例体系**。

### 5.4 为什么这很重要

对编码智能体而言，生成 WebGPU 代码的最大失败模式是"API 记错 + 无法验证"。vgpu 给出的闭环是：

```
搜索示例 → 拉取可运行源码 → 离线查文档 → check 校验着色器 → mock 环境跑测试
```

每一步都不需要 GPU，不需要联网，且输出机器可读。这是目前 WebGPU 生态里唯一做到这个闭环的库。

---

## 6. ML 互操作：零拷贝 GPU 张量

vgpu 提供了一个 WebGPU 图形库中罕见的能力：**与 ONNX Runtime Web 的 WebGPU Execution Provider 共享同一个 GPUDevice，模型输出不回读 CPU 直接渲染**。

### 6.1 机制

```ts
import { initFromDevice } from "vgpu";
const gpu = await initFromDevice(ortDevice);  // 借用，永不销毁
```

要点：

- `init()` 创建并**拥有** device；`initFromDevice(device)` **借用**外部 device，**永不销毁**。
- 这是 v0.2.0 的 **Breaking 变更**（PR #210），取代了分支上未发布的 `init({ device })`。
- 采用时会做结构化 `GPUDevice` 校验（`VGPU-INIT-DEVICE-INVALID`）与 dispose-on-throw 保护。
- 返回的 `Gpu` **没有 `adapter` 字段**——结构性地证明它不拥有 Dawn adapter。

外部 buffer 通过 `Device.wrapBuffer` 做**非拥有包装**。严格生命周期：

```
retain → wrap → submit → flush → wrapper.dispose() → tensor dispose
```

在 success、error、unmount 三条路径上都必须执行。

### 6.2 实际效果

| 示例 | 模型 | 输出 | 说明 |
| --- | --- | --- | --- |
| MNIST Classifier | mnist-12.onnx（26 KB） | 10 个 logits，**40 字节** | softmax 在 WGSL 里算 |
| Depth Estimation | FastDepth / MiDaS v2.1 / Depth Anything V2-S | 深度图 | 三模型 picker，合计 163 MiB |
| Air Painting | MediaPipe 手部追踪（palm + landmark） | 双手关键点 | 擦雾绘画隐喻 |

零拷贝是真实的，不是演示噱头：CPPN 示例的 1 MiB 输出图像**从未被拷贝或读回**，只有 4 字节的时间值跨越边界。深度估计每帧 25 万个深度值同样留在 GPU 上做 range reduction——如果回读 CPU 计算，就违背了这个示例存在的意义。

### 6.3 这一层的工程复杂度

从 commit 记录看，团队踩过的坑相当硬核，且都留下了文档：

- **tf2onnx 不可字节复现**：同输入同工具链同机器，7 次转换产生 7 个不同的 SHA-256（生成的 tensor 名来自进程全局计数器，`PYTHONHASHSEED=0` 也修不了）。最终改用 **canonical graph digest**（opsets、I/O 签名、拓扑节点顺序、initializer 内容，生成名按内容寻址归一化）作为可复现契约，byte digest 只做完整性检查。
- **int8 Depth Anything V2 导出被拒**：`ConvInteger` / `MatMulInteger` / `DynamicQuantizeLinear` 没有 WebGPU EP 实现，会被拖回 CPU，而门禁设计上视其为失败。
- **MiDaS 图内部已烘焙 ImageNet 归一化**，必须喂 `rgb/255`，否则双重归一化。
- **ORT WASM 必须同源自托管**（`public/ort/`），严禁 CDN；浏览器 smoke test 会断言 demo 路径上 ORT 从未被 fetch。

这部分工作量不小，但它是三个 ML 示例的地基，而非核心库的一部分——**vgpu 包本身永远不依赖 onnxruntime-web**。

---

## 7. 工程纪律

### 7.1 测试

- Vitest：**220 个文件通过 / 23 跳过，1587 个测试通过 / 126 跳过**
- 文档中的代码片段会被**真实执行**（对 `vgpu/mock`），防止文档与 API 漂移
- 浏览器 smoke test 断言所有请求 same-origin
- Node E2E 在 CI 中需 provision Vulkan

### 7.2 性能手册

官方 [performance playbook](https://vgpu.sh/docs/guides/performance-playbook) 给出 13 条"应作为默认写法"的模式，每条都配 Before/After：

1. bundle 录制静态绘制并 replay
2. `await draw.compile(target)` 管线预热
3. `UniformPool` + dynamic offsets 处理大量同 shader 对象
4. `set()` 原地更新（注意：`set()` 不做相等性检查，静态值必须提到循环外）
5. 静态输入 bake 一次
6. instancing 取代 N 次 draw
7. `uniforms(gpu)` 共享值
8. `pingPong` 保持两个稳定身份 + 两个 bundle 分别录奇偶
9. MSAA/depth 归属 target
10. 闭合几何体 `cull: "back"`
11. `visibility()` 遮挡剔除（核心 WebGPU，无需额外 feature）
12. `indirect` 让 GPU 自决数量，避免回读停顿
13. `timer()` 先测再优化（CPU 计时器只能看到编码时间）

手册明确写道："CPU 计时器只看到编码——编码器记录命令，GPU 之后才执行——所以'slow pass'的判定需要 GPU 时间戳。"这类提醒在同类文档里经常被略过。

### 7.3 发布流程

- Changesets 管理版本
- rc 版本走 `next` dist-tag，`latest` 始终指向最后稳定版
- npm Trusted Publishing（OIDC）
- CONTRIBUTING 中特别强调："忘记勾选 rc 复选框是唯一会把候选版推到 latest 的错误"

---

## 8. 治理与贡献者结构

| 贡献者 | 提交数 |
| --- | --- |
| matiasngf | 1,021 |
| claude | 21 |
| dev-tmg | 1 |
| vercel[bot] | 1 |

**这是本项目最大的结构性问题**：核心作者一人贡献了约 98% 的提交，bus factor 为 1。第二名 `claude` 显然是 AI 辅助提交。

不过从 issue 与 PR 的组织方式看，开发流程本身是高度规范化的——存在 `.codex`、`.conductor`、`.review/` 目录，`skills/` 目录，以及 `[DECISIONS]`、`[RESEARCH]`、`[META]` 等编号议题（#7、#8~#12、#16、#18）。这说明**工作流是围绕人机协作构建的**，单人 + 大量 AI 辅助是这个项目的既定模式，而非偶发状态。

---

## 9. 竞争格局

| 项目 | Stars | Forks | npm 月下载 | 创建 | 定位 |
| --- | --- | --- | --- | --- | --- |
| **vgpu** | **977** | **40** | **32,746** | 2026-05 | WGSL 原生的跨运行时薄类型层 |
| typegpu | 3,136 | 116 | 332,871 | 2024-02 | 用 TypeScript 写 shader，强类型推导 |
| webgpu-utils | 311 | 15 | — | 2022-11 | Gregg Tavares 的 WebGPU 辅助函数集 |
| wgsl_reflect | 293 | 31 | — | 2021-11 | WGSL 解析器与反射库 |
| gpu.js | 15,405 | 663 | — | 2016-02 | WebGL 时代的 GPGPU（不同赛道） |
| three.js | — | — | 59,168,657 | — | 完整引擎，含 WebGPURenderer（不同赛道） |

### 与 typegpu 的正面对比

typegpu 是唯一真正的同赛道竞品，stars 是 vgpu 的 3.2 倍，npm 下载量是 10.2 倍，且早两年起步。

| 维度 | vgpu | typegpu |
| --- | --- | --- |
| Shader 写法 | **WGSL 原生** + 构建期反射 | **TypeScript** 写 shader，类型推导生成 WGSL |
| 类型安全来源 | 反射推导 | 宿主语言本身（更强） |
| WGSL 可移植性 | 高（可复制到任何项目） | 低（绑定 typegpu 运行时） |
| 无头渲染 | 一等公民（Dawn + 可选软渲染） | 支持 Node |
| 无 GPU 测试 | **确定性 mock 适配器** | 无同等设施 |
| 体积门禁 | **CI 硬门禁，字节级** | 未见同等机制 |
| Agent 工具链 | **CLI + MCP + llms.txt + OpenAPI** | 无 |
| 采用量 | 977 stars / 3.3 万次月下载 | 3,136 stars / 33 万次月下载 |

**判断**：两者不是替代关系，而是哲学分歧。typegpu 走"把 shader 变成 TS"的深度集成路线，类型更强但绑定更深；vgpu 走"让 WGSL 保持 WGSL，把周边工程化做扎实"的路线，可移植性更强，且在**可测试性与智能体可用性**上明显领先。

vgpu 的短板是时间与规模——它比 typegpu 年轻两年，生态积累差距是真实的。

---

## 10. 风险清单

### 10.1 高优先级

**R1 · 贡献者单点依赖**
matiasngf 一人占约 98% 提交，bus factor = 1。项目存续高度绑定个人。

**R2 · API 尚未稳定，且已知还要再重构一次**
0.1.0（7/21）到 0.3.1（8/26）之间已发生多次 Breaking Change：
- `Draw.draw()` 改为返回 void
- `effect()` 的 UV 原点改为左上角
- bundle 从按尺寸兼容改为按 target 签名兼容
- `init({ device })` 被 `initFromDevice()` 取代

更关键的是 issue **#320「vNext API」**——一份已修订到第 4 版的纯 API 设计文档，列出了 0.3.0 中**四个已验证的设计缺陷**：

1. `compute(...).dispatch()` 自建 encoder 并立即提交。队列顺序虽保留，但在 frame 回调内部发起的 dispatch 会**先于** frame 自己的 encoder 提交——**程序序与执行序分离**，compute 与 render 无法作为同一个显式帧被编码、插桩和提交。
2. `bundle()` 在**热路径同步编译**缺失的 pipeline，没有异步准备路径，bundle 就绪状态不可观测。
3. `uniforms()` 是值优先 / 顺序依赖的，且真正的需求——**一个共享 buffer 跨 pipeline 复用**——没有好的公开路径。资源所有权由调用顺序锁定（`VGPU-R1-OWNERSHIP-FLIP`），这种错误类本应不可表达。
4. 可复用模块必须接受 `gpu` 参数，即便描述的都是静态数据——今天一个模块无法把"bloom effect"作为值导出。

这意味着**还会有一次结构性重构**。生产项目现在接入，需要预留迁移成本。

**R3 · 未修复的正确性缺陷**

45 个开放 issue 中，若干属于实质性 bug 而非功能请求：

| Issue | 问题 |
| --- | --- |
| #339 | `UniformPool.endFrame()` / `StructuredUniform.write()` **绕过受保护的队列**：设备丢失后的上传静默失败 |
| #334 | `markStale()` 通过全局 `recordingDepth` 抑制，可能让陈旧 bundle 保持 ready（跨 bundle 污染） |
| #332 | `gpu.settled()` **从不等待 compute pipeline 编译完成** |
| #325 | 在 `set()` 与 dispatch/draw 之间被释放的绑定，**在编码时未被检测** |
| #323 | MSAA 离屏 target 上 `preserve: true` 会加载已丢弃的附件（内容未定义且无报错） |

第 4 条尤其值得注意——它意味着一类资源生命周期错误会静默通过。

### 10.2 中优先级

**R4 · 平台兼容性缺口**
- #385：FFT ocean 示例在 **Firefox 下不可用**
- #383：`examples pull` 在 **Windows 上失败**（safe destination storage 不支持 win32）
- #382：macOS 上 webpack fileDependencies 比较前需解析 tmpdir 符号链接
- #380 / #381：`canvasMouseTracker` 指针读数按 1/devicePixelRatio 缩放错误

**R5 · ML 栈的可维护性**
- 深度三模型合计 163 MiB，gitignored，按需 fetch + SHA-256 校验
- MediaPipe 手部模型对 14.78 MiB，超过 12 MiB 目标（tf2onnx 把 float16 权重反量化成 float32）
- 模型依赖手工转换管线，tf2onnx 不可复现问题已用 graph digest 绕开，但仍是长期维护负担

**R6 · 软件渲染性能**
SwiftShader 下 CPPN 示例仅 **2.9 fps**；MoveNet / MediaPipe 图在软光栅器下根本无法完成 `session.run`。软渲染只适合冒烟测试，不适合性能验证。

### 10.3 能力缺口

**R7 · Scene 层尚未落地**
Scene API 仍在设计阶段（#214 `program()` 工厂与 SCENE_PROGRAM 协议、#215 `renderTree()`、#216 shading pack、#217 instancedMesh、#219 北极星设计）。**需要完整 PBR 材质、光照系统或场景图的项目，目前 three.js 的 WebGPURenderer 是更现实的选择。**

---

## 11. 结论与建议

### 11.1 总体判断

vgpu 是一个**工程密度远超其星标量**的项目。三个判断：

1. **它的工程纪律是真实的**。字节级体积硬门禁、1587 个测试、机器可读结构化错误、文档片段被真实执行以防漂移、模型 SHA-256 校验、tf2onnx 不可复现问题的诊断与绕开——这些不是装点门面的工程表演，是能追溯到具体 commit 的实际投入。

2. **Agent-native 是它最锋利的差异化，也最契合当下**。当编码智能体成为主流开发方式，一个把文档、示例、校验、诊断全部做成可编程接口的库，其边际价值会被显著放大。8 月份日下载量 7.7 倍的增长与这批能力上线的时间吻合，不是巧合。

3. **它还没到可以被生产依赖的阶段**，且这不是保守说法——issue #320 白纸黑字列出了四个已验证的设计缺陷，团队自己承认还要重构一次。

### 11.2 适用场景

**推荐采用：**

- 需要在 **Node / 服务端 / 无头环境**做 GPU 渲染（Dawn 后端 + `vgpu doctor` 的环境诊断是同类里最好的）
- 需要在 **CI 中回归测试着色器**（`vgpu/mock` 让这成为可能，这是刚需且稀缺）
- **用编码智能体生成 WebGPU 代码**（CLI + MCP + llms.txt 的闭环目前无替代品）
- 需要**在 GPU 上直接消费 ML 模型输出**（`initFromDevice` + `wrapBuffer` 的零拷贝路径）
- 对**包体积极度敏感**的浏览器项目（25 KB 全屏 effect + CI 字节级门禁）
- 学习 WebGPU：22 个示例 + 高质量文档

**建议观望：**

- 生产关键路径 —— 等到 1.0，或至少等 issue #320 的 vNext 重构落地
- 需要完整 PBR / 光照 / 场景图 —— Scene 层（#214~#219）仍在设计中，three.js WebGPURenderer 更成熟
- 需要 Firefox 一等支持 —— #385 显示仍有缺口

### 11.3 值得持续跟踪的信号

1. **Issue #320 的合并时间** —— 决定 API 何时稳定
2. **是否出现第二位稳定贡献者** —— 决定项目能否脱离单点依赖
3. **1.0 的发布时间点**
4. **#339 / #325 这两个静默失败类缺陷的修复** —— 反映团队对正确性问题的响应速度
5. **npm 月下载量能否突破 10 万** —— 验证 Agent-native 路线能否真正带来规模

---

## 附：主要数据来源

- GitHub REST API v3：`/repos/vercel-labs/vgpu`、`/languages`、`/contributors`、`/stats/commit_activity`、`/releases`、`/issues`、`/pulls`
- npm registry + downloads API：`vgpu`、`typegpu`、`three`
- vgpu.sh：`/llms.txt`、`/openapi.json`、`/api/examples/v1/latest.json`、`/docs/reference/vgpu/gpu.md`、`/docs/guides/performance-playbook.md`
- 仓库文件：README.md、CHANGELOG.md、CONTRIBUTING.md、CONTEXT.md
- GitHub Issue：#320（vNext API 设计文档，第 4 版）
