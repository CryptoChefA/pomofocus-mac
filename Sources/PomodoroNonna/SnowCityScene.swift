import SwiftUI

/// The First Snow theme's scene: the painted city, dimmed so text stays readable, with snow
/// falling over it. Only the snow moves, and it stops when the window isn't in front or
/// Reduce Motion is on.
struct SnowCityScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var activeState
    @State private var painting = Self.painted

    /// Kept once painted, which takes under half a second away from the main thread.
    @MainActor private static var painted: CGImage?
    @MainActor private static let flakes: [CGImage] = [
        ParticleImage.make(Circle(), color: Color(hex: "F4F2E2").opacity(0.75), size: 7),
        ParticleImage.make(Circle(), color: Color(hex: "DDE4D6").opacity(0.55), size: 4),
    ].compactMap { $0 }

    var body: some View {
        ZStack {
            Color(hex: "1B2B26")
            if let painting {
                GeometryReader { proxy in
                    Image(decorative: painting, scale: 1)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
                        .clipped()
                }
                .transition(.opacity)
                LinearGradient(colors: [Color(hex: "1B2B26").opacity(0.46), Color(hex: "16231F").opacity(0.5)], startPoint: .top, endPoint: .bottom)
            }
            if !reduceMotion {
                FallingParticles(images: Self.flakes, birthRate: 1.2, speed: 20, running: activeState != .inactive)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            guard painting == nil else { return }
            let made = await Task.detached(priority: .userInitiated) { SnowCityArt.paint() }.value
            Self.painted = made
            withAnimation(.easeOut(duration: 0.5)) { painting = made }
        }
    }
}
