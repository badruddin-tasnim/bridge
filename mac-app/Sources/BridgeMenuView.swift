import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Design Tokens & Styles

struct BridgeColors {
    static let ink = Color(red: 0x0E / 255.0, green: 0x0F / 255.0, blue: 0x12 / 255.0)
    static let bg = Color.black.opacity(0.18)
    static let panel = Color.white.opacity(0.065)
    static let line = Color.white.opacity(0.10)
    static let line2 = Color.white.opacity(0.16)
    static let activeTab = Color.white.opacity(0.17)
    static let text = Color.white
    static let soft = Color(red: 235 / 255.0, green: 235 / 255.0, blue: 245 / 255.0).opacity(0.85)
    static let muted = Color(red: 235 / 255.0, green: 235 / 255.0, blue: 245 / 255.0).opacity(0.6)
    static let lime = Color(red: 0xC8 / 255.0, green: 0xF1 / 255.0, blue: 0x35 / 255.0)
    static let amber = Color(red: 0xF5 / 255.0, green: 0xA6 / 255.0, blue: 0x23 / 255.0)
    static let coral = Color(red: 1, green: 0.27, blue: 0.23)
}

struct BridgeLogoMark: View {
    var body: some View {
        if let img = loadCrispLogo() {
            Image(nsImage: img)
                .resizable()
                .scaledToFit()
                .frame(width: 32, height: 32)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        } else {
            RoundedRectangle(cornerRadius: 10)
                .fill(BridgeColors.lime)
                .frame(width: 32, height: 32)
        }
    }
    
    private func loadCrispLogo() -> NSImage? {
        if let path2x = Bundle.main.path(forResource: "BridgeLogoMark@2x", ofType: "png"),
           let img2x = NSImage(contentsOfFile: path2x) {
            img2x.size = NSSize(width: 32, height: 32)
            return img2x
        }
        if let path = Bundle.main.path(forResource: "BridgeLogoMark", ofType: "png"),
           let img = NSImage(contentsOfFile: path) {
            img.size = NSSize(width: 32, height: 32)
            return img
        }
        return nil
    }
}

/// Crisp vector unlink / unpair icon in a 24x24 coordinate space
struct UnlinkIconShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let sx = rect.width / 24.0
        let sy = rect.height / 24.0
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }
        
        // Top-right link half
        path.move(to: pt(18.84, 12.25))
        path.addLine(to: pt(20.56, 10.54))
        path.addCurve(to: pt(20.44, 3.47), control1: pt(22.45, 8.65), control2: pt(22.40, 5.43))
        path.addCurve(to: pt(13.49, 3.47), control1: pt(18.52, 1.55), control2: pt(15.41, 1.55))
        path.addLine(to: pt(11.77, 5.18))
        
        // Bottom-left link half
        path.move(to: pt(5.17, 11.75))
        path.addLine(to: pt(3.46, 13.46))
        path.addCurve(to: pt(3.58, 20.53), control1: pt(1.57, 15.35), control2: pt(1.62, 18.57))
        path.addCurve(to: pt(10.53, 20.53), control1: pt(5.50, 22.45), control2: pt(8.61, 22.45))
        path.addLine(to: pt(12.24, 18.82))
        
        // Break ticks (top-left & bottom-right)
        path.move(to: pt(8, 2))
        path.addLine(to: pt(8, 5))
        path.move(to: pt(2, 8))
        path.addLine(to: pt(5, 8))
        path.move(to: pt(16, 19))
        path.addLine(to: pt(16, 22))
        path.move(to: pt(19, 16))
        path.addLine(to: pt(22, 16))
        
        return path
    }
}

struct BatteryRingView: View {
    let level: Int?
    let isCharging: Bool
    let isStale: Bool

    private let ringSize: CGFloat = 38
    private let ringStroke: CGFloat = 3.8
    private let badgeSize: CGFloat = 15

    private var hasValidLevel: Bool {
        level != nil && !isStale
    }

    private var clampedLevel: Int {
        max(0, min(100, level ?? 0))
    }

    private var ringColor: Color {
        guard hasValidLevel else {
            return BridgeColors.line2.opacity(0.75)
        }
        if isCharging {
            return BridgeColors.amber
        }
        return clampedLevel <= 15 ? BridgeColors.coral : BridgeColors.lime
    }

