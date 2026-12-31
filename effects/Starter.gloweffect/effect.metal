// Says what colour the point p of the screen is, right now.
//
//   p      where, in points from the top left corner
//   glow   the moment: glow.time, glow.progress (0 to 1), glow.size, glow.notch, glow.side, glow.leaving
//   my     the controls from effect.json
//
// Give back float4(red, green, blue, 0). Black is nothing. Save the file and look at Glow's settings.
float4 effect(float2 p, Glow glow, Controls my) {
  float up = glow.size.y - p.y;                         // how far from the bottom edge
  float light = kit::line(up, my.width);                // bright at the edge, fading upwards

  // Runs out from the cable; when something is pulled out, it draws back.
  float reach = glow.leaving ? 1.0 - glow.progress : smoothstep(0.0, 0.5, glow.progress);
  light *= 1.0 - smoothstep(reach * 1.2 - 0.2, reach * 1.2, kit::along(p, glow));

  light *= kit::fade(glow, 0.15, 0.6);
  return float4(my.hue * light, 0);
}
