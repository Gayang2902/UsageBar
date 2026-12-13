import SwiftUI

private struct GlassBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

struct GlassBackground: View {
    var body: some View {
        GlassBackdrop()
            .overlay {
                LinearGradient(colors: [.accentColor.opacity(0.08), .clear, .mint.opacity(0.05)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }
}
