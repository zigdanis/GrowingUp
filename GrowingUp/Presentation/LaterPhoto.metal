// Photo filters for a photo shown before the day it was taken ("a photo from later").
// Each shader changes the photo layer itself and draws nothing else; `amount` 0 returns the photo unchanged and the
// way in and out is a plain cross-fade. Colours arrive premultiplied and gamma-encoded (sRGB); photos are opaque, so
// alpha only matters on a clipped edge. Colour is held to 0…1 on the way in and on the way out, so a wide-colour
// photo loses whatever it has outside sRGB from the first moment a filter is on.
// Every `smoothstep` here has its edges in ascending order; a falling edge is written as 1 - smoothstep.
//
// Shared arguments:
//   bounds   the photo layer's rectangle, in points (`.boundingRect`)
//   amount   0…1
//   scale    the display scale, so dots and grain are sized in device pixels
// Structure is sized from `unit`, the layer's width over a 190 pt mosaic tile, so a full-screen page shows the same
// picture, larger. The visual constants of each filter are listed at the top of its section.

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// MARK: Helpers ---------------------------------------------------------------------------------------------------------

static inline float luma(float3 c) { return dot(c, float3(0.299, 0.587, 0.114)); }

static inline float hash12(float2 p) {
    float3 p3 = fract(float3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

static inline float valueNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash12(i), hash12(i + float2(1, 0)), f.x),
               mix(hash12(i + float2(0, 1)), hash12(i + float2(1, 1)), f.x), f.y);
}

/// The colour without its alpha, held to 0…1: a wide-colour photo can carry values outside that range, and the
/// curves below (powers, hue maths) are only defined inside it.
static inline float3 unpremultiplied(half4 color) {
    return color.a > 0.0h ? clamp(float3(color.rgb) / float(color.a), 0.0, 1.0) : float3(0.0);
}

/// Every shader returns through here, so no channel leaves 0…1 at any `amount`, the fade in and out included.
static inline half4 premultiplied(float3 rgb, half alpha) {
    return half4(half3(clamp(rgb, 0.0, 1.0)) * alpha, alpha);
}

static inline float3 saturated(float3 c, float s) { return mix(float3(luma(c)), c, s); }

/// The colour `c` at luminance `target`, losing saturation instead of clipping when a channel would pass 1.
static inline float3 atLuminance(float3 c, float target) {
    float3 x = c * target / max(luma(c), 0.001);
    float over = max(max(x.r, x.g), x.b);
    if (over > 1.0) {
        x = mix(float3(target), x, clamp((1.0 - target) / max(over - target, 0.001), 0.0, 1.0));
    }
    return x;
}

/// Film grain that never moves: clumps of `size` device pixels with single-pixel specks in them, seeded by the pixel's
/// own place in the layer. Returns roughly -1…1 around 0.
static inline float filmGrain(float2 px, float size, float salt) {
    float2 p = px / size + salt * 17.31;
    float clump = valueNoise(p) + 0.6 * valueNoise(p * 2.17 + 31.7);
    float speck = hash12(floor(px) + salt * 101.0);
    return (clump - 0.8) * 1.6 + (speck - 0.5) * 0.7;
}

/// Reads the layer without leaving it, so offsets never pull in the transparent outside.
static inline float3 insideSample(SwiftUI::Layer layer, float2 p, float4 bounds, float scale) {
    float2 inset = float2(0.5 / scale);
    p = clamp(p, bounds.xy + inset, bounds.xy + bounds.zw - inset);
    return unpremultiplied(layer.sample(p));
}

static inline float3 rgbToHSV(float3 c) {
    float4 k = float4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
    float4 p = mix(float4(c.bg, k.wz), float4(c.gb, k.xy), step(c.b, c.g));
    float4 q = mix(float4(p.xyw, c.r), float4(c.r, p.yzx), step(p.x, c.r));
    float d = q.x - min(q.w, q.y);
    return float3(abs(q.z + (q.w - q.y) / (6.0 * d + 1.0e-6)), d / (q.x + 1.0e-6), q.x);
}

