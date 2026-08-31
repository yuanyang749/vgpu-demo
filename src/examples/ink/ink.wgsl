// 踏雪寻梅 · 寒梅初绽（Winter Snow & Blooming Plum Blossom）
//
// 意境构图：
// 1. 苍龙横斜中心：老梅树干自左下方遒劲蜿蜒穿过画面视觉中心，向上中右舒展
// 2. 繁花次第绽放：十二朵红梅依主侧枝错落有致绽放于画面中心核心区
// 3. 枝头积雪与生宣皴纹：焦墨树皮自然皴擦、枯笔飞白、枝脊自然堆积皑皑冬雪
// 4. 漫天飞雪与落英缤纷：多层景深雪花飞旋飘落，零落花瓣随风曼舞
// 5. 题跋「遥知不是雪 为有暗香来」与朱砂印章「傲雪」

import { simplex2d, fbmSimplex2d } from "@vgpu/wgsl-std/noise/simplex";
import { hash2 } from "@vgpu/wgsl-std/hash";
import { tonemapAces, linearToSrgb3 } from "@vgpu/wgsl-std/color";

struct Params {
  time: f32,
  aspect: f32,
  mouse: vec2f,
  intensity: f32,
}

@group(0) @binding(0) var<uniform> params: Params;

// 宣纸纸纤维与冬日清冷质感
fn winterPaper(uv: vec2f) -> vec3f {
  let paperBase = vec3f(0.925, 0.915, 0.885); // 暖象牙古宣色
  let fiber1 = simplex2d(uv * 160.0) * 0.015;
  let fiber2 = simplex2d(uv * 400.0) * 0.01;
  let stain = fbmSimplex2d(uv * 2.2, 3, 2.0, 0.5) * 0.025;
  let vignette = 1.0 - length(uv * vec2f(0.65, 0.95)) * 0.15;
  return (paperBase + fiber1 + fiber2 + stain) * vignette;
}

// 2D 旋转
fn rot2D(p: vec2f, a: f32) -> vec2f {
  let c = cos(a);
  let s = sin(a);
  return vec2f(p.x * c - p.y * s, p.x * s + p.y * c);
}

// 胶囊/线段 SDF (用于苍劲梅枝结构)
fn capSDF(p: vec2f, a: vec2f, b: vec2f, rA: f32, rB: f32) -> f32 {
  let pa = p - a;
  let ba = b - a;
  let h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
  let r = mix(rA, rB, h);
  return length(pa - ba * h) - r;
}

