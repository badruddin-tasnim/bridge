import SwiftUI
import AppKit

// MARK: - Pages & navigation

enum BridgeSettingsPage: String, CaseIterable, Identifiable {
    case phones, update, general, notifications, clipboard, files, calls, mirroring, privacy
    var id: String { rawValue }

    var title: String {
        switch self {
        case .phones: return "Phones"
        case .update: return "Software Update"
        case .general: return "General"
        case .notifications: return "Notifications"
        case .clipboard: return "Clipboard"
        case .files: return "Files"
        case .calls: return "Calls & Media"
        case .mirroring: return "Phone Mirroring"
        case .privacy: return "Privacy & Security"
        }
    }

    var symbol: String {
        switch self {
        case .phones: return "iphone"
        case .update: return "arrow.down.circle.fill"
        case .general: return "gearshape.fill"
        case .notifications: return "bell.badge.fill"
        case .clipboard: return "doc.on.clipboard.fill"
        case .files: return "folder.fill"
        case .calls: return "phone.fill"
        case .mirroring: return "rectangle.on.rectangle"
        case .privacy: return "hand.raised.fill"
        }
    }

    var color: Color {
        switch self {
        case .phones: return Color(red: 0.2, green: 0.5, blue: 1)
        case .update: return Color(white: 0.55)
        case .general: return Color(white: 0.55)
        case .notifications: return Color(red: 1, green: 0.27, blue: 0.23)
        case .clipboard: return Color(red: 1, green: 0.62, blue: 0.04)
        case .files: return Color(red: 0.04, green: 0.52, blue: 1)
        case .calls: return Color(red: 0.19, green: 0.82, blue: 0.35)
        case .mirroring: return Color(red: 0.37, green: 0.36, blue: 0.90)
        case .privacy: return Color(red: 0.04, green: 0.52, blue: 1)
        }
    }

    /// Extra words the sidebar search matches.
    var keywords: String {
        switch self {
        case .phones: return "pair unpair disconnect battery qr code key device"
        case .update: return "update version download"
        case .general: return "login dock update version release"
        case .notifications: return "alerts banners sounds battery mac phone"
        case .clipboard: return "copy paste text images"
        case .files: return "transfer accept save downloads gatekeeper"
        case .calls: return "call answer media pause music"
        case .mirroring: return "mirror screen window top"
        case .privacy: return "security permissions accessibility network unpair codes"
        }
    }
}

final class BridgeSettingsRouter: ObservableObject {
    @Published private(set) var page: BridgeSettingsPage = .phones
    @Published private(set) var back: [BridgeSettingsPage] = []
    @Published private(set) var forward: [BridgeSettingsPage] = []

    func go(_ next: BridgeSettingsPage) {
        guard next != page else { return }
        back.append(page)
        forward.removeAll()
        page = next
    }

    func goBack() {
        guard let prev = back.popLast() else { return }
        forward.append(page)
        page = prev
    }

    func goForward() {
        guard let next = forward.popLast() else { return }
        back.append(page)
        page = next
    }
}

// MARK: - Window

final class BridgeSettingsWindowController: NSObject, NSWindowDelegate {
    static let shared = BridgeSettingsWindowController()

    private var window: NSWindow?
    private weak var model: BridgeModel?
    private let router = BridgeSettingsRouter()

    func configure(model: BridgeModel) {
        self.model = model
    }

    func show(page: BridgeSettingsPage?) {
        guard let model = model else { return }
        if let page = page { router.go(page) }

        if window == nil {
            let hosting = NSHostingController(rootView: BridgeSettingsView(model: model, router: router))
            if #available(macOS 14.0, *) {
                // Lets SwiftUI's .toolbar, .navigationTitle and .searchable drive the real window toolbar.
                hosting.sceneBridgingOptions = [.toolbars, .title]
            }
            let win = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 880, height: 640),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            win.contentViewController = hosting
            win.title = "Bridge Settings"
            win.toolbarStyle = .unified
            win.minSize = NSSize(width: 640, height: 460)
            win.setContentSize(NSSize(width: 880, height: 640))
            win.isReleasedWhenClosed = false
            win.delegate = self
            win.center()
            win.setFrameAutosaveName("BridgeSettingsWindow2")
            window = win
        }
        model.handleMenuOpened()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { [weak self] in self?.widenSidebar() }
    }

    /// SwiftUI ignores `navigationSplitViewColumnWidth` in an AppKit-hosted window, so size the
    /// sidebar on the NSSplitView it builds, the way System Settings sizes its sidebar.
    private func widenSidebar() {
        guard let root = window?.contentView, let split = Self.findSplitView(in: root) else { return }
        if let controller = split.delegate as? NSSplitViewController, let sidebar = controller.splitViewItems.first {
            sidebar.minimumThickness = 240
            sidebar.maximumThickness = 340
            sidebar.canCollapse = false
        }
        if let first = split.arrangedSubviews.first, first.frame.width < 260 {
            split.setPosition(270, ofDividerAt: 0)
        }
    }

    private static func findSplitView(in view: NSView) -> NSSplitView? {
        if let split = view as? NSSplitView { return split }
        for sub in view.subviews {
            if let found = findSplitView(in: sub) { return found }
        }
        return nil
    }
}

