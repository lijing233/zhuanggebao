import AppKit
import CoreServices
import ServiceManagement
import UniformTypeIdentifiers
import UserNotifications

final class Model: ObservableObject {
  @Published var files = [APK]()
  @Published var fileError = ""
  @Published var devices = [Device]()
  @Published var selection = ""
  @Published var deviceError = "正在检查设备…"
  @Published var busy = false
  @Published var message = ""
  @Published var failed = false
  @Published var settings = false
  @Published var pending: APK?
  @Published var mirror: Process?
  @Published var login = false
  @Published var associated = false
  var show: () -> Void = {}
  #if TESTING
    let defaults = UserDefaults(suiteName: "APKQuickTests" + UUID().uuidString)!
  #else
    let defaults = UserDefaults.standard
  #endif
  @Published var hasScrcpy = Tools.find("scrcpy") != nil
  var autoCast: Bool { hasScrcpy && defaults.bool(forKey: "cast") }
  var directory: URL {
    if let path = defaults.string(forKey: "folder"), !path.isEmpty {
      return URL(fileURLWithPath: path)
    }
    return FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
  }
  var target: Device? { devices.first { $0.ready && $0.id == selection } }
  var scanning = false
  func scan() {
    guard !scanning else { return }
    scanning = true
    DispatchQueue.global().async {
      let r = Tools.adb(["devices", "-l"])
      let list = r.ok ? Device.parse(r.text) : []
      DispatchQueue.main.async {
        self.scanning = false
        self.devices = list
        self.deviceError = r.ok ? "未连接设备" : r.message
        if list.count == 1 && list[0].ready {
          self.selection = list[0].id
        } else if self.target == nil || !self.explicitSelection {
          self.selection = ""
        }
        if list.count <= 1 || self.selection.isEmpty { self.explicitSelection = false }
      }
    }
  }
  var explicitSelection = false
  private var events: FSEventStreamRef?
  private var watched: URL?
  private var search: Task<Void, Never>?
  private var dirty = true
  private var visible = false
  @Published var searching = false

