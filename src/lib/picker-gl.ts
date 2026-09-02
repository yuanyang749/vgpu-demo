// WebGL 驱动的超通透晶体折射与量子流光导航栏
// 具备极高透明度、物理高光倒角、彩虹棱镜色散与弹簧惯性滑块。

export interface PickerGlController {
  setActive(index: number): void;
  dispose(): void;
}

const VERTEX_SHADER = `#version 300 es
precision highp float;
in vec2 a_position;
out vec2 v_uv;
void main() {
  v_uv = a_position * 0.5 + 0.5;
  v_uv.y = 1.0 - v_uv.y; // 匹配屏幕坐标 (0在顶部)
  gl_Position = vec4(a_position, 0.0, 1.0);
}
`;

const FRAGMENT_SHADER = `#version 300 es
precision highp float;

in vec2 v_uv;
out vec4 fragColor;

uniform vec2 u_resolution;
uniform float u_time;
uniform vec4 u_active;   // x, y, width, height in screen pixels
uniform vec4 u_hover;    // x, y, width, height in screen pixels
uniform float u_hover_alpha;
uniform vec3 u_click;    // x, y, timeSinceClick
uniform float u_dpr;

// 2D 矩形 SDF (带圆角)
float roundedBoxSDF(vec2 p, vec2 b, vec4 r) {
  r.xy = (p.x > 0.0) ? r.xy : r.zw;
  r.x  = (p.y > 0.0) ? r.x  : r.y;
  vec2 q = abs(p) - b + r.x;
  return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r.x;
}

// 简易哈希与高斯流体噪声
float hash12(vec2 p) {
  vec3 p3  = fract(vec3(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  float a = hash12(i);
  float b = hash12(i + vec2(1.0, 0.0));
  float c = hash12(i + vec2(0.0, 1.0));
  float d = hash12(i + vec2(1.0, 1.0));
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(a, b, u.x) + (c - a) * u.y * (1.0 - u.x) + (d - b) * u.x * u.y;
}

void main() {
  vec2 pixelCoord = v_uv * u_resolution;
  
  // 1. 底栏大圆角胶囊容器 SDF
  vec2 dockCenter = u_resolution * 0.5;
  vec2 dockHalf = (u_resolution - vec2(2.0)) * 0.5;
  float dockRadius = dockHalf.y;
  float dockDist = roundedBoxSDF(pixelCoord - dockCenter, dockHalf, vec4(dockRadius));

  if (dockDist > 1.5) {
    discard;
  }

  // 2. Active 滑块胶囊 SDF
  vec2 activeCenter = u_active.xy + u_active.zw * 0.5;
  vec2 activeHalf = u_active.zw * 0.5;
  float activeRadius = activeHalf.y;
  float activeDist = roundedBoxSDF(pixelCoord - activeCenter, activeHalf, vec4(activeRadius));

  // 3. Hover 预览胶囊 SDF
  vec2 hoverCenter = u_hover.xy + u_hover.zw * 0.5;
  vec2 hoverHalf = u_hover.zw * 0.5;
  float hoverRadius = hoverHalf.y;
  float hoverDist = roundedBoxSDF(pixelCoord - hoverCenter, hoverHalf, vec4(hoverRadius));

  // 4. 超通透晶体基底（完全去除发灰的厚底色，保持透明空灵）
  vec3 col = vec3(0.0);
  float alpha = 0.0;

  // 5. 极微弱的晶体流光折射 (Subtle Caustics)
  float flow = noise(v_uv * vec2(8.0, 3.0) + vec2(u_time * 0.18, -u_time * 0.08));
  col += vec3(0.45, 0.7, 1.0) * flow * 0.06;
  alpha += flow * 0.025;

  // 6. Hover 悬停探照光晕
  if (u_hover_alpha > 0.001) {
    float hGlow = smoothstep(16.0, -2.0, hoverDist);
    col += vec3(0.5, 0.75, 1.0) * hGlow * u_hover_alpha * 0.35;
    alpha += hGlow * u_hover_alpha * 0.22;
  }

  // 7. Active 晶体滑块：高透光亮白 + 量子彩虹棱镜色散
  if (activeDist < 24.0) {
    float innerMask = smoothstep(0.5, -0.5, activeDist);
    
    // 动态彩虹色散
    float angle = atan(pixelCoord.y - activeCenter.y, pixelCoord.x - activeCenter.x);
    float hue = fract(angle / 6.2831853 + u_time * 0.08);
    vec3 rainbow = 0.5 + 0.5 * cos(hue * 6.2831853 + vec3(0.0, 2.1, 4.2));

    // 滑块主体：高反差乳白微光晶体
    vec3 pillFill = mix(vec3(0.98, 0.99, 1.0), vec3(0.85, 0.93, 1.0), clamp((pixelCoord.y - u_active.y) / max(1.0, u_active.w), 0.0, 1.0));
    
    // 顶部镜面高光 (Top Specular Highlight)
    float topShine = smoothstep(2.5, 0.0, abs(pixelCoord.y - (u_active.y + 2.5))) * smoothstep(0.0, -1.0, activeDist);
    pillFill += vec3(1.0) * topShine * 0.4;

    // 内边缘色散折射
    float innerRim = smoothstep(-2.0, 0.0, activeDist) * smoothstep(0.5, -0.5, activeDist);
    pillFill += rainbow * innerRim * 0.25;

    col = mix(col, pillFill, innerMask);
    alpha = mix(alpha, 0.95, innerMask);

    // 滑块外部柔和光晕 (Outer Halo Aura)
    float aura = smoothstep(22.0, 0.0, activeDist);
    vec3 auraColor = mix(vec3(0.4, 0.75, 1.0), rainbow, 0.5);
    col += auraColor * aura * 0.55;
    alpha = max(alpha, aura * 0.45);

    // 棱镜外圈细线 (Prism Rim)
    float rim = smoothstep(2.2, 0.0, abs(activeDist));
    col += rainbow * rim * 0.65;
    alpha = max(alpha, rim * 0.7);
  }

  // 8. 点击波纹激波 (Click Shockwave)
  if (u_click.z < 1.0) {
    float waveDist = length(pixelCoord - u_click.xy);
    float waveRadius = u_click.z * 220.0;
    float waveWidth = 20.0;
    float wave = smoothstep(waveWidth, 0.0, abs(waveDist - waveRadius));
    float fade = (1.0 - u_click.z);
    col += vec3(0.6, 0.9, 1.0) * wave * fade * 0.8;
    alpha = max(alpha, wave * fade * 0.5);
  }

  // 9. 晶莹边框棱镜反光 (Top pure highlight, bottom ambient reflection)
  float borderDist = abs(dockDist);
  float borderAlpha = smoothstep(1.5, 0.0, borderDist);
  float topHighlight = smoothstep(1.2, 0.0, abs(dockDist)) * smoothstep(dockHalf.y * 1.5, 0.0, pixelCoord.y);
  float bottomRefract = smoothstep(1.2, 0.0, abs(dockDist)) * smoothstep(0.0, dockHalf.y * 1.5, pixelCoord.y);
  
  col += vec3(1.0, 1.0, 1.0) * topHighlight * 0.7;
  col += vec3(0.45, 0.7, 1.0) * bottomRefract * 0.35;
  alpha = max(alpha, borderAlpha * (topHighlight * 0.7 + bottomRefract * 0.35));

  // 抗锯齿边缘裁剪
  float dockMask = smoothstep(0.5, -0.5, dockDist);
  fragColor = vec4(col, alpha * dockMask);
}
`;