static inline float3 hsvToRGB(float3 c) {
    float3 p = abs(fract(c.xxx + float3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
    return c.z * mix(float3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

/// One plate of a halftone screen: round dots on a grid turned by `angle`, grown with `value`, 1 where ink lands.
static inline float halftone(float2 u, float pitch, float angle, float value, float scale) {
    float s = sin(angle);
    float c = cos(angle);
    float2 f = fract(float2(c * u.x + s * u.y, -s * u.x + c * u.y) / pitch) - 0.5;
    float radius = sqrt(clamp(value, 0.0, 1.0)) * 0.74;
    float soft = 0.75 / (pitch * scale);
    return (1.0 - smoothstep(radius - soft, radius + soft, length(f))) * step(0.004, value);
}

// MARK: Inks shared by Riso and Ink split ---------------------------------------------------------------------------------
// Three inks on cream paper, and a second pass of blue for the darkest lines. The plates are cut by tone, with the
// photo's own warmth and coldness only leaning them, so a grey, dark or cool photo prints as fully as a warm one:
//   blue     the shadows, and whatever is cold
//   coral    whatever is warm (skin, fur, wood), deeper the darker it is, and a little of every middle tone
//   yellow   pale and middle tones of whatever is not warm, in place of blue, so the frame stays light

constant float3 inkPaper = float3(0.972, 0.945, 0.875);
constant float3 inkYellow = float3(1.00, 0.80, 0.26);
constant float3 inkCoral = float3(1.00, 0.38, 0.35);
constant float3 inkBlue = float3(0.03, 0.40, 0.72);
/// What the second pass of blue leaves of the print under it: a deep navy line.
constant float3 inkKey = float3(0.16, 0.22, 0.42);
/// How much the darks are lifted before the plates are cut.
constant float inkShadowLift = 0.18;

/// How warm a colour is for its tone; skin, fur and wood score highest.
static inline float inkWarmth(float3 c, float l) { return max(c.r - 0.5 * (c.g + c.b), 0.0) / (0.40 + 0.60 * l); }

/// 0…1: how much a colour is treated as skin, fur or wood.
static inline float inkWarmSkin(float3 c, float l) { return clamp(inkWarmth(c, l) * 2.4, 0.0, 1.0); }

/// (yellow, coral, blue), each 0…1, as continuous tone.
static inline float3 inkPlates(float3 c) {
    float l = luma(c);
    float d = 1.0 - l;
    d *= 1.0 - inkShadowLift * d;

    float warm = inkWarmth(c, l);
    float warmSkin = inkWarmSkin(c, l);
    float cold = clamp((c.b - c.r) * 1.8, 0.0, 1.0);
    float green = clamp((c.g - max(c.r, c.b)) * 4.0, 0.0, 1.0);

    float blue = smoothstep(0.50, 0.90, d) * (1.0 - 0.40 * warmSkin) + 0.45 * cold * smoothstep(0.12, 0.55, d)
        + 0.35 * warmSkin * smoothstep(0.35, 0.75, d);
    float middle = smoothstep(0.10, 0.35, d) * (1.0 - smoothstep(0.55, 0.85, d));
    float coral = 0.02 + 0.70 * warm + 0.45 * warmSkin * smoothstep(0.25, 0.70, d) + 0.13 * middle * (1.0 - cold)
        + 0.28 * d * d * d * d;
    float yellow = smoothstep(0.0, 0.25, d) * (1.0 - smoothstep(0.62, 0.94, d)) * (0.30 - 0.26 * warmSkin) * (1.0 - 0.8 * cold)
        + 0.35 * green * smoothstep(0.15, 0.45, d);
    // Yellow steps back where blue prints, so blue stays blue instead of turning slate.
    yellow *= 1.0 - 0.8 * clamp(blue, 0.0, 1.0);
    return clamp(float3(yellow, coral, blue), 0.0, float3(1.0, 0.95, 1.0));
}

static inline float3 inkPrint(float3 paper, float3 plates) {
    return paper * mix(float3(1.0), inkYellow, plates.x) * mix(float3(1.0), inkCoral, plates.y) * mix(float3(1.0), inkBlue, plates.z);
}

static inline float3 paperAt(float2 u, float scale) {
    return inkPaper * (1.0 + 0.02 * (hash12(floor(u * scale)) - 0.5));
}

// MARK: Riso ------------------------------------------------------------------------------------------------------------
// A risograph print of the photo. On top of the plates:
//   a key line prints whatever is darker than its surroundings (lashes, pupils, a nose, the line of a mouth) solid, in
//     deep navy, measured against how dark the surroundings are, so eyes still draw on a dark photo; the very darkest
//     tones take some of it too;
//   a catchlight inside something dark, and anything light that is much lighter than its surroundings (teeth, the
//     white of an eye), prints nothing and is bare paper; soft highlights on skin are not light enough to count;
//   the print is shaded a little by the photo's own local contrast, so faces keep their modelling;
//   faint detail in pale areas is printed stronger, so a washed-out photo keeps its shapes;
//   the screens are fine and grow slowly with the layer; dense shadows fill solid and a light blue prints as an even
//     tint; a flat place (a wall, a sky, the blur behind a subject) prints as an even tint whatever its tone, so the
//     screen shows where the photo has texture and on skin and fur, and never as a mesh on a wall.

/// A dot every this many points on a mosaic tile; it grows with the layer's width to the power `risoDotGrowth`.
constant float risoDotPitch = 1.5;
constant float risoDotGrowth = 0.45;
/// The screen never gets finer than this many device pixels, so dots stay round on 2x displays.
constant float risoMinDotPixels = 4.0;
/// How much of each plate is dots; the rest is continuous tone. Yellow, coral, blue.
constant float3 risoScreen = float3(0.30, 0.45, 0.62);
constant float3 risoScreenAngles = float3(1.31, 0.26, 0.785);
/// Radius of the ring of six reads the key line, bare paper and shading are measured against, in points on a tile.
constant float risoRing = 2.6;
/// How far the blue plate is printed out of register, in points on a tile.
constant float2 risoMisregister = float2(0.75, -0.45);
/// How much of the navy second pass the very darkest tones take, so dark hair stays a dark mass.
constant float risoDeepTone = 0.45;
/// A place is flat when tone varies by less than the first value across the ring, and textured from the second on.
/// Flat places print blue and yellow as an even tint, and coral too unless it is skin or fur (by `risoFlatCoral`).
constant float2 risoFlatRange = float2(0.035, 0.11);
constant float risoFlatCoral = 0.7;

[[ stitchable ]] half4 laterPhotoRiso(float2 position, SwiftUI::Layer layer, float4 bounds, float amount, float scale) {
    half4 here = layer.sample(position);
    float3 c = unpremultiplied(here);
    float2 u = position - bounds.xy;
    float unit = clamp(bounds.z / 190.0, 0.25, 6.0);
    float grow = pow(unit, risoDotGrowth);

    float l = luma(c);
    float ring = 0.0;
    float low = l;
    float high = l;
    for (int k = 0; k < 6; k++) {
        float angle = 1.0472 * float(k) + 0.5;
        float around = luma(insideSample(layer, position + risoRing * unit * float2(cos(angle), sin(angle)), bounds, scale));
        ring += around;
        low = min(low, around);
        high = max(high, around);
    }
    ring /= 6.0;
    float flat = 1.0 - smoothstep(risoFlatRange.x, risoFlatRange.y, high - low);
    float key = smoothstep(0.20, 0.55, (ring - l) / (ring + 0.04)) * (1.0 - smoothstep(0.38, 0.58, l));
    float catchlight = smoothstep(0.9, 1.6, (l - ring) / (ring + 0.04)) * (1.0 - smoothstep(0.22, 0.40, ring))
        * smoothstep(0.10, 0.22, l);
    // Skin highlights are warm; teeth and the white of an eye are not.
    float warmLight = smoothstep(0.10, 0.22, c.r - 0.5 * (c.g + c.b));
    float bare = max(smoothstep(0.12, 0.24, l - ring) * smoothstep(0.55, 0.75, l) * (1.0 - warmLight), catchlight);
    float faint = clamp((ring - l) * 5.0, 0.0, 0.35) * smoothstep(0.55, 0.80, l);

    float3 plates = inkPlates(c);
    plates.z = inkPlates(insideSample(layer, position + risoMisregister * grow * amount, bounds, scale)).z;
    plates.x += faint;
    plates.y += 0.4 * faint;

    float pitch = max(risoDotPitch * grow, risoMinDotPixels / scale);
    float density = 0.94 + 0.06 * valueNoise(u / (0.9 * grow));
    float solid = smoothstep(0.45, 0.78, plates.z);
    float3 screen = risoScreen * (1.0 - flat * float3(1.0, risoFlatCoral * (1.0 - inkWarmSkin(c, l)), 1.0));
    plates.x = mix(plates.x, halftone(u, pitch, risoScreenAngles.x, plates.x, scale), screen.x) * density;
    plates.y = mix(plates.y, halftone(u, pitch, risoScreenAngles.y, plates.y, scale), screen.y) * density;
    // A light blue prints as an even tint: sparse blue dots over a warm tone would read as a grey mesh on a flat wall.
    float tint = 1.0 - smoothstep(0.12, 0.40, plates.z);
    plates.z = mix(plates.z, halftone(u, pitch, risoScreenAngles.z, plates.z, scale), screen.z * (1.0 - solid) * (1.0 - tint))
        * density;
    plates *= 1.0 - bare;

    float3 print = inkPrint(paperAt(u, scale), clamp(plates, 0.0, 1.0));
    print *= clamp(1.0 + 1.2 * (l - ring), 0.78, 1.0) * (1.0 - bare) + bare;
    float deep = risoDeepTone * smoothstep(0.78, 0.97, 1.0 - l);
    print *= mix(float3(1.0), inkKey, max(0.95 * key, deep) * (1.0 - bare));
    return premultiplied(mix(c, print, amount), here.a);
}

// MARK: Ink split -------------------------------------------------------------------------------------------------------
// The same inks with no dots and nothing read from around the pixel: a flat spot-colour print. The plates are cut
// steeper, a deep navy key ink is cut from tone alone, and the tones are gathered into a few flat steps. The print
// then takes the photo's own brightness back, with the darks a little lifted, so it is never paler or flatter than
// the photo. Skin and fur are the exception to the steps: they shade smoothly, with less coral in their middle
// tones, so a face has no hard-edged red patches. Hair, clothes and background keep the poster look.

/// How many flat steps the tones are gathered into, and how far (0 leaves them smooth).
constant float splitSteps = 5.0;
constant float splitFlatness = 0.65;
/// How much steeper than Riso's the plates are cut.
constant float splitSteepness = 0.4;
/// How much of the navy key the darkest tones take, how much the darks are lifted, and how much of its colour the
/// print keeps once it takes the photo's brightness back (inks darkened to a photo's tones come out too loud).
constant float splitKey = 0.50;
constant float splitShadowLift = 0.24;
constant float splitSaturation = 1.12;
/// How much blue steps back on warm colours, so shadows on skin stay warm instead of turning blue.
constant float splitWarmHold = 0.55;
/// On skin and fur (warm and not dark): how much of the stepping and steepening is taken away, so faces shade
/// smoothly, and how much coral is taken out of their middle tones.
constant float splitSkinFeather = 0.9;
constant float splitSkinEase = 0.28;
/// Colourless things are split by tone into three inks, so a grey photo prints in amber, rose and blue instead of
/// tan and navy: yellow only in the upper middle tones, this much coral in the middle, this much blue from the lower
/// middle down.
constant float splitNeutralCoral = 0.38;
constant float splitNeutralBlue = 0.70;

[[ stitchable ]] half4 laterPhotoInkSplit(float2 position, half4 color, float4 bounds, float amount, float scale) {
    float2 u = position - bounds.xy;
    float3 c = unpremultiplied(color);
    float l = clamp(luma(c), 0.0, 1.0);

    float d = 1.0 - l;
    float warmSkin = inkWarmSkin(c, l);
    float skin = warmSkin * smoothstep(0.22, 0.42, l);
    float neutral = 1.0 - smoothstep(0.06, 0.22, max(max(c.r, c.g), c.b) - min(min(c.r, c.g), c.b));
    float upper = smoothstep(0.10, 0.26, d) * (1.0 - smoothstep(0.34, 0.50, d));
    float middle = smoothstep(0.28, 0.42, d) * (1.0 - smoothstep(0.55, 0.72, d));
    float lower = smoothstep(0.48, 0.74, d);

    float3 plates = inkPlates(c);
    plates = mix(plates, plates * plates * (3.0 - 2.0 * plates), splitSteepness * (1.0 - splitSkinFeather * skin));
    plates.z *= 1.0 - splitWarmHold * max(plates.y, warmSkin);
    plates.y *= 1.0 - splitSkinEase * skin * smoothstep(0.12, 0.45, d);
    plates.x = mix(plates.x, min(plates.x * 1.4, 1.0) * upper, neutral);
    plates.y = plates.y * (1.0 - 0.6 * neutral * lower) + splitNeutralCoral * neutral * middle;
    plates.z = max(plates.z, splitNeutralBlue * neutral * lower);
    float3 paper = paperAt(u, scale);
    float3 print = inkPrint(paper, plates) * mix(float3(1.0), inkKey, splitKey * smoothstep(0.66, 0.92, 1.0 - l));

    float t = l * splitSteps;
    float stepped = (floor(t) + smoothstep(0.32, 0.68, fract(t))) / splitSteps;
    float dark = 1.0 - mix(l, stepped, splitFlatness * (1.0 - splitSkinFeather * skin));
    float tone = (1.0 - dark * (1.0 - splitShadowLift * dark)) * luma(inkPaper);
    float3 x = min(saturated(atLuminance(print, tone), splitSaturation), paper);

    return premultiplied(mix(c, x, amount), color.a);
}

// MARK: Aerochrome ------------------------------------------------------------------------------------------------------
// False-colour film as one smooth colour map over the whole frame, subject included. Hue is bent continuously: warm
// hues, skin and fur among them, all move one even step towards rose; green goes to pink, teal to violet, blue to
// indigo. The less colour a pixel has, the more it takes a tint that follows its tone (indigo shadows, rose middle,
// amber lights, almost none in whites). Tones are then lifted by a gamma, subject and background alike, so a dark
// photo comes out brighter with its contrast intact, never as a veil. One thing is read from around the pixel: a green or blue thing enclosed by skin or fur,
// an iris, keeps its hue.

/// How far warm hues move towards rose, as a fraction of the colour wheel.
constant float aeroWarmStep = 0.06;
/// The tint colourless things take: its hue in shadows, middle tones and lights, and its strength.
constant float3 aeroToneHues = float3(0.68, 0.93, 1.10);
constant float aeroToneSaturation = 0.42;
/// Tones are lifted by this gamma, which brightens dark photos most and keeps their contrast; black stays black.
constant float aeroLift = 0.74;
/// How much violet light is left in the very darkest tones.
constant float3 aeroShadowGlow = float3(0.035, 0.02, 0.07);
/// Radii of the two rings that look for skin or fur round a pixel, in points on a tile.
constant float2 aeroRings = float2(4.5, 9.5);
constant float aeroGrain = 0.035;

static inline float falseHue(float h) {
    if (h < 0.125) return h - aeroWarmStep;
    if (h < 0.175) return mix(0.125 - aeroWarmStep, -0.05, smoothstep(0.125, 0.175, h));
    if (h < 0.45) return mix(-0.05, -0.12, (h - 0.175) / 0.275);
    if (h < 0.60) return mix(-0.12, -0.31, (h - 0.45) / 0.15);
    if (h < 0.75) return mix(-0.31, -0.28, (h - 0.60) / 0.15);
    if (h < 0.97) return mix(-0.28, -0.03 - aeroWarmStep, (h - 0.75) / 0.22);
    return h - 1.0 - aeroWarmStep;
}

/// How much a colour belongs to skin, fur, hair or wood: a red-to-amber hue with some saturation. 0…1.
static inline float warmth(float3 c) {
    float3 hsv = rgbToHSV(c);
    float hue = (1.0 - smoothstep(0.110, 0.150, hsv.x)) + smoothstep(0.955, 0.985, hsv.x);
    return clamp(hue, 0.0, 1.0) * smoothstep(0.07, 0.17, hsv.y) * smoothstep(0.02, 0.10, hsv.z);
}

/// How much of a pixel's surroundings is skin or fur, on two rings. Background beside a subject scores under a half.
static inline float warmAround(SwiftUI::Layer layer, float2 position, float4 bounds, float scale, float unit) {
    float near = 0.0;
    for (int k = 0; k < 4; k++) {
        float angle = 1.5708 * float(k) + 0.3;
        near += warmth(insideSample(layer, position + aeroRings.x * unit * float2(cos(angle), sin(angle)), bounds, scale));
    }
    float far = 0.0;
    for (int k = 0; k < 6; k++) {
        float angle = 1.0472 * float(k) + 0.8;
        far += warmth(insideSample(layer, position + aeroRings.y * unit * float2(cos(angle), sin(angle)), bounds, scale));
    }
    return max(near / 4.0, far / 6.0);
}

[[ stitchable ]] half4 laterPhotoAerochrome(float2 position, SwiftUI::Layer layer, float4 bounds, float amount, float scale) {
    float2 u = position - bounds.xy;
    float unit = clamp(bounds.z / 190.0, 0.25, 2.5);
    half4 here = layer.sample(position);
    float3 c = unpremultiplied(here);
    float3 hsv = rgbToHSV(c);
    float l = clamp(luma(c), 0.0, 1.0);

    float isWarm = (1.0 - smoothstep(0.10, 0.16, hsv.x)) + smoothstep(0.93, 0.98, hsv.x);
    float3 coloured = hsvToRGB(float3(fract(falseHue(hsv.x)), clamp(hsv.y * 0.95 + 0.08 * (1.0 - isWarm), 0.0, 0.82), hsv.z));
    float toneHue = mix(mix(aeroToneHues.x, aeroToneHues.y, smoothstep(0.12, 0.48, l)), aeroToneHues.z, smoothstep(0.48, 0.85, l));
    float toneSaturation = mix(aeroToneSaturation, 0.10, smoothstep(0.72, 0.96, l));
    float3 toned = hsvToRGB(float3(fract(toneHue), toneSaturation, hsv.z));
    float3 x = atLuminance(mix(coloured, toned, 1.0 - smoothstep(0.06, 0.34, hsv.y)), pow(l, aeroLift));

    // An iris: green to blue, even a pale one, with skin or fur all round it.
    float cool = smoothstep(0.13, 0.18, hsv.x) * (1.0 - smoothstep(0.75, 0.80, hsv.x)) * smoothstep(0.04, 0.10, hsv.y);
    // The rings are only read where there is a green or blue pixel to decide about.
    float keepIris = cool > 0.001 ? smoothstep(0.40, 0.70, warmAround(layer, position, bounds, scale, unit)) * cool : 0.0;

    x = mix(x, pow(c, float3(aeroLift)), keepIris);
    x = 1.0 - (1.0 - clamp(x, 0.0, 1.0)) * (1.0 - aeroShadowGlow * (1.0 - smoothstep(0.0, 0.30, l)));
    x += aeroGrain * filmGrain(u * scale, scale * 0.6 * sqrt(unit), 9.0);

    return premultiplied(mix(c, x, amount), here.a);
}
