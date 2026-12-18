import SwiftUI

enum GlassCapability {
    static var isNativeLiquidGlassAvailable: Bool {
        #if os(visionOS)
        return false
        #else
        if #available(iOS 26.0, macOS 26.0, watchOS 26.0, tvOS 26.0, *) {
            return true
        }
        return false
        #endif
    }
}

extension View {
    @ViewBuilder
    func liquidGlassStyle(cornerRadius: CGFloat = 20) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if os(visionOS)
        self
            .background(.ultraThinMaterial, in: shape)
            .overlay(shape.strokeBorder(.primary.opacity(0.14), lineWidth: 1))
        #else
        if #available(iOS 26.0, macOS 26.0, watchOS 26.0, tvOS 26.0, *) {
            self.glassEffect(.regular, in: shape)
        } else {
            self
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.12), lineWidth: 1))
        }
        #endif
    }

    @ViewBuilder
    func liquidGlassButtonStyle(isProminent: Bool = false) -> some View {
        #if os(visionOS)
        if isProminent {
            self.buttonStyle(.borderedProminent)
        } else {
            self.buttonStyle(.bordered)
        }
        #else
        if #available(iOS 26.0, macOS 26.0, watchOS 26.0, tvOS 26.0, *) {
            if isProminent {
                self.buttonStyle(.glassProminent)
            } else {
                self.buttonStyle(.glass)
            }
        } else {
            if isProminent {
                self.buttonStyle(.borderedProminent)
            } else {
                self.buttonStyle(.bordered)
            }
        }
        #endif
    }
}
