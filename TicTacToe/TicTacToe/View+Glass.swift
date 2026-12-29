import SwiftUI

public enum LiquidGlassMode: String, CaseIterable, Identifiable {
    // Raw values double as the picker labels and the persisted storage key.
    case apple = "Apple Liquid Glass"
    case backup = "Backup Liquid Glass"
    case none = "None"

    public var id: String { rawValue }

    /// Lists modes supported on the current OS/platform.
    public static var availableModes: [LiquidGlassMode] {
        #if os(watchOS)
        return GlassCapability.isNativeLiquidGlassAvailable ? [.apple, .none] : [.none]
        #else
        if GlassCapability.isNativeLiquidGlassAvailable {
            return [.apple, .backup, .none]
        } else {
            return [.backup, .none]
        }
        #endif
    }

    /// Resolves the active rendering mode safely per platform and OS version.
    public var resolved: LiquidGlassMode {
        #if os(watchOS)
        if self == .apple && GlassCapability.isNativeLiquidGlassAvailable {
            return .apple
        }
        return .none
        #else
        if self == .apple && !GlassCapability.isNativeLiquidGlassAvailable {
            return .backup
        }
        return self
        #endif
    }
}

public enum GlassCapability {
    public static var isNativeLiquidGlassAvailable: Bool {
        if #available(macOS 26.0, iOS 26.0, tvOS 26.0, visionOS 26.0, watchOS 26.0, *) {
            return true
        }
        return false
    }
}

/// Wraps grouped floating controls in Apple's native `GlassEffectContainer`
/// on platforms where Liquid Glass is supported for controls.
public struct GlassActionContainer<Content: View>: View {
    public var spacing: CGFloat
    @ViewBuilder public let content: () -> Content

    public init(spacing: CGFloat = 12, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    public var body: some View {
        #if os(visionOS)
        content()
        #else
        if #available(macOS 26.0, iOS 26.0, tvOS 26.0, watchOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
        #endif
    }
}

/// Content-layer surface modifier.
/// Follows Apple HIG by keeping Liquid Glass reserved for floating controls/chrome,
/// while content cards and trays use crisp native SwiftUI materials with subtle rims.
public struct LiquidGlassCardModifier: ViewModifier {
    @AppStorage("liquidGlassMode") private var storedModeRaw = LiquidGlassMode.apple.rawValue
    @Environment(\.colorScheme) private var colorScheme

    public var cornerRadius: CGFloat
    public var ior: CGFloat
    public var thickness: CGFloat
    public var dispersion: CGFloat

    public init(
        cornerRadius: CGFloat = 22,
        ior: CGFloat = 1.52,
        thickness: CGFloat = 24,
        dispersion: CGFloat = 0.035
    ) {
        self.cornerRadius = cornerRadius
        self.ior = ior
        self.thickness = thickness
        self.dispersion = dispersion
    }

    private var activeMode: LiquidGlassMode {
        (LiquidGlassMode(rawValue: storedModeRaw) ?? .apple).resolved
    }

    @ViewBuilder
    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        switch activeMode {
        case .none:
            content
                .background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.08), lineWidth: 1))

        case .apple:
            #if os(visionOS)
            content
                .glassBackgroundEffect(in: shape)
            #else
            if #available(macOS 26.0, iOS 26.0, tvOS 26.0, watchOS 26.0, *) {
                content
                    .glassEffect(.regular, in: shape)
            } else {
                content
                    .background(.regularMaterial, in: shape)
            }
            #endif

        case .backup:
            #if os(watchOS)
            content
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.10), lineWidth: 1))
            #else
            let maxOffset = CGSize(width: thickness * 2.5, height: thickness * 2.5)
            content
                .background {
                    GeometryReader { proxy in
                        ZStack {
                            Rectangle()
                                .fill(colorScheme == .dark ? Color.white.opacity(0.04) : Color.white.opacity(0.16))

                            LinearGradient(
                                colors: [
                                    .white.opacity(0.16),
                                    .clear,
                                    .white.opacity(0.06)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        }
                        .layerEffect(
                            ShaderLibrary.realLiquidGlassRegion(
                                .float4(0, 0, proxy.size.width, proxy.size.height),
                                .float(cornerRadius),
                                .float(ior),
                                .float(thickness),
                                .float(dispersion)
                            ),
                            maxSampleOffset: maxOffset
                        )
                    }
                    .clipShape(shape)
                }
                .overlay(shape.strokeBorder(.primary.opacity(0.10), lineWidth: 0.75))
            #endif
        }
    }
}