  func panelVisibility(_ open: Bool) {
    visible = open
    if open {
      scan()
      if dirty || events == nil || directory != watched { refresh() }
    }
  }
  private func changed() {
    dirty = true
    if visible && !searching { refresh() }
  }
  private func watch(_ folder: URL) {
    if folder == watched && events != nil { return }
    stopWatching()
    watched = folder
    files = []
    var context = FSEventStreamContext(
      version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil,
      copyDescription: nil)
    let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagWatchRoot)
    guard
      let stream = FSEventStreamCreate(
        nil,
        { _, info, _, _, _, _ in
          guard let info else { return }
          Unmanaged<Model>.fromOpaque(info).takeUnretainedValue().changed()
        }, &context, [folder.path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
        1.0, flags)
    else { return }
    events = stream
    FSEventStreamSetDispatchQueue(stream, .main)
    if !FSEventStreamStart(stream) { stopWatching() }
  }
  private func stopWatching() {
    if let events {
      FSEventStreamStop(events)
      FSEventStreamInvalidate(events)
      FSEventStreamRelease(events)
      self.events = nil
    }
  }
  deinit {
    stopWatching()
    search?.cancel()
  }
  func refresh() {
    hasScrcpy = Tools.find("scrcpy") != nil
    scan()
    let folder = directory
    watch(folder)
    dirty = false
    searching = true
    let count = defaults.integer(forKey: "count")
    let recursive = defaults.object(forKey: "recursive") as? Bool ?? true
    search?.cancel()
    search = Task.detached(priority: .utility) { [weak self] in
      let result = Result { try APK.recent(folder, count, recursive: recursive) }
      await MainActor.run { [weak self] in
        guard let self, !Task.isCancelled else { return }
        self.searching = false
        switch result {
        case .success(let items):
          self.files = items
          self.fileError = ""
        case .failure(let error):
          self.files = []
          self.fileError = "无法读取目录，请在设置中重新选择。" + error.localizedDescription
          self.stopWatching()
        }
        if self.dirty && self.visible { self.refresh() }
      }
    }
  }
  func choose(folder: Bool = false) {
    let panel = NSOpenPanel()
    panel.directoryURL = directory
    panel.canChooseDirectories = folder
    panel.canChooseFiles = !folder
    if !folder { panel.allowedContentTypes = [UTType(filenameExtension: "apk")!] }
    NSApp.activate(ignoringOtherApps: true)
    guard panel.runModal() == .OK, let url = panel.url else {
      show()
      return
    }
    if folder {
      defaults.set(url.path, forKey: "folder")
      refresh()
      show()
    } else {
      open([url])
    }
  }
  func open(_ urls: [URL]) {
    settings = false
    show()
    guard !busy else {
      alert("正在安装，请稍后再打开新的 APK。")
      return
    }
    guard urls.count == 1, urls[0].isFileURL, let file = APK(urls[0]) else {
      status("请一次打开一个完整的 APK 文件。", true)
      return
    }
    pending = file
    DispatchQueue.global().async {
      let result = Tools.adb(["devices", "-l"])
      let list = Device.parse(result.text)
      DispatchQueue.main.async {
        guard self.pending == file else { return }
        if result.ok && list.count == 1 && list[0].ready {
          self.devices = list
          self.explicitSelection = false
          self.selection = list[0].id
          self.install(file)
        } else {
          self.scan()
          self.status("请选择已授权的设备，再点安装。", true)
        }
      }
    }
  }
  func status(_ text: String, _ error: Bool = false) {
    message = text
    failed = error
  }
  @discardableResult func alert(_ title: String, _ detail: String = "", confirm: String? = nil)
    -> Bool
  {
    NSApp.activate(ignoringOtherApps: true)
    let a = NSAlert()
    a.messageText = title
    a.informativeText = detail
    if let confirm {
      a.addButton(withTitle: "取消")
      a.addButton(withTitle: confirm).hasDestructiveAction = true
    } else {
      a.addButton(withTitle: "知道了")
    }
    return a.runModal() == .alertSecondButtonReturn
  }
  func install(_ file: APK) {
    guard !busy, let device = target else { return }
    pending = nil
    busy = true
    let name = file.id.lastPathComponent
    status("正在安装 " + name)
    let launch = defaults.bool(forKey: "launch")
    let cast = autoCast
    DispatchQueue.global(qos: .userInitiated).async {
      let prefix = ["-s", device.id]
      func finish(_ text: String, _ error: Bool) {
        DispatchQueue.main.async {
          self.busy = false
          self.status(text, error)
          self.notify(name, text)
          self.refresh()
          if !error && cast && Tools.find("scrcpy") != nil { self.project(device) }
        }
      }
      guard file.unchanged else {
        finish("安装包已变化，请刷新后重试。", true)
        return
      }
      var result = Tools.adb(prefix + ["install", "-r", file.id.path])
      let package = (launch || result.mismatch) ? Tools.package(file.id) : nil
      if result.mismatch, let pkg = package, file.unchanged {
        let yes = DispatchQueue.main.sync {
          self.alert(
            "签名冲突，是否卸载旧版？",
            "设备 " + device.model + " (" + device.id + ")\n" + pkg + "\n卸载会永久删除应用及其本地数据。新版可能仍然安装失败。",
            confirm: "卸载并重装")
        }
        guard yes else {
          finish("已取消重装，旧版和数据已保留。", true)
          return
        }
        guard file.unchanged else {
          finish("文件已变化，已取消卸载。", true)
          return
        }
        let removal = Tools.adb(prefix + ["uninstall", pkg])
        guard removal.installed else {
          finish("卸载失败 · " + removal.message, true)
          return
        }
        result = Tools.adb(prefix + ["install", "-r", file.id.path])
        if !result.installed {
          finish("旧版已卸载，新版安装失败 · " + result.message, true)
          return
        }
      }
      guard result.installed else {
        finish("安装失败 · " + result.message, true)
        return
      }
      if launch {
        guard let pkg = package, file.unchanged else {
          finish("安装成功，无法读取包名，请手动启动。", false)
          return
        }
        let launcher = [
          "-a", "android.intent.action.MAIN", "-c", "android.intent.category.LAUNCHER",
        ]
        let resolved = Tools.adb(prefix + ["shell", "cmd", "package", "resolve-activity", "--brief"]
          + launcher + ["-p", pkg])
        let component = resolved.text.components(separatedBy: .newlines).last?.trimmingCharacters(in: .whitespaces)
        guard resolved.ok, let component, component.hasPrefix(pkg + "/"),
          component.range(of: #"^[A-Za-z0-9_.]+/\.?[A-Za-z_][A-Za-z0-9_.$]*$"#, options: .regularExpression) != nil
        else {
          finish("安装成功，未找到可启动的页面，请在手机上打开。", false)
          return
        }
        // Quote the component for Android's shell, including any '$' in a class name.
        let start = Tools.adb(prefix + ["shell", "am", "start", "-W"] + launcher
          + ["-n", "'" + component + "'"])
        guard start.ok, start.text.components(separatedBy: .newlines).contains("Status: ok") else {
          finish("安装成功，无法自动启动，请在手机上打开。", false)
          return
        }
      }
      finish(launch ? "安装成功，已发送启动指令" : "安装成功 · " + name, false)
    }
  }
  func notify(_ name: String, _ text: String) {
    guard defaults.bool(forKey: "notify") else { return }
    let center = UNUserNotificationCenter.current()
    center.requestAuthorization(options: [.alert, .sound]) { allowed, _ in
      guard allowed else { return }
      let content = UNMutableNotificationContent()
      content.title = name
      content.body = text
      content.sound = .default
      center.add(
        UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }
  }
  func project(_ device: Device) {
    if let p = mirror, p.isRunning {
      if mirrorID != device.id {
        status("已有其他设备在投屏，请先关闭投屏窗口。", true)
        return
      }
      NSRunningApplication(processIdentifier: p.processIdentifier)?.activate(options: [
        .activateAllWindows
      ])
      return
    }
    guard let path = Tools.find("scrcpy") else {
      status("找不到 scrcpy", true)
      return
    }
    let p = Tools.process(path, [])
    var env = p.environment!
    env["ANDROID_SERIAL"] = device.id
    p.environment = env
    let pipe = Pipe()
    p.standardError = pipe
    p.standardOutput = pipe
    do { try p.run() } catch {
      status(error.localizedDescription, true)
      return
    }
    mirror = p
    mirrorID = device.id
    DispatchQueue.global().async {
      let log = pipe.fileHandleForReading.readDataToEndOfFile()
      p.waitUntilExit()
      DispatchQueue.main.async {
        guard self.mirror === p else { return }
        self.mirror = nil
        if p.terminationStatus != 0 {
          self.status("投屏失败 · " + String(decoding: log.suffix(240), as: UTF8.self), true)
          self.show()
        }
      }
    }
  }
  var mirrorID = ""
  func startup(_ enable: Bool) {
    do {
      if enable {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
      if SMAppService.mainApp.status == .requiresApproval { status("请在系统设置的登录项中允许 装个包。", true) }
    } catch { status("登录项设置失败 · " + error.localizedDescription, true) }
    login = SMAppService.mainApp.status == .enabled
  }
  let handlerID = "local.shareit.APKQuick.Open"
  func checkAssociation() {
    guard let type = UTType(filenameExtension: "apk") else { return }
    associated =
      NSWorkspace.shared.urlForApplication(toOpen: type).flatMap {
        Bundle(url: $0)?.bundleIdentifier
      } == handlerID
  }
  func associate() {
    let fm = FileManager.default
    let dir = fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
    let url = dir.appendingPathComponent("APK 双击安装.app")
    do {
      if !fm.fileExists(atPath: url.path) {
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let zip = Bundle.main.url(forResource: "Opener", withExtension: "zip")!
        let r = Tools.run("/usr/bin/ditto", ["-x", "-k", zip.path, dir.path])
        guard r.ok else {
          status(r.message, true)
          return
        }
      }
      guard Bundle(url: url)?.bundleIdentifier == handlerID,
        LSRegisterURL(url as CFURL, true) == noErr,
        let type = UTType("com.android.package-archive"), type.preferredFilenameExtension == "apk"
      else {
        status("请在 Finder 中选中 APK，显示简介，选择 APK 双击安装并点全部更改。", true)
        return
      }
      NSWorkspace.shared.setDefaultApplication(at: url, toOpen: type) { error in
        DispatchQueue.main.async {
          self.checkAssociation()
          self.status(error?.localizedDescription ?? "已设置 APK 双击安装", error != nil)
          self.show()
        }
      }
    } catch { status(error.localizedDescription, true) }
  }
}
