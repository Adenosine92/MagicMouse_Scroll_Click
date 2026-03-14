import Cocoa

let appVersion = "1.01"

// MARK: - Trigger

enum Trigger: String, CaseIterable {
    case cmdRight    = "cmd_right"
    case optionRight = "option_right"
    case doubleRight = "double_right"

    var label: String {
        switch self {
        case .cmdRight:    return "⌘ Cmd + Right-click"
        case .optionRight: return "⌥ Option + Right-click"
        case .doubleRight: return "Double Right-click"
        }
    }
}

// MARK: - Event Handler

class MiddleClickHandler {
    static let shared = MiddleClickHandler()

    var trigger: Trigger = .cmdRight
    var enabled: Bool = true

    // Double-click state
    private let doubleInterval: TimeInterval = 0.32
    private var lastDownTime: TimeInterval = 0
    private var pendingTimer: DispatchWorkItem?
    private var bypassNext = false   // let re-posted right-clicks pass through

    func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        guard enabled else { return .passRetained(event) }

        switch trigger {
        case .cmdRight:    return modifierTrigger(event: event, type: type, flag: .maskCommand)
        case .optionRight: return modifierTrigger(event: event, type: type, flag: .maskAlternate)
        case .doubleRight: return doubleRightTrigger(type: type, event: event)
        }
    }

    // MARK: Modifier trigger

    private func modifierTrigger(event: CGEvent, type: CGEventType, flag: CGEventFlags) -> Unmanaged<CGEvent>? {
        guard event.flags.contains(flag) else { return .passRetained(event) }
        return remapped(type: type, event: event)
    }

    private func remapped(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let newType: CGEventType = type == .rightMouseDown ? .otherMouseDown : .otherMouseUp
        guard let e = CGEvent(mouseEventSource: nil, mouseType: newType,
                              mouseCursorPosition: event.location, mouseButton: .center) else {
            return .passRetained(event)
        }
        return .passRetained(e)
    }

    // MARK: Double right-click trigger

    private func doubleRightTrigger(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // Re-posted events (from the delayed right-click fallback) pass straight through
        if bypassNext {
            if type == .rightMouseUp { bypassNext = false }
            return .passRetained(event)
        }

        switch type {
        case .rightMouseDown:
            let now = Date().timeIntervalSinceReferenceDate

            if lastDownTime > 0 && (now - lastDownTime) < doubleInterval {
                // ✓ Second click within window → middle click
                lastDownTime = 0
                pendingTimer?.cancel()
                pendingTimer = nil
                postMiddleClick(at: event.location)
                return nil  // suppress second right-down
            } else {
                // First click — suppress it, wait for a possible second
                lastDownTime = now
                let loc = event.location
                pendingTimer?.cancel()
                let item = DispatchWorkItem { [weak self] in
                    guard let self = self else { return }
                    // No second click came → replay as a normal right-click
                    self.lastDownTime = 0
                    self.bypassNext = true
                    self.postEvent(type: .rightMouseDown, button: .right, at: loc)
                    self.postEvent(type: .rightMouseUp,   button: .right, at: loc)
                }
                pendingTimer = item
                DispatchQueue.main.asyncAfter(deadline: .now() + doubleInterval, execute: item)
                return nil  // suppress first right-down for now
            }

        case .rightMouseUp:
            // Suppress the up that pairs with a suppressed down
            if lastDownTime > 0 { return nil }
            return .passRetained(event)

        default:
            return .passRetained(event)
        }
    }

    // MARK: Helpers

    private func postMiddleClick(at loc: CGPoint) {
        postEvent(type: .otherMouseDown, button: .center, at: loc)
        postEvent(type: .otherMouseUp,   button: .center, at: loc)
    }

    private func postEvent(type: CGEventType, button: CGMouseButton, at loc: CGPoint) {
        CGEvent(mouseEventSource: nil, mouseType: type,
                mouseCursorPosition: loc, mouseButton: button)?.post(tap: .cghidEventTap)
    }
}

