import AppKit
import IOKit
import IOKit.ps

// MARK: - Power reading

struct AdapterInfo {
    let connected: Bool
    let watts: Int?
    let name: String?
    let voltage: Double?   // V
    let current: Double?   // A
}

func readAdapterInfo() -> AdapterInfo {
    let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
    guard service != IO_OBJECT_NULL else {
        return AdapterInfo(connected: false, watts: nil, name: nil, voltage: nil, current: nil)
    }
    defer { IOObjectRelease(service) }

    var rawProps: Unmanaged<CFMutableDictionary>?
    guard IORegistryEntryCreateCFProperties(service, &rawProps, kCFAllocatorDefault, 0) == kIOReturnSuccess,
          let dict = rawProps?.takeRetainedValue() as? [String: Any]
    else {
        return AdapterInfo(connected: false, watts: nil, name: nil, voltage: nil, current: nil)
    }

    // AdapterDetails.Watts > 0 is the sole source of truth for "connected"
    guard let details = dict["AdapterDetails"] as? [String: Any],
          let watts = details["Watts"] as? Int,
          watts > 0
    else {
        return AdapterInfo(connected: false, watts: nil, name: nil, voltage: nil, current: nil)
    }

    let name = details["Description"] as? String ?? details["Name"] as? String

    // Actual voltage/current — only shown in dropdown, never used for connection state
    var voltage: Double? = nil
    var current: Double? = nil
    if let charger = dict["ChargerData"] as? [String: Any] {
        if let mv = charger["ChargingVoltage"] as? Int, mv > 0 {
            voltage = Double(mv) / 1000.0
        }
        if let ma = charger["ChargingCurrent"] as? Int, ma > 0 {
            current = Double(ma) / 1000.0
        }
    }

    return AdapterInfo(connected: true, watts: watts, name: name, voltage: voltage, current: current)
}

// MARK: - App delegate

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var runLoopSource: CFRunLoopSource?
    var lastConnected = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        let info = readAdapterInfo()
        lastConnected = info.connected
        refresh(info: info)
        setupPowerNotifications()
    }

    // MARK: IOKit notification

    func setupPowerNotifications() {
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        let src = IOPSNotificationCreateRunLoopSource({ rawCtx in
            guard let rawCtx else { return }
            let delegate = Unmanaged<AppDelegate>.fromOpaque(rawCtx).takeUnretainedValue()
            DispatchQueue.main.async { delegate.powerDidChange() }
        }, ctx)
        runLoopSource = src?.takeRetainedValue()
        if let s = runLoopSource {
            CFRunLoopAddSource(CFRunLoopGetMain(), s, .defaultMode)
        }
    }

    func powerDidChange() {
        // Delay 300ms to let USB-C PD negotiation settle before reading wattage
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self else { return }
            let info = readAdapterInfo()
            self.refresh(info: info)

            if info.connected != self.lastConnected {
                self.lastConnected = info.connected
                self.notify(info: info)
            }
        }
    }

    // MARK: Menu bar display

    func refresh(info: AdapterInfo) {
        guard let button = statusItem.button else { return }

        if info.connected, let w = info.watts {
            button.title = "⚡ \(w)W"
            statusItem.isVisible = true
        } else {
            statusItem.isVisible = false
        }

        let menu = NSMenu()

        if info.connected {
            var summary = "⚡ Charger connected"
            if let w = info.watts, w > 0 { summary = "⚡ \(w)W charger" }
            menu.addItem(disabled(summary))

            if let n = info.name, !n.isEmpty {
                menu.addItem(disabled(n))
            }
            if let v = info.voltage, let c = info.current {
                menu.addItem(disabled(String(format: "%.1fV · %.2fA · %.1fW actual", v, c, v * c)))
            }
        } else {
            menu.addItem(disabled("No charger connected"))
        }

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    // MARK: Notification via osascript (no bundle ID needed)

    func notify(info: AdapterInfo) {
        let (title, message): (String, String)
        if info.connected {
            let wStr = info.watts.map { "\($0)W " } ?? ""
            title = "Charger Connected"
            message = "\(wStr)adapter plugged in"
        } else {
            title = "Charger Disconnected"
            message = "Running on battery"
        }

        let script = """
            display notification "\(message)" with title "\(title)"
            """
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        task.arguments = ["-e", script]
        try? task.run()
    }
}

// MARK: - Entry point

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
