import SwiftUI
import AppKit

/// Static renderers (README screenshots) can't draw Liquid Glass, so they switch to the
/// classic styles the app already uses before macOS 26.
enum BridgeGlassRendering {
    static var useClassicStyles = false
}

// MARK: - Liquid Glass helpers
// Glass belongs only on the functional layer (popover chrome, controls). On macOS 26+
// this uses the system Liquid Glass; older systems fall back to a blurred material.

extension View {
    @ViewBuilder
    func bridgeGlass<S: Shape>(_ shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        if #available(macOS 26.0, *), !BridgeGlassRendering.useClassicStyles {
            self.glassEffect(interactive ? Glass.regular.tint(tint).interactive() : Glass.regular.tint(tint), in: shape)
        } else {
            self
                .background(shape.fill(.ultraThinMaterial))
                .background(shape.fill(tint ?? Color.clear))
                .overlay(shape.stroke(Color.white.opacity(0.16), lineWidth: 0.5))
        }
    }

    /// Plain translucent card (cards sit on glass, so they are not glass themselves).
    func bridgeCard(cornerRadius: CGFloat = 14) -> some View {
        self
            .background(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(Color.white.opacity(0.065)))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).stroke(Color.white.opacity(0.07), lineWidth: 1))
    }
}

/// Local view state without `@State` (that macro needs a SwiftUI plugin our plain swiftc build lacks).
final class ViewFlag: ObservableObject {
    @Published var value = false
}

final class ViewText: ObservableObject {
    @Published var value = ""
}

/// Text color on the lime accent.
let bridgeOnAccent = Color(red: 0x1C / 255.0, green: 0x1C / 255.0, blue: 0x1E / 255.0)

// MARK: - Native glass buttons
// System button styles: Liquid Glass on macOS 26+, standard bordered buttons before.

extension View {
    @ViewBuilder
    func glassButton(prominent: Bool = false) -> some View {
        if #available(macOS 26.0, *), !BridgeGlassRendering.useClassicStyles {
            if prominent { self.buttonStyle(.glassProminent) } else { self.buttonStyle(.glass) }
        } else {
            if prominent { self.buttonStyle(.borderedProminent) } else { self.buttonStyle(.bordered) }
        }
    }

    /// Capsule buttons (macOS 26 style). Apply on a container; an inner `circleButtonShape()` still wins.
    @ViewBuilder
    func capsuleButtonShape() -> some View {
        if #available(macOS 14.0, *) { self.buttonBorderShape(.capsule) } else { self }
    }

    @ViewBuilder
    func circleButtonShape() -> some View {
        if #available(macOS 14.0, *) { self.buttonBorderShape(.circle) } else { self }
    }
}

/// Native switch tinted with the Bridge accent (buttons keep the system look).
struct AccentSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        if BridgeGlassRendering.useClassicStyles {
            // Static renderers can't draw the system switch's tint, so draw an equivalent one.
            HStack {
                configuration.label
                Spacer()
                Capsule()
                    .fill(configuration.isOn ? BridgeColors.lime : Color.white.opacity(0.18))
                    .frame(width: 38, height: 22)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(Color.white).shadow(color: .black.opacity(0.25), radius: 1, y: 0.5).padding(2)
                    }
            }
        } else if #available(macOS 14.0, *) {
            Toggle(configuration).toggleStyle(.switch).tint(BridgeColors.lime)
        } else {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        }
    }
}

/// Colored rounded-square icon, as in System Settings.
struct SettingsIcon: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 22
    var foreground: Color = .white

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            .fill(LinearGradient(colors: [color.opacity(0.92), color], startPoint: .top, endPoint: .bottom))
            .overlay(
                Image(systemName: symbol)
                    .font(.system(size: size * 0.46, weight: .semibold))
                    .imageScale(.medium)
                    .foregroundColor(foreground)
                    .frame(width: size * 0.66, height: size * 0.66)
            )
            .frame(width: size, height: size)
    }
}

// MARK: - Phone thumbnail
// Drawn from what the phone reports (`device_profile`): real screen proportions,
// screen corner radius, camera cutout and wallpaper colors.

struct PhoneThumbnailView: View {
    let profile: PhoneProfile?
    var height: CGFloat = 42