// MARK: - App Delegate

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var eventTap: CFMachPort?
    let handler = MiddleClickHandler.shared

    private let triggerKey = "trigger"
    private let enabledKey = "middleclick_enabled"

    func applicationDidFinishLaunching(_ n: Notification) {
        // Restore saved settings
        if let raw = UserDefaults.standard.string(forKey: triggerKey),
           let t = Trigger(rawValue: raw) {
            handler.trigger = t
        }
        if UserDefaults.standard.object(forKey: enabledKey) != nil {
            handler.enabled = UserDefaults.standard.bool(forKey: enabledKey)
        }

        setupStatusBar()

        guard AXIsProcessTrusted() else {
            let opts = [kAXTrustedCheckOptionPrompt.takeRetainedValue() as String: true] as CFDictionary
            AXIsProcessTrustedWithOptions(opts)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                let a = NSAlert()
                a.messageText = "Accessibility Permission Required"
                a.informativeText = "System Settings → Privacy & Security → Accessibility\nEnable this app, then relaunch."
                a.alertStyle = .warning
                a.addButton(withTitle: "OK")
                a.runModal()
            }
            return
        }

        startTap()
    }

    // MARK: Status Bar

    func setupStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        refreshIcon()
        rebuildMenu()
    }

    func refreshIcon() {
        guard let btn = statusItem?.button else { return }
        let on = handler.enabled
        if #available(macOS 11, *),
           let img = NSImage(systemSymbolName: on ? "computermouse.fill" : "computermouse",
                            accessibilityDescription: nil) {
            btn.image = img
            btn.title = ""
        } else {
            btn.image = nil
            btn.title  = on ? "●" : "○"
        }
        btn.toolTip = on ? "MiddleClick: ON" : "MiddleClick: OFF"
    }

    func rebuildMenu() {
        let menu = NSMenu()

        // Toggle
        let toggle = NSMenuItem(title: handler.enabled ? "Enabled  ✓" : "Disabled",
                                action: #selector(toggleEnabled), keyEquivalent: "")
        toggle.tag = 1
        menu.addItem(toggle)

        menu.addItem(.separator())

        // Trigger header
        let header = NSMenuItem(title: "Trigger", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        for t in Trigger.allCases {
            let item = NSMenuItem(title: t.label, action: #selector(selectTrigger(_:)), keyEquivalent: "")
            item.representedObject = t.rawValue
            item.state = (t == handler.trigger) ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(.separator())

        let versionItem = NSMenuItem(title: "v\(appVersion)", action: nil, keyEquivalent: "")
        versionItem.isEnabled = false
        menu.addItem(versionItem)

        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        statusItem.menu = menu
    }

    @objc func toggleEnabled() {
        handler.enabled.toggle()
        UserDefaults.standard.set(handler.enabled, forKey: enabledKey)
        if let tap = eventTap { CGEvent.tapEnable(tap: tap, enable: handler.enabled) }
        refreshIcon()
        rebuildMenu()
    }

    @objc func selectTrigger(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let t = Trigger(rawValue: raw) else { return }
        handler.trigger = t
        UserDefaults.standard.set(raw, forKey: triggerKey)
        rebuildMenu()
    }

    // MARK: Event Tap

    func startTap() {
        let mask: CGEventMask =
            (1 << CGEventType.rightMouseDown.rawValue) |
            (1 << CGEventType.rightMouseUp.rawValue)

        eventTap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, _ -> Unmanaged<CGEvent>? in
                MiddleClickHandler.shared.handle(type: type, event: event)
            },
            userInfo: nil
        )

        guard let tap = eventTap else {
            print("Failed to create event tap — check Accessibility permission.")
            return
        }

        let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), src, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: handler.enabled)
    }
}

// MARK: - Main

let app = NSApplication.shared
app.setActivationPolicy(.accessory)   // no Dock icon
let delegate = AppDelegate()
app.delegate = delegate
app.run()
