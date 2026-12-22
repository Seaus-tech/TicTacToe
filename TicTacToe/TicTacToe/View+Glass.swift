import SwiftUI

public enum LiquidGlassMode: String, CaseIterable, Identifiable {
    // Raw values double as the picker labels and the persisted storage key.
    case apple = "Apple Liquid Glass"
    case backup = "Backup Liquid Glass"
    case none = "None"

    public var id: String { rawValue }

    /// Only includes "Apple Liquid Glass" on OS 26.0+.
    public static var availableModes: [LiquidGlassMode] {
        if GlassCapability.isNativeLiquidGlassAvailable {
            return [.apple, .backup, .none]
        } else {
            return [.backup, .none]
        }
    }

    /// Resolves the active rendering mode, safely falling back to `.backup` on OS < 26.
    public var resolved: LiquidGlassMode {
        #if os(watchOS)
        // The watch UI never invokes the SwiftUI/Metal glass shader; render flat.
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
        #if os(watchOS)
        // watchOS never ships the SwiftUI glass shader path in this project.
        return false
        #else
        if #available(macOS 26.0, iOS 26.0, tvOS 26.0, visionOS 26.0, *) {
            return true
        }
        return false
        #endif
    }
}

public struct LiquidGlassCardModifier: ViewModifier {
    @AppStorage("liquidGlassMode") private var storedModeRaw = LiquidGlassMode.apple.rawValue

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
                .overlay(shape.strokeBorder(.primary.opacity(0.12), lineWidth: 1))

        case .apple:
            #if os(visionOS)
            content
                .glassBackgroundEffect(in: shape)
            #else
            if #available(macOS 26.0, iOS 26.0, tvOS 26.0, watchOS 26.0, *) {
                content
                    .glassEffect(.regular, in: shape)
            }
            #endif

        case .backup:
            #if os(watchOS)
            // watchOS has no layerEffect/ShaderLibrary surface — flat glass.
            content
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.12), lineWidth: 1))
            #else
            let maxOffset = CGSize(width: thickness * 2.5, height: thickness * 2.5)
            content
                .background {
                    GeometryReader { proxy in
                        ZStack {
                            Rectangle()
                                .fill(.ultraThinMaterial)

                            LinearGradient(
                                colors: [
                                    .white.opacity(0.14),
                                    .clear,
                                    .cyan.opacity(0.05),
                                    .white.opacity(0.08)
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
                .shadow(color: .black.opacity(0.28), radius: 16, x: 0, y: 8)
            #endif
        }
    }
}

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

    @ViewBuilder
    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        switch activeMode {
        case .none:
            content
                .buttonStyle(.plain)
                .fontWeight(.semibold)
                .foregroundStyle(isProminent ? .white : .primary)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background(
                    isProminent ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.regularMaterial),
                    in: shape
                )
                .overlay(
                    shape.strokeBorder(.primary.opacity(isProminent ? 0 : 0.14), lineWidth: 1)
                )

        case .apple:
            #if os(visionOS)
            content
                .buttonStyle(.plain)
                .fontWeight(.semibold)
                .foregroundStyle(isProminent ? .white : .primary)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .glassBackgroundEffect(in: shape)
            #else
            if #available(macOS 26.0, iOS 26.0, tvOS 26.0, watchOS 26.0, *) {
                content
                    .buttonStyle(.plain)
                    .fontWeight(.semibold)
                    .foregroundStyle(isProminent ? .white : .primary)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background {
                        if isProminent {
                            shape.fill(Color.accentColor.opacity(0.75))
                        }
                    }
                    .glassEffect(.regular.interactive(), in: shape)
            }
            #endif

        case .backup:
            #if os(watchOS)
            // watchOS has no layerEffect/ShaderLibrary surface — flat button.
            content
                .buttonStyle(.plain)
                .fontWeight(.semibold)
                .foregroundStyle(isProminent ? .white : .primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    isProminent ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.ultraThinMaterial),
                    in: shape
                )
                .overlay(shape.strokeBorder(.primary.opacity(isProminent ? 0 : 0.14), lineWidth: 1))
            #else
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
                                Color.accentColor.opacity(0.65)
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
                .shadow(color: .black.opacity(0.22), radius: 10, x: 0, y: 5)
            #endif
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

private struct AppleBoardGlassModifier<S: InsettableShape>: ViewModifier {
    @AppStorage("liquidGlassMode") private var storedModeRaw = LiquidGlassMode.apple.rawValue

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
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.12), lineWidth: 1))

        case .apple:
            #if os(visionOS)
            if let tint {
                content
                    .glassBackgroundEffect(in: shape)
                    .overlay(shape.fill(tint.opacity(0.18)))
            } else {
                content.glassBackgroundEffect(in: shape)
            }
            #elseif os(watchOS)
            // watchOS never resolves to the native glass path; flat fallback.
            content
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.12), lineWidth: 1))
            #else
            if #available(macOS 26.0, iOS 26.0, tvOS 26.0, *) {
                if let tint, interactive {
                    content.glassEffect(.regular.tint(tint.opacity(0.25)).interactive(), in: shape)
                } else if let tint {
                    content.glassEffect(.regular.tint(tint.opacity(0.25)), in: shape)
                } else if interactive {
                    content.glassEffect(.regular.interactive(), in: shape)
                } else {
                    content.glassEffect(.regular, in: shape)
                }
            } else {
                content
                    .background(.ultraThinMaterial, in: shape)
                    .overlay(shape.strokeBorder(.primary.opacity(0.12), lineWidth: 1))
            }
            #endif

        case .backup:
            #if os(watchOS)
            // watchOS has no layerEffect/ShaderLibrary surface — flat glass.
            content
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.12), lineWidth: 1))
            #else
            content
                .background {
                    GeometryReader { proxy in
                        ZStack {
                            Rectangle()
                                .fill(.ultraThinMaterial)

                            if let tint {
                                tint.opacity(0.20)
                            }

                            LinearGradient(
                                colors: [
                                    .white.opacity(0.12),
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
            #endif
        }
    }
}
