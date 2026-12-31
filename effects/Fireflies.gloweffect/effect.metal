float4 effect(float2 p, Glow glow, Controls my) {
  float up = glow.size.y - p.y;
  float3 light = float3(0);

  // The screen is cut into columns with one firefly each; only the near ones can reach this point.
  float column = floor(p.x / my.gap);
  for (int i = -1; i <= 1; i++) {
    float n = column + i, a = kit::random(n + 3.7), b = kit::random(n * 1.7 + 11.3);
    float x = (n + 0.5 + (a - 0.5) * 0.7) * my.gap;
    float wait = kit::along(float2(x, 0), glow) * glow.duration * 0.28 + b * glow.duration * 0.15;
    float life = (glow.time - wait) / (glow.duration * 0.55);
    if (life <= 0.0 || life >= 1.0) continue;

    float climb = 1.0 - pow(1.0 - life, 2.0);
    float high = my.rise * (0.35 + 0.65 * b) * (glow.leaving ? 1.0 - climb : climb);
    x += sin(life * 5.0 + a * 6.28) * 9.0;

    float d = length(p - float2(x, glow.size.y - 5.0 - high)), shine = sin(life * M_PI_F);
    light += shine * (my.hue * exp(-d / 13.0) * 0.9 + mix(my.hue, float3(1), 0.6) * exp(-d * d / 9.0));
  }

  // A low warmth along the edge that they come out of.
  light += my.hue * kit::line(up, 11.0) * 0.5 * kit::fade(glow, 0.4, 1.0);
  return float4(light, 0);
}