// 单朵梅花结构发生器（含花萼、花瓣展开、花蕊与花粉）
// bloomProgress: 0.0 = 含苞花蕾, 0.5 = 展瓣初绽, 1.0 = 盛开吐蕊
fn drawPlumFlower(p: vec2f, center: vec2f, baseAngle: f32, bloomProgress: f32) -> vec4f {
  if (bloomProgress <= 0.001) {
    return vec4f(0.0);
  }

  let local = p - center;
  let dist = length(local);
  
  // 1. 深褐/绛紫花萼 (Calyx at the base of flower)
  let calyx = smoothstep(0.035, 0.0, dist) * step(0.0, -local.y);
  let calyxColor = vec3f(0.18, 0.08, 0.06);

  // 2. 五瓣梅花瓣瓣舒展 (5 Petals with Organic Unfolding)
  var petalTotal = 0.0;
  var petalColorAcc = vec3f(0.0);
  var petalWeight = 0.0;

  // 开花尺度：从 0.35(花蕾) 扩大到 1.0(盛放)
  let flowerScale = mix(0.35, 1.0, smoothstep(0.0, 0.8, bloomProgress));
  // 展开张角：花苞闭合 -> 盛开向外舒展
  let spread = mix(0.3, 1.0, smoothstep(0.2, 1.0, bloomProgress));

  for (var k = 0; k < 5; k = k + 1) {
    let angle = baseAngle + f32(k) * (6.2831853 / 5.0);
    let pRot = rot2D(local, -angle);
    
    // 花瓣椭圆/水滴 SDF
    let petalP = (pRot - vec2f(0.0, 0.045 * spread * flowerScale)) / (flowerScale * 0.068);
    let pDist = length(petalP * vec2f(1.15, 0.95)) - 1.0;
    
    if (pDist < 0.5) {
      let mask = smoothstep(0.08, -0.08, pDist);
      
      // 胭脂/朱砂渐变：花心深红胭脂 -> 花瓣边缘晶莹粉白
      let grad = saturate(length(petalP) * 0.65);
      let pColor = mix(
        vec3f(0.85, 0.08, 0.18), // 浓艳胭脂
        vec3f(0.98, 0.55, 0.65), // 娇嫩绯红
        grad
      );
      // 花瓣最外缘透光白晕 (Delicate Translucent Petal Edge)
      let edgeShine = smoothstep(0.8, 1.0, length(petalP));
      let finalPetalColor = mix(pColor, vec3f(1.0, 0.92, 0.94), edgeShine * 0.6);

      petalColorAcc += finalPetalColor * mask;
      petalWeight += mask;
      petalTotal = max(petalTotal, mask);
    }
  }

  var flowerColor = vec3f(0.8, 0.1, 0.2);
  if (petalWeight > 0.001) {
    flowerColor = petalColorAcc / petalWeight;
  }

  // 3. 金黄花蕊与花丝 (Golden Stamens & Pistils) —— 仅在绽放至 40% 以上时长出
  var stamenTotal = 0.0;
  if (bloomProgress > 0.4) {
    let stamenBloom = smoothstep(0.4, 0.9, bloomProgress);
    let stamenScale = 0.035 * stamenBloom * flowerScale;
    
    // 辐射状花丝
    let sAngle = atan2(local.y, local.x);
    let stamenNoise = simplex2d(vec2f(sAngle * 4.0, dist * 80.0));
    let stamenLines = smoothstep(0.003, 0.0, abs(sin(sAngle * 16.0)) * dist - 0.001) *
                      smoothstep(stamenScale, stamenScale * 0.2, dist);

    // 花药金黄花粉点 (Golden Anther Tips)
    let antherRing = smoothstep(0.008, 0.0, abs(dist - stamenScale * 0.85)) * step(0.3, stamenNoise);
    let stamens = max(stamenLines, antherRing);

    let goldPollen = mix(vec3f(1.0, 0.88, 0.2), vec3f(1.0, 0.98, 0.6), antherRing);
    flowerColor = mix(flowerColor, goldPollen, stamens * stamenBloom * 0.9);
    stamenTotal = stamens * stamenBloom;
  }

  // 4. 花心深色蕊座
  let core = smoothstep(0.015 * flowerScale, 0.0, dist);
  flowerColor = mix(flowerColor, vec3f(0.45, 0.05, 0.08), core * 0.85);

  let totalAlpha = max(petalTotal, max(calyx * 0.85, stamenTotal));
  return vec4f(flowerColor, saturate(totalAlpha));
}

