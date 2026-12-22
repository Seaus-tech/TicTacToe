#include <metal_stdlib>
using namespace metal;

#if defined(NEOGRID_WATCH) || defined(__ENVIRONMENT_WATCH_OS_VERSION_MIN_REQUIRED__)
// watchOS Metal SDKs do not ship the SwiftUI<->Metal layer interop header, and
// the watch UI always renders with the "None" glass mode (see GlassCapability
// in View+Glass.swift). Compile a same-named stub so the generated
// ShaderLibrary symbol still exists for Swift type-checking.
[[ stitchable ]]
half4 realLiquidGlassRegion(
    float2 position,
    float4 glassRect,
    float cornerRadius,
    float ior,
    float thickness,
    float dispersion
) {
    return half4(0.0h, 0.0h, 0.0h, 0.0h);
}
#else
#include <SwiftUI/SwiftUI_Metal.h>

// ---------------------------------------------------------------------------
// Geometry helpers
// ---------------------------------------------------------------------------
static float sdRoundedBox(float2 p, float2 b, float r) {
    float2 q = abs(p) - b + r;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

// Dome surface normal of the glass lens: the bevel profile uses a smooth
// cosine falloff so the rim curvature stays continuous (no faceted edges).
static float3 domeNormal(float2 p, float2 halfSize, float r, float bevelWidth) {
    const float eps = 1.0;
    float d  = sdRoundedBox(p, halfSize, r);
    float dx = sdRoundedBox(p + float2(eps, 0.0), halfSize, r) - d;
    float dy = sdRoundedBox(p + float2(0.0, eps), halfSize, r) - d;

    float2 grad = normalize(float2(dx, dy) + 1e-5);
    float inset = clamp(-d, 0.0, bevelWidth);
    float t = 1.0 - (inset / bevelWidth);
    float slope = sin(t * 1.5707963 * 0.92); // slightly wider polished rim

    float2 xy = grad * slope;
    float z = sqrt(max(0.001, 1.0 - dot(xy, xy)));
    return normalize(float3(xy, z));
}

static float2 rotate2(float2 v, float radians) {
    float s = sin(radians);
    float c = cos(radians);
    return float2(c * v.x - s * v.y, s * v.x + c * v.y);
}

// ---------------------------------------------------------------------------
// Liquid Glass approximation for OS 18-and-older devices.
//
// The shader reproduces the visual pillars of Apple's Liquid Glass material:
//   1. Frosted diffusion of the backdrop behind the lens (multi-ring blur).
//   2. Chromatic refraction: per-wavelength UV offsets through a dome normal,
//      including barrel lens warp that magnifies content near the rim.
//   3. Schlick fresnel rim sheen plus two specular lobes (key + rim light)
//      and a directional sheen band, mimicking the moving highlight of glass.
//   4. Gentle saturation/contrast lift of the refracted content.
// ---------------------------------------------------------------------------
[[ stitchable ]]
half4 realLiquidGlassRegion(
    float2 position,
    SwiftUI::Layer layer,
    float4 glassRect,     // x, y, width, height of the glass lens in layer space
    float cornerRadius,
    float ior,            // Index of Refraction (1.52 = crown glass)
    float thickness,      // Optical depth in points
    float dispersion      // Chromatic aberration (RGB split)
) {
    float2 size = glassRect.zw;
    if (size.x <= 0.0 || size.y <= 0.0) {
        return layer.sample(position);
    }

    float2 center = glassRect.xy + size * 0.5;
    float2 p = position - center;
    float2 halfSize = size * 0.5;

    float maxRadius = min(halfSize.x, halfSize.y);
    float r = clamp(cornerRadius, 0.0, maxRadius);
    float dist = sdRoundedBox(p, halfSize, r);

    // Pass background straight through outside the lens.
    if (dist > 0.0) {
        return layer.sample(position);
    }

    // Feathered lens mask so the glass fades in across the bevel.
    float alphaMask = smoothstep(0.0, -1.4, dist);

    float bevelWidth = clamp(thickness * 1.55, 6.0, maxRadius);
    float3 normal = domeNormal(p, halfSize, r, bevelWidth);
    float3 viewDir = float3(0.0, 0.0, -1.0);

    // ------------------------------------------------------------------
    // 1) Frosted diffusion: center tap + two rotated sample rings
    //    approximates the Gaussian backdrop blur of real glass.
    // ------------------------------------------------------------------
    float blurRadius = clamp(thickness * 0.42, 1.5, 15.0);

    half4 frost = layer.sample(position);
    float weightSum = 1.0;

    for (int ring = 0; ring < 2; ring++) {
        float ringRadius = blurRadius * (ring == 0 ? 0.62 : 1.38);
        float baseAngle = (ring == 0 ? 0.2618 : 0.5236); // staggered phases
        for (int t = 0; t < 6; t++) {
            float a = baseAngle + (float(t) * 6.2831853 / 6.0);
            float2 offset = rotate2(float2(ringRadius, 0.0), a);
            frost += layer.sample(position + offset);
            weightSum += 1.0;
        }
    }
    frost = half4(half3(float3(frost.rgb) / weightSum), frost.a);

    // ------------------------------------------------------------------
    // 2) Chromatic refraction with per-wavelength offsets + rim lens warp.
    // ------------------------------------------------------------------
    float etaBase = 1.0 / max(1.05, ior);
    float3 nR = normal;
    float3 nG = normalize(normal + float3(0.0, 0.0, 0.035 * sign(normal.z)));
    float3 nB = normalize(normal - float3(0.0, 0.0, 0.035 * sign(normal.z)));

    float3 refractR = refract(viewDir, nR, etaBase * (1.0 + dispersion * 0.5));
    float3 refractG = refract(viewDir, nG, etaBase);
    float3 refractB = refract(viewDir, nB, etaBase * (1.0 - dispersion * 0.5));

    float depthScale = thickness * 0.85;
    float2 offsetR = (refractR.xy / max(0.18, abs(refractR.z))) * depthScale;
    float2 offsetG = (refractG.xy / max(0.18, abs(refractG.z))) * depthScale;
    float2 offsetB = (refractB.xy / max(0.18, abs(refractB.z))) * depthScale;

    // Rim magnification: content near the bevel is pulled outward slightly,
    // the barrel-lens behavior seen in Liquid Glass edges.
    float rimPull = clamp(-dist / max(1.0, bevelWidth), 0.0, 1.0);
    float2 warp = normalize(p + 1e-5) * rimPull * thickness * 0.10;

    half4 sampleR = layer.sample(position + offsetR + warp);
    half4 sampleG = layer.sample(position + offsetG + warp);
    half4 sampleB = layer.sample(position + offsetB + warp);

    // Blend sharp refracted taps with the frosted backdrop per channel.
    half3 refracted = half3(
        mix(float(sampleR.r), float(frost.r), 0.34),
        mix(float(sampleG.g), float(frost.g), 0.42),
        mix(float(sampleB.b), float(frost.b), 0.34)
    );

    // ------------------------------------------------------------------
    // 3) Saturation / contrast lift of the refracted content.
    // ------------------------------------------------------------------
    float luma = dot(float3(refracted), float3(0.2126, 0.7152, 0.0722));
    float3 saturated = mix(float3(luma), float3(refracted), 1.10);
    saturated = (saturated - 0.5) * 1.045 + 0.5;
    saturated = clamp(saturated + 0.012, 0.0, 1.0);

    // ------------------------------------------------------------------
    // 4) Fresnel rim sheen, dual specular lobes and a directional sheen band.
    // ------------------------------------------------------------------
    float cosTheta = clamp(dot(-viewDir, normal), 0.0, 1.0);
    float f0 = pow((1.0 - ior) / (1.0 + ior), 2.0);
    float fresnel = f0 + (1.0 - f0) * pow(1.0 - cosTheta, 5.0);

    float3 keyDir = normalize(float3(-0.48, -0.78, 0.55));
    float3 rimDir = normalize(float3(0.62, 0.70, 0.36));
    float3 halfKey = normalize(keyDir - viewDir);
    float3 halfRim = normalize(rimDir - viewDir);

    float specKey = pow(max(dot(normal, halfKey), 0.0), 78.0);
    float specRim = pow(max(dot(normal, halfRim), 0.0), 26.0);

    // Static approximation of Liquid Glass's sweeping highlight band.
    float sheenAxis = dot(normalize(p + 1e-5), normalize(float2(-0.72, -0.70)));
    float sheenBand = smoothstep(0.62, 0.98, sheenAxis) * fresnel * 0.14;

    half3 glassTint = half3(0.968h, 0.988h, 1.0h);
    float3 finalRGB = saturated * float3(glassTint);
    finalRGB += float3(1.0) * (fresnel * 0.46 + specKey * 0.58 + specRim * 0.22 + sheenBand);

    // Total-internal-reflection darkening toward the steep rim.
    float edgeDarkening = smoothstep(-3.0, 0.0, dist) * 0.15;
    finalRGB *= (1.0 - edgeDarkening);

    half4 bg = layer.sample(position);
    return mix(bg, half4(half3(finalRGB), half(1.0)), half(alphaMask));
}
#endif // watchOS stub vs full SwiftUI layer shader