export function initPickerGl(pickerEl: HTMLElement): PickerGlController {
  const canvas = document.createElement("canvas");
  canvas.className = "picker-gl-canvas";
  canvas.setAttribute("aria-hidden", "true");
  pickerEl.prepend(canvas);

  const gl = canvas.getContext("webgl2", {
    alpha: true,
    antialias: true,
    premultipliedAlpha: false,
    powerPreference: "low-power",
  });

  if (!gl) {
    return {
      setActive(): void {},
      dispose(): void {
        canvas.remove();
      },
    };
  }

  function compileShader(src: string, type: number): WebGLShader {
    const s = gl!.createShader(type)!;
    gl!.shaderSource(s, src);
    gl!.compileShader(s);
    if (!gl!.getShaderParameter(s, gl!.COMPILE_STATUS)) {
      const err = gl!.getShaderInfoLog(s);
      gl!.deleteShader(s);
      throw new Error(`Shader compile failed: ${err}`);
    }
    return s;
  }

  const vs = compileShader(VERTEX_SHADER, gl.VERTEX_SHADER);
  const fs = compileShader(FRAGMENT_SHADER, gl.FRAGMENT_SHADER);
  const program = gl.createProgram()!;
  gl.attachShader(program, vs);
  gl.attachShader(program, fs);
  gl.linkProgram(program);

  if (!gl.getProgramParameter(program, gl.LINK_STATUS)) {
    console.error(gl.getProgramInfoLog(program));
    return {
      setActive(): void {},
      dispose(): void {
        canvas.remove();
      },
    };
  }

  gl.useProgram(program);

  const quadBuf = gl.createBuffer();
  gl.bindBuffer(gl.ARRAY_BUFFER, quadBuf);
  gl.bufferData(
    gl.ARRAY_BUFFER,
    new Float32Array([-1, -1, 1, -1, -1, 1, -1, 1, 1, -1, 1, 1]),
    gl.STATIC_DRAW,
  );

  const posLoc = gl.getAttribLocation(program, "a_position");
  gl.enableVertexAttribArray(posLoc);
  gl.vertexAttribPointer(posLoc, 2, gl.FLOAT, false, 0, 0);

  const uResLoc = gl.getUniformLocation(program, "u_resolution");
  const uTimeLoc = gl.getUniformLocation(program, "u_time");
  const uActiveLoc = gl.getUniformLocation(program, "u_active");
  const uHoverLoc = gl.getUniformLocation(program, "u_hover");
  const uHoverAlphaLoc = gl.getUniformLocation(program, "u_hover_alpha");
  const uClickLoc = gl.getUniformLocation(program, "u_click");
  const uDprLoc = gl.getUniformLocation(program, "u_dpr");

  const currentActive = { x: 0, y: 0, w: 0, h: 0 };
  const targetActive = { x: 0, y: 0, w: 0, h: 0 };
  const currentHover = { x: 0, y: 0, w: 0, h: 0 };
  const targetHover = { x: 0, y: 0, w: 0, h: 0 };
  let hoverAlpha = 0;
  let targetHoverAlpha = 0;

  const clickEffect = { x: 0, y: 0, time: 2.0 };
  let lastClickTime = -100;

  let activeIdx = 0;
  let rafId = 0;
  let isDisposed = false;
  const startTime = performance.now();

  function updateTargetRects(): void {
    const buttons = pickerEl.querySelectorAll<HTMLButtonElement>("button");
    const dockRect = pickerEl.getBoundingClientRect();
    if (dockRect.width === 0 || dockRect.height === 0) return;

    const activeBtn = buttons[activeIdx];
    if (activeBtn) {
      const bRect = activeBtn.getBoundingClientRect();
      targetActive.x = bRect.left - dockRect.left;
      targetActive.y = bRect.top - dockRect.top;
      targetActive.w = bRect.width;
      targetActive.h = bRect.height;
    }
  }

  pickerEl.addEventListener("pointermove", (e) => {
    const dockRect = pickerEl.getBoundingClientRect();
    const btn = (e.target as HTMLElement).closest("button");
    if (btn && pickerEl.contains(btn)) {
      const bRect = btn.getBoundingClientRect();
      targetHover.x = bRect.left - dockRect.left;
      targetHover.y = bRect.top - dockRect.top;
      targetHover.w = bRect.width;
      targetHover.h = bRect.height;
      targetHoverAlpha = 1.0;
    } else {
      targetHoverAlpha = 0.0;
    }
  });

  pickerEl.addEventListener("pointerleave", () => {
    targetHoverAlpha = 0.0;
  });

  pickerEl.addEventListener("click", (e) => {
    const btn = (e.target as HTMLElement).closest("button");
    if (btn && pickerEl.contains(btn)) {
      const dockRect = pickerEl.getBoundingClientRect();
      clickEffect.x = e.clientX - dockRect.left;
      clickEffect.y = e.clientY - dockRect.top;
      lastClickTime = performance.now();
    }
  });

  function resize(): void {
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    const w = pickerEl.clientWidth;
    const h = pickerEl.clientHeight;
    if (w === 0 || h === 0) return;

    const pw = Math.round(w * dpr);
    const ph = Math.round(h * dpr);

    if (canvas.width !== pw || canvas.height !== ph) {
      canvas.width = pw;
      canvas.height = ph;
      gl!.viewport(0, 0, pw, ph);
    }
  }

  let initialized = false;

  function render(): void {
    if (isDisposed) return;
    rafId = requestAnimationFrame(render);

    resize();
    updateTargetRects();

    const now = performance.now();
    const elapsed = (now - startTime) / 1000;

    if (!initialized && targetActive.w > 0) {
      currentActive.x = targetActive.x;
      currentActive.y = targetActive.y;
      currentActive.w = targetActive.w;
      currentActive.h = targetActive.h;
      currentHover.x = targetHover.x;
      currentHover.y = targetHover.y;
      currentHover.w = targetHover.w;
      currentHover.h = targetHover.h;
      initialized = true;
    } else {
      const dx = targetActive.x - currentActive.x;
      const dw = targetActive.w - currentActive.w;
      // 轨道滚动时目标矩形会跳变，过小的跟随系数会让指示器看起来卡住
      const speed = Math.abs(dx) + Math.abs(dw) > 48 ? 0.38 : 0.16;
      currentActive.x += dx * speed;
      currentActive.y += (targetActive.y - currentActive.y) * speed;
      currentActive.w += dw * speed;
      currentActive.h += (targetActive.h - currentActive.h) * speed;

      currentHover.x += (targetHover.x - currentHover.x) * 0.22;
      currentHover.y += (targetHover.y - currentHover.y) * 0.22;
      currentHover.w += (targetHover.w - currentHover.w) * 0.22;
      currentHover.h += (targetHover.h - currentHover.h) * 0.22;
      hoverAlpha += (targetHoverAlpha - hoverAlpha) * 0.15;
    }

    const clickProgress = (now - lastClickTime) / 600;

    gl!.useProgram(program);
    gl!.uniform2f(uResLoc, pickerEl.clientWidth, pickerEl.clientHeight);
    gl!.uniform1f(uTimeLoc, elapsed);
    gl!.uniform4f(
      uActiveLoc,
      currentActive.x,
      currentActive.y,
      currentActive.w,
      currentActive.h,
    );
    gl!.uniform4f(
      uHoverLoc,
      currentHover.x,
      currentHover.y,
      currentHover.w,
      currentHover.h,
    );
    gl!.uniform1f(uHoverAlphaLoc, hoverAlpha);
    gl!.uniform3f(
      uClickLoc,
      clickEffect.x,
      clickEffect.y,
      Math.min(1.0, Math.max(0.0, clickProgress)),
    );
    gl!.uniform1f(uDprLoc, Math.min(window.devicePixelRatio || 1, 2));

    gl!.drawArrays(gl!.TRIANGLES, 0, 6);
  }

  rafId = requestAnimationFrame(render);

  return {
    setActive(index: number): void {
      activeIdx = index;
      updateTargetRects();
    },
    dispose(): void {
      isDisposed = true;
      cancelAnimationFrame(rafId);
      gl.deleteProgram(program);
      gl.deleteShader(vs);
      gl.deleteShader(fs);
      gl.deleteBuffer(quadBuf);
      canvas.remove();
    },
  };
}