/// Control-layer button modifier.
/// Uses Apple's native `.glass` / `.glassProminent` button styles on OS 26+
/// (and `.bordered` / `.borderedProminent` on visionOS and earlier OSes).
public struct LiquidGlassButtonModifier: ViewModifier {
    @AppStorage("liquidGlassMode") private var storedModeRaw = LiquidGlassMode.apple.rawValue

    public var isProminent: Bool
    public var cornerRadius: CGFloat

    public init(isProminent: Bool = false, cornerRadius: CGFloat = 999) {
        self.isProminent = isProminent
        self.cornerRadius = cornerRadius
    }

    private var activeMode: LiquidGlassMode {
        (LiquidGlassMode(rawValue: storedModeRaw) ?? .apple).resolved
    }

    private var borderShape: ButtonBorderShape {
        cornerRadius >= 100 ? .capsule : .roundedRectangle(radius: cornerRadius)
    }

    @ViewBuilder
    public func body(content: Content) -> some View {
        switch activeMode {
        case .none:
            applyBorderedStyle(to: content)

        case .apple:
            #if os(visionOS)
            applyBorderedStyle(to: content)
            #else
            if #available(macOS 26.0, iOS 26.0, tvOS 26.0, watchOS 26.0, *) {
                if isProminent {
                    content
                        .buttonStyle(.glassProminent)
                        .buttonBorderShape(borderShape)
                } else {
                    content
                        .buttonStyle(.glass)
                        .buttonBorderShape(borderShape)
                }
            } else {
                applyBorderedStyle(to: content)
            }
            #endif

        case .backup:
            #if os(watchOS)
            applyBorderedStyle(to: content)
            #else
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            let thickness: CGFloat = isProminent ? 22 : 16
            let maxOffset = CGSize(width: thickness * 2.5, height: thickness * 2.5)

            content
                .buttonStyle(.plain)
                .fontWeight(.semibold)
                .foregroundStyle(isProminent ? .white : .primary)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background {
                    GeometryReader { proxy in
                        ZStack {
                            Rectangle()
                                .fill(.ultraThinMaterial)

                            if isProminent {
                                Color.accentColor.opacity(0.75)
                            } else {
                                Color.white.opacity(0.08)
                            }
                        }
                        .layerEffect(
                            ShaderLibrary.realLiquidGlassRegion(
                                .float4(0, 0, proxy.size.width, proxy.size.height),
                                .float(cornerRadius),
                                .float(1.54),
                                .float(thickness),
                                .float(isProminent ? 0.045 : 0.03)
                            ),
                            maxSampleOffset: maxOffset
                        )
                    }
                    .clipShape(shape)
                }
                .overlay(shape.strokeBorder(.primary.opacity(isProminent ? 0 : 0.12), lineWidth: 0.75))
            #endif
        }
    }

    @ViewBuilder
    private func applyBorderedStyle(to content: Content) -> some View {
        if isProminent {
            content
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(borderShape)
        } else {
            content
                .buttonStyle(.bordered)
                .buttonBorderShape(borderShape)
        }
    }
}

public extension View {
    func liquidGlassStyle(
        cornerRadius: CGFloat = 22,
        ior: CGFloat = 1.52,
        thickness: CGFloat = 24,
        dispersion: CGFloat = 0.035
    ) -> some View {
        modifier(
            LiquidGlassCardModifier(
                cornerRadius: cornerRadius,
                ior: ior,
                thickness: thickness,
                dispersion: dispersion
            )
        )
    }

