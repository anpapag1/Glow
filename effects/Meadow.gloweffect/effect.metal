float4 effect(float2 p, Glow glow, Controls my) {
  const float apart = 9.0;
  float up = glow.size.y - p.y, k = glow.progress;
  float away = glow.side > 0.5 && glow.side < 1.5 ? -1.0 : 1.0;              // the wind blows from the cable
  if (glow.side > 1.5) away = p.x < glow.size.x * 0.5 ? -1.0 : 1.0;
  float ground = glow.leaving ? 1.0 - k : smoothstep(0.0, 0.25, k * 1.1 - kit::along(p, glow) * 0.30);
  float3 light = my.root * (kit::line(up, 4.0) * 0.7 + kit::line(up, 30.0) * 0.22) * ground;

  // A gust goes through the grass once, and it swings back after it.
  float since = k * 2.1 - 0.55 - kit::along(p, glow), gust = exp(-since * since / 0.022), after = since > 0.0 ? exp(-since * 5.0) * sin(since * 16.0) : 0.0;
  float wind = away * (my.wind * (0.12 + 0.85 * gust - 0.22 * after) - (glow.leaving ? 0.5 * smoothstep(0.0, 0.5, k) : 0.0));

  // A blade leans over its neighbours, so those on both sides are looked at too; above the grass there is nothing to look for.
  float column = floor(p.x / apart), high = my.height * (0.30 + 0.35 * kit::noise(p.x / 70.0)), most = (high + my.height * 0.35) * 1.08;
  for (int i = -4; i <= 4 && up < most; i++) {
    float n = column + float(i), a = kit::random(n + 5.3), b = kit::random(n * 1.3 + 1.9);
    float x = (n + 0.5 + (b - 0.5) * 0.9) * apart, far = kit::along(float2(x, 0.0), glow);

    // Up one after the other, a little too far and back; away again in the same order.
    float s = saturate((k - far * 0.30 - b * 0.05) / 0.26), grown = 1.0 - pow(1.0 - s, 3.0) * cos(s * 4.5);
    grown *= 1.0 - smoothstep(0.0, 1.0, (k - 0.66 - far * 0.10) / 0.24);
    if (glow.leaving) grown = 1.0 - smoothstep(0.0, 1.0, (k - (1.0 - far) * 0.35 - b * 0.05) / 0.45);
    float tall = (high + my.height * 0.35 * a) * grown;
    if (tall < 1.0 || up > tall || abs(p.x - x) > 36.0 * up * up / (tall * tall) * 1.6 + 7.0) continue;

    // Every blade has a bow of its own, and the wind adds to it.
    float push = (a - 0.45) * 0.55 + 0.05 * sin(glow.time * 2.4 + n * 0.7) + wind;
    float bend = clamp(push, -0.9, 0.9) * min(tall, 40.0);
    tall *= 1.0 - 0.22 * push * push;                                         // what leans is lower

    float h = saturate(up / tall), d = p.x - x - bend * h * h, slope = 2.0 * bend * h / tall;
    float near = d / sqrt(1.0 + slope * slope), wide = mix(2.1, 0.45, h) * (0.7 + 0.5 * b);
    float blade = exp(-near * near / (wide * wide)) * smoothstep(tall + 0.5, tall - 2.5, up);
    light += mix(my.root, my.tip, h * sqrt(h)) * blade * (0.18 + 0.85 * h) * (0.25 + 0.75 * b * b) * (1.0 + 0.8 * gust);
  }

  return float4(light * kit::fade(glow, 0.1, 0.5), 0.0);
}
