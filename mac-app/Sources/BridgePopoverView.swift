import SwiftUI
import AppKit
import UniformTypeIdentifiers

extension Notification.Name {
    /// Posted when a view asks the menu bar popover to close (e.g. after opening Settings).
    static let bridgeClosePopover = Notification.Name("BridgeClosePopover")
}

private let secondaryText = Color(red: 235 / 255, green: 235 / 255, blue: 245 / 255).opacity(0.72)
private let tertiaryText = Color(red: 235 / 255, green: 235 / 255, blue: 245 / 255).opacity(0.6)
private let systemGreen = Color(red: 0.19, green: 0.82, blue: 0.35)
private let systemRed = Color(red: 1, green: 0.27, blue: 0.23)
private let systemIndigo = Color(red: 0.37, green: 0.36, blue: 0.90)

// MARK: - Popover

struct BridgeMenuView: View {
    @ObservedObject var model: BridgeModel
    @ObservedObject var notifManager: BridgeNotificationManager = BridgeNotificationManager.shared
    @ObservedObject var fileTransferManager: BridgeFileTransferManager = BridgeFileTransferManager.shared
    @ObservedObject var axObserver: AXNotificationObserver = AXNotificationObserver.shared

    static let width: CGFloat = 372

    private var isPaired: Bool { model.isConnected || model.pairedDevice != nil }
    private var phones: [ConnectedDeviceInfo] { Array(model.connectedDevicesList.prefix(BridgeServer.maxConnectedPhones)) }
    private var hasTwoPhones: Bool { phones.count >= 2 }

    private var selectedPhone: ConnectedDeviceInfo? {
        phones.first(where: { $0.id == model.selectedTargetDeviceId }) ?? phones.first
    }

    private var tab: BridgeModel.BridgeTab {
        model.selectedTab == .settings ? .devices : model.selectedTab
    }