    private struct Geometry {
        var aspect: CGFloat          // screen height / width
        var cornerRatio: CGFloat     // screen corner radius / screen width
        var sideBezel: CGFloat       // ratio of screen width
        var chinBezel: CGFloat       // ratio of screen width
        var camera: CGRect?          // in unit screen coords (x,y,w,h as ratios of width)
        var frame: Color
        var edge: Color
    }

    private var geometry: Geometry {
        let p = profile
        let w = CGFloat(max(1, p?.screenWidth ?? 0))
        let hasScreen = (p?.screenWidth ?? 0) > 0
        let aspect = hasScreen ? CGFloat(p!.screenHeight) / w : 2.17
        let cornerRatio = (hasScreen && (p?.cornerRadius ?? 0) > 0) ? CGFloat(p!.cornerRadius) / w : 0.12
        let maker = (p?.manufacturer ?? "").lowercased()
        let model = (p?.model ?? "").uppercased()
        // Budget Samsung models (A/M series) have a noticeably thicker chin.
        let thickChin = maker.contains("samsung") && (model.hasPrefix("SM-A") || model.hasPrefix("SM-M"))
        var camera: CGRect? = nil
        if hasScreen, let c = p?.cutout {
            camera = CGRect(x: c.minX / w, y: c.minY / w, width: c.width / w, height: c.height / w)
        } else if !hasScreen {
            camera = CGRect(x: 0.46, y: 0.03, width: 0.08, height: 0.08)
        }
        let isPixel = maker.contains("google")
        return Geometry(
            aspect: max(1.6, min(2.6, aspect)),
            cornerRatio: max(0.04, min(0.3, cornerRatio)),
            sideBezel: 0.075,
            chinBezel: thickChin ? 0.15 : 0.075,
            camera: camera,
            frame: isPixel ? Color(red: 0.07, green: 0.07, blue: 0.07) : Color(red: 0.10, green: 0.11, blue: 0.14),
            edge: isPixel ? Color(white: 0.88, opacity: 0.6) : Color(red: 0.55, green: 0.63, blue: 1, opacity: 0.45)
        )
    }

    private var wallpaper: some View {
        let colors = profile?.wallpaperColors.map { Color(nsColor: $0) } ?? []
        let palette: [Color] = colors.isEmpty
            ? [Color(red: 0.31, green: 0.49, blue: 1), Color(red: 0.54, green: 0.36, blue: 1), Color(red: 1, green: 0.49, blue: 0.70)]
            : (colors.count == 1 ? [colors[0], colors[0].opacity(0.7)] : colors)
        return ZStack {
            LinearGradient(colors: palette, startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [Color.white.opacity(0.35), .clear], center: UnitPoint(x: 0.3, y: 0.22), startRadius: 0, endRadius: height * 0.35)
        }
    }

    var body: some View {
        let g = geometry
        // Outer height = top bezel + screen + chin, all in units of screen width.
        let unitsTall = g.sideBezel + g.aspect + g.chinBezel
        let screenW = height / unitsTall
        let outerW = screenW * (1 + 2 * g.sideBezel)
        let bezel = screenW * g.sideBezel
        let innerR = max(1.5, screenW * g.cornerRatio)

        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: innerR + bezel, style: .continuous)
                .fill(g.frame)
                .overlay(RoundedRectangle(cornerRadius: innerR + bezel, style: .continuous).stroke(g.edge, lineWidth: 0.7))
                .shadow(color: .black.opacity(0.45), radius: 4, y: 3)

            ZStack(alignment: .topLeading) {
                wallpaper
                if let cam = g.camera {
                    let camW = max(2.2, cam.width * screenW)
                    let camH = max(2.2, cam.height * screenW)
                    let isPunchHole = cam.width < cam.height * 2
                    let d = isPunchHole ? max(2.2, min(camW, camH) * 0.85) : camH
                    Capsule()
                        .fill(Color.black)
                        .frame(width: isPunchHole ? d : camW * 0.8, height: d)
                        .offset(
                            x: cam.midX * screenW - (isPunchHole ? d : camW * 0.8) / 2,
                            y: max(1, cam.midY * screenW - d / 2)
                        )
                }
            }
            .frame(width: screenW, height: screenW * g.aspect)
            .clipShape(RoundedRectangle(cornerRadius: innerR, style: .continuous))
            .padding(.top, bezel)
        }
        .frame(width: outerW, height: height)
        .accessibilityHidden(true)
    }
}
