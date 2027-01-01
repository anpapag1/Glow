// Half a snowflake, with its heart on the edge. Its six arms are one arm, turned: q is the point, seen from the heart.
// Gives back the light of the ice, and of the ends that are still growing.
static float2 flake(float2 q, float whole, float grown, float gap, float turn, float seed) {
  float far = length(q), tip = whole * grown;
  if (far > tip + 12.0) return float2(0.0);
  const float sixth = M_PI_F / 3.0;
  float angle = atan2(q.x, q.y) + turn; angle -= sixth * round(angle / sixth);
  float along = far * cos(angle), out_ = abs(far * sin(angle));
  float arm = exp(-out_ * out_ / mix(1.6, 0.5, saturate(along / whole))) * smoothstep(tip + 1.0, tip - 2.0, along);

  // Needles leave the arm at sixty degrees. Which one could reach this point, and where on it is that?
  float from = along - out_ * 0.577, n = max(round(from / gap), 1.0), root = n * gap;
  float off = (from - root) * 0.866, on = out_ * 1.155 + (from - root) * 0.5;
  float most = min(root * 0.62, (whole - root) * 0.95) * (0.45 + 0.55 * kit::random(n * 3.1 + seed));
  float reach = most * smoothstep(0.0, 0.30, (tip - root) / whole);
  float needle = exp(-off * off / 0.55) * smoothstep(reach + 1.0, reach - 2.0, on) * step(1.0, reach);

  // And a plate of thin ice between the arms, near the heart.
  float plate = whole * (0.20 + 0.10 * kit::random(seed + 4.0)) * min(grown * 1.6, 1.0), rim = along - plate;
  float glass = exp(-rim * rim / 0.8) * 0.7 + smoothstep(1.0, -1.0, rim) * 0.14;

  float ends = exp(-abs(along - tip) / 5.0) * arm + exp(-abs(on - reach) / 3.0) * needle * 0.6;
  return float2(arm + needle * 0.8 + glass, ends);
}

float4 effect(float2 p, Glow glow, Controls my) {
  float up = glow.size.y - p.y, wide = my.height * 0.80, column = floor(p.x / wide);
  float3 light = float3(0.0);

  // One flake to a column. Only the near ones can reach this point.
  for (int i = -2; i <= 2 && up < my.height; i++) {
    float n = column + float(i), a = kit::random(n + 2.3), b = kit::random(n * 1.9 + 7.1);
    float x = (n + 0.5 + (b - 0.5) * 0.7) * wide, far = kit::along(float2(x, 0.0), glow);
    float whole = my.height * (0.38 + 0.62 * a * a);
    float grown = glow.leaving ? 1.0 - smoothstep(0.0, 1.0, (glow.progress - (1.0 - far) * 0.30) / 0.55)
                               : 1.0 - pow(1.0 - saturate((glow.progress - far * 0.30 - b * 0.06) / 0.40), 2.6);
    if (grown <= 0.01) continue;
    float2 c = flake(float2(p.x - x, up + 2.0), whole, grown, my.gap, (b - 0.5) * 1.0, n);
    light += mix(my.ice, my.glint, 0.10 + 0.50 * up / my.height) * c.x * (0.45 + 0.40 * a) + my.glint * c.y * 0.9;
  }

  // Once it stands, a glint passes over it from the cable. Then it melts.
  float pass = (kit::along(p, glow) + up / glow.size.x - (glow.progress - 0.40) * 3.2) / 0.11;
  if (!glow.leaving) light *= (1.0 + 1.5 * exp(-pass * pass)) * (1.0 - smoothstep(0.66, 0.96, glow.progress));
  float here = glow.leaving ? 1.0 - glow.progress : smoothstep(0.0, 0.25, glow.progress - kit::along(p, glow) * 0.30);
  light += my.ice * (kit::line(up, 3.5) * 0.9 + kit::line(up, 26.0) * 0.30) * here * (1.0 - smoothstep(0.70, 1.0, glow.progress));
  return float4(light * kit::fade(glow, 0.1, 0.2), 0.0);
}