    var body: some View {
        ZStack(alignment: .center) {
            ZStack {
                Circle()
                    .stroke(BridgeColors.line2.opacity(0.75), lineWidth: ringStroke)

                if hasValidLevel {
                    Circle()
                        .trim(from: 0, to: CGFloat(clampedLevel) / 100.0)
                        .stroke(
                            ringColor,
                            style: StrokeStyle(lineWidth: ringStroke, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(.easeInOut(duration: 0.25), value: clampedLevel)
                        .animation(.easeInOut(duration: 0.25), value: isCharging)
                }

                if !hasValidLevel {
                    Text("--")
                        .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                        .foregroundColor(BridgeColors.muted)
                } else {
                    Text("\(clampedLevel)")
                        .font(.custom("PlusJakartaSans-SemiBold", size: clampedLevel == 100 ? 11 : 12.5))
                        .foregroundColor(BridgeColors.text)
                        .offset(y: isCharging ? 2.5 : 0)
                }
            }
            .frame(width: ringSize, height: ringSize)
            .offset(y: 3)

            if hasValidLevel && isCharging {
                ZStack {
                    Circle()
                        .fill(BridgeColors.amber)
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundColor(.white)
                }
                .frame(width: badgeSize, height: badgeSize)
                .offset(y: -(ringSize / 2) + 3)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(width: 44, height: 48)
        .animation(.easeInOut(duration: 0.2), value: isCharging)
    }
}

struct QuickControlTileButton: View {
    let iconName: String
    let label: String
    let fillColor: Color
    let borderColor: Color
    let iconColor: Color
    let labelColor: Color
    let helpText: String
    var isPending: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(fillColor)
                        .frame(height: 44)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(borderColor, lineWidth: 1)
                        )

                    Image(systemName: iconName)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(iconColor)
                        .opacity(isPending ? 0.55 : 1.0)
                }

                Text(label)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(labelColor)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(helpText)
    }
}

struct NowPlayingCardView: View {
    let device: ConnectedDeviceInfo
    let media: MediaPlaybackInfo
    @ObservedObject var model: BridgeModel

