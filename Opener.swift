import AppKit

final class Opener: NSObject, NSApplicationDelegate {
  func application(_ application: NSApplication, open urls: [URL]) {
    let files = urls.filter { $0.isFileURL && $0.pathExtension.lowercased() == "apk" }
    guard !files.isEmpty,
      let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "local.shareit.APKQuick")
    else {
      application.terminate(nil)
      return
    }
    NSWorkspace.shared.open(files, withApplicationAt: app, configuration: .init()) { _, error in
      if let error { NSAlert(error: error).runModal() }
      NSApp.terminate(nil)
    }
  }
}
let app = NSApplication.shared
let delegate = Opener()
app.delegate = delegate
DispatchQueue.main.asyncAfter(deadline: .now() + 8) { NSApp.terminate(nil) }
app.run()