// 飘落的雪花与飞舞的落梅 (Falling Snowflakes & Fluttering Plum Petals)
fn drawFallingSnowAndPetals(uv: vec2f, time: f32) -> vec4f {
  var color = vec3f(1.0);
  var alpha = 0.0;

  // 3 层不同深度与速度的落雪
  for (var layer = 0; layer < 3; layer = layer + 1) {
    let lF = f32(layer);
    let speed = 0.22 + lF * 0.14;
    let scale = 16.0 + lF * 14.0;
    
    // 斜向下飘落 + 左右风摆
    let wind = sin(time * 1.1 + uv.y * 2.5 + lF) * 0.09 + (uv.y * 0.12);
    let sPos = vec2f(uv.x * params.aspect - wind, uv.y + time * speed);
    let grid = floor(sPos * scale);
    let cell = fract(sPos * scale) - 0.5;
    let h = hash2(grid + vec2f(lF * 33.1, lF * 71.3));

    if (h.x > 0.70) {
      let flakeOffset = (h - 0.5) * 0.6;
      let flakeDist = length(cell - flakeOffset);
      let flakeSize = 0.06 + h.y * 0.09;
      let flakeMask = smoothstep(flakeSize, 0.0, flakeDist);
      
      let snowLight = mix(vec3f(0.90, 0.93, 0.98), vec3f(1.0, 1.0, 1.0), h.y);
      color = mix(color, snowLight, flakeMask);
      alpha = max(alpha, flakeMask * (0.45 + lF * 0.25));
    }
  }

  // 随风飞舞的 4 枚落梅花瓣 (Fluttering Red Petals)
  for (var pIdx = 0; pIdx < 4; pIdx = pIdx + 1) {
    let pF = f32(pIdx);
    let pTime = time * 0.35 + pF * 3.7;
    let startX = -0.35 + pF * 0.32;
    
    // 优美的螺旋飘零轨迹
    let fallY = 0.65 - fract(pTime * 0.18) * 1.5;
    let swayX = startX + sin(pTime * 1.6) * 0.24 + sin(pTime * 3.2) * 0.06;
    let petalPos = vec2f(swayX, fallY);

    let pLocal = uv - petalPos;
    let pAngle = pTime * 2.5 + pF * 1.7;
    let pRot = rot2D(pLocal, pAngle);

    let tumble = abs(sin(pTime * 2.1)) * 0.6 + 0.4;
    let pShape = length(pRot * vec2f(1.2, 1.0 / tumble) * 65.0) - 1.0;

    if (pShape < 0.2) {
      let pMask = smoothstep(0.1, -0.1, pShape);
      let petalGrad = mix(vec3f(0.85, 0.1, 0.2), vec3f(0.98, 0.55, 0.65), saturate(length(pRot) * 40.0));
      color = mix(color, petalGrad, pMask);
      alpha = max(alpha, pMask * 0.92);
    }
  }

  return vec4f(color, alpha);
}

// 仿古篆刻朱砂印章「傲雪」
fn drawSeal(uv: vec2f, rect: vec4f) -> vec4f {
  let sealRed = vec3f(0.82, 0.16, 0.12);
  let inRect = step(rect.x, uv.x) * step(uv.x, rect.x + rect.z) *
              step(rect.y, uv.y) * step(uv.y, rect.y + rect.w);
              
  if (inRect < 0.5) {
    return vec4f(0.0);
  }

  let local = (uv - rect.xy) / rect.zw;
  let edgeDist = min(min(local.x, 1.0 - local.x), min(local.y, 1.0 - local.y));
  let frame = smoothstep(0.05, 0.08, edgeDist);

  let grid = floor(local * 6.0);
  let h = hash2(grid);
  let charStroke = step(0.46, h.x + simplex2d(local * 22.0) * 0.15);

  let sealNoise = fbmSimplex2d(local * 30.0, 3, 2.0, 0.5) * 0.2;
  let alpha = (frame * charStroke + (1.0 - frame)) * smoothstep(0.1, 0.4, 0.5 + sealNoise);
  return vec4f(sealRed, alpha * 0.92);
}

// 右侧竖排写意题诗「遥知不是雪 为有暗香来」
fn drawPoem(uv: vec2f, topPos: vec2f) -> f32 {
  let local = (uv - topPos) * vec2f(80.0, 30.0);
  if (local.x < 0.0 || local.x > 1.2 || local.y < 0.0 || local.y > 10.0) {
    return 0.0;
  }
  let charIdx = floor(local.y);
  let charFrac = fract(local.y);
  let h = hash2(vec2f(charIdx, 7.8));
  
  let brushNoise = simplex2d(vec2f(local.x * 6.0, local.y * 12.0));
  let stroke = smoothstep(0.35, 0.75, abs(brushNoise) + h.x * 0.3) *
               smoothstep(0.05, 0.15, charFrac) * smoothstep(0.95, 0.85, charFrac) *
               smoothstep(0.05, 0.2, local.x) * smoothstep(1.15, 0.9, local.x);
  return stroke * 0.8;
}

@vertex
fn vs_main(@builtin(vertex_index) vi: u32) -> @builtin(position) vec4f {
  var corners = array<vec2f, 3>(
    vec2f(-1.0, -1.0),
    vec2f(3.0, -1.0),
    vec2f(-1.0, 3.0),
  );
  return vec4f(corners[vi], 0.0, 1.0);
}