    private static func formatTime(ms: Int64) -> String {
        let totalSeconds = max(0, Int(ms / 1000))
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    private var subtitleText: String {
        if !media.artist.isEmpty && !media.album.isEmpty && media.album != media.artist {
            return "\(media.artist) · \(media.album)"
        }
        if !media.artist.isEmpty {
            return media.artist
        }
        if !media.album.isEmpty {
            return media.album
        }
        return media.appName.isEmpty ? "Playing on phone" : media.appName
    }

    private var volumeIconName: String {
        if media.volumeIndex <= 0 {
            return "speaker.slash.fill"
        }
        let ratio = Double(media.volumeIndex) / Double(max(1, media.maxVolume))
        return ratio < 0.45 ? "speaker.wave.1.fill" : "speaker.wave.2.fill"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Source pill: "Spotify · on Galaxy A52"
            HStack(spacing: 5) {
                Image(systemName: "music.note")
                    .font(.system(size: 9, weight: .semibold))
                Text(sourcePillText)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
            }
            .padding(.leading, 8)
            .padding(.trailing, 10)
            .frame(height: 22)
            .background(Capsule().fill(Color.black.opacity(0.26)))
            .bridgeGlass(Capsule())

            Spacer(minLength: 28)

            Text(media.title)
                .font(.system(size: 15, weight: .semibold))
                .kerning(-0.23)
                .lineLimit(1)
                .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
            Text(subtitleText)
                .font(.system(size: 12))
                .foregroundColor(Color.white.opacity(0.82))
                .lineLimit(1)

            if media.canSeek && media.durationMs > 0 {
                Group {
                    if media.isPlaying {
                        TimelineView(.periodic(from: .now, by: 1.0)) { _ in
                            progressBarSection(positionMs: media.estimatedPositionMs())
                        }
                    } else {
                        progressBarSection(positionMs: media.estimatedPositionMs())
                    }
                }
                .padding(.top, 7)
            } else {
                transportControls.padding(.top, 10)
            }

            if media.canControlVolume {
                volumeRow.padding(.top, 8)
            }
        }
        .foregroundColor(.white)
        .padding(.horizontal, 14)
        .padding(.top, 11)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, minHeight: 196, alignment: .topLeading)
        .background(
            ZStack {
                if let art = media.artworkImage {
                    GeometryReader { geo in
                        Image(nsImage: art)
                            .resizable()
                            .scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                    }
                } else {
                    LinearGradient(
                        colors: [Color(red: 0.36, green: 0.27, blue: 0.60), Color(red: 0.13, green: 0.16, blue: 0.33)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                    Image(systemName: "music.note")
                        .font(.system(size: 64, weight: .light))
                        .foregroundColor(Color.white.opacity(0.12))
                }
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0), location: 0),
                        .init(color: .black.opacity(0.1), location: 0.3),
                        .init(color: .black.opacity(0.74), location: 1)
                    ],
                    startPoint: .top, endPoint: .bottom
                )
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.25), radius: 9, y: 6)
    }

    var sourceName: String? = nil

    private var sourcePillText: String {
        let app = media.appName.isEmpty ? "Now Playing" : media.appName
        if let source = sourceName, !source.isEmpty { return "\(app) · on \(source)" }
        return app
    }

    private var transportControls: some View {
        HStack(spacing: 14) {
            Button { model.sendMediaPrevious(for: device) } label: {
                Image(systemName: "backward.fill").frame(width: 18, height: 18)
            }
            .glassButton()
            .circleButtonShape()
            .disabled(!media.canSkipPrevious)
            .help("Previous track")

            Button { model.sendMediaPlayPause(for: device) } label: {
                Image(systemName: media.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 16))
                    .frame(width: 24, height: 24)
            }
            .glassButton()
            .circleButtonShape()
            .controlSize(.large)
            .help(media.isPlaying ? "Pause" : "Play")

            Button { model.sendMediaNext(for: device) } label: {
                Image(systemName: "forward.fill").frame(width: 18, height: 18)
            }
            .glassButton()
            .circleButtonShape()
            .disabled(!media.canSkipNext)
            .help("Next track")
        }
    }

    private var volumeRow: some View {
        HStack(spacing: 8) {
            Button {
                let target = media.volumeIndex > 0 ? 0 : max(1, media.maxVolume / 2)
                model.setMediaVolume(for: device, volumeIndex: target, forceSend: true)
            } label: {
                Image(systemName: volumeIconName)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(Color.white.opacity(0.8))
                    .frame(width: 16, height: 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(media.volumeIndex > 0 ? "Mute phone media" : "Unmute phone media")

            GeometryReader { geo in
                let maxVol = max(1, media.maxVolume)
                let fraction = max(0.0, min(1.0, Double(media.volumeIndex) / Double(maxVol)))
                let width = max(1, geo.size.width)
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.28)).frame(height: 4)
                    Capsule().fill(Color.white).frame(width: max(4, width * CGFloat(fraction)), height: 4)
                }
                .frame(height: 14)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let pct = max(0.0, min(1.0, Double(value.location.x / width)))
                            model.setMediaVolume(for: device, volumeIndex: Int((pct * Double(maxVol)).rounded()), forceSend: false)
                        }
                        .onEnded { value in
                            let pct = max(0.0, min(1.0, Double(value.location.x / width)))
                            model.setMediaVolume(for: device, volumeIndex: Int((pct * Double(maxVol)).rounded()), forceSend: true)
                        }
                )
            }
            .frame(height: 14)
            .help("Phone media volume")
        }
    }

    @ViewBuilder
    private func progressBarSection(positionMs: Int64) -> some View {
        let duration = max(1, media.durationMs)
        let dragFraction = model.mediaSeekDragFraction[device.id]
        let isHoveredOrDragging = (model.hoveredSeekDeviceId == device.id) || (dragFraction != nil)
        let activeFraction = dragFraction
            ?? max(0.0, min(1.0, Double(positionMs) / Double(duration)))
        let displayPosMs = dragFraction.map { Int64(Double(duration) * $0) }
            ?? positionMs
        let remainingMs = max(0, duration - displayPosMs)

        VStack(spacing: 4) {
            GeometryReader { geo in
                let width = max(1, geo.size.width)
                let trackHeight: CGFloat = isHoveredOrDragging ? 5 : 4

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.22))
                        .frame(height: trackHeight)

                    Capsule()
                        .fill(Color.white)
                        .frame(width: max(trackHeight, width * CGFloat(activeFraction)), height: trackHeight)

                    let thumbSize: CGFloat = isHoveredOrDragging ? 11 : 6
                    Circle()
                        .fill(Color.white.opacity(isHoveredOrDragging ? 1.0 : 0.85))
                        .frame(width: thumbSize, height: thumbSize)
                        .shadow(color: Color.black.opacity(0.45), radius: 2, x: 0, y: 1)
                        .offset(x: max(0, min(width - thumbSize, width * CGFloat(activeFraction) - thumbSize / 2.0)))
                }
                .frame(height: 14)
                .contentShape(Rectangle())
                .onHover { hovering in
                    if hovering {
                        model.hoveredSeekDeviceId = device.id
                    } else if model.hoveredSeekDeviceId == device.id {
                        model.hoveredSeekDeviceId = nil
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            model.mediaSeekDragFraction[device.id] = max(0.0, min(1.0, Double(value.location.x / width)))
                        }
                        .onEnded { value in
                            let pct = max(0.0, min(1.0, Double(value.location.x / width)))
                            model.mediaSeekDragFraction.removeValue(forKey: device.id)
                            model.sendMediaSeek(for: device, positionMs: Int64(Double(duration) * pct))
                        }
                )
            }
            .frame(height: 14)

            HStack {
                Text(Self.formatTime(ms: displayPosMs))
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundColor(Color.white.opacity(0.75))
                    .frame(width: 40, alignment: .leading)
                Spacer(minLength: 0)
                transportControls
                Spacer(minLength: 0)
                Text("-\(Self.formatTime(ms: remainingMs))")
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundColor(Color.white.opacity(0.75))
                    .frame(width: 40, alignment: .trailing)
            }
        }
    }
}

struct MaskedIpToggleView: View {
    let prefix: String
    let ip: String
    let suffix: String
    let isRevealed: Bool
    let fontName: String
    let onToggle: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            if !prefix.isEmpty {
                Text(prefix)
                    .font(.custom(fontName, size: 11.5))
                    .foregroundColor(BridgeColors.muted)
                    .lineLimit(1)
            }

