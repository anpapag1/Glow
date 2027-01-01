// The fourth number is how much of the black is left: each slat gets thinner as it turns, and the desktop shows between them.
float4 effect(float2 p, Glow glow, Controls my) {
  float tall = glow.size.y / round(my.slats), id = floor(p.y / tall), from = (p.y / tall - id - 0.5) * tall;
  float low = (id + 0.5) * tall / glow.size.y, k = glow.progress;

  // The top one starts, the rest follow.
  float s = smoothstep(0.0, 1.0, (k * 1.5 - low * 0.62) / 0.80), turn = s * M_PI_F * 0.5;
  if (s <= 0.0 || s >= 1.0) return float4(0.0, 0.0, 0.0, 1.0 - s);
  float line = max(2.5, fwidth(p.y));                       // never thinner than a pixel, or it would shimmer in a small preview
  float half_ = tall * 0.5 * cos(turn) + line * 0.5 * (1.0 - s), edge = abs(from) - half_;        // above 0 in the gap
  float slat = smoothstep(line * 0.4, line * -0.4, edge) * (1.0 - smoothstep(0.90, 1.0, s));

  // The cords that hold them, thin and dark against the light.
  float cord = abs(abs(p.x - glow.size.x * 0.5) - glow.size.x * 0.31);
  slat = max(slat, (1.0 - smoothstep(line * 0.3, line * 0.6, cord)) * 0.75 * (1.0 - smoothstep(0.55, 0.95, s)));

  // The sun stands a little to one side and comes in at a slant; the light is strongest in the narrowest gap.
  float across = (p.x - glow.size.x * (0.62 - 0.10 * k) + (p.y - glow.size.y * 0.5) * 0.35) / (glow.size.x * 0.34);
  float beam = 0.22 + 0.78 * exp(-across * across), slit = smoothstep(0.0, 0.10, s) * (1.0 - smoothstep(0.35, 0.95, s));
  float gap = max(edge, 0.0), on = max(-edge, 0.0);
  float3 light = mix(my.sun, float3(1.0), 0.35) * exp(-gap / line) * (1.0 - slat) * 0.9 * slit;
  light += my.sun * (1.0 - slat) * 0.30 * slit;
  float top = mix(1.0, 0.35, smoothstep(-0.25, 0.25, from / tall));                       // some of it falls on the slat, more from above
  light += my.sun * (exp(-on / (tall * 0.14)) * 0.55 + max(0.0, 0.10 - 0.2 * on / tall)) * slat * top * slit;
  return float4(light * beam, slat);
}