    func liquidGlassButtonStyle(
        isProminent: Bool = false,
        cornerRadius: CGFloat = 999
    ) -> some View {
        modifier(
            LiquidGlassButtonModifier(
                isProminent: isProminent,
                cornerRadius: cornerRadius
            )
        )
    }

    @ViewBuilder
    func appleBoardGlass<S: InsettableShape>(
        enabled: Bool = true,
        in shape: S,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        modifier(
            AppleBoardGlassModifier(
                enabled: enabled,
                shape: shape,
                tint: tint,
                interactive: interactive
            )
        )
    }
}

/// Clean translucent content-layer material for game board trays, cells, and score summaries.
/// Avoids nesting Liquid Glass across 9–64 grid cells or inside visionOS glass windows.
private struct AppleBoardGlassModifier<S: InsettableShape>: ViewModifier {
    @AppStorage("liquidGlassMode") private var storedModeRaw = LiquidGlassMode.apple.rawValue
    @Environment(\.colorScheme) private var colorScheme

    let enabled: Bool
    let shape: S
    let tint: Color?
    let interactive: Bool

    private var activeMode: LiquidGlassMode {
        if !enabled { return .none }
        return (LiquidGlassMode(rawValue: storedModeRaw) ?? .apple).resolved
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        switch activeMode {
        case .none:
            content
                .background(surfaceFill, in: shape)
                .overlay(
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.30), .white.opacity(0.08), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.85
                    )
                )

        case .apple:
            #if os(visionOS)
            if let tint {
                content
                    .glassBackgroundEffect(in: shape)
                    .overlay(shape.fill(tint.opacity(0.18)))
            } else {
                content.glassBackgroundEffect(in: shape)
            }
            #else
            if #available(macOS 26.0, iOS 26.0, tvOS 26.0, watchOS 26.0, *) {
                let topRim = shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            .white.opacity(0.32),
                            .white.opacity(0.08),
                            .clear
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.85
                )
                if let tint, interactive {
                    content
                        .glassEffect(.clear.tint(tint.opacity(0.26)).interactive(), in: shape)
                        .overlay(topRim)
                } else if let tint {
                    content
                        .glassEffect(.clear.tint(tint.opacity(0.26)), in: shape)
                        .overlay(topRim)
                } else if interactive {
                    content
                        .glassEffect(.clear.interactive(), in: shape)
                        .overlay(topRim)
                } else {
                    content
                        .glassEffect(.clear, in: shape)
                        .overlay(topRim)
                }
            } else {
                content
                    .background(.ultraThinMaterial, in: shape)
                    .overlay(shape.strokeBorder(.primary.opacity(0.12), lineWidth: 1))
            }
            #endif

        case .backup:
            #if os(watchOS)
            content
                .background(surfaceFill, in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.10), lineWidth: 0.75))
            #else
            content
                .background {
                    GeometryReader { proxy in
                        ZStack {
                            Rectangle()
                                .fill(colorScheme == .dark ? Color.white.opacity(0.03) : Color.white.opacity(0.14))
                            if let tint {
                                tint.opacity(0.22)
                            }
                            LinearGradient(
                                colors: [
                                    .white.opacity(0.18),
                                    .clear,
                                    .white.opacity(0.06)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        }
                        .layerEffect(
                            ShaderLibrary.realLiquidGlassRegion(
                                .float4(0, 0, proxy.size.width, proxy.size.height),
                                .float(18),
                                .float(1.52),
                                .float(18),
                                .float(0.03)
                            ),
                            maxSampleOffset: CGSize(width: 45, height: 45)
                        )
                    }
                    .clipShape(shape)
                }
                .overlay(
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.30), .white.opacity(0.08), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.85
                    )
                )
            #endif
        }
    }

    private var surfaceFill: AnyShapeStyle {
        #if os(watchOS)
        return AnyShapeStyle(Color.secondary.opacity(0.18))
        #elseif os(visionOS)
        return AnyShapeStyle(.thinMaterial)
        #else
        return AnyShapeStyle(colorScheme == .dark ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(.thinMaterial))
        #endif
    }
}