            Button(action: onToggle) {
                HStack(spacing: 5) {
                    Text("\(isRevealed ? ip : "•••.•••.•••")\(suffix)")
                        .font(.custom(fontName, size: 11.5))
                        .foregroundColor(BridgeColors.muted)
                        .lineLimit(1)

                    Image(systemName: isRevealed ? "eye.slash" : "eye")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(BridgeColors.muted.opacity(0.85))
                        .frame(width: 15, height: 15)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isRevealed ? "Hide IP address" : "Show IP address")
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Notification Card Item

struct NotificationCardView: View {
    let notification: BridgeNotification
    @ObservedObject var manager: BridgeNotificationManager
    /// Shown next to the app name when two phones are connected.
    var sourceDeviceName: String? = nil

    private var replyBinding: Binding<String> {
        Binding(
            get: { manager.replyDrafts[notification.id] ?? "" },
            set: { manager.replyDrafts[notification.id] = $0 }
        )
    }

    private var isReplyEmpty: Bool {
        (manager.replyDrafts[notification.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header: App icon + App name + Time + Close
            HStack(spacing: 8) {
                if let icon = notification.iconImage {
                    Image(nsImage: icon)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 18, height: 18)
                        .cornerRadius(4)
                } else {
                    Image(systemName: "app.badge.fill")
                        .font(.system(size: 14))
                        .foregroundColor(BridgeColors.lime)
                }

                Text(notification.app ?? "Phone")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(BridgeColors.text)
                    .lineLimit(1)

                if let source = sourceDeviceName {
                    Text("· \(source)")
                        .font(.system(size: 11.5))
                        .foregroundColor(BridgeColors.soft)
                        .lineLimit(1)
                }

                Text("•")
                    .font(.system(size: 10))
                    .foregroundColor(BridgeColors.muted)

                Text(notification.relativeTimeText)
                    .font(.system(size: 11, weight: .regular))
                    .foregroundColor(BridgeColors.muted)

                if let count = notification.messages?.count, count > 1 {
                    Text("\(count)")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(BridgeColors.lime)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(
                            Capsule().fill(BridgeColors.lime.opacity(0.18))
                        )
                }

                Spacer()

                Button(action: {
                    manager.dismiss(id: notification.id)
                }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(BridgeColors.muted)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Dismiss notification")
            }

            // Title (Sender or conversation name)
            if let title = notification.title, !title.isEmpty {
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(BridgeColors.text)
                    .lineLimit(2)
            }

            // Body: Multi-line messages or single content
            if let msgList = notification.messages, msgList.count > 1 {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(msgList) { msg in
                        VStack(alignment: .leading, spacing: 1.5) {
                            if let sender = msg.sender, !sender.isEmpty, sender != notification.title {
                                Text(sender)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(BridgeColors.lime)
                            }
                            Text(msg.text)
                                .font(.system(size: 12, weight: .regular))
                                .foregroundColor(BridgeColors.soft)
                                .lineSpacing(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            } else if let text = notification.text, !text.isEmpty {
                Text(text)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundColor(BridgeColors.soft)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // Inline Reply Field (if reply action exists)
            if let replyAction = notification.actions?.first(where: { $0.hasInput }) {
                HStack(spacing: 8) {
                    TextField(replyAction.placeholder ?? "Reply…", text: replyBinding, onCommit: {
                        submitReply(actionId: replyAction.id)
                    })
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .regular))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(BridgeColors.bg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(BridgeColors.line2, lineWidth: 1)
                    )

                    Button(action: {
                        submitReply(actionId: replyAction.id)
                    }) {
                        Text("Send")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(BridgeColors.ink)
                            .padding(.horizontal, 12)
                            .frame(height: 28)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(BridgeColors.lime)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(isReplyEmpty)
                }
                .padding(.top, 2)
            }

            // Reply failure error state
            if let errorMsg = manager.replyErrors[notification.id] {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundColor(BridgeColors.coral)

                    Text(errorMsg)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundColor(BridgeColors.coral)

                    Spacer()

                    if let replyAction = notification.actions?.first(where: { $0.hasInput }) {
                        Button(action: {
                            submitReply(actionId: replyAction.id)
                        }) {
                            Text("Retry")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(BridgeColors.coral)
                                .underline()
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 1)
            }

            // Standard Action Buttons (e.g. "Mark as read", "Archive")
            if let actions = notification.actions?.filter({ !$0.hasInput }), !actions.isEmpty {
                HStack(spacing: 8) {
                    ForEach(actions) { action in
                        Button(action: {
                            manager.sendAction(id: notification.id, actionId: action.id)
                        }) {
                            Text(action.title)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(BridgeColors.soft)
                                .padding(.horizontal, 10)
                                .frame(height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .stroke(BridgeColors.line2, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(12)
        .bridgeCard()
    }

    private func submitReply(actionId: Int) {
        let text = manager.replyDrafts[notification.id] ?? ""
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        manager.sendReply(id: notification.id, actionId: actionId, replyText: trimmed)
        manager.replyDrafts[notification.id] = ""
    }
}

// MARK: - File Transfer Card View

struct FileTransferCardView: View {
    @ObservedObject var item: FileTransferItem
    let manager: BridgeFileTransferManager

    private var isFailed: Bool {
        if case .failed = item.status { return true }
        return false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(BridgeColors.bg)
                        .frame(width: 32, height: 32)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(BridgeColors.line2, lineWidth: 1)
                        )

                    Image(systemName: item.iconSymbolName)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(statusAccentColor)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Image(systemName: item.direction == .outgoing ? "arrow.up.right" : "arrow.down.left")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(BridgeColors.muted)

                        Text(item.fileName)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(BridgeColors.text)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(item.fileName)
                    }

                    Text(statusSubtitle)
                        .font(.system(size: 10.5, weight: .regular).monospacedDigit())
                        .foregroundColor(isFailed ? BridgeColors.coral : (item.status == .cancelled ? BridgeColors.muted : (item.status == .completed ? BridgeColors.lime : BridgeColors.muted)))
                        .lineLimit(1)
                        .help(item.status == .completed ? "\(item.direction == .incoming ? "Received from" : "Sent to") \(item.deviceName) (\(item.formattedTotalSize))" : statusSubtitle)

                    if item.status == .transferring && !item.remainingTimeText.isEmpty {
                        Text(item.remainingTimeText)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(BridgeColors.soft)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                // Action controls depending on transfer state
                HStack(spacing: 4) {
                    if item.status == .waitingConfirmation && item.direction == .incoming {
                        Button(action: {
                            manager.acceptIncomingTransfer(item)
                        }) {
                            Text("Accept")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(BridgeColors.ink)
                                .padding(.horizontal, 10)
                                .frame(height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 7)
                                        .fill(BridgeColors.lime)
                                )
                        }
                        .buttonStyle(.plain)

                        Button(action: {
                            manager.cancelTransfer(id: item.id)
                        }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(BridgeColors.muted)
                                .frame(width: 24, height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 7)
                                        .fill(BridgeColors.bg)
                                )
                        }
                        .buttonStyle(.plain)
                        .help("Decline")
                    } else if item.status == .transferring {
                        Button(action: {
                            manager.pauseTransfer(id: item.id)
                        }) {
                            Image(systemName: "pause.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(BridgeColors.soft)
                                .frame(width: 24, height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 7)
                                        .fill(BridgeColors.bg)
                                )
                        }
                        .buttonStyle(.plain)
                        .help("Pause transfer")

                        Button(action: {
                            manager.cancelTransfer(id: item.id)
                        }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(BridgeColors.coral)
                                .frame(width: 24, height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 7)
                                        .fill(BridgeColors.bg)
                                )
                        }
                        .buttonStyle(.plain)
                        .help("Cancel transfer")
                    } else if item.status == .paused {
                        Button(action: {
                            manager.resumeTransfer(id: item.id)
                        }) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(BridgeColors.lime)
                                .frame(width: 24, height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 7)
                                        .fill(BridgeColors.bg)
                                )
                        }
                        .buttonStyle(.plain)
                        .help("Resume transfer")

                        Button(action: {
                            manager.cancelTransfer(id: item.id)
                        }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(BridgeColors.coral)
                                .frame(width: 24, height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 7)
                                        .fill(BridgeColors.bg)
                                )
                        }
                        .buttonStyle(.plain)
                        .help("Cancel transfer")
                    } else if item.status == .hashing || item.status == .waitingConfirmation || item.status == .verifying {
                        Button(action: {
                            manager.cancelTransfer(id: item.id)
                        }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(BridgeColors.muted)
                                .frame(width: 24, height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 7)
                                        .fill(BridgeColors.bg)
                                )
                        }
                        .buttonStyle(.plain)
                        .help("Cancel")
                    } else if item.status == .completed, let savedURL = (item.destinationUrl ?? item.sourceUrl) {
                        Button(action: {
                            NSWorkspace.shared.activateFileViewerSelecting([savedURL])
                        }) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(BridgeColors.soft)
                                .frame(width: 24, height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 7)
                                        .fill(BridgeColors.bg)
                                )
                        }
                        .buttonStyle(.plain)
                        .help("Show in Finder")

                        if item.direction == .incoming {
                            Button(action: {
                                NSWorkspace.shared.open(savedURL)
                            }) {
                                Text("Open")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(BridgeColors.lime)
                                    .padding(.horizontal, 8)
                                    .frame(height: 24)
                                    .background(
                                        RoundedRectangle(cornerRadius: 7)
                                            .stroke(BridgeColors.lime.opacity(0.35), lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    } else if case .failed(let reason) = item.status {
                        if reason.contains("System Settings") || reason.contains("Permission denied") {
                            Button(action: {
                                manager.openFilesAndFoldersSettings()
                            }) {
                                Text("Settings")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(BridgeColors.lime)
                                    .padding(.horizontal, 8)
                                    .frame(height: 24)
                                    .background(
                                        RoundedRectangle(cornerRadius: 7)
                                            .stroke(BridgeColors.lime.opacity(0.4), lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                            .help("Open macOS Privacy & Security Settings")
                        } else {
                            Button(action: {
                                manager.retryTransfer(id: item.id)
                            }) {
                                Text("Retry")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(BridgeColors.lime)
                                    .padding(.horizontal, 8)
                                    .frame(height: 24)
                                    .background(
                                        RoundedRectangle(cornerRadius: 7)
                                            .stroke(BridgeColors.lime.opacity(0.4), lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                            .help("Retry transfer")
                        }

                        Button(action: {
                            manager.dismissTransfer(id: item.id)
                        }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(BridgeColors.muted)
                                .frame(width: 24, height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 7)
                                        .fill(BridgeColors.bg)
                                )
                        }
                        .buttonStyle(.plain)
                        .help("Dismiss")
                    } else if item.status == .cancelled {
                        Button(action: {
                            manager.dismissTransfer(id: item.id)
                        }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(BridgeColors.muted)
                                .frame(width: 24, height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 7)
                                        .fill(BridgeColors.bg)
                                )
                        }
                        .buttonStyle(.plain)
                        .help("Dismiss")
                    }
                }
            }

            // Progress bar for active/paused transfers
            if item.status == .transferring || item.status == .paused || item.status == .verifying {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(BridgeColors.bg)
                            .frame(height: 5)

                        Capsule()
                            .fill(item.status == .paused ? BridgeColors.muted : BridgeColors.lime)
                            .frame(width: max(6, geo.size.width * CGFloat(item.progress)), height: 5)
                    }
                }
                .frame(height: 5)
            }

            if item.isExecutable {
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 9.5))
                        .foregroundColor(BridgeColors.amber)
                    Text("Executable file · Verify sender before opening")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(BridgeColors.amber)
                    Spacer()
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(BridgeColors.amber.opacity(0.12))
                )
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(BridgeColors.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(BridgeColors.line2.opacity(0.45), lineWidth: 1)
        )
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "h:mm a"
        return f
    }()

    private var statusAccentColor: Color {
        switch item.status {
        case .completed:
            return BridgeColors.lime
        case .failed:
            return BridgeColors.coral
        case .cancelled:
            return BridgeColors.muted
        case .paused:
            return BridgeColors.muted
        default:
            return BridgeColors.lime
        }
    }

    private var statusSubtitle: String {
        switch item.status {
        case .hashing:
            return item.isFolder ? "Packaging folder…" : "\(item.formattedTotalSize) · Preparing…"
        case .waitingConfirmation:
            return item.direction == .incoming
                ? "\(item.formattedTotalSize) · From \(item.deviceName)"
                : "\(item.formattedTotalSize) · Connecting to \(item.deviceName)…"
        case .transferring:
            let pct = item.percentageInt
            let speedStr = item.formattedSpeed.isEmpty ? "" : " · \(item.formattedSpeed)"
            return "\(pct)% · \(item.formattedProgressSize)\(speedStr)"
        case .paused:
            let pct = item.percentageInt
            return "Paused (\(pct)%) · \(item.formattedProgressSize)"
        case .verifying:
            return item.isFolder ? "Extracting folder…" : "Verifying SHA-256 checksum…"
        case .completed:
            let dev = item.deviceName.isEmpty ? "" : " · \(item.deviceName)"
            return "\(item.formattedTotalSize)\(dev)"
        case .cancelled:
            return "Cancelled"
        case .failed(let msg):
            return msg.isEmpty ? "Connection lost during transfer." : msg
        }
    }
}

// MARK: - Isolated Status Dot View

final class StatusDotTicker: ObservableObject {
    static let shared = StatusDotTicker()
    @Published var breathe: Bool = false
    private var timer: Timer?

    private init() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: true) { [weak self] _ in
            self?.breathe.toggle()
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        breathe = false
    }
}

struct StatusDotView: View {
    let isConnected: Bool
    @ObservedObject private var ticker = StatusDotTicker.shared

    var body: some View {
        Circle()
            .fill(isConnected ? BridgeColors.lime : BridgeColors.muted)
            .frame(width: 7, height: 7)
            .scaleEffect(ticker.breathe && isConnected ? 0.8 : 1.0)
            .opacity(ticker.breathe && isConnected ? 0.35 : 1.0)
            .animation(
                isConnected ? Animation.easeInOut(duration: 1.2) : .default,
                value: ticker.breathe
            )
    }
}

struct BridgeSwitchToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button(action: {
            withAnimation(.easeInOut(duration: 0.16)) {
                configuration.isOn.toggle()
            }
        }) {
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                Capsule()
                    .fill(configuration.isOn ? BridgeColors.lime : BridgeColors.line2)
                    .frame(width: 38, height: 22)

                Circle()
                    .fill(Color.white)
                    .shadow(color: Color.black.opacity(0.22), radius: 1.5, x: 0, y: 1)
                    .frame(width: 18, height: 18)
                    .padding(2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Phosphor Navigation Tab Icons

struct PhosphorIcons {
    static let svgs: [String: String] = [
        "device-mobile": "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" fill=\"black\"><path d=\"M176,16H80A24,24,0,0,0,56,40V216a24,24,0,0,0,24,24h96a24,24,0,0,0,24-24V40A24,24,0,0,0,176,16ZM72,64H184V192H72Zm8-32h96a8,8,0,0,1,8,8v8H72V40A8,8,0,0,1,80,32Zm96,192H80a8,8,0,0,1-8-8v-8H184v8A8,8,0,0,1,176,224Z\"/></svg>",
        "device-mobile-bold": "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\"><rect x=\"64\" y=\"24\" width=\"128\" height=\"208\" rx=\"16\" fill=\"none\" stroke=\"black\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"24\"/><line x1=\"64\" y1=\"64\" x2=\"192\" y2=\"64\" fill=\"none\" stroke=\"black\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"24\"/><line x1=\"64\" y1=\"192\" x2=\"192\" y2=\"192\" fill=\"none\" stroke=\"black\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"24\"/></svg>",
        "device-mobile-fill": "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" fill=\"black\"><path d=\"M176,16H80A24,24,0,0,0,56,40V216a24,24,0,0,0,24,24h96a24,24,0,0,0,24-24V40A24,24,0,0,0,176,16ZM80,32h96a8,8,0,0,1,8,8v8H72V40A8,8,0,0,1,80,32Zm96,192H80a8,8,0,0,1-8-8v-8H184v8A8,8,0,0,1,176,224Z\"/></svg>",
        "bell": "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" fill=\"black\"><path d=\"M221.8,175.94C216.25,166.38,208,139.33,208,104a80,80,0,1,0-160,0c0,35.34-8.26,62.38-13.81,71.94A16,16,0,0,0,48,200H88.81a40,40,0,0,0,78.38,0H208a16,16,0,0,0,13.8-24.06ZM128,216a24,24,0,0,1-22.62-16h45.24A24,24,0,0,1,128,216ZM48,184c7.7-13.24,16-43.92,16-80a64,64,0,1,1,128,0c0,36.05,8.28,66.73,16,80Z\"/></svg>",
        "bell-bold": "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\"><path d=\"M96,184v8a32,32,0,0,0,64,0v-8\" fill=\"none\" stroke=\"black\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"24\"/><path d=\"M56,104a72,72,0,0,1,144,0c0,35.82,8.3,56.6,14.9,68A8,8,0,0,1,208,184H48a8,8,0,0,1-6.88-12C47.71,160.6,56,139.81,56,104Z\" fill=\"none\" stroke=\"black\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"24\"/></svg>",
        "bell-fill": "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" fill=\"black\"><path d=\"M221.8,175.94C216.25,166.38,208,139.33,208,104a80,80,0,1,0-160,0c0,35.34-8.26,62.38-13.81,71.94A16,16,0,0,0,48,200H88.81a40,40,0,0,0,78.38,0H208a16,16,0,0,0,13.8-24.06ZM128,216a24,24,0,0,1-22.62-16h45.24A24,24,0,0,1,128,216Z\"/></svg>",
        "paper-plane-tilt": "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" fill=\"black\"><path d=\"M227.32,28.68a16,16,0,0,0-15.66-4.08l-.15,0L19.57,82.84a16,16,0,0,0-2.49,29.8L102,154l41.3,84.87A15.86,15.86,0,0,0,157.74,248q.69,0,1.38-.06a15.88,15.88,0,0,0,14-11.51l58.2-191.94c0-.05,0-.1,0-.15A16,16,0,0,0,227.32,28.68ZM157.83,231.85l-.05.14,0-.07-40.06-82.3,48-48a8,8,0,0,0-11.31-11.31l-48,48L24.08,98.25l-.07,0,.14,0L216,40Z\"/></svg>",
        "paper-plane-tilt-bold": "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\"><line x1=\"108\" y1=\"148\" x2=\"160\" y2=\"96\" fill=\"none\" stroke=\"black\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"24\"/><path d=\"M223.69,42.18a8,8,0,0,0-9.87-9.87l-192,58.22a8,8,0,0,0-1.25,14.93L108,148l42.54,87.42a8,8,0,0,0,14.93-1.25Z\" fill=\"none\" stroke=\"black\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"24\"/></svg>",
        "paper-plane-tilt-fill": "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" fill=\"black\"><path d=\"M231.4,44.34s0,.1,0,.15l-58.2,191.94a15.88,15.88,0,0,1-14,11.51q-.69.06-1.38.06a15.86,15.86,0,0,1-14.42-9.15L107,164.15a4,4,0,0,1,.77-4.58l57.92-57.92a8,8,0,0,0-11.31-11.31L96.43,148.26a4,4,0,0,1-4.58.77L17.08,112.64a16,16,0,0,1,2.49-29.8l191.94-58.2.15,0A16,16,0,0,1,231.4,44.34Z\"/></svg>",
        "gear-six": "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" fill=\"black\"><path d=\"M128,80a48,48,0,1,0,48,48A48.05,48.05,0,0,0,128,80Zm0,80a32,32,0,1,1,32-32A32,32,0,0,1,128,160Zm109.94-52.79a8,8,0,0,0-3.89-5.4l-29.83-17-.12-33.62a8,8,0,0,0-2.83-6.08,111.91,111.91,0,0,0-36.72-20.67,8,8,0,0,0-6.46.59L128,41.85,97.88,25a8,8,0,0,0-6.47-.6A112.1,112.1,0,0,0,54.73,45.15a8,8,0,0,0-2.83,6.07l-.15,33.65-29.83,17a8,8,0,0,0-3.89,5.4,106.47,106.47,0,0,0,0,41.56,8,8,0,0,0,3.89,5.4l29.83,17,.12,33.62a8,8,0,0,0,2.83,6.08,111.91,111.91,0,0,0,36.72,20.67,8,8,0,0,0,6.46-.59L128,214.15,158.12,231a7.91,7.91,0,0,0,3.9,1,8.09,8.09,0,0,0,2.57-.42,112.1,112.1,0,0,0,36.68-20.73,8,8,0,0,0,2.83-6.07l.15-33.65,29.83-17a8,8,0,0,0,3.89-5.4A106.47,106.47,0,0,0,237.94,107.21Zm-15,34.91-28.57,16.25a8,8,0,0,0-3,3c-.58,1-1.19,2.06-1.81,3.06a7.94,7.94,0,0,0-1.22,4.21l-.15,32.25a95.89,95.89,0,0,1-25.37,14.3L134,199.13a8,8,0,0,0-3.91-1h-.19c-1.21,0-2.43,0-3.64,0a8.08,8.08,0,0,0-4.1,1l-28.84,16.1A96,96,0,0,1,67.88,201l-.11-32.2a8,8,0,0,0-1.22-4.22c-.62-1-1.23-2-1.8-3.06a8.09,8.09,0,0,0-3-3.06l-28.6-16.29a90.49,90.49,0,0,1,0-28.26L61.67,97.63a8,8,0,0,0,3-3c.58-1,1.19-2.06,1.81-3.06a7.94,7.94,0,0,0,1.22-4.21l.15-32.25a95.89,95.89,0,0,1,25.37-14.3L122,56.87a8,8,0,0,0,4.1,1c1.21,0,2.43,0,3.64,0a8.08,8.08,0,0,0,4.1-1l28.84-16.1A96,96,0,0,1,188.12,55l.11,32.2a8,8,0,0,0,1.22,4.22c.62,1,1.23,2,1.8,3.06a8.09,8.09,0,0,0,3,3.06l28.6,16.29A90.49,90.49,0,0,1,222.9,142.12Z\"/></svg>",
        "gear-six-bold": "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\"><circle cx=\"128\" cy=\"128\" r=\"40\" fill=\"none\" stroke=\"black\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"24\"/><path d=\"M130.05,206.11c-1.34,0-2.69,0-4,0L94,224a104.61,104.61,0,0,1-34.11-19.2l-.12-36c-.71-1.12-1.38-2.25-2-3.41L25.9,147.24a99.15,99.15,0,0,1,0-38.46l31.84-18.1c.65-1.15,1.32-2.29,2-3.41l.16-36A104.58,104.58,0,0,1,94,32l32,17.89c1.34,0,2.69,0,4,0L162,32a104.61,104.61,0,0,1,34.11,19.2l.12,36c.71,1.12,1.38,2.25,2,3.41l31.85,18.14a99.15,99.15,0,0,1,0,38.46l-31.84,18.1c-.65,1.15-1.32,2.29-2,3.41l-.16,36A104.58,104.58,0,0,1,162,224Z\" fill=\"none\" stroke=\"black\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"24\"/></svg>",
        "gear-six-fill": "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" fill=\"black\"><path d=\"M237.94,107.21a8,8,0,0,0-3.89-5.4l-29.83-17-.12-33.62a8,8,0,0,0-2.83-6.08,111.91,111.91,0,0,0-36.72-20.67,8,8,0,0,0-6.46.59L128,41.85,97.88,25a8,8,0,0,0-6.47-.6A111.92,111.92,0,0,0,54.73,45.15a8,8,0,0,0-2.83,6.07l-.15,33.65-29.83,17a8,8,0,0,0-3.89,5.4,106.47,106.47,0,0,0,0,41.56,8,8,0,0,0,3.89,5.4l29.83,17,.12,33.63a8,8,0,0,0,2.83,6.08,111.91,111.91,0,0,0,36.72,20.67,8,8,0,0,0,6.46-.59L128,214.15,158.12,231a7.91,7.91,0,0,0,3.9,1,8.09,8.09,0,0,0,2.57-.42,112.1,112.1,0,0,0,36.68-20.73,8,8,0,0,0,2.83-6.07l.15-33.65,29.83-17a8,8,0,0,0,3.89-5.4A106.47,106.47,0,0,0,237.94,107.21ZM128,168a40,40,0,1,1,40-40A40,40,0,0,1,128,168Z\"/></svg>"
    ]

    private static var cache: [String: NSImage] = [:]

    static func image(named name: String) -> NSImage? {
        if let cached = cache[name] { return cached }
        guard let svg = svgs[name], let data = svg.data(using: .utf8), let img = NSImage(data: data) else {
            return nil
        }
        img.isTemplate = true
        cache[name] = img
        return img
    }
}

struct PhosphorIconView: View {
    let name: String
    var size: CGFloat = 15

    var body: some View {
        if let img = PhosphorIcons.image(named: name) {
            Image(nsImage: img)
                .renderingMode(.template)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
        }
    }
}

// MARK: - Main Menu Bar View

struct MacSaveLocationRow: View {
    @ObservedObject var fileTransferManager: BridgeFileTransferManager

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Location to Save Files")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(BridgeColors.text)
                Text(fileTransferManager.saveLocationDisplayName)
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundColor(BridgeColors.muted)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            HStack(spacing: 6) {
                if fileTransferManager.hasCustomSaveLocation {
                    Button(action: {
                        fileTransferManager.resetSaveLocation()
                    }, label: {
                        Text("Reset")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(BridgeColors.muted)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(BridgeColors.line)
                            .cornerRadius(6)
                    })
                    .buttonStyle(PlainButtonStyle())
                }

                Button(action: {
                    fileTransferManager.chooseSaveLocation()
                }, label: {
                    Text("Change")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(BridgeColors.lime)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(BridgeColors.lime.opacity(0.12))
                        .cornerRadius(6)
                })
                .buttonStyle(PlainButtonStyle())
            }
        }
    }
}
