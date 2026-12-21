import Foundation
import AppKit
import ApplicationServices

func logDebugAX(_ msg: String) {
    // Do not write notification contents to world-readable /tmp files
}

public class AXNotificationObserver: ObservableObject {

    public static let shared = AXNotificationObserver()

    @Published public var isAccessibilityTrusted: Bool = AXIsProcessTrusted()

    public var onNotificationCaptured: ((BridgeNotification) -> Void)?
    public var hasConnectedClientsProvider: () -> Bool = { true }

    private let axQueue = DispatchQueue(label: "com.link.bridge.axObserver", qos: .utility)
    private var observer: AXObserver?
    private var observerSource: CFRunLoopSource?
    private var isObserving = false
    private var recentAlertSignatures = [String: Date]() // signature -> last seen (accessed on axQueue)
    private var activeCardElements = [String: AXUIElement]() // id -> AXUIElement (accessed on axQueue)
    private var activeCardOrder = [String]()
    private static let maxActiveCardElements = 50
    private var pollSourceTimer: DispatchSourceTimer?
    private var pendingScanWorkItem: DispatchWorkItem?
    private var tickCount = 0
    private var iconCache = [String: String]()

    private init() {
        self.isAccessibilityTrusted = AXIsProcessTrusted()
        try? FileManager.default.removeItem(atPath: "/tmp/bridge_debug.log")
    }

    public func promptAccessibilityPermissions() {
        NSApp.activate(ignoringOtherApps: true)
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        openAccessibilitySettings()
    }

    public func openAccessibilitySettings() {
        let urls = [
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
            "x-apple.systempreferences:com.apple.Settings.PrivacySecurity.extension?Privacy_Accessibility"
        ]
        for urlStr in urls {
            if let url = URL(string: urlStr) {
                if NSWorkspace.shared.open(url) { return }
            }
        }
    }

