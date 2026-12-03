#if canImport(SwiftUI)
import SwiftUI
#else
import SwiftCrossUI
import DefaultBackend
#endif

struct WhatsNewView: View {
    @Binding var isPresented: Bool

    var body: some View {
        #if os(watchOS)
        WatchWhatsNewView(isPresented: $isPresented)
        #else
        FullWhatsNewView(isPresented: $isPresented)
        #endif
    }
}

// MARK: - watchOS: compact release notes
#if os(watchOS)
private struct WatchWhatsNewView: View {
    @Binding var isPresented: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("What's New")
                        .font(.system(.headline, design: .rounded).weight(.black))
                        .foregroundStyle(.tint)
                    Text(ReleaseNotesRegistry.currentVersion)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                ForEach(ReleaseNotesRegistry.latestNotes) { group in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(group.sectionTitle)
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .kerning(1.1)
                        ForEach(group.items) { item in
                            HStack(alignment: .top, spacing: 6) {
                                Text(item.emoji)
                                    .font(.system(size: 12))
                                Text(item.text)
                                    .font(.system(size: 11, design: .rounded))
                                    .foregroundStyle(.primary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }

                Button("Continue") { isPresented = false }
                    .buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 8)
        }
        .containerBackground(.black.gradient, for: .tabView)
        .navigationTitle("What's New")
    }
}
#endif

// MARK: - Full layout (iOS / macOS / tvOS / visionOS)
#if !os(watchOS)
private struct FullWhatsNewView: View {
    @Binding var isPresented: Bool

    var body: some View {
        VStyleContainer {
            VStack(spacing: 0) {
                // Persistent Title Header Section
                VStack(spacing: 8) {
                    Text("Welcome to")
                        .font(.system(.title2, design: .rounded))
                        .fontWeight(.bold)
                        .foregroundColor(.secondary)
                    
                    Text("NEO-GRID")
                        .font(.system(.largeTitle, design: .rounded))
                        .fontWeight(.black)
                        .foregroundColor(.primary)
                    
                    Text(ReleaseNotesRegistry.currentVersion)
                        .font(.caption.monospaced())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.08), in: Capsule())
                        .foregroundColor(.secondary)
                }
                .padding(.top, 45)
                .padding(.bottom, 20)
                
                // Pure Native Type-Safe List Feed
                ScrollView(showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 28) {
                        ForEach(ReleaseNotesRegistry.latestNotes) { group in
                            VStack(alignment: .leading, spacing: 14) {
                                // Section Title Header Label
                                Text(group.sectionTitle)
                                    .font(.system(.caption, design: .rounded))
                                    .fontWeight(.bold)
                                    .foregroundColor(.secondary)
                                    .tracking(1.5)
                                
                                // Grouped Feature Feeds
                                VStack(alignment: .leading, spacing: 16) {
                                    ForEach(group.items) { item in
                                        HStack(alignment: .top, spacing: 14) {
                                            Text(item.emoji)
                                                .font(.title3)
                                                .frame(width: 28, alignment: .center)
                                            
                                            Text(item.text)
                                                .font(.system(.body, design: .rounded))
                                                .foregroundColor(.primary)
                                                .lineSpacing(3)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 32)
                    .padding(.bottom, 20)
                }
                
                // Bottom Fixed CTA Action Area
                VStack(spacing: 16) {
                    Button(action: { isPresented = false }) {
                        Text("Continue")
                            .fontWeight(.bold)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(BorderedProminentButtonStyle())
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                    .padding(.top, 16)
                }
            }
        }
        #if !os(watchOS)
        .frame(minWidth: 460, minHeight: 680)
        #endif
    }
}
#endif // !os(watchOS)

// Multiplatform background wrapper helper container frame
struct VStyleContainer<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        #if os(macOS)
        content.background(VisualEffectView().ignoresSafeArea())
        #elseif os(watchOS)
        // watchOS has no UIKit — use plain background
        content.background(Color.black.opacity(0.9).ignoresSafeArea())
        #else
        content.background(Color(light: Color(white: 1.0), dark: Color(white: 0.11)).ignoresSafeArea())
        #endif
    }
}

#if os(macOS)
struct VisualEffectView: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.state = .active
        view.material = .hudWindow
        return view
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
#endif
// MARK: - Adaptive color helper extension (iOS/macOS only — watchOS uses semantic colors)
#if !os(watchOS)
extension Color {
    /// Creates a color that switches between light and dark mode values.
    init(light: Color, dark: Color) {
        self.init(uiOrNSColor: .init(
            light: light.uiOrNSColor,
            dark:  dark.uiOrNSColor
        ))
    }

    #if os(macOS)
    private var uiOrNSColor: NSColor {
        NSColor(self)
    }
    private init(uiOrNSColor: NSColor) {
        self.init(nsColor: uiOrNSColor)
    }
    #else
    private var uiOrNSColor: UIColor {
        UIColor(self)
    }
    private init(uiOrNSColor: UIColor) {
        self.init(uiColor: uiOrNSColor)
    }
    #endif
}

#if os(macOS)
private extension NSColor {
    convenience init(light: NSColor, dark: NSColor) {
        self.init(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        }
    }
}
#else
private extension UIColor {
    convenience init(light: UIColor, dark: UIColor) {
        self.init { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? dark : light
        }
    }
}
#endif
#endif // !os(watchOS)
