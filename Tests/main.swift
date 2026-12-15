import Foundation

let dir = URL(fileURLWithPath: ProcessInfo.processInfo.environment["MOCK_BIN"]!)
let url = dir.appendingPathComponent("中文 测试.APK")
try Data([1, 2, 3]).write(to: url)
let list = try APK.recent(dir, 5)
precondition(list.count == 1 && list[0].unchanged)
precondition(Tools.packageName("package: name='bad;cmd'") == nil)
precondition(
  Tools.packageName("package: name='com.example.game' versionCode='2'") == "com.example.game")
precondition(
  Device.parse(
    "List of devices attached\na                   unauthorized usb:1\nb offline\nc device model:Demo"
  ).map { $0.ready } == [false, false, true])
precondition(ResultText(ok: false, text: "INSTALL_FAILED_UPDATE_INCOMPATIBLE").mismatch)
func waitFor(_ done: () -> Bool) {
  let end = Date().addingTimeInterval(5)
  while !done() && Date() < end {
    _ = RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.02))
  }
  precondition(done())
}
let m = Model()
m.defaults.set(dir.appendingPathComponent("Downloads").path, forKey: "folder")
m.defaults.set(5, forKey: "count")
m.defaults.set(true, forKey: "launch")
func mode(_ value: String) {
  try! value.write(to: dir.appendingPathComponent("mode"), atomically: true, encoding: .utf8)
}
mode("multi")
m.open([url])
waitFor { m.devices.count == 2 }
precondition(m.target == nil && m.pending != nil && !m.busy)
mode("ok")
m.open([url])
waitFor { m.pending == nil && !m.busy }
print(m.message)
precondition(!m.failed && m.message.contains("启动"))
let log = try String(contentsOf: dir.appendingPathComponent("log"), encoding: .utf8)
precondition(
  log.contains("5 -s dev install -r " + url.path)
    && log.contains("resolve-activity --brief")
    && log.contains("-n 'com.example.game/.LauncherActivity'"))
mode("fail")
m.install(list[0])
waitFor { !m.busy }
precondition(m.failed && m.message.contains("存储"))
try Data([1]).write(to: url)
precondition(!list[0].unchanged)
m.install(list[0])
waitFor { !m.busy }
precondition(m.failed && m.message.contains("变化"))
print("OK: files, device selection, install, launch, storage failure, changed APK")
m.defaults.set(true, forKey: "cast")
precondition(!m.hasScrcpy && !m.autoCast)
let fake = dir.appendingPathComponent("scrcpy")
try Data("#!/bin/sh\nexit 0\n".utf8).write(to: fake)
try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fake.path)
m.refresh()
precondition(m.hasScrcpy && m.autoCast)
try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: fake.path)
m.refresh()
precondition(!m.hasScrcpy && !m.autoCast)
m.open([url, url])
precondition(!m.busy && m.failed && m.pending == nil)
m.open([fake])
precondition(!m.busy && m.failed && m.pending == nil)
print("OK: scrcpy detection, missing scrcpy, invalid drops")
let downloads = m.directory
for folder in ["chrome/inside", "hidden.app/inside", ".hidden", "other"] {
  let parent = downloads.appendingPathComponent(folder)
  try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
  try Data([1]).write(to: parent.appendingPathComponent("example.apk"))
}
try FileManager.default.createSymbolicLink(
  at: downloads.appendingPathComponent("link"), withDestinationURL: dir)
let flat = try APK.recent(downloads, 5, recursive: false)
let nested = try APK.recent(downloads, 5)
precondition(flat.isEmpty && nested.count == 2)
m.panelVisibility(true)
m.refresh()
waitFor { !m.searching && m.files.count == 2 }
m.defaults.set(false, forKey: "recursive")
m.refresh()
waitFor { !m.searching && m.files.isEmpty }
print(
  "OK: nested folders, duplicate filenames, skipped packages, links and hidden files, flat mode")
