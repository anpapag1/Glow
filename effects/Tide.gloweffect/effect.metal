float4 effect(float2 p, Glow glow, Controls my) {
  float up = glow.size.y - p.y, x = kit::along(p, glow);
  float front = glow.leaving ? 1.25 * (1.0 - glow.progress) : 1.25 * (1.0 - pow(1.0 - min(glow.progress / 0.75, 1.0), 2.0));
  float wet = smoothstep(0.0, 0.25, front - x);

  // Two swells of different length keep it from looking like a drawn sine.
  float swell = 0.62 + 0.24 * sin(p.x / 92.0 - glow.time * 3.0) + 0.14 * sin(p.x / 37.0 + glow.time * 2.1);
  float top = my.height * wet * swell;

  float inside = smoothstep(top + 3.0, top - 3.0, up) * wet;
  float foam = exp(-abs(up - top) / 5.0) * wet;
  float3 light = my.deep * inside * (0.20 + 0.45 * up / max(top, 1.0)) + my.shallow * foam * 0.85 + my.deep * kit::line(up, 9.0) * wet * 0.5;
  return float4(light * kit::fade(glow, 0.12, 0.8), 0);
}