@fragment
fn fs_main(@builtin(position) coord: vec4f) -> @location(0) vec4f {
  let aspectUv = vec2f(
    (coord.x * 2.0 - (coord.w * 1000.0 * params.aspect)) / (coord.w * 1000.0),
    1.0 - coord.y * 2.0 / (coord.w * 1000.0)
  );

  let mouseShift = params.mouse * vec2f(0.06, 0.04);
  let p = aspectUv + mouseShift;

  // 1. 冬日生宣古纸本底
  var finalColor = winterPaper(aspectUv);

  // 2. 远山雪霁图（冬日雪雾远山）
  let snowMist = fbmSimplex2d(vec2f(p.x * 1.5 + params.time * 0.02, p.y * 1.2), 3, 2.0, 0.5) * 0.5 + 0.5;
  let bgMountainH = simplex2d(vec2f(p.x * 0.55 + 1.2, 4.5)) * 0.22 + 0.18;
  if (p.y < bgMountainH) {
    let mDepth = (bgMountainH - p.y) * 2.5;
    let snowyMountain = mix(vec3f(0.85, 0.87, 0.91), vec3f(0.56, 0.61, 0.67), saturate(mDepth * 0.7));
    let fade = smoothstep(-0.2, 0.35, p.y + snowMist * 0.25);
    finalColor = mix(finalColor, snowyMountain, (1.0 - fade) * 0.42);
  }

  // 3. 居中穿插·苍劲铁骨老梅枝 (Centered Gnarled Plum Branch Architecture)
  // 主干自左下蜿蜒伸向画面视觉中心，并向中右上展开
  let n0 = vec2f(-0.95, -0.68);
  let n1 = vec2f(-0.52, -0.38);
  let n2 = vec2f(-0.12, -0.06);
  let n3 = vec2f(0.24, 0.08);
  let n4 = vec2f(0.58, 0.15);
  let n5 = vec2f(0.82, 0.19);

  // 上中侧枝群 (Upper Branches towards center-top)
  let s1 = vec2f(-0.30, 0.14);
  let s2 = vec2f(-0.06, 0.32);
  let s2b = vec2f(0.08, 0.42);
  let t1 = vec2f(-0.42, 0.26);

  // 下中侧枝群 (Lower Branches sweeping under center)
  let s3 = vec2f(0.06, -0.22);
  let s4 = vec2f(0.32, -0.32);
  let s4b = vec2f(0.48, -0.35);

  // 右上侧枝群 (Right Upper Branches)
  let s5 = vec2f(0.38, 0.30);
  let s6 = vec2f(0.54, 0.40);
  let t2 = vec2f(0.70, 0.02);

  var branchDist = 999.0;

  // 主干穿过画面核心区域
  branchDist = min(branchDist, capSDF(p, n0, n1, 0.046, 0.034));
  branchDist = min(branchDist, capSDF(p, n1, n2, 0.034, 0.024));
  branchDist = min(branchDist, capSDF(p, n2, n3, 0.024, 0.016));
  branchDist = min(branchDist, capSDF(p, n3, n4, 0.016, 0.010));
  branchDist = min(branchDist, capSDF(p, n4, n5, 0.010, 0.005));

  // 上向侧枝
  branchDist = min(branchDist, capSDF(p, n1, s1, 0.022, 0.014));
  branchDist = min(branchDist, capSDF(p, s1, s2, 0.014, 0.008));
  branchDist = min(branchDist, capSDF(p, s2, s2b, 0.008, 0.004));
  branchDist = min(branchDist, capSDF(p, s1, t1, 0.012, 0.004));

  // 下向侧枝
  branchDist = min(branchDist, capSDF(p, n2, s3, 0.018, 0.010));
  branchDist = min(branchDist, capSDF(p, s3, s4, 0.010, 0.006));
  branchDist = min(branchDist, capSDF(p, s4, s4b, 0.006, 0.003));

  // 右上侧枝
  branchDist = min(branchDist, capSDF(p, n3, s5, 0.014, 0.007));
  branchDist = min(branchDist, capSDF(p, s5, s6, 0.007, 0.003));
  branchDist = min(branchDist, capSDF(p, n4, t2, 0.009, 0.003));

  // 树皮苍老皴纹与干笔飞白
  let barkNoise = simplex2d(p * vec2f(35.0, 120.0)) * 0.005;
  let finalBranchDist = branchDist + barkNoise;

  if (finalBranchDist < 0.008) {
    let branchMask = smoothstep(0.008, -0.004, finalBranchDist);
    let barkCun = simplex2d(p * vec2f(50.0, 150.0)) * 0.5 + 0.5;
    
    // 焦墨老干色
    let woodInk = mix(vec3f(0.12, 0.11, 0.10), vec3f(0.03, 0.03, 0.035), barkCun);
    
    // 枝头积雪 (自然堆叠在树枝上脊)
    let snowOnBranch = smoothstep(-0.003, 0.012, -finalBranchDist) * step(-0.55, p.y);
    let woodColor = mix(woodInk, vec3f(0.96, 0.97, 0.99), snowOnBranch * 0.65);

    finalColor = mix(finalColor, woodColor, branchMask * 0.96);
  }

  // 4. 十二朵红梅错落绽放于画面中心及主干周围 (12 Blooming Flowers Centered Across Page)
  let flowerPos = array<vec2f, 12>(
    vec2f(-0.42, 0.26),  // Flower 0 (左上侧枝)
    vec2f(-0.06, 0.32),  // Flower 1 (中上高枝)
    vec2f(0.08, 0.42),   // Flower 2 (中央高枝盛放)
    vec2f(-0.12, -0.06), // Flower 3 (画面视觉中心主干)
    vec2f(0.24, 0.08),   // Flower 4 (中心向阳主干)
    vec2f(-0.30, 0.14),  // Flower 5 (左中主干分叉)
    vec2f(0.06, -0.22),  // Flower 6 (中下侧枝初绽)
    vec2f(0.32, -0.32),  // Flower 7 (右下垂枝盛放)
    vec2f(0.48, -0.35),  // Flower 8 (右下末梢花蕾)
    vec2f(0.38, 0.30),   // Flower 9 (右上侧枝)
    vec2f(0.54, 0.40),   // Flower 10 (右上高枝初展)
    vec2f(0.70, 0.02),   // Flower 11 (右中梢头含苞)
  );

  let flowerAngles = array<f32, 12>(
    0.25, -0.65, 0.85, 1.45, -0.35, -1.15, 0.45, -0.75, 1.10, 0.15, -0.55, 0.95
  );

  // 周期性优雅循环开花：从左至右、由内及外依次绽放
  let loopPeriod = 18.0;
  let cycleTime = fract(params.time / loopPeriod) * loopPeriod;

  for (var i = 0; i < 12; i = i + 1) {
    let startT = f32(i) * 0.9 + 0.3;
    let bloomDuration = 2.0;
    let bloomT = smoothstep(startT, startT + bloomDuration, cycleTime);
    
    // 微风轻拂花瓣摇曳
    let petalSway = sin(params.time * 2.0 + f32(i) * 1.3) * 0.04;
    let fl = drawPlumFlower(p, flowerPos[i], flowerAngles[i] + petalSway, bloomT);
    if (fl.a > 0.01) {
      finalColor = mix(finalColor, fl.rgb, fl.a);
    }
  }

  // 5. 漫天飞雪与落梅纷飞 (Falling Snow & Drifting Petals)
  let snowAndPetals = drawFallingSnowAndPetals(p, params.time);
  if (snowAndPetals.a > 0.01) {
    finalColor = mix(finalColor, snowAndPetals.rgb, snowAndPetals.a);
  }

  // 6. 右上方竖排题诗与朱印「傲雪」
  let poem = drawPoem(aspectUv, vec2f(0.78, 0.48));
  if (poem > 0.01) {
    finalColor = mix(finalColor, vec3f(0.14, 0.12, 0.12), poem);
  }

  let sealRect = vec4f(0.77, 0.14, 0.08, 0.10);
  let seal = drawSeal(aspectUv, sealRect);
  if (seal.a > 0.01) {
    finalColor = mix(finalColor, seal.rgb, seal.a);
  }

  // 7. 色调温润微调
  finalColor = finalColor * params.intensity;

  return vec4f(linearToSrgb3(tonemapAces(finalColor * 1.04)), 1.0);
}