    public func checkTrustNow() {
        let trusted = AXIsProcessTrusted()
        if Thread.isMainThread {
            if self.isAccessibilityTrusted != trusted {
                self.isAccessibilityTrusted = trusted
                logDebugAX("checkTrustNow: Trust changed to \(trusted)")
            }
            if trusted {
                self.checkObserverHealthOnMain()
            }
        } else {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if self.isAccessibilityTrusted != trusted {
                    self.isAccessibilityTrusted = trusted
                    logDebugAX("checkTrustNow: Trust changed to \(trusted)")
                }
                if trusted {
                    self.checkObserverHealthOnMain()
                }
            }
        }
        if trusted {
            scanActiveNotificationWindows()
        }
    }

    public func start() {
        axQueue.async { [weak self] in
            guard let self, !self.isObserving else { return }
            self.isObserving = true

            let trusted = AXIsProcessTrusted()
            logDebugAX("start() called. isAccessibilityTrusted=\(trusted)")

            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if self.isAccessibilityTrusted != trusted {
                    self.isAccessibilityTrusted = trusted
                }
                if trusted {
                    self.startObservingNotificationCenterOnMain()
                }
            }

            self.pollSourceTimer?.cancel()
            let timer = DispatchSource.makeTimerSource(queue: self.axQueue)
            timer.schedule(deadline: .now() + 0.5, repeating: 2.0)
            timer.setEventHandler { [weak self] in
                self?.periodicCheckLocked()
            }
            timer.resume()
            self.pollSourceTimer = timer
        }
    }

    public func stop() {
        axQueue.async { [weak self] in
            guard let self else { return }
            self.pollSourceTimer?.cancel()
            self.pollSourceTimer = nil
            self.pendingScanWorkItem?.cancel()
            self.pendingScanWorkItem = nil
            self.isObserving = false

            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if self.observer != nil, let src = self.observerSource {
                    CFRunLoopRemoveSource(CFRunLoopGetMain(), src, .commonModes)
                    self.observer = nil
                    self.observerSource = nil
                }
            }
        }
    }

    private func periodicCheckLocked() {
        let trusted = AXIsProcessTrusted()
        tickCount += 1
        if tickCount % 5 == 0 {
            logDebugAX("periodicCheck heartbeat: trusted=\(trusted)")
        }

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if self.isAccessibilityTrusted != trusted {
                self.isAccessibilityTrusted = trusted
                logDebugAX("Accessibility trust changed to: \(trusted)")
                NSLog("[AXNotifObserver] Accessibility trust changed to: \(trusted)")
            }
            if trusted {
                self.checkObserverHealthOnMain()
            }
        }

        if trusted && hasConnectedClientsProvider() {
            scanActiveNotificationWindowsLocked()
        }
    }

    private func checkObserverHealthOnMain() {
        guard AXIsProcessTrusted() else { return }
        if observer == nil {
            startObservingNotificationCenterOnMain()
        }
    }

    private func startObservingNotificationCenterOnMain() {
        let targetBundleIds = [
            "com.apple.notificationcenterui",
            "com.apple.UserNotificationCenter"
        ]

        var targetApp: NSRunningApplication?
        for bid in targetBundleIds {
            if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bid).first {
                targetApp = app
                break
            }
        }

        guard let ncApp = targetApp else {
            logDebugAX("startObserving: No target app found for notification observing.")
            return
        }

        let pid = ncApp.processIdentifier
        var localObserver: AXObserver?

        let callback: AXObserverCallback = { (observer, element, notification, refcon) in
            guard let refcon = refcon else { return }
            let instance = Unmanaged<AXNotificationObserver>.fromOpaque(refcon).takeUnretainedValue()
            instance.handleAXEvent(element: element, notification: notification as String)
        }

        let result = AXObserverCreate(pid, callback, &localObserver)
        guard result == .success, let obs = localObserver else {
            logDebugAX("Failed to create AXObserver for PID \(pid): \(result.rawValue)")
            return
        }

        self.observer = obs
        let appElement = AXUIElementCreateApplication(pid)
        let refcon = Unmanaged.passUnretained(self).toOpaque()

        let noteNames: [CFString] = [
            kAXWindowCreatedNotification as CFString,
            kAXFocusedUIElementChangedNotification as CFString,
            kAXLayoutChangedNotification as CFString
        ]

        for note in noteNames {
            AXObserverAddNotification(obs, appElement, note, refcon)
        }

        let source = AXObserverGetRunLoopSource(obs)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        self.observerSource = source

        logDebugAX("Attached AXObserver to \(ncApp.bundleIdentifier ?? "") (PID: \(pid)).")
    }

    private func handleAXEvent(element: AXUIElement, notification: String) {
        logDebugAX("handleAXEvent received: \(notification)")
        axQueue.async { [weak self] in
            guard let self, self.isObserving, self.hasConnectedClientsProvider() else { return }
            self.pendingScanWorkItem?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.isObserving, self.hasConnectedClientsProvider() else { return }
                self.scanActiveNotificationWindowsLocked()
            }
            self.pendingScanWorkItem = work
            self.axQueue.asyncAfter(deadline: .now() + 0.15, execute: work)
        }
    }

    public func scanActiveNotificationWindows() {
        axQueue.async { [weak self] in
            self?.scanActiveNotificationWindowsLocked()
        }
    }

    private func scanActiveNotificationWindowsLocked() {
        guard AXIsProcessTrusted() else { return }

        let targetBundleIds = [
            "com.apple.notificationcenterui",
            "com.apple.UserNotificationCenter"
        ]

        var targetApps: [NSRunningApplication] = []
        for bid in targetBundleIds {
            targetApps.append(contentsOf: NSRunningApplication.runningApplications(withBundleIdentifier: bid))
        }

        for app in targetApps {
            let pid = app.processIdentifier
            let appElement = AXUIElementCreateApplication(pid)

            var elementsToInspect: [AXUIElement] = []

            var windowsRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
               let windows = windowsRef as? [AXUIElement] {
                elementsToInspect.append(contentsOf: windows)
            }

            var childrenRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(appElement, kAXChildrenAttribute as CFString, &childrenRef) == .success,
               let children = childrenRef as? [AXUIElement] {
                for child in children {
                    elementsToInspect.append(child)
                }
            }

            // Only inspect real notification banners/alerts. Notification Center also hosts the
            // widgets panel (Photos "Featured", Weather, Calendar, …); scanning whole windows made
            // widget text look like notifications and spammed the phone.
            var notificationElements: [AXUIElement] = []
            for element in elementsToInspect {
                collectNotificationElements(from: element, into: &notificationElements, depth: 0)
            }
            for element in notificationElements {
                inspectWindowForAlert(element)
            }
        }
        pruneRecentAlertSignatures(now: Date())
    }

    /// macOS (11+) tags each notification card with one of these accessibility subroles.
    /// Widgets and the Notification Center chrome never carry them.
    static let notificationSubroles: Set<String> = [
        "AXNotificationCenterBanner",
        "AXNotificationCenterAlert"
    ]

    static func isNotificationSubrole(_ subrole: String?) -> Bool {
        guard let subrole else { return false }
        return notificationSubroles.contains(subrole)
    }

    private func collectNotificationElements(from element: AXUIElement, into results: inout [AXUIElement], depth: Int) {
        guard depth <= 12, results.count < 24 else { return }

        var subroleRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subroleRef) == .success,
           Self.isNotificationSubrole(subroleRef as? String) {
            results.append(element)
            return
        }

        var childrenRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenRef) == .success,
           let children = childrenRef as? [AXUIElement] {
            for child in children {
                collectNotificationElements(from: child, into: &results, depth: depth + 1)
            }
        }
    }

    /// Suppresses re-forwarding the same notification text while it stays on screen / in Notification Center.
    static let duplicateSuppressionWindow: TimeInterval = 30 * 60

    private func shouldSuppressDuplicate(signature: String, now: Date) -> Bool {
        if let seenAt = recentAlertSignatures[signature],
           now.timeIntervalSince(seenAt) < Self.duplicateSuppressionWindow {
            recentAlertSignatures[signature] = now
            return true
        }
        recentAlertSignatures[signature] = now
        return false
    }

    private func pruneRecentAlertSignatures(now: Date) {
        if recentAlertSignatures.count <= 200 { return }
        recentAlertSignatures = recentAlertSignatures.filter {
            now.timeIntervalSince($0.value) < Self.duplicateSuppressionWindow
        }
        if recentAlertSignatures.count > 200 {
            let newest = recentAlertSignatures.sorted { $0.value > $1.value }.prefix(200)
            recentAlertSignatures = Dictionary(uniqueKeysWithValues: newest.map { ($0.key, $0.value) })
        }
    }

    private func inspectWindowForAlert(_ window: AXUIElement) {
        var stringsFound: [String] = []
        extractTexts(from: window, into: &stringsFound, depth: 0)

        guard !stringsFound.isEmpty else { return }

        let ignoredWords: Set<String> = [
            "options", "reply", "close", "clear all", "clear", "more", "notification center",
            "actions", "snooze", "manage", "dismiss", "mute",
            "confirm show less", "show less", "show more", "confirm", "open", "view",
            "today", "yesterday", "widgets", "edit widgets", "mark as read"
        ]

        let cleanStrings = stringsFound
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { str in
                let lower = str.lowercased()
                if lower.isEmpty || ignoredWords.contains(lower) { return false }
                if lower.starts(with: "confirm show less") || lower.starts(with: "show less") || lower.starts(with: "show more") {
                    return false
                }
                return true
            }

        guard cleanStrings.count >= 2 else { return }

        let appName = cleanStrings[0]
        let lowerApp = appName.lowercased()

        // 1. Blacklist system widgets, macOS tools, and input helpers
        let blacklistedApps: Set<String> = [
            "screentime", "screen time", "screentimewidget", "screentimeextension",
            "calendar", "calendar widget", "clock", "weather", "weather widget",
            "script editor", "applescript", "automator", "shortcuts",
            "controlcenter", "control center", "control center widget",
            "system information", "about this mac", "apple",
            "notification center", "notificationcenter", "notificationcenterui",
            "bridge", "finder", "dock",
            "system settings", "system preferences",
            "battery", "wifi", "wi-fi", "bluetooth", "sound", "display",
            "today", "widgets", "corelocationagent",
            "autofill", "passwords", "passwords…", "contact…", "credit card…", "dictation", "emoji & symbols"
        ]

        if blacklistedApps.contains(lowerApp) || lowerApp.contains("widget") || lowerApp.contains("screentime") || lowerApp.contains("bridge") || lowerApp.contains("autofill") || lowerApp == "apple" {
            return
        }

        let title: String
        let body: String
        if cleanStrings.count == 2 {
            title = ""
            body = cleanStrings[1]
        } else {
            title = cleanStrings[1]
            body = cleanStrings[2...].joined(separator: "\n")
        }

        let lowerTitle = title.lowercased()
        let lowerBody = body.lowercased()

        if blacklistedApps.contains(lowerTitle) || lowerTitle.contains("about this mac") || lowerTitle.contains("screentime") || lowerTitle.contains("widget") || lowerBody.contains("about this mac") {
            return
        }

        // Filter out Calendar / Date timeline widgets (e.g. "TUESDAY, 03 NOVEMBER", "WEDNESDAY, 04 NOVEMBER")
        let dayNames = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]
        if dayNames.contains(where: { lowerTitle.starts(with: $0) || lowerBody.starts(with: $0) }) {
            return
        }

        // 2. Filter out phone-app echoes and notifications already mirrored from Android
        let mirroredNotifications = BridgeNotificationManager.shared.activeNotificationsSnapshot()
        let isMirroredFromPhone = mirroredNotifications.contains { phoneNotif in
            let pApp = phoneNotif.app?.lowercased() ?? ""
            let pTitle = phoneNotif.title?.lowercased() ?? ""
            let pText = phoneNotif.text?.lowercased() ?? ""

            let appMatches = !pApp.isEmpty && (lowerApp == pApp || lowerApp.contains(pApp) || pApp.contains(lowerApp))
            let titleMatches = !pTitle.isEmpty && (lowerTitle == pTitle || lowerBody == pTitle || lowerTitle.contains(pTitle) || pTitle.contains(lowerTitle))
            let textMatches = !pText.isEmpty && (lowerBody == pText || lowerTitle == pText || (pText.count > 4 && lowerBody.contains(pText)))

            return appMatches || (titleMatches && textMatches)
        }
        if isMirroredFromPhone {
            logDebugAX("Dropping phone echo banner: [\(appName)] \(title): \(body)")
            return
        }

        let signature = "\(appName)|\(title)|\(body)"
        if shouldSuppressDuplicate(signature: signature, now: Date()) { return }

        let notifId = "mac_\(Int(Date().timeIntervalSince1970))_\(abs(signature.hashValue % 10000))"
        activeCardElements[notifId] = window
        activeCardOrder.append(notifId)
        while activeCardOrder.count > Self.maxActiveCardElements {
            let evicted = activeCardOrder.removeFirst()
            activeCardElements.removeValue(forKey: evicted)
        }

        // Retrieve scaled 96x96 PNG base64 icon
        let iconBase64 = getAppIconBase64(appName: appName)

        let notif = BridgeNotification(
            id: notifId,
            source: "mac",
            pkg: "com.apple",
            app: appName,
            title: title,
            text: body,
            icon: iconBase64,
            timestamp: Int64(Date().timeIntervalSince1970 * 1000)
        )

        logDebugAX("Captured Mac Notification: [\(appName)] (iconLen=\(iconBase64?.count ?? 0))")
        NSLog("[AXNotifObserver] Captured Mac notification from %@", appName)
        let callback = onNotificationCaptured
        DispatchQueue.main.async {
            callback?(notif)
        }
    }

    private func extractTexts(from element: AXUIElement, into results: inout [String], depth: Int) {
        if depth > 16 { return }

        var roleRef: CFTypeRef?
        var roleStr = ""
        if AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &roleRef) == .success,
           let role = roleRef as? String {
            roleStr = role
        }

        // Skip buttons, sliders, and non-content controls
        if roleStr == (kAXButtonRole as String) || roleStr == "AXSlider" || roleStr == "AXScrollBar" {
            return
        }

        // Static text elements contain the clean individual text fields
        if roleStr == (kAXStaticTextRole as String) {
            var valRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &valRef) == .success,
               let val = valRef {
                if let str = val as? String, !str.isEmpty {
                    let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty && !results.contains(trimmed) {
                        results.append(trimmed)
                    }
                } else if let attrStr = val as? NSAttributedString, !attrStr.string.isEmpty {
                    let trimmed = attrStr.string.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty && !results.contains(trimmed) {
                        results.append(trimmed)
                    }
                }
            }
        } else {
            // Fallback for custom views that have single title without compound descriptions
            var titleRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, kAXTitleAttribute as CFString, &titleRef) == .success,
               let titleVal = titleRef as? String {
                let trimmed = titleVal.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty && !results.contains(trimmed) && trimmed.count < 80 {
                    results.append(trimmed)
                }
            }
        }

        var childrenRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenRef) == .success,
           let children = childrenRef as? [AXUIElement] {
            for child in children {
                extractTexts(from: child, into: &results, depth: depth + 1)
            }
        }
    }

    private func getAppIconBase64(appName: String) -> String? {
        let key = appName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let cached = iconCache[key] {
            return cached
        }

        var image: NSImage?

        // 1. Try running apps with exact or substring match
        let runningApps = NSWorkspace.shared.runningApplications
        if let app = runningApps.first(where: {
            guard let name = $0.localizedName?.lowercased(), !name.isEmpty else { return false }
            return key == name || key.contains(name) || name.contains(key)
        }) {
            image = app.icon
        }

        // 2. Try standard application paths
        if image == nil {
            let firstWord = key.split(separator: " ").first.map(String.init) ?? key
            let candidateNames = [appName, firstWord]
            for cName in candidateNames {
                let candidates = [
                    "/Applications/\(cName).app",
                    "/System/Applications/\(cName).app",
                    "/System/Applications/Utilities/\(cName).app",
                    "/Applications/Utilities/\(cName).app"
                ]
                for p in candidates {
                    if FileManager.default.fileExists(atPath: p) {
                        image = NSWorkspace.shared.icon(forFile: p)
                        break
                    }
                }
                if image != nil { break }
            }
        }

        // 3. Try finding app in /Applications with prefix
        if image == nil {
            let firstWord = key.split(separator: " ").first.map(String.init) ?? key
            if let apps = try? FileManager.default.contentsOfDirectory(atPath: "/Applications") {
                if let match = apps.first(where: {
                    let lower = $0.lowercased()
                    return (lower.hasPrefix(firstWord) || lower.contains(firstWord)) && lower.hasSuffix(".app")
                }) {
                    image = NSWorkspace.shared.icon(forFile: "/Applications/\(match)")
                }
            }
        }

        guard let iconImage = image else { return nil }

        // Scale to 96x96 to keep payload small (~10KB PNG)
        let targetSize = NSSize(width: 96, height: 96)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(targetSize.width),
            pixelsHigh: Int(targetSize.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return nil }

        rep.size = targetSize
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        iconImage.draw(in: NSRect(origin: .zero, size: targetSize), from: .zero, operation: .copy, fraction: 1.0)
        NSGraphicsContext.restoreGraphicsState()

        guard let pngData = rep.representation(using: .png, properties: [:]) else { return nil }
        let b64 = pngData.base64EncodedString()
        iconCache[key] = b64
        return b64
    }

    public func dismissMacNotification(id: String) {
        axQueue.async { [weak self] in
            guard let self else { return }
            guard let window = self.activeCardElements[id] else {
                self.dismissAnyActiveBanner()
                return
            }

            if self.performCloseAction(on: window) {
                self.activeCardElements.removeValue(forKey: id)
                self.activeCardOrder.removeAll { $0 == id }
                logDebugAX("Successfully dismissed Mac banner \(id)")
                NSLog("[AXNotifObserver] Successfully dismissed Mac banner %@", id)
            } else {
                self.dismissAnyActiveBanner()
            }
        }
    }

    private func performCloseAction(on element: AXUIElement) -> Bool {
        var actionsRef: CFArray?
        if AXUIElementCopyActionNames(element, &actionsRef) == .success,
           let actions = actionsRef as? [String] {
            for action in actions {
                if action == "AXPress" || action == "Close" || action == "Clear" {
                    AXUIElementPerformAction(element, action as CFString)
                    return true
                }
            }
        }

        var childrenRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenRef) == .success,
           let children = childrenRef as? [AXUIElement] {
            for child in children {
                if performCloseAction(on: child) {
                    return true
                }
            }
        }
        return false
    }

    private func dismissAnyActiveBanner() {
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui")
        guard let ncApp = apps.first else { return }

        let appElement = AXUIElementCreateApplication(ncApp.processIdentifier)
        var windowsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
              let windows = windowsRef as? [AXUIElement] else { return }

        for window in windows {
            if performCloseAction(on: window) {
                return
            }
        }
    }
}