    var body: some View {
        VStack(spacing: 10) {
            if isPaired {
                header
                tabBar
                switch tab {
                case .notifications: alertsTab
                case .files: filesTab
                default: phoneTab
                }
            } else {
                pairingView
            }

            Rectangle()
                .fill(Color.white.opacity(0.1))
                .frame(height: 1)
                .padding(.horizontal, 6)

            footerMenu
        }
        .padding(12)
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
        .capsuleButtonShape()
        .background(
            // A frosted layer under the content, like Control Center, so busy wallpapers don't show through as much.
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Color.black.opacity(0.18))
                .padding(-60)
                .ignoresSafeArea()
        )
        .foregroundColor(.white)
        .environment(\.colorScheme, .dark)
        .onAppear {
            axObserver.checkTrustNow()
            model.refreshLaunchAtLoginStatus()
        }
    }

    // MARK: Header

    @ViewBuilder
    private var header: some View {
        if hasTwoPhones {
            HStack(spacing: 6) {
                ForEach(phones) { phone in
                    let isSelected = phone.id == selectedPhone?.id
                    Button {
                        withAnimation(.easeOut(duration: 0.2)) { model.selectedTargetDeviceId = phone.id }
                    } label: {
                        HStack(spacing: 8) {
                            PhoneThumbnailView(profile: phone.profile, height: 42)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(phone.name)
                                    .font(.system(size: 12, weight: .semibold))
                                    .lineLimit(1)
                                Text("\(batteryText(phone)) · Wi-Fi")
                                    .font(.system(size: 10))
                                    .foregroundColor(tertiaryText)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.leading, 9)
                        .padding(.trailing, 12)
                        .frame(maxWidth: .infinity, minHeight: 54, maxHeight: 54)
                        .background(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .fill(isSelected ? Color.white.opacity(0.17) : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .stroke(Color.white.opacity(isSelected ? 0.14 : 0), lineWidth: 0.5)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .help("Show \(phone.name)")
                }
            }
            .padding(.horizontal, 2)
            .padding(.top, 2)
        } else {
            HStack(spacing: 10) {
                PhoneThumbnailView(profile: selectedPhone?.profile, height: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(selectedPhone?.name ?? model.pairedDevice ?? "Phone")
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        Circle()
                            .fill(model.isConnected ? systemGreen : Color.gray)
                            .frame(width: 6, height: 6)
                        Text(model.isConnected ? "Connected · Same Wi-Fi" : "Not connected · Open Bridge on your phone")
                            .font(.system(size: 11))
                            .foregroundColor(secondaryText)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                if let phone = selectedPhone, phone.batteryLevel != nil {
                    BatteryGlyph(level: phone.batteryLevel ?? 0, isCharging: phone.isCharging)
                        .opacity(model.isBatteryStale(phone) ? 0.5 : 1)
                }
                Button {
                    openSettings(.phones)
                } label: {
                    Image(systemName: "plus").frame(width: 16, height: 16)
                }
                .glassButton()
                .circleButtonShape()
                .help("Pair another phone")
                .accessibilityLabel("Pair another phone")
            }
            .padding(.horizontal, 4)
            .padding(.top, 4)
        }
    }

    private func batteryText(_ phone: ConnectedDeviceInfo) -> String {
        guard let level = phone.batteryLevel else { return "—" }
        return "\(level)%"
    }

    // MARK: Tabs

    private var tabBar: some View {
        HStack(spacing: 4) {
            tabButton(.devices, title: "Phone", symbol: "iphone", badge: 0)
            tabButton(.notifications, title: "Alerts", symbol: "bell", badge: notifManager.activeNotifications.count)
            tabButton(.files, title: "Files", symbol: "folder", badge: 0)
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 19, style: .continuous).fill(Color(red: 118 / 255, green: 118 / 255, blue: 128 / 255).opacity(0.24)))
        .padding(.vertical, 4)
    }

    private func tabButton(_ value: BridgeModel.BridgeTab, title: String, symbol: String, badge: Int) -> some View {
        let isSelected = tab == value
        return Button {
            if model.selectedTab != value { model.selectedTab = value }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .medium))
                Text(title)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                if badge > 0 {
                    Text("\(badge)")
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundColor(bridgeOnAccent)
                        .padding(.horizontal, 5)
                        .frame(minWidth: 18, minHeight: 16, maxHeight: 16)
                        .background(Capsule().fill(BridgeColors.lime))
                }
            }
            .foregroundColor(isSelected ? .white : secondaryText)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 30, maxHeight: 30)
            .background(
                Capsule().fill(isSelected ? Color.white.opacity(0.22) : Color.clear)
                    .shadow(color: .black.opacity(isSelected ? 0.25 : 0), radius: 1.5, y: 1)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: Phone tab

    @ViewBuilder
    private var phoneTab: some View {
        VStack(spacing: 10) {
            if let phone = selectedPhone {
                quickButtons(phone)
                controlHint(phone)
                if let media = phone.mediaInfo, media.isActive {
                    NowPlayingCardView(device: phone, media: media, model: model, sourceName: phone.name)
                }
            } else {
                HStack(spacing: 10) {
                    Image(systemName: "wifi.exclamationmark")
                        .font(.system(size: 16))
                        .foregroundColor(secondaryText)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Waiting for \(model.pairedDevice ?? "your phone")")
                            .font(.system(size: 13, weight: .medium))
                        Text("Open Bridge on your phone and tap Connect. Both need the same Wi-Fi.")
                            .font(.system(size: 11))
                            .foregroundColor(tertiaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
                .bridgeCard()
            }

            VStack(spacing: 0) {
                menuCardRow(symbol: "doc.on.clipboard", title: "Clipboard", subtitle: clipboardHint)
                Button {
                    closePopover()
                    model.selectFilesToSend()
                } label: {
                    menuCardRow(symbol: "square.and.arrow.down", title: "Send a file…", subtitle: "Or drop files on the menu bar icon")
                }
                .buttonStyle(HoverRowButtonStyle())
                .disabled(!model.isConnected)
                .opacity(model.isConnected ? 1 : 0.5)
            }
            .padding(4)
            .bridgeCard()
        }
    }

    private var clipboardHint: String {
        if !notifManager.isClipboardSyncEnabled { return "Off · turn on in Settings → Clipboard" }
        guard let text = model.lastSyncedText?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return hasTwoPhones ? "Copy on any device · goes to both phones" : "Copy on one device, paste on the other"
        }
        let snippet = text.count > 40 ? String(text.prefix(40)) + "…" : text
        let direction = model.lastSyncedOutgoing ? (hasTwoPhones ? "sent to both phones" : "sent to phone") : "from phone"
        return "“\(snippet.replacingOccurrences(of: "\n", with: " "))” · \(direction)"
    }

    private func menuCardRow(symbol: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 13))
                .foregroundColor(secondaryText)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(tertiaryText)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .contentShape(Rectangle())
    }

    private func quickButtons(_ phone: ConnectedDeviceInfo) -> some View {
        let mirrorState = model.phoneMirrorState(for: phone)
        let mirrorActive = mirrorState == .streaming
        let mirrorPending = mirrorState == .waitingForPhone
        let soundActive = phone.ringerMode != .normal
        return HStack(alignment: .top, spacing: 8) {
            RoundQuickButton(
                symbol: phone.ringerMode.symbolName,
                label: phone.ringerMode.displayName,
                fill: soundActive ? BridgeColors.lime : nil,
                foreground: soundActive ? bridgeOnAccent : .white,
                isPending: model.pendingRingerDeviceIds.contains(phone.id),
                help: "Sound mode on \(phone.name): Sound → Vibrate → Silent"
            ) { model.cycleRingerMode(for: phone) }

            RoundQuickButton(
                symbol: "moon.fill",
                label: "Focus",
                fill: phone.isDndEnabled ? systemIndigo : nil,
                foreground: .white,
                isPending: model.pendingDndDeviceIds.contains(phone.id),
                help: phone.isDndEnabled ? "Turn off Do Not Disturb on \(phone.name)" : "Turn on Do Not Disturb on \(phone.name)"
            ) { model.toggleDnd(for: phone) }

            RoundQuickButton(
                symbol: "rectangle.on.rectangle",
                label: mirrorActive ? "Mirroring" : (mirrorPending ? "Starting…" : "Mirror"),
                fill: (mirrorActive || mirrorPending) ? BridgeColors.lime : nil,
                foreground: (mirrorActive || mirrorPending) ? bridgeOnAccent : .white,
                isPending: mirrorPending,
                help: mirrorActive ? "Stop mirroring \(phone.name)" : "Show \(phone.name) on this Mac"
            ) { model.togglePhoneMirroring(for: phone) }

            RoundQuickButton(
                symbol: phone.isRingingPhone ? "bell.and.waves.left.and.right.fill" : "bell",
                label: phone.isRingingPhone ? "Stop" : "Ring",
                fill: phone.isRingingPhone ? systemRed : nil,
                foreground: .white,
                isPending: model.pendingRingDeviceIds.contains(phone.id),
                help: phone.isRingingPhone ? "Stop ringing \(phone.name)" : "Ring \(phone.name) until stopped"
            ) { model.toggleRingPhone(for: phone) }
        }
    }

    @ViewBuilder
    private func controlHint(_ phone: ConnectedDeviceInfo) -> some View {
        let message: String? = {
            if let err = model.controlErrorHints[phone.id] { return err }
            if case .error(let mirrorErr) = model.phoneMirrorState(for: phone) { return mirrorErr }
            if model.dndHintDeviceIds.contains(phone.id) && !phone.hasDndPermission {
                return "Allow Do Not Disturb access in Bridge on \(phone.name)."
            }
            return nil
        }()
        if let message = message {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.system(size: 11))
                    .foregroundColor(systemRed)
                Text(message)
                    .font(.system(size: 11))
                    .foregroundColor(secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
        }
    }

    // MARK: Alerts tab

    private var alertsTab: some View {
        VStack(spacing: 6) {
            if !notifManager.isSystemNotificationAllowed && notifManager.isEffectiveAndroidReceiveEnabled {
                permissionNotice(
                    symbol: "bell.badge",
                    title: "Mac banners are off",
                    detail: "Allow Bridge in System Settings → Notifications."
                ) { notifManager.openNotificationSettings() }
            }
            if !axObserver.isAccessibilityTrusted && notifManager.isEffectiveMacForwardEnabled {
                permissionNotice(
                    symbol: "hand.raised",
                    title: "Mac alerts aren't reaching your phone",
                    detail: "Allow Bridge in System Settings → Accessibility."
                ) { axObserver.promptAccessibilityPermissions() }
            }

            if notifManager.activeNotifications.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: notifManager.isEffectiveAndroidReceiveEnabled ? "bell.slash" : "pause.circle")
                        .font(.system(size: 22))
                        .foregroundColor(tertiaryText)
                    Text(notifManager.isEffectiveAndroidReceiveEnabled ? "No Notifications" : "Notifications Paused")
                        .font(.system(size: 13, weight: .semibold))
                    Text(notifManager.isEffectiveAndroidReceiveEnabled
                         ? "New notifications from your phone appear here."
                         : "Turn on Phone Notifications on Mac in Settings.")
                        .font(.system(size: 11))
                        .foregroundColor(tertiaryText)
                        .multilineTextAlignment(.center)
                }
                .padding(.vertical, 22)
                .frame(maxWidth: .infinity)
                .bridgeCard()
            } else {
                HStack {
                    Text(hasTwoPhones ? "From both phones" : "From your phone")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(tertiaryText)
                    Spacer()
                    Button("Clear All") { notifManager.clearAll() }
                        .glassButton()
                        .controlSize(.small)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 2)

                let list = VStack(spacing: 6) {
                    ForEach(notifManager.activeNotifications) { notif in
                        NotificationCardView(
                            notification: notif,
                            manager: notifManager,
                            sourceDeviceName: hasTwoPhones ? notifManager.sourceDeviceNames[notif.id] : nil
                        )
                    }
                }
                ViewThatFits(in: .vertical) {
                    list
                    ScrollView(.vertical, showsIndicators: true) { list }
                        .frame(height: 260)
                }
                .frame(maxHeight: 260)
            }
        }
    }

    private func permissionNotice(symbol: String, title: String, detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                SettingsIcon(symbol: symbol, color: systemRed, size: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 12, weight: .semibold))
                    Text(detail).font(.system(size: 11)).foregroundColor(tertiaryText)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(tertiaryText)
            }
            .padding(10)
            .bridgeCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Files tab

    private var filesTab: some View {
        let target = selectedPhone?.name ?? model.targetDeviceDisplayName
        return VStack(spacing: 8) {
            VStack(spacing: 6) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 24, weight: .light))
                    .foregroundColor(model.isDropTargeted ? BridgeColors.lime : secondaryText)
                Text(model.isConnected
                     ? (model.isDropTargeted ? "Release to send to \(target)" : "Drop files to send to \(target)")
                     : "Connect your phone to send files")
                    .font(.system(size: 13, weight: .semibold))
                    .multilineTextAlignment(.center)
                Text("Direct over Wi-Fi · encrypted end to end")
                    .font(.system(size: 11))
                    .foregroundColor(tertiaryText)
                Button("Choose Files…") {
                    closePopover()
                    model.selectFilesToSend()
                }
                .glassButton()
                .disabled(!model.isConnected)
                .padding(.top, 4)
            }
            .padding(18)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(model.isDropTargeted ? BridgeColors.lime.opacity(0.1) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(model.isDropTargeted ? BridgeColors.lime : Color.white.opacity(0.25),
                                  style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            )
            .contentShape(Rectangle())
            .onDrop(of: [.fileURL], isTargeted: $model.isDropTargeted, perform: handleDrop)

            if !fileTransferManager.transfers.isEmpty {
                HStack {
                    Text("Transfers")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(tertiaryText)
                    Spacer()
                    if fileTransferManager.transfers.contains(where: { $0.status == .completed }) {
                        Button("Clear Completed") { fileTransferManager.clearCompletedTransfers() }
                            .glassButton()
                        .controlSize(.small)
                    }
                }
                .padding(.horizontal, 6)

                let list = VStack(spacing: 6) {
                    ForEach(fileTransferManager.transfers) { item in
                        FileTransferCardView(item: item, manager: fileTransferManager)
                    }
                }
                ViewThatFits(in: .vertical) {
                    list
                    ScrollView(.vertical, showsIndicators: true) { list }
                        .frame(height: 240)
                }
                .frame(maxHeight: 240)
            }
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard model.isConnected else { return false }
        var collected: [URL] = []
        let group = DispatchGroup()
        let lock = NSLock()
        for provider in providers where provider.canLoadObject(ofClass: NSURL.self) {
            group.enter()
            _ = provider.loadObject(ofClass: NSURL.self) { object, _ in
                defer { group.leave() }
                if let url = object as? URL {
                    lock.lock(); collected.append(url); lock.unlock()
                }
            }
        }
        group.notify(queue: .main) {
            if !collected.isEmpty { model.sendFiles(collected) }
        }
        return true
    }

    // MARK: Pairing (no phone yet)

    private var pairingView: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                BridgeLogoMark()
                VStack(alignment: .leading, spacing: 1) {
                    Text("Bridge").font(.system(size: 15, weight: .semibold))
                    Text("Pair your Android phone").font(.system(size: 11)).foregroundColor(secondaryText)
                }
                Spacer()
            }
            .padding(.horizontal, 4)
            .padding(.top, 4)

            VStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.white)
                        .frame(width: 168, height: 168)
                    if let qr = model.qrCodeImage {
                        Image(nsImage: qr)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .padding(12)
                            .frame(width: 168, height: 168)
                    }
                }
                .accessibilityLabel("Pairing QR code")

                Text("Open Bridge on your phone and scan this code, or type the code below.")
                    .font(.system(size: 12))
                    .foregroundColor(secondaryText)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)

                HStack(spacing: 12) {
                    Text(model.formattedCode)
                        .font(.system(size: 26, weight: .semibold, design: .rounded).monospacedDigit())
                        .kerning(1.5)
                        .textSelection(.enabled)
                    Button(model.copiedNotice ? "Copied" : "Copy") { model.copyPairingCode() }
                        .glassButton(prominent: model.copiedNotice)
                        .controlSize(.large)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .bridgeCard(cornerRadius: 18)
        }
    }

    // MARK: Footer

    private var footerMenu: some View {
        VStack(spacing: 1) {
            Button { openSettings(nil) } label: {
                footerRow(symbol: "gearshape", title: "Settings…") {
                    Text("⌘,").foregroundColor(Color.white.opacity(0.5))
                }
            }
            .buttonStyle(HoverRowButtonStyle())
            .keyboardShortcut(",", modifiers: .command)

            Button {
                if model.availableUpdateVersion != nil {
                    model.openUpdateDownload()
                    closePopover()
                } else {
                    model.checkForUpdates(forceNetwork: true)
                }
            } label: {
                footerRow(symbol: "arrow.clockwise", title: "Check for Updates…") {
                    if model.availableUpdateVersion != nil {
                        Text("1 update")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(bridgeOnAccent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(BridgeColors.lime))
                    }
                }
            }
            .buttonStyle(HoverRowButtonStyle())

            Button { NSApp.terminate(nil) } label: {
                footerRow(symbol: "power", title: "Quit Bridge") {
                    Text("⌘Q").foregroundColor(Color.white.opacity(0.5))
                }
            }
            .buttonStyle(HoverRowButtonStyle())
            .keyboardShortcut("q", modifiers: .command)
        }
    }

    private func footerRow<Trailing: View>(symbol: String, title: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 13))
                .frame(width: 16)
            Text(title).font(.system(size: 13))
            Spacer()
            trailing().font(.system(size: 13))
        }
        .padding(.horizontal, 9)
        .frame(height: 28)
        .contentShape(Rectangle())
    }

    private func openSettings(_ page: BridgeSettingsPage?) {
        closePopover()
        BridgeSettingsWindowController.shared.show(page: page)
    }

    private func closePopover() {
        NotificationCenter.default.post(name: .bridgeClosePopover, object: nil)
    }
}

