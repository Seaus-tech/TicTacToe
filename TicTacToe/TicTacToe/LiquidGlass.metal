#include <metal_stdlib>
using namespace metal;

#if defined(NEOGRID_WATCH) || defined(__ENVIRONMENT_WATCH_OS_VERSION_MIN_REQUIRED__)
// watchOS Metal SDKs do not ship the SwiftUI<->Metal layer interop header;
// watchOS 26+ renders native Apple Liquid Glass via SwiftUI (.glassEffect),
// falling back to .none on older watchOS versions (see GlassCapability in
// View+Glass.swift). Compile a same-named stub so the generated ShaderLibrary
// symbol still exists for Swift type-checking.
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

static float3 domeNormal(float2 p, float2 halfSize, float r, float bevelWidth) {
    const float eps = 1.0;
    float d  = sdRoundedBox(p, halfSize, r);
    float dx = sdRoundedBox(p + float2(eps, 0.0), halfSize, r) - d;
    float dy = sdRoundedBox(p + float2(0.0, eps), halfSize, r) - d;

    float2 grad = normalize(float2(dx, dy) + 1e-5);
    float inset = clamp(-d, 0.0, bevelWidth);
    float t = 1.0 - (inset / bevelWidth);
    float slope = sin(t * 1.5707963 * 0.78);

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
// Calibrated Liquid Glass Shader (Matches Apple's Clear Frosted Appearance)
// ---------------------------------------------------------------------------
[[ stitchable ]]
half4 realLiquidGlassRegion(
    float2 position,
    SwiftUI::Layer layer,
    float4 glassRect,
    float cornerRadius,
    float ior,
    float thickness,
    float dispersion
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

    if (dist > 0.0) {
        return layer.sample(position);
    }

    float alphaMask = smoothstep(0.0, -1.2, dist);
    float bevelWidth = clamp(thickness * 0.85, 5.0, min(18.0, maxRadius));
    float3 normal = domeNormal(p, halfSize, r, bevelWidth);
    float3 viewDir = float3(0.0, 0.0, -1.0);

    // 1) Frosted multi-ring blur
    float blurRadius = clamp(thickness * 0.45, 2.0, 14.0);
    half4 frost = layer.sample(position);
    float weightSum = 1.0;

    for (int ring = 0; ring < 2; ring++) {
        float ringRadius = blurRadius * (ring == 0 ? 0.60 : 1.35);
        float baseAngle = (ring == 0 ? 0.2618 : 0.5236);
        for (int t = 0; t < 6; t++) {
            float a = baseAngle + (float(t) * 6.2831853 / 6.0);
            float2 offset = rotate2(float2(ringRadius, 0.0), a);
            frost += layer.sample(position + offset);
            weightSum += 1.0;
        }
    }
    frost = half4(half3(float3(frost.rgb) / weightSum), frost.a / half(weightSum));

    // 2) Subtle chromatic refraction (clamped to avoid black edge pull)
    float etaBase = 1.0 / max(1.05, ior);
    float3 refractR = refract(viewDir, normal, etaBase * (1.0 + dispersion * 0.35));
    float3 refractG = refract(viewDir, normal, etaBase);
    float3 refractB = refract(viewDir, normal, etaBase * (1.0 - dispersion * 0.35));

    float depthScale = thickness * 0.32;
    float2 offsetR = (refractR.xy / max(0.35, abs(refractR.z))) * depthScale;
    float2 offsetG = (refractG.xy / max(0.35, abs(refractG.z))) * depthScale;
    float2 offsetB = (refractB.xy / max(0.35, abs(refractB.z))) * depthScale;

    half4 sampleR = layer.sample(position + offsetR);
    half4 sampleG = layer.sample(position + offsetG);
    half4 sampleB = layer.sample(position + offsetB);

    // Lift transparent samples so empty cells never turn black
    float3 rawRefract = float3(
        mix(float(sampleR.r), float(frost.r), 0.55),
        mix(float(sampleG.g), float(frost.g), 0.60),
        mix(float(sampleB.b), float(frost.b), 0.55)
    );

    // 3) Clear frosted glass body (airy cool-neutral translucency like Apple's glass)
    float3 clearFrostBase = float3(0.30, 0.315, 0.345);
    float sampleCoverage = clamp(float(frost.a) * 1.35, 0.0, 0.85);
    float3 glassBody = mix(clearFrostBase, rawRefract + clearFrostBase * 0.45, sampleCoverage);

    // Gentle vertical light gradient across the pane
    float verticalGrad = clamp((-p.y / max(1.0, halfSize.y)) * 0.5 + 0.5, 0.0, 1.0);
    glassBody += float3(0.035, 0.038, 0.045) * verticalGrad;

    // 4) Crisp Fresnel rim & top-edge specular sheen (replaces dark edge shadow)
    float cosTheta = clamp(dot(-viewDir, normal), 0.0, 1.0);
    float f0 = 0.04;
    float fresnel = f0 + (1.0 - f0) * pow(1.0 - cosTheta, 4.0);

    float3 keyDir = normalize(float3(-0.35, -0.85, 0.55));
    float3 halfKey = normalize(keyDir - viewDir);
    float specKey = pow(max(dot(normal, halfKey), 0.0), 48.0);

    // Delicate 1.5pt hairline rim highlight around the rounded border
    float hairlineRim = smoothstep(-2.2, -0.4, dist) * (0.16 + 0.14 * verticalGrad);

    float3 finalRGB = glassBody + float3(0.95, 0.97, 1.0) * (fresnel * 0.22 + specKey * 0.26 + hairlineRim);
    finalRGB = clamp(finalRGB, 0.0, 1.0);

    half4 bg = layer.sample(position);
    float glassOpacity = 0.58 * alphaMask;
    return mix(bg, half4(half3(finalRGB), half(0.72)), half(glassOpacity));
}
#endif // watchOS stub vs full SwiftUI layer shader
