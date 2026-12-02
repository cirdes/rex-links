// Rex Links: a stand-in default browser for Rex. Web links clicked in Rex open in a floating
// pane inside Rex; ⌥-click (or any link from another app) goes to your real browser.
//
// It finds the app that sent the link from the Apple Event's sender PID (like Finicky). For a
// Rex link it leaves the URL in a file and presses the plugin's key (⌘⇧B) in Rex, whose action
// reads the file and opens the pane next to the one you clicked in. Pressing the key is the only
// way to reach the pane in focus: Rex doesn't tell outside programs which session is on screen.
// That's why the app needs the Accessibility permission.
//
// Settings (`defaults write com.cirdes.rex-links KEY VALUE`):
//   browser   bundle ID of the browser for everything else (set by build.sh --set-default)
//   modifier  key that sends a Rex link to the browser instead: option, shift, control (default: option)

import Cocoa

let rexBundleID = "com.superlogical.rex"
let settings = UserDefaults.standard
let fallbackBrowser = settings.string(forKey: "browser") ?? "com.apple.Safari"
let pendingDir = NSHomeDirectory() + "/Library/Caches/rex-links"
let pendingPath = pendingDir + "/pending-url" // read and deleted by the plugin's action
let keyB: CGKeyCode = 11 // kVK_ANSI_B, pressed with ⌘⇧

func modifierFlag() -> CGEventFlags {
  switch settings.string(forKey: "modifier") ?? "option" {
  case "shift": return .maskShift
  case "control": return .maskControl
  default: return .maskAlternate
  }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
  private var quitWork: DispatchWorkItem?

  func applicationWillFinishLaunching(_ notification: Notification) {
    NSAppleEventManager.shared().setEventHandler(
      self, andSelector: #selector(handleGetURL(_:withReply:)),
      forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
  }

  func applicationDidFinishLaunching(_ notification: Notification) { scheduleQuit() }

  @objc func handleGetURL(_ event: NSAppleEventDescriptor, withReply reply: NSAppleEventDescriptor) {
    defer { scheduleQuit() }
    guard let raw = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
          let url = URL(string: raw) else { return }

    // Read the modifier now, while the key from the click is still held.
    let toBrowser = CGEventSource.flagsState(.combinedSessionState).contains(modifierFlag())
    let pid = event.attributeDescriptor(forKeyword: AEKeyword(keySenderPIDAttr))?.int32Value ?? 0
    let opener = pid > 0 ? NSRunningApplication(processIdentifier: pid_t(pid)) : nil
    let scheme = url.scheme?.lowercased() ?? ""

    if !toBrowser, let rex = opener, rex.bundleIdentifier == rexBundleID, scheme == "http" || scheme == "https",
       openInRex(url, rex: rex) {
      return
    }
    openInBrowser(url)
  }

  // Leaves the URL for the action and presses ⌘⇧B in Rex, which runs it in the focused pane.
  private func openInRex(_ url: URL, rex: NSRunningApplication) -> Bool {
    let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
    guard AXIsProcessTrustedWithOptions(options) else { return false } // no permission: use the browser

    do {
      try FileManager.default.createDirectory(atPath: pendingDir, withIntermediateDirectories: true)
      try url.absoluteString.write(toFile: pendingPath, atomically: true, encoding: .utf8)
    } catch { return false }

    rex.activate()
    let source = CGEventSource(stateID: .hidSystemState)
    for down in [true, false] {
      let ev = CGEvent(keyboardEventSource: source, virtualKey: keyB, keyDown: down)
      ev?.flags = [.maskCommand, .maskShift]
      ev?.post(tap: .cghidEventTap)
    }
    return true
  }

  private func openInBrowser(_ url: URL) {
    let ws = NSWorkspace.shared
    guard let app = ws.urlForApplication(withBundleIdentifier: fallbackBrowser) else { return }
    ws.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
  }

  private func scheduleQuit() {
    quitWork?.cancel()
    let work = DispatchWorkItem { NSApp.terminate(nil) }
    quitWork = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
  }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.prohibited)
app.run()
