#if canImport(SwiftUI)
import SwiftUI
#else
import SwiftCrossUI
import DefaultBackend
#endif

// MARK: - Liquid Glass / material style
// glassEffect and GlassEffectContainer are iOS/macOS/tvOS 26+ only — not available on visionOS or watchOS.

extension View {

    @ViewBuilder
    func liquidGlassStyle(cornerRadius: CGFloat = 16) -> some View {
        #if os(watchOS)
        // watchOS: plain rounded rect background, no materials
        self.background(Color.primary.opacity(0.08),
                        in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        #elseif os(visionOS)
        // visionOS: use standard material — glass APIs unavailable here
        self.background(.regularMaterial,
                        in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        #else
        if #available(iOS 26, macOS 26, tvOS 26, *) {
            self.glassEffect(.regular.interactive(),
                             in: .rect(cornerRadius: cornerRadius))
        } else {
            self.background(.regularMaterial,
                            in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.3), .clear, .black.opacity(0.15)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.5
                        )
                }
        }
        #endif
    }

    func liquidGlassButtonStyle(isProminent: Bool = false) -> some View {
        self.modifier(GlassButtonCompatibilityWrapper(isProminent: isProminent))
    }
}

// MARK: - Liquid morphing container (groups glass shapes so they blend)
struct LiquidGlassGroup<Content: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder var content: () -> Content

    var body: some View {
        #if !os(watchOS) && !os(visionOS)
        if #available(iOS 26, macOS 26, tvOS 26, *) {
            GlassEffectContainer(spacing: spacing) { content() }
        } else {
            ZStack { content() }
        }
        #else
        ZStack { content() }
        #endif
    }
}

// MARK: - Button style wrapper
private struct GlassButtonCompatibilityWrapper: ViewModifier {
    let isProminent: Bool

    func body(content: Content) -> some View {
        #if os(watchOS)
        if isProminent {
            content.buttonStyle(.borderedProminent)
        } else {
            content.buttonStyle(.bordered)
        }
        #elseif os(visionOS)
        if isProminent {
            content.buttonStyle(.borderedProminent)
        } else {
            content.buttonStyle(.bordered)
        }
        #else
        if #available(iOS 26, macOS 26, tvOS 26, *) {
            if isProminent {
                content.buttonStyle(GlassProminentButtonStyle())
            } else {
                content.buttonStyle(GlassButtonStyle())
            }
        } else {
            if isProminent {
                content.buttonStyle(.borderedProminent)
            } else {
                content.buttonStyle(.bordered)
            }
        }
        #endif
    }
}

// Color(light:dark:) is defined in WhatsNewView.swift with watchOS guard.
