// The look of a photo shown before the day it was taken ("a photo from later"): a hologram. The photo goes grey with a
// little more contrast, then takes the hue and saturation of a diagonal rainbow while keeping its own brightness, so the
// face reads clearly but the colours could never be that day's picture. It changes the photo layer only and draws
// nothing else; `amount` 0 returns the photo unchanged.
//
// Colours arrive premultiplied and gamma-encoded (sRGB); photos are opaque, so alpha only matters on a clipped edge.
// The hologram is held to 0…1; the photo it fades from is passed through untouched.
//
// Arguments:
//   bounds   the photo layer's rectangle, in points (`.boundingRect`)
//   amount   0…1, a cross-fade from the photo to the full look

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// MARK: Look ------------------------------------------------------------------------------------------------------------

/// The rainbow, from the top-left corner to the bottom-right: pink, orchid, lilac, periwinkle, sky, mint.
constant float3 rainbow[6] = {
    float3(1.000, 0.416, 0.835),
    float3(0.780, 0.455, 0.910),
    float3(0.678, 0.549, 1.000),
    float3(0.529, 0.584, 0.910),
    float3(0.580, 0.816, 1.000),
    float3(0.478, 1.000, 0.757),
};
/// The rainbow's direction, as a CSS angle: 0° points up, 90° right.
constant float rainbowAngle = 115.0;
/// How far the grey photo is pushed apart around middle grey before it is coloured.
constant float contrast = 1.2;
/// How much of the coloured photo covers the grey one.
constant float tint = 0.85;

// MARK: Helpers ---------------------------------------------------------------------------------------------------------

/// The colour without its alpha, held to 0…1.
static inline float3 unpremultiplied(half4 color) {
    return color.a > 0.0h ? clamp(float3(color.rgb) / float(color.a), 0.0, 1.0) : float3(0.0);
}

static inline half4 premultiplied(float3 rgb, half alpha) {
    return half4(half3(clamp(rgb, 0.0, 1.0)) * alpha, alpha);
}

/// Luminosity as the "color" blend mode measures it.
static inline float blendLum(float3 c) { return dot(c, float3(0.3, 0.59, 0.11)); }

/// `c` moved to luminosity `l`, its channels pulled back into 0…1 around that luminosity: the "color" blend mode's
/// SetLum and ClipColor.
static inline float3 atLum(float3 c, float l) {
    c += l - blendLum(c);
    float lum = blendLum(c);
    float lo = min(min(c.r, c.g), c.b);
    float hi = max(max(c.r, c.g), c.b);
    if (lo < 0.0) { c = lum + (c - lum) * lum / max(lum - lo, 1.0e-4); }
    if (hi > 1.0) { c = lum + (c - lum) * (1.0 - lum) / max(hi - lum, 1.0e-4); }
    return c;
}

/// The rainbow at `t`, 0…1 along its direction.
static inline float3 rainbowAt(float t) {
    float x = clamp(t, 0.0, 1.0) * 5.0;
    int i = min(int(x), 4);
    return mix(rainbow[i], rainbow[i + 1], x - float(i));
}

// MARK: Hologram --------------------------------------------------------------------------------------------------------

[[ stitchable ]] half4 laterPhotoHologram(float2 position, half4 color, float4 bounds, float amount) {
    float3 photo = unpremultiplied(color);

    float grey = clamp((dot(photo, float3(0.2126, 0.7152, 0.0722)) - 0.5) * contrast + 0.5, 0.0, 1.0);

    // A CSS linear-gradient: the line runs through the centre and is just long enough to reach both far corners.
    float angle = rainbowAngle * M_PI_F / 180.0;
    float2 direction = float2(sin(angle), -cos(angle));
    float2 size = bounds.zw;
    float span = abs(size.x * direction.x) + abs(size.y * direction.y);
    float t = dot(position - (bounds.xy + size * 0.5), direction) / max(span, 1.0) + 0.5;

    float3 hologram = mix(float3(grey), atLum(rainbowAt(t), grey), tint);
    // The photo side of the fade is the untouched input, so a wide-colour photo does not jump as the look comes on.
    return mix(color, premultiplied(hologram, color.a), half(clamp(amount, 0.0, 1.0)));
}
