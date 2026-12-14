// AgentNotify: posts a native macOS notification for a terminal agent session.
// build.sh compiles this once and wraps it in one app bundle per agent
// (own name + logo), so each notification shows that agent's identity.
//
//   <bundle>/Contents/MacOS/AgentNotify --title T [--subtitle S] [--body B]
//        [--sound Glass] [--thread id] [--pane N] [--wezterm /path/to/wezterm]
//   AgentNotify --badge out.png --letter C --color '#fab387'   (logo fallback)
//
// Clicking a notification focuses WezTerm and the pane it came from.

import Cocoa
import UserNotifications

func parseArgs() -> [String: String] {
    var out: [String: String] = [:]
    var key: String?
    for a in CommandLine.arguments.dropFirst() {
        if a.hasPrefix("--") { key = String(a.dropFirst(2)); out[key!] = "" }
        else if let k = key { out[k] = a; key = nil }
    }
    return out
}

func color(hex: String) -> NSColor {
    var v: UInt64 = 0
    Scanner(string: hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))).scanHexInt64(&v)
    return NSColor(red: CGFloat((v >> 16) & 0xff) / 255, green: CGFloat((v >> 8) & 0xff) / 255,
                   blue: CGFloat(v & 0xff) / 255, alpha: 1)
}

// 1024px rounded-square badge with a letter, for agents without a logo file
func makeBadge(path: String, letter: String, accent: NSColor) {
    let size = 1024.0
    let img = NSImage(size: NSSize(width: size, height: size))
    img.lockFocus()
    let rect = NSRect(x: 100, y: 100, width: size - 200, height: size - 200)
    let shape = NSBezierPath(roundedRect: rect, xRadius: 185, yRadius: 185)
    NSGradient(starting: NSColor(red: 0.17, green: 0.17, blue: 0.24, alpha: 1),
               ending: NSColor(red: 0.07, green: 0.07, blue: 0.11, alpha: 1))!.draw(in: shape, angle: -90)
    accent.withAlphaComponent(0.9).setStroke()
    shape.lineWidth = 18
    shape.stroke()
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 520, weight: .heavy),
        .foregroundColor: accent, .paragraphStyle: style,
    ]
    let text = NSAttributedString(string: letter, attributes: attrs)
    let h = text.size().height
    text.draw(in: NSRect(x: rect.minX, y: rect.midY - h / 2, width: rect.width, height: h))
    img.unlockFocus()
    let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

final class Delegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate,
                      NSUserNotificationCenterDelegate {
    let args = parseArgs()

    func applicationDidFinishLaunching(_ note: Notification) {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        NSUserNotificationCenter.default.delegate = self
        guard let title = args["title"] else {
            // Launched by a click on an earlier notification
            if let n = note.userInfo?[NSApplication.launchUserNotificationUserInfoKey] as? NSUserNotification {
                focus(n.userInfo ?? [:])
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { exit(0) }
                return
            }
            // (modern API: wait for didReceive)
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { exit(0) }
            return
        }
        center.requestAuthorization(options: [.alert, .sound]) { granted, error in
            guard granted else {
                fputs("AgentNotify: UNUserNotificationCenter refused (\(error?.localizedDescription ?? "denied")); using NSUserNotification\n", stderr)
                DispatchQueue.main.async { self.postLegacy(title: title) }
                return
            }
            let content = UNMutableNotificationContent()
            content.title = title
            content.subtitle = self.args["subtitle"] ?? ""
            content.body = self.args["body"] ?? ""
            content.threadIdentifier = self.args["thread"] ?? "agent"
            content.userInfo = ["pane": self.args["pane"] ?? "", "wezterm": self.args["wezterm"] ?? ""]
            let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
            center.add(request) { err in
                if let err = err { fputs("AgentNotify: \(err.localizedDescription)\n", stderr); exit(1) }
                DispatchQueue.main.async {
                    // System sounds by name (Glass, Ping, …); NSSound finds /System/Library/Sounds
                    if let s = self.args["sound"], !s.isEmpty, let sound = NSSound(named: s) {
                        sound.play()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { exit(0) }
                    } else {
                        exit(0)
                    }
                }
            }
        }
    }

    // Fallback when the modern API is refused (e.g. no permission prompt for
    // ad-hoc signed apps): the deprecated NSUserNotificationCenter still posts.
    func postLegacy(title: String) {
        let n = NSUserNotification()
        n.title = title
        n.subtitle = args["subtitle"]
        n.informativeText = args["body"]
        n.soundName = (args["sound"] ?? "").isEmpty ? nil : args["sound"]
        n.userInfo = ["pane": args["pane"] ?? "", "wezterm": args["wezterm"] ?? ""]
        let center = NSUserNotificationCenter.default
        center.delegate = self
        center.deliver(n)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { exit(0) }
    }

    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .list])
    }

    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        focus(response.notification.request.content.userInfo)
        done()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { exit(0) }
    }

    func userNotificationCenter(_ c: NSUserNotificationCenter, shouldPresent n: NSUserNotification) -> Bool { true }

    func userNotificationCenter(_ c: NSUserNotificationCenter, didActivate n: NSUserNotification) {
        focus(n.userInfo ?? [:])
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { exit(0) }
    }

    // Focus WezTerm and the pane the notification came from
    func focus(_ info: [AnyHashable: Any]) {
        if let pane = info["pane"] as? String, !pane.isEmpty,
           let wez = info["wezterm"] as? String, !wez.isEmpty {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: wez)
            p.arguments = ["cli", "activate-pane", "--pane-id", pane]
            try? p.run()
            p.waitUntilExit()
        }
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.github.wez.wezterm") {
            NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        }
    }
}

let cli = parseArgs()
if let out = cli["badge"] {
    makeBadge(path: out, letter: cli["letter"] ?? "?", accent: color(hex: cli["color"] ?? "#cdd6f4"))
    exit(0)
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = Delegate()
app.delegate = delegate
app.run()
