// 踏雪寻梅 · 寒梅初绽（Winter Snow & Blooming Plum Blossom）
//
// 意境构图：
// 1. 苍龙横斜中心：老梅树干自左下方遒劲蜿蜒穿过画面视觉中心，向上中右舒展
// 2. 疏影横斜精巧梅朵：精致小巧的红梅依主侧枝错落绽放（含苞、初绽、盛开、金蕊吐芳）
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

// 冬日生宣：冷青灰雪天，给落雪留出亮度差
fn winterPaper(uv: vec2f) -> vec3f {
  let paperBase = vec3f(0.72, 0.76, 0.80);
  let fiber1 = simplex2d(uv * 160.0) * 0.012;
  let fiber2 = simplex2d(uv * 400.0) * 0.008;
  let stain = fbmSimplex2d(uv * 2.2, 3, 2.0, 0.5) * 0.03;
  let skyGrad = mix(vec3f(0.62, 0.68, 0.74), paperBase, saturate(uv.y * 0.5 + 0.55));
  let vignette = 1.0 - length(uv * vec2f(0.55, 0.85)) * 0.18;
  return (skyGrad + fiber1 + fiber2 + stain) * vignette;
}

// 漫天细雪雾：远景密度幕，近景飞雪才有景深
fn fallingSnowVeil(uv: vec2f, time: f32) -> vec3f {
  let drift = vec2f(time * 0.07, time * 0.18);
  let far = fbmSimplex2d(uv * vec2f(7.0, 11.0) + drift, 3, 2.0, 0.5) * 0.5 + 0.5;
  let mid = fbmSimplex2d(uv * vec2f(18.0, 28.0) + drift * 1.6, 3, 2.0, 0.5) * 0.5 + 0.5;
  let density = saturate(far * 0.55 + mid * 0.35);
  let falloff = mix(0.22, 0.08, saturate(uv.y * 0.5 + 0.5));
  return vec3f(0.92, 0.95, 0.98) * density * falloff;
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

// 精致小巧单朵梅花结构发生器（含花萼、花瓣展开、花蕊与花粉）
// bloomProgress: 0.0 = 含苞花蕾, 0.5 = 展瓣初绽, 1.0 = 盛开吐蕊
fn drawPlumFlower(p: vec2f, center: vec2f, baseAngle: f32, sizeFactor: f32, bloomProgress: f32) -> vec4f {
  if (bloomProgress <= 0.001) {
    return vec4f(0.0);
  }

  let local = p - center;
  let dist = length(local);
  
  // 1. 深褐/绛紫花萼 (Calyx at the base of flower)
  let calyx = smoothstep(0.016 * sizeFactor, 0.0, dist) * step(0.0, -local.y);
  let calyxColor = vec3f(0.18, 0.08, 0.06);

  // 2. 五瓣精致梅花瓣瓣舒展 (5 Dainty Petals with Organic Unfolding)
  var petalTotal = 0.0;
  var petalColorAcc = vec3f(0.0);
  var petalWeight = 0.0;

  // 开花尺度：从 0.35(花蕾) 扩大到 1.0(盛放)
  let flowerScale = mix(0.35, 1.0, smoothstep(0.0, 0.8, bloomProgress)) * sizeFactor;
  // 展开张角：花苞闭合 -> 盛开向外舒展
  let spread = mix(0.3, 1.0, smoothstep(0.2, 1.0, bloomProgress));

  for (var k = 0; k < 5; k = k + 1) {
    let angle = baseAngle + f32(k) * (6.2831853 / 5.0);
    let pRot = rot2D(local, -angle);
    
    // 花瓣椭圆/水滴 SDF (精致小巧体量)
    let petalP = (pRot - vec2f(0.0, 0.018 * spread * flowerScale)) / (flowerScale * 0.026);
    let pDist = length(petalP * vec2f(1.15, 0.95)) - 1.0;
    
    if (pDist < 0.5) {
      let mask = smoothstep(0.08, -0.08, pDist);
      
      // 胭脂/朱砂渐变：花心深红胭脂 -> 花瓣边缘晶莹粉白
      let grad = saturate(length(petalP) * 0.65);
      let pColor = mix(
        vec3f(0.86, 0.08, 0.18), // 浓艳胭脂
        vec3f(0.98, 0.56, 0.66), // 娇嫩绯红
        grad
      );
      // 花瓣最外缘透光白晕
      let edgeShine = smoothstep(0.78, 1.0, length(petalP));
      let finalPetalColor = mix(pColor, vec3f(1.0, 0.93, 0.95), edgeShine * 0.65);

      petalColorAcc += finalPetalColor * mask;
      petalWeight += mask;
      petalTotal = max(petalTotal, mask);
    }
  }

  var flowerColor = vec3f(0.8, 0.1, 0.2);
  if (petalWeight > 0.001) {
    flowerColor = petalColorAcc / petalWeight;
  }

  // 3. 金黄花蕊与花丝 (Golden Stamens & Pistils)
  var stamenTotal = 0.0;
  if (bloomProgress > 0.4) {
    let stamenBloom = smoothstep(0.4, 0.9, bloomProgress);
    let stamenScale = 0.014 * stamenBloom * flowerScale;
    
    let sAngle = atan2(local.y, local.x);
    let stamenNoise = simplex2d(vec2f(sAngle * 4.0, dist * 140.0));
    let stamenLines = smoothstep(0.0015, 0.0, abs(sin(sAngle * 16.0)) * dist - 0.0005) *
                      smoothstep(stamenScale, stamenScale * 0.2, dist);

    let antherRing = smoothstep(0.0035, 0.0, abs(dist - stamenScale * 0.85)) * step(0.3, stamenNoise);
    let stamens = max(stamenLines, antherRing);

    let goldPollen = mix(vec3f(1.0, 0.88, 0.2), vec3f(1.0, 0.98, 0.6), antherRing);
    flowerColor = mix(flowerColor, goldPollen, stamens * stamenBloom * 0.92);
    stamenTotal = stamens * stamenBloom;
  }

  // 4. 花心深色蕊座
  let core = smoothstep(0.006 * flowerScale, 0.0, dist);
  flowerColor = mix(flowerColor, vec3f(0.45, 0.05, 0.08), core * 0.85);

  let totalAlpha = max(petalTotal, max(calyx * 0.85, stamenTotal));
  return vec4f(flowerColor, saturate(totalAlpha));
}

// 6-折径向对称真实六角冰晶雪花 SDF (Stellar Dendrite Snowflake)
fn snowflakeCrystalSDF(p: vec2f, r: f32) -> f32 {
  let dist = length(p);
  if (dist > r * 1.35) {
    return dist - r;
  }

  // 60° (pi/3) 极坐标对称折叠至 0~30° 单个半对称扇区
  let angle = atan2(p.y, p.x);
  let sector = 1.04719755; // pi / 3 = 60°
  let aMod = ((angle % sector) + sector) % sector;
  let aFold = abs(aMod - sector * 0.5); // 0 ~ 30°

  // 旋转展开至单个主冰棱轴向
  let q = vec2f(cos(aFold), sin(aFold)) * dist;

  // 1. 主干冰棱（6 根主放射针状晶棱）
  let spineW = r * 0.055;
  let dSpine = max(abs(q.y) - spineW, q.x - r);

  // 2. 主分支冰羽 (60° 侧向外展主分叉)
  let b1Pos = q - vec2f(r * 0.44, 0.0);
  let b1Rot = rot2D(b1Pos, -1.04719755); // -60°
  let dB1 = max(abs(b1Rot.y) - spineW * 0.8, max(-b1Rot.x, b1Rot.x - r * 0.36));

  // 3. 次分支小冰羽 (近梢头的次级侧分叉)
  let b2Pos = q - vec2f(r * 0.72, 0.0);
  let b2Rot = rot2D(b2Pos, -1.04719755); // -60°
  let dB2 = max(abs(b2Rot.y) - spineW * 0.7, max(-b2Rot.x, b2Rot.x - r * 0.22));

  // 4. 中心六角星晶核 (Central Hexagonal Crystal Core)
  let dCenter = max(abs(q.x * 0.866025 + q.y * 0.5) - r * 0.16, abs(q.y) - r * 0.16);

  // 5. 针梢菱形晶簇 (Tip Diamond Crystal)
  let tipPos = q - vec2f(r * 0.95, 0.0);
  let dTip = (abs(tipPos.x) + abs(tipPos.y) * 1.5) - r * 0.08;

  return min(min(min(dSpine, dB1), min(dB2, dCenter)), dTip);
}

// 具象化六角冰晶飞雪与落梅 (Geometric Crystal Snowflakes & Falling Plum Petals)
fn drawFallingSnowAndPetals(uv: vec2f, time: f32) -> vec4f {
  var color = vec3f(1.0);
  var alpha = 0.0;

  // 1. 前景 8 朵清晰可见的大型六角冰晶雪花（缓缓旋转、随风飘舞）
  for (var sIdx = 0; sIdx < 8; sIdx = sIdx + 1) {
    let sF = f32(sIdx);
    let sTime = time * 0.26 + sF * 2.87;
    let startX = -0.85 + sF * 0.25 + sin(sF * 4.3) * 0.08;

    let fallY = 0.95 - fract(sTime * 0.13) * 2.0;
    let swayX = startX + sin(sTime * 1.1 + sF) * 0.18 + sin(sTime * 2.4) * 0.05;
    let sPos = vec2f(swayX, fallY);

    let sLocal = uv - sPos;
    let sRadius = 0.038 + sin(sF * 2.4) * 0.012 + 0.012; // 具象大雪花尺寸
    let spinDir = select(-1.0, 1.0, (sIdx & 1) == 0);
    let sRot = rot2D(sLocal, time * (0.32 + sF * 0.12) * spinDir);

    let d = snowflakeCrystalSDF(sRot, sRadius);
    if (d < 0.015) {
      let core = smoothstep(0.002, -0.002, d);
      let halo = smoothstep(0.012, 0.0, d) * 0.45;
      let sMask = max(core, halo);

      let flakeColor = mix(vec3f(0.88, 0.94, 1.0), vec3f(1.0, 1.0, 1.0), core);
      color = mix(color, flakeColor, sMask * 0.94);
      alpha = max(alpha, sMask * 0.94);
    }
  }

  // 2. 中景 10 朵中型六角晶体雪花（丰富空间层次）
  for (var mIdx = 0; mIdx < 10; mIdx = mIdx + 1) {
    let mF = f32(mIdx);
    let mTime = time * 0.32 + mF * 1.93;
    let startX = -0.90 + mF * 0.20 + sin(mF * 3.1) * 0.06;

    let fallY = 0.95 - fract(mTime * 0.17) * 2.0;
    let swayX = startX + sin(mTime * 1.3 + mF) * 0.14;
    let mPos = vec2f(swayX, fallY);

    let mLocal = uv - mPos;
    let mRadius = 0.022 + sin(mF * 3.7) * 0.006 + 0.004; // 中型晶花
    let spinDir = select(-1.0, 1.0, (mIdx & 1) == 0);
    let mRot = rot2D(mLocal, time * (0.45 + mF * 0.1) * spinDir);

    let d = snowflakeCrystalSDF(mRot, mRadius);
    if (d < 0.010) {
      let mMask = smoothstep(0.0025, -0.002, d);
      let midColor = vec3f(0.92, 0.96, 1.0);
      color = mix(color, midColor, mMask * 0.82);
      alpha = max(alpha, mMask * 0.82);
    }
  }

  // 3. 远景少量稀疏微雪尘粒子（点缀深处背景）
  let scale = 7.0;
  let wind = sin(time * 0.8 + uv.y * 2.0) * 0.08 + uv.y * 0.08;
  let sPos = vec2f(uv.x * params.aspect - wind, uv.y + time * 0.18);
  let grid = floor(sPos * scale);
  let cell = fract(sPos * scale) - 0.5;
  let h = hash2(grid + vec2f(44.2, 88.6));

  if (h.x > 0.65) {
    let flakeOffset = (h - 0.5) * 0.5;
    let flakeDist = length(cell - flakeOffset);
    let flakeSize = 0.05 + h.y * 0.04;
    let flakeMask = smoothstep(flakeSize, flakeSize * 0.2, flakeDist);
    let snowLight = mix(vec3f(0.85, 0.90, 0.96), vec3f(1.0, 1.0, 1.0), h.y);
    color = mix(color, snowLight, flakeMask * 0.4);
    alpha = max(alpha, flakeMask * 0.35);
  }

  // 4. 随风飞舞的 4 枚精致落梅花瓣 (Fluttering Red Petals)
  for (var pIdx = 0; pIdx < 4; pIdx = pIdx + 1) {
    let pF = f32(pIdx);
    let pTime = time * 0.35 + pF * 3.7;
    let startX = -0.35 + pF * 0.32;
    
    let fallY = 0.65 - fract(pTime * 0.18) * 1.5;
    let swayX = startX + sin(pTime * 1.6) * 0.24 + sin(pTime * 3.2) * 0.06;
    let petalPos = vec2f(swayX, fallY);

    let pLocal = uv - petalPos;
    let pAngle = pTime * 2.5 + pF * 1.7;
    let pRot = rot2D(pLocal, pAngle);

    let tumble = abs(sin(pTime * 2.1)) * 0.6 + 0.4;
    let pShape = length(pRot * vec2f(1.2, 1.0 / tumble) * 135.0) - 1.0;

    if (pShape < 0.2) {
      let pMask = smoothstep(0.1, -0.1, pShape);
      let petalGrad = mix(vec3f(0.85, 0.1, 0.2), vec3f(0.98, 0.55, 0.65), saturate(length(pRot) * 80.0));
      color = mix(color, petalGrad, pMask);
      alpha = max(alpha, pMask * 0.92);
    }
  }

  return vec4f(color, alpha);
}

@fragment
fn fs_main(@location(0) uv: vec2f) -> @location(0) vec4f {
  let aspectUv = vec2f((uv.x - 0.5) * params.aspect, 0.5 - uv.y) * 2.0;

  let mouseShift = params.mouse * vec2f(0.06, 0.04);
  let p = aspectUv + mouseShift;

  // 1. 冬日生宣古纸本底
  var finalColor = winterPaper(aspectUv);

  // 2. 远山雪霁图（冬日雪雾远山）
  let snowMist = fbmSimplex2d(vec2f(p.x * 1.5 + params.time * 0.02, p.y * 1.2), 3, 2.0, 0.5) * 0.5 + 0.5;
  let bgMountainH = simplex2d(vec2f(p.x * 0.55 + 1.2, 4.5)) * 0.22 + 0.18;
  if (p.y < bgMountainH) {
    let mDepth = (bgMountainH - p.y) * 2.5;
    let snowyMountain = mix(vec3f(0.78, 0.82, 0.86), vec3f(0.48, 0.54, 0.60), saturate(mDepth * 0.7));
    let fade = smoothstep(-0.2, 0.35, p.y + snowMist * 0.25);
    finalColor = mix(finalColor, snowyMountain, (1.0 - fade) * 0.38);
  }

  // 2b. 漫天细雪雾幕，先铺远景再叠近雪
  let veil = fallingSnowVeil(aspectUv, params.time);
  finalColor = mix(finalColor, vec3f(0.93, 0.96, 0.99), saturate(length(veil) * 1.8));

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
  branchDist = min(branchDist, capSDF(p, n0, n1, 0.038, 0.028));
  branchDist = min(branchDist, capSDF(p, n1, n2, 0.028, 0.020));
  branchDist = min(branchDist, capSDF(p, n2, n3, 0.020, 0.014));
  branchDist = min(branchDist, capSDF(p, n3, n4, 0.014, 0.009));
  branchDist = min(branchDist, capSDF(p, n4, n5, 0.009, 0.004));

  // 上向侧枝
  branchDist = min(branchDist, capSDF(p, n1, s1, 0.018, 0.011));
  branchDist = min(branchDist, capSDF(p, s1, s2, 0.011, 0.006));
  branchDist = min(branchDist, capSDF(p, s2, s2b, 0.006, 0.003));
  branchDist = min(branchDist, capSDF(p, s1, t1, 0.009, 0.003));

  // 下向侧枝
  branchDist = min(branchDist, capSDF(p, n2, s3, 0.015, 0.008));
  branchDist = min(branchDist, capSDF(p, s3, s4, 0.008, 0.005));
  branchDist = min(branchDist, capSDF(p, s4, s4b, 0.005, 0.003));

  // 右上侧枝
  branchDist = min(branchDist, capSDF(p, n3, s5, 0.011, 0.006));
  branchDist = min(branchDist, capSDF(p, s5, s6, 0.006, 0.003));
  branchDist = min(branchDist, capSDF(p, n4, t2, 0.008, 0.003));

  // 树皮苍老皴纹与干笔飞白
  let barkNoise = simplex2d(p * vec2f(35.0, 120.0)) * 0.004;
  let finalBranchDist = branchDist + barkNoise;

  if (finalBranchDist < 0.007) {
    let branchMask = smoothstep(0.007, -0.003, finalBranchDist);
    let barkCun = simplex2d(p * vec2f(50.0, 150.0)) * 0.5 + 0.5;
    
    // 焦墨老干色
    let woodInk = mix(vec3f(0.12, 0.11, 0.10), vec3f(0.03, 0.03, 0.035), barkCun);
    
    // 枝头积雪 (自然堆叠在树枝上脊)
    let snowOnBranch = smoothstep(-0.003, 0.010, -finalBranchDist) * step(-0.55, p.y);
    let woodColor = mix(woodInk, vec3f(0.96, 0.97, 0.99), snowOnBranch * 0.65);

    finalColor = mix(finalColor, woodColor, branchMask * 0.96);
  }

  // 4. 精巧红梅错落绽放于画面中心及主侧枝（15 朵疏密有致的花朵与花蕾）
  let flowerPos = array<vec2f, 15>(
    vec2f(-0.42, 0.26),  // 0: 左上初展
    vec2f(-0.06, 0.32),  // 1: 中上高枝盛放
    vec2f(0.08, 0.42),   // 2: 中央顶梢盛开
    vec2f(-0.12, -0.06), // 3: 中心主干繁花
    vec2f(0.24, 0.08),   // 4: 中心向阳盛开
    vec2f(-0.30, 0.14),  // 5: 左中分叉盛放
    vec2f(0.06, -0.22),  // 6: 中下侧枝初展
    vec2f(0.32, -0.32),  // 7: 右下垂枝盛开
    vec2f(0.48, -0.35),  // 8: 右下末梢花蕾
    vec2f(0.38, 0.30),   // 9: 右上侧枝娇艳
    vec2f(0.54, 0.40),   // 10: 右上顶梢初绽
    vec2f(0.70, 0.02),   // 11: 右中梢头含苞
    vec2f(0.58, 0.15),   // 12: 右侧主枝繁花
    vec2f(-0.20, 0.22),  // 13: 左上副枝含苞
    vec2f(0.82, 0.19),   // 14: 枝头极细新苞
  );

  let flowerAngles = array<f32, 15>(
    0.25, -0.65, 0.85, 1.45, -0.35, -1.15, 0.45, -0.75, 1.10, 0.15, -0.55, 0.95, 0.30, -0.80, -0.40
  );

  // 花朵尺寸比例：大花 (~1.0)、中花 (~0.75)、小蕾 (~0.55)
  let flowerSizes = array<f32, 15>(
    0.85, 1.05, 0.90, 1.15, 1.10, 0.95, 0.80, 1.00, 0.60, 0.90, 0.75, 0.65, 0.95, 0.70, 0.55
  );

  // 周期性优雅循环开花：由内及外、由主干向梢头依次绽放
  let loopPeriod = 18.0;
  let cycleTime = fract(params.time / loopPeriod) * loopPeriod;

  for (var i = 0; i < 15; i = i + 1) {
    let startT = f32(i) * 0.75 + 0.2;
    let bloomDuration = 1.8;
    let bloomT = smoothstep(startT, startT + bloomDuration, cycleTime);
    
    // 微风轻拂花瓣摇曳
    let petalSway = sin(params.time * 2.0 + f32(i) * 1.3) * 0.04;
    let fl = drawPlumFlower(p, flowerPos[i], flowerAngles[i] + petalSway, flowerSizes[i], bloomT);
    if (fl.a > 0.01) {
      finalColor = mix(finalColor, fl.rgb, fl.a);
    }
  }

  // 5. 漫天飞雪与落梅纷飞 (Falling Snow & Drifting Petals)
  let snowAndPetals = drawFallingSnowAndPetals(p, params.time);
  if (snowAndPetals.a > 0.01) {
    finalColor = mix(finalColor, snowAndPetals.rgb, snowAndPetals.a);
  }

  // 6. 色调温润微调
  finalColor = finalColor * params.intensity;

  return vec4f(linearToSrgb3(tonemapAces(finalColor * 1.04)), 1.0);
}