// MARK: - Settings view (native NavigationSplitView + grouped Form)

struct BridgeSettingsView: View {
    @ObservedObject var model: BridgeModel
    @ObservedObject var router: BridgeSettingsRouter
    @ObservedObject var notifManager: BridgeNotificationManager = .shared
    @ObservedObject var fileTransferManager: BridgeFileTransferManager = .shared
    @ObservedObject var axObserver: AXNotificationObserver = .shared
    @ObservedObject var mirrorManager: PhoneMirrorManager = .shared

    @StateObject private var searchText = ViewText()
    @StateObject private var keyInfo = ViewFlag()

    private var phones: [ConnectedDeviceInfo] { Array(model.connectedDevicesList.prefix(BridgeServer.maxConnectedPhones)) }

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 240, ideal: 270, max: 340)
                .removingSidebarToggle()
        } detail: {
            detail
        }
        .searchable(text: $searchText.value, placement: .sidebar, prompt: "Search")
        .frame(minWidth: 640, minHeight: 460)
        .onAppear {
            axObserver.checkTrustNow()
            notifManager.checkNotificationAuth()
            model.refreshLaunchAtLoginStatus()
        }
    }

    // MARK: Sidebar

    private func matches(_ page: BridgeSettingsPage) -> Bool {
        let q = searchText.value.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return true }
        return page.title.lowercased().contains(q) || page.keywords.contains(q)
    }

    private var selection: Binding<BridgeSettingsPage?> {
        Binding(get: { router.page }, set: { if let p = $0 { router.go(p) } })
    }

    private var sidebar: some View {
        List(selection: selection) {
            Section {
                if matches(.phones) {
                    phonesSidebarRow.tag(BridgeSettingsPage.phones)
                }
                if model.availableUpdateVersion != nil, matches(.update) {
                    Text("Bridge Update Available")
                        .badge(1)
                        .tag(BridgeSettingsPage.update)
                }
            }
            Section { rows([.general, .notifications, .clipboard, .files, .calls, .mirroring, .privacy]) }
        }
        .listStyle(.sidebar)
    }

    @ViewBuilder
    private func rows(_ pages: [BridgeSettingsPage]) -> some View {
        ForEach(pages.filter(matches)) { page in
            Label {
                Text(page.title)
            } icon: {
                SettingsIcon(symbol: page.symbol, color: page.color, size: 20)
            }
            .tag(page)
        }
    }

    private var phonesSidebarRow: some View {
        let subtitle: String = {
            if phones.count >= 2 { return phones.map(\.name).joined(separator: " · ") }
            if let p = phones.first { return "Connected" + (p.batteryLevel.map { " · \($0)%" } ?? "") }
            if model.pairedDevice != nil { return "Not connected" }
            return "Pair a phone"
        }()
        return HStack(spacing: 10) {
            ZStack {
                if phones.count >= 2 {
                    PhoneThumbnailView(profile: phones[1].profile, height: 32)
                        .rotationEffect(.degrees(9))
                        .offset(x: 6, y: 1)
                    PhoneThumbnailView(profile: phones[0].profile, height: 32)
                        .rotationEffect(.degrees(-6))
                        .offset(x: -5)
                } else {
                    PhoneThumbnailView(profile: phones.first?.profile, height: 34)
                }
            }
            .frame(width: 34, height: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text(phones.count >= 2 ? "2 Phones" : (phones.first?.name ?? model.pairedDevice ?? "Phones"))
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: Detail

    private var detail: some View {
        Form {
            page(router.page)
        }
        .formStyle(.grouped)
        .toggleStyle(AccentSwitchStyle())
        .capsuleButtonShape()
        .navigationTitle(router.page.title)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                ControlGroup {
                    Button { router.goBack() } label: { Label("Back", systemImage: "chevron.left") }
                        .disabled(router.back.isEmpty)
                    Button { router.goForward() } label: { Label("Forward", systemImage: "chevron.right") }
                        .disabled(router.forward.isEmpty)
                }
                .controlGroupStyle(.navigation)
            }
        }
    }

    @ViewBuilder
    private func page(_ page: BridgeSettingsPage) -> some View {
        switch page {
        case .phones: phonesPage
        case .update, .general: generalPage
        case .notifications: notificationsPage
        case .clipboard: clipboardPage
        case .files: filesPage
        case .calls: callsPage
        case .mirroring: mirroringPage
        case .privacy: privacyPage
        }
    }

    private func icon(_ symbol: String, _ color: Color) -> some View {
        SettingsIcon(symbol: symbol, color: color, size: 20)
    }

    private func row(_ title: String, _ symbol: String, _ color: Color) -> some View {
        Label { Text(title) } icon: { icon(symbol, color) }
    }

    private func row(_ title: String, _ subtitle: String?, _ symbol: String, _ color: Color) -> some View {
        Label {
            Text(title)
            if let subtitle = subtitle { Text(subtitle) }
        } icon: { icon(symbol, color) }
    }

    // MARK: Phones

    @ViewBuilder
    private var phonesPage: some View {
        if phones.count >= 2 {
            ForEach(phones) { phone in
                Section {
                    phoneHeader(phone, thumbnail: 40) {
                        Text(phone.batteryLevel.map { "\($0)%" } ?? "—").foregroundStyle(.secondary)
                    }
                    LabeledContent("Own device key") {
                        Button("Disconnect") { model.disconnect(deviceId: phone.id) }
                        .tint(.orange)
                        Button("Unpair…", role: .destructive) { confirmUnpair(phone) }
                        .tint(.red)
                    }
                    .foregroundStyle(.secondary)
                }
            }
            Section {
                LabeledContent {
                    Text("Both Phones")
                } label: {
                    row("Mac Clipboard Goes To", "Calls and Now Playing follow the phone in use", "doc.on.clipboard.fill", BridgeSettingsPage.clipboard.color)
                }
            } footer: {
                Text("Bridge works with up to two phones at a time. Unpair one to add another.")
            }
        } else if let phone = phones.first {
            Section {
                phoneHeader(phone, thumbnail: 44) {
                    Button("Disconnect") { model.disconnect(deviceId: phone.id) }
                        .tint(.orange)
                }
                LabeledContent { Text(batteryDescription(phone)) } label: { row("Battery", "battery.75percent", systemGreen) }
                LabeledContent { Text("Wi-Fi · Same network") } label: { row("Connection", "wifi", BridgeSettingsPage.files.color) }
                LabeledContent {
                    HStack(spacing: 6) {
                        Text("Own device key")
                        Button { keyInfo.value.toggle() } label: { Image(systemName: "info.circle") }
                            .buttonStyle(.borderless)
                            .help("About device keys")
                            .popover(isPresented: $keyInfo.value, arrowEdge: .bottom) {
                                Text("This phone got its own key when it paired. It reconnects with that key, so the 6-digit code is only needed to pair a new phone. Unpairing deletes the key.")
                                    .font(.system(size: 12))
                                    .frame(width: 260)
                                    .padding(14)
                            }
                    }
                } label: { row("Security", "key.fill", Color(white: 0.5)) }
                HStack {
                    Spacer()
                    Button("Unpair…", role: .destructive) { confirmUnpair(phone) }
                        .tint(.red)
                }
            }
        } else if let name = model.pairedDevice {
            Section {
                HStack(spacing: 12) {
                    PhoneThumbnailView(profile: nil, height: 44).opacity(0.6)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).font(.system(size: 13, weight: .semibold))
                        Text("Not connected · Open Bridge on your phone and tap Connect")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Unpair…", role: .destructive) { confirmUnpairAll() }
                        .tint(.red)
                }
            }
        }

        if phones.count < BridgeServer.maxConnectedPhones {
            Section(phones.isEmpty && model.pairedDevice == nil ? "Pair a Phone" : "Pair Another Phone") {
                pairingContent
            }
        }
    }

    private func phoneHeader<Trailing: View>(_ phone: ConnectedDeviceInfo, thumbnail: CGFloat, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 12) {
            PhoneThumbnailView(profile: phone.profile, height: thumbnail)
            VStack(alignment: .leading, spacing: 2) {
                Text(phone.name).font(.system(size: 13, weight: .semibold))
                HStack(spacing: 5) {
                    Circle().fill(systemGreen).frame(width: 6, height: 6)
                    Text("Connected · Same Wi-Fi").font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            Spacer()
            trailing()
        }
    }

    /// QR beside the instructions when there is room; stacked when the window is narrow.
    private var pairingContent: some View {
        let qr = ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white)
            if let image = model.qrCodeImage {
                Image(nsImage: image).interpolation(.none).resizable().scaledToFit().padding(8)
            }
        }
        .frame(width: 120, height: 120)
        .accessibilityLabel("Pairing QR code")

        let info = VStack(alignment: .leading, spacing: 10) {
            Text("Open Bridge on your Android phone and scan this code, or type it in. Each code works once. After pairing, every phone gets its own key.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(model.formattedCode)
                .font(.system(size: 24, weight: .semibold, design: .rounded).monospacedDigit())
                .kerning(1.5)
                .textSelection(.enabled)
                .fixedSize()
            HStack(spacing: 8) {
                Button("New Code") { model.generateNewPairingCode() }
                Button(model.copiedNotice ? "Copied" : "Copy Code") { model.copyPairingCode() }
            }
        }

        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 16) {
                qr
                info.frame(width: 280, alignment: .leading)
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 12) {
                qr
                info
            }
        }
        .padding(.vertical, 4)
    }

    private func batteryDescription(_ phone: ConnectedDeviceInfo) -> String {
        guard let level = phone.batteryLevel else { return "Unknown" }
        return "\(level)% · " + (phone.isCharging ? "Charging" : "Not charging")
    }

    private func confirmUnpair(_ phone: ConnectedDeviceInfo) {
        let alert = NSAlert()
        alert.messageText = "Unpair \(phone.name)?"
        alert.informativeText = "This deletes the phone's key. To use it with this Mac again, you'll need to pair it with a new code."
        alert.addButton(withTitle: "Unpair")
        alert.addButton(withTitle: "Cancel")
        alert.buttons.first?.hasDestructiveAction = true
        if alert.runModal() == .alertFirstButtonReturn {
            model.unpair(deviceId: phone.id)
        }
    }

    private func confirmUnpairAll() {
        let alert = NSAlert()
        alert.messageText = "Unpair all phones?"
        alert.informativeText = "Every phone's key is deleted. Each phone will need a new code to pair again."
        alert.addButton(withTitle: "Unpair All")
        alert.addButton(withTitle: "Cancel")
        alert.buttons.first?.hasDestructiveAction = true
        if alert.runModal() == .alertFirstButtonReturn {
            model.unpair(deviceId: nil)
        }
    }

    // MARK: General

    @ViewBuilder
    private var generalPage: some View {
        if let version = model.availableUpdateVersion {
            Section {
                LabeledContent {
                    Button("Update Now") { model.openUpdateDownload() }
                        .buttonStyle(.borderedProminent)
                        .foregroundStyle(bridgeOnAccent)
                } label: {
                    row("Bridge \(version) is available", "Downloads the new version from GitHub", "arrow.down.circle.fill", BridgeSettingsPage.files.color)
                }
            }
        }
        Section {
            Toggle(isOn: Binding(get: { model.isLaunchAtLoginEnabled }, set: { model.setLaunchAtLogin(enabled: $0) })) {
                row("Open at Login",
                    model.launchAtLoginRequiresApproval ? "Allow Bridge in System Settings → Login Items" : model.launchAtLoginError,
                    "power", Color(white: 0.5))
            }
            if model.launchAtLoginRequiresApproval || model.launchAtLoginError != nil {
                HStack {
                    Spacer()
                    Button("Open Login Items…") { model.openLoginItemsSettings() }
                }
            }
            Toggle(isOn: $model.isShowInDockEnabled) {
                row("Show in Dock", "Bridge always stays in the menu bar", "dock.rectangle", BridgeSettingsPage.files.color)
            }
        }
        Section {
            LabeledContent {
                Text((Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "—")
            } label: { row("Version", "info.circle.fill", Color(white: 0.5)) }
            LabeledContent {
                Button("View…") { model.openReleaseNotes() }
            } label: { row("Release Notes", "doc.text.fill", Color(red: 1, green: 0.62, blue: 0.04)) }
            LabeledContent {
                Text("\(model.localIp):\(String(model.port))").textSelection(.enabled)
            } label: { row("This Mac's Address", "Phones connect to this address on your Wi-Fi", "desktopcomputer", Color(white: 0.5)) }
        }
    }

    // MARK: Notifications

    @ViewBuilder
    private var notificationsPage: some View {
        Section {
            HStack(alignment: .center, spacing: 12) {
                SettingsIcon(symbol: "bell.badge.fill", color: BridgeSettingsPage.notifications.color, size: 36)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Notifications").font(.system(size: 13, weight: .semibold))
                    Text("Mirror notifications between your phone and this Mac. Nothing leaves your Wi-Fi network.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 4)
            Toggle(isOn: $notifManager.isMasterNotificationsEnabled) {
                row("Sync Notifications", "arrow.left.arrow.right", BridgeSettingsPage.notifications.color)
            }
        }
        Section {
            Toggle(isOn: $notifManager.isMirroringEnabled) {
                row("Phone Notifications on Mac", "Shown as Mac banners you can reply to", "iphone", BridgeSettingsPage.phones.color)
            }
            Toggle(isOn: $notifManager.isMacAlertsForwardingEnabled) {
                row("Mac Notifications on Phone",
                    axObserver.isAccessibilityTrusted ? "Real banners only. Widgets and repeats are skipped." : "Needs Accessibility permission (see Privacy & Security)",
                    "laptopcomputer", Color(white: 0.5))
            }
            Toggle(isOn: $notifManager.isSoundEnabled) {
                row("Play Sounds", "speaker.wave.2.fill", Color(red: 1, green: 0.22, blue: 0.37))
            }
        }
        .disabled(!notifManager.isMasterNotificationsEnabled)
        Section {
            Toggle(isOn: $model.isLowBatteryAlertEnabled) {
                row("Low Battery Alert", "When the phone drops to 15%", "battery.25percent", systemRed)
            }
        }
    }

    // MARK: Clipboard

    private var clipboardPage: some View {
        let state = notifManager.isClipboardSyncEnabled ? "Synced" : "Off"
        return Group {
            Section {
                Toggle(isOn: $notifManager.isClipboardSyncEnabled) {
                    row("Clipboard Sync", "Copy on your Mac or phone, paste on the other. Changes here also apply on your phone.", "doc.on.clipboard.fill", BridgeSettingsPage.clipboard.color)
                }
            }
            Section {
                LabeledContent { Text(state) } label: {
                    row("Copied Text", "Both directions, only over your Wi-Fi", "textformat", BridgeSettingsPage.clipboard.color)
                }
                LabeledContent { Text(state) } label: {
                    row("Copied Images", "Screenshots and photos", "photo.fill", Color(red: 1, green: 0.22, blue: 0.37))
                }
                LabeledContent {
                    if model.lastSyncedText != nil { Text(model.lastSyncedOutgoing ? "To phone" : "From phone") }
                } label: {
                    row("Last Synced", model.lastSyncedText.map { "“\($0.prefix(60))”" } ?? "Nothing yet", "clock.fill", Color(white: 0.5))
                }
            }
            .disabled(!notifManager.isClipboardSyncEnabled)
        }
    }

    // MARK: Files

    private var saveLocationSelection: Binding<String> {
        Binding(
            get: { fileTransferManager.hasCustomSaveLocation ? "custom" : "default" },
            set: { value in
                switch value {
                case "default": fileTransferManager.resetSaveLocation()
                case "choose": DispatchQueue.main.async { fileTransferManager.chooseSaveLocation() }
                default: break
                }
            }
        )
    }

    private var filesPage: some View {
        Section {
            Toggle(isOn: $fileTransferManager.autoAcceptIncomingFiles) {
                row("Auto-Accept Files", "Apps, scripts and folders always ask first", "checkmark.circle.fill", systemGreen)
            }
            Picker(selection: saveLocationSelection) {
                Text("Downloads").tag("default")
                if fileTransferManager.hasCustomSaveLocation {
                    Text(fileTransferManager.saveLocationDisplayName).tag("custom")
                }
                Divider()
                Text("Other…").tag("choose")
            } label: {
                row("Save Received Files To", "folder.fill", BridgeSettingsPage.files.color)
            }
            LabeledContent { Text("Always on") } label: {
                row("Gatekeeper Check", "Received apps are checked like browser downloads", "checkmark.shield.fill", Color(white: 0.5))
            }
        }
    }

    // MARK: Calls & Media

    private var callsPage: some View {
        Section {
            Toggle(isOn: Binding(
                get: { notifManager.isCallsOnMacEnabled },
                set: { newValue in
                    guard newValue != notifManager.isCallsOnMacEnabled else { return }
                    // Same path as before, so Pause Mac Media gets its default and banners are dismissed.
                    model.toggleGetCallOnMac(for: phones.first ?? ConnectedDeviceInfo(id: UUID(), name: "", ip: nil, isConnected: false))
                }
            )) {
                row("Calls on Mac", "Answer or decline phone calls here", "phone.fill", systemGreen)
            }
            Toggle(isOn: $model.isAutoPauseMacMediaEnabled) {
                row("Pause Mac Media During Calls", "Resumes when the call ends", "pause.circle.fill", Color(red: 1, green: 0.22, blue: 0.37))
            }
            .disabled(!model.isAnyGetCallOnMacEnabled)
        }
    }

    // MARK: Mirroring

    private var mirroringPage: some View {
        Section {
            Toggle(isOn: $mirrorManager.isAlwaysOnTop) {
                row("Keep Mirror Window on Top", "Stays above other windows while mirroring", "macwindow.on.rectangle", BridgeSettingsPage.mirroring.color)
            }
            LabeledContent { Text("Always on") } label: {
                row("Control Phone with Mouse", "Click, scroll and type on the mirrored screen", "cursorarrow.click.2", Color(white: 0.5))
            }
        } footer: {
            Text("Start mirroring from the Mirror button in the Bridge menu.")
        }
    }

    // MARK: Privacy & Security

    @ViewBuilder
    private var privacyPage: some View {
        Section {
            HStack(alignment: .center, spacing: 12) {
                SettingsIcon(symbol: "hand.raised.fill", color: BridgeSettingsPage.privacy.color, size: 36)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Privacy").font(.system(size: 13, weight: .semibold))
                    Text("Bridge works only on your local network. No accounts, no cloud, no tracking.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 4)
        }
        Section("Permissions") {
            permissionRow("Accessibility", "Needed to send Mac notifications to your phone", "accessibility", BridgeSettingsPage.files.color,
                          allowed: axObserver.isAccessibilityTrusted) { axObserver.promptAccessibilityPermissions() }
            permissionRow("Notifications", "Needed to show phone banners", "bell.badge.fill", systemRed,
                          allowed: notifManager.isSystemNotificationAllowed) { notifManager.openNotificationSettings() }
            permissionRow("Files & Folders", "Needed to send files from Documents", "folder.fill", BridgeSettingsPage.files.color,
                          allowed: fileTransferManager.isFilesAndFoldersAllowed) { fileTransferManager.openFilesAndFoldersSettings() }
            permissionRow("Local Network", "Needed to find and talk to your phone", "network", BridgeSettingsPage.files.color,
                          allowed: model.isConnected ? true : nil) {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocalNetwork") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
        Section {
            LabeledContent {
                Text("\(model.wrongPairingCodeCount) of \(BridgeHandshakeGate.maxCodePairingFailures)")
            } label: {
                row("Wrong Pairing Codes", "Pairing pauses after 10 wrong codes until you open Bridge", "lock.fill", Color(white: 0.5))
            }
            if model.pairedDevice != nil || !phones.isEmpty {
                HStack {
                    Spacer()
                    Button("Unpair All Phones…", role: .destructive) { confirmUnpairAll() }
                        .tint(.red)
                }
            }
        }
    }

    /// `allowed == nil` means unknown.
    private func permissionRow(_ title: String, _ subtitle: String, _ symbol: String, _ color: Color, allowed: Bool?, open: @escaping () -> Void) -> some View {
        LabeledContent {
            HStack(spacing: 8) {
                Text(allowed == true ? "Allowed" : (allowed == false ? "Not Allowed" : "—"))
                    .foregroundStyle(allowed == false ? AnyShapeStyle(systemRed) : AnyShapeStyle(.secondary))
                Button("Open…", action: open)
            }
        } label: {
            row(title, subtitle, symbol, color)
        }
    }
}

private let systemRed = Color(red: 1, green: 0.27, blue: 0.23)
private let systemGreen = Color(red: 0.19, green: 0.82, blue: 0.35)

private extension View {
    /// System Settings has no sidebar toggle button.
    @ViewBuilder
    func removingSidebarToggle() -> some View {
        if #available(macOS 14.0, *) { self.toolbar(removing: .sidebarToggle) } else { self }
    }
}
