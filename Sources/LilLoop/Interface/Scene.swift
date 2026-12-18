import SwiftUI
import LoopCore
import LoopArt

/// A neutral studio floor. Every place that shows the companion in the app
/// draws the same three layers: backdrop, fixtures, people.
struct SceneBackdrop: View {
    /// Distance of the floor line from the top, as a fraction of the height.
    var horizon: CGFloat = 0.72
    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            ZStack(alignment: .top) {
                LinearGradient(
                    colors: [Color.primary.opacity(0.035), Color.primary.opacity(0.075)],
                    startPoint: .top, endPoint: .bottom)
                LinearGradient(
                    colors: [Color.primary.opacity(0.07), Color.primary.opacity(0.02)],
                    startPoint: .top, endPoint: .bottom
                )
                .frame(height: max(0, h * (1 - horizon)))
                .offset(y: h * horizon)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Artwork for home fixtures. A fixture without artwork is kept in the save
/// and skipped here, so adding a house later only needs an image returned
/// from this function and a control that calls `Game.home.place`.
@MainActor
enum FixtureArt {
    static func image(_ kind: Fixture.Kind, look: Look) -> CGImage? {
        switch kind {
        case .house: nil
        }
    }
}

struct FixtureLayer: View {
    @Environment(\.loopLook) private var look
    let scene: HomeScene
    /// Floor line from the top of the layer, in points.
    let floor: CGFloat
    /// Height of a standing adult in this scene, in points.
    let unit: CGFloat
    var body: some View {
        GeometryReader { geo in
            ForEach(scene.fixtures) { item in
                if let image = FixtureArt.image(item.kind, look: look) {
                    let h = unit * item.scale
                    let w = h * CGFloat(image.width) / CGFloat(max(1, image.height))
                    Image(decorative: image, scale: 1).resizable().interpolation(.high)
                        .frame(width: w, height: h)
                        .position(x: geo.size.width * item.x, y: floor - h / 2)
                        .accessibilityLabel(item.kind.title)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// A still portrait on the studio floor, used by previews and pickers.
struct PortraitScene: View {
    let art: ArtFrame
    var look: Look? = nil
    var personal: CGImage? = nil
    var seated = false
    var radius: CGFloat = 12
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let floor = h * 0.9
            let size = min(w * 0.86, h * (seated ? 0.66 : 0.8))
            ZStack {
                SceneBackdrop(horizon: 0.76)
                GroundShadow(width: size * (seated ? 0.62 : 0.3), seated: seated)
                    .position(x: w / 2, y: floor - 2)
                Photo(art, look: look, personal: personal)
                    .frame(width: size, height: size, alignment: .bottom)
                    .position(x: w / 2, y: floor - size / 2)
            }
            .frame(width: w, height: h)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
    }
}