// MARK: - Small pieces

/// Menu-style row: highlights on hover like a native menu item.
struct HoverRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HoverRow(configuration: configuration)
    }

    private struct HoverRow: View {
        let configuration: ButtonStyleConfiguration
        @StateObject private var hovering = ViewFlag()
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.white.opacity(configuration.isPressed ? 0.16 : (hovering.value && isEnabled ? 0.1 : 0)))
                )
                .onHover { hovering.value = $0 }
        }
    }
}

/// Control Center style round button (48pt) with a label underneath.
struct RoundQuickButton: View {
    let symbol: String
    let label: String
    /// Tint when the control is on; nil means off (plain glass).
    let fill: Color?
    let foreground: Color
    var isPending: Bool = false
    let help: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            Button(action: action) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(fill == nil ? Color.white : foreground)
                    .opacity(isPending ? 0.5 : 1)
                    .frame(width: 34, height: 34)
            }
            .glassButton(prominent: fill != nil)
            .circleButtonShape()
            .controlSize(.large)
            .tint(fill)
            .help(help)
            .accessibilityLabel(help)

            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Compact battery glyph with percentage, as in the macOS menu bar.
struct BatteryGlyph: View {
    let level: Int
    let isCharging: Bool

    var body: some View {
        HStack(spacing: 4) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3)
                    .stroke(Color.white.opacity(0.55), lineWidth: 1.2)
                    .frame(width: 20, height: 11)
                RoundedRectangle(cornerRadius: 1.6)
                    .fill(level <= 20 && !isCharging ? Color(red: 1, green: 0.27, blue: 0.23) : Color(red: 0.19, green: 0.82, blue: 0.35))
                    .frame(width: max(2, 16 * CGFloat(max(0, min(100, level))) / 100), height: 7)
                    .padding(.leading, 2)
                if isCharging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 20)
                }
            }
            Capsule()
                .fill(Color.white.opacity(0.55))
                .frame(width: 1.5, height: 4)
                .padding(.leading, -3)
            Text("\(level)%")
                .font(.system(size: 12).monospacedDigit())
                .foregroundColor(Color.white.opacity(0.8))
        }
        .accessibilityElement()
        .accessibilityLabel("Battery \(level) percent\(isCharging ? ", charging" : "")")
    }
}
