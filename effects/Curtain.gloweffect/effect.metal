// A wake effect starts with the screen black. The fourth number is how much of that black is left here:
// 1 hides the desktop, 0 shows it.
float4 effect(float2 p, Glow glow, Controls my) {
  float far = abs(p.x - glow.notch.x), k = glow.progress;
  float open = (k * k * (3.0 - 2.0 * k)) * (glow.size.x * 0.5 + 160.0);
  float edge = open + sin(p.y / 70.0 + glow.time * 2.5) * my.folds * smoothstep(0.0, 0.2, k) - 30.0;

  float dark = smoothstep(edge - 26.0, edge + 26.0, far);
  float seam = exp(-abs(far - edge) / 16.0) * smoothstep(0.0, 0.12, k);
  float hem = exp(-abs(far - edge) / 70.0) * smoothstep(0.0, 0.12, k) * 0.35;
  return float4(my.hue * (seam * 0.8 + hem) + seam * seam * 0.25, dark);
}
