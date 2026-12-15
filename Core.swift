import Foundation

struct ResultText {
  let ok: Bool
  let text: String
  var installed: Bool { ok && text.components(separatedBy: .newlines).contains("Success") }
  var mismatch: Bool { text.contains("INSTALL_FAILED_UPDATE_INCOMPATIBLE") }
  var message: String {
    for (key, hint) in [
      ("INSTALL_FAILED_VERSION_DOWNGRADE", "手机上的版本更新，请选择同版或更高版本。"),
      ("INSTALL_FAILED_INSUFFICIENT_STORAGE", "手机存储空间不足。"),
      ("INSTALL_FAILED_USER_RESTRICTED", "手机拒绝安装，请检查 USB 安装权限。"),
      ("INSTALL_FAILED_MISSING_SPLIT", "缺少分包，请使用完整 APK。"),
      ("INSTALL_FAILED_NO_MATCHING_ABIS", "APK 不支持这台设备的处理器。"),
      ("INSTALL_FAILED_TEST_ONLY", "这是 testOnly 包，请使用普通测试构建。"),
      ("INSTALL_FAILED_UPDATE_INCOMPATIBLE", "已安装的版本与此 APK 签名不兼容。"),
    ] where text.contains(key) { return hint }
    return text.isEmpty ? "命令未返回结果" : String(text.suffix(450))
  }
}

enum Tools {
  static let fm = FileManager.default
  static let sdk = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Android/sdk")
  static let paths = [
    "/opt/homebrew/bin", "/usr/local/bin", sdk.path + "/platform-tools", "/usr/bin", "/bin",
  ]
  static func find(_ name: String) -> String? {
    #if TESTING
      let path = ProcessInfo.processInfo.environment["MOCK_BIN"]! + "/" + name
      return fm.isExecutableFile(atPath: path) ? path : nil
    #else
      if let tools = Bundle.main.executableURL?.deletingLastPathComponent(),
        Bundle.main.bundleIdentifier == "local.shareit.APKQuick"
      {
        let bundled = tools.appendingPathComponent(name).path
        if fm.isExecutableFile(atPath: bundled) { return bundled }
      }
      var dirs = paths
      if name == "aapt" {
        let builds = sdk.appendingPathComponent("build-tools")
        dirs += ((try? fm.contentsOfDirectory(atPath: builds.path)) ?? [])
          .sorted { $0.localizedStandardCompare($1) == .orderedDescending }.map {
            builds.path + "/" + $0
          }
      }
      return dirs.map { $0 + "/" + name }.first(where: fm.isExecutableFile(atPath:))
    #endif
  }
  static func process(_ path: String, _ args: [String]) -> Process {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    var env = ProcessInfo.processInfo.environment
    env["PATH"] = paths.joined(separator: ":")
    if let executable = Bundle.main.executableURL,
      Bundle.main.bundleIdentifier == "local.shareit.APKQuick",
      URL(fileURLWithPath: path).deletingLastPathComponent().path
        == executable.deletingLastPathComponent().path
    {
      let dir = executable.deletingLastPathComponent()
      env["PATH"] = dir.path + ":/usr/bin:/bin"
      env["ADB"] = dir.appendingPathComponent("adb").path
      if path.hasSuffix("/scrcpy"), let resources = Bundle.main.resourceURL {
        env["SCRCPY_SERVER_PATH"] = resources.appendingPathComponent("scrcpy-server").path
        env["SCRCPY_ICON_DIR"] = resources.path
      }
    }
    p.environment = env
    return p
  }
  static func run(_ path: String, _ args: [String]) -> ResultText {
    let p = process(path, args)
    let pipe = Pipe()
    p.standardOutput = pipe
    p.standardError = pipe
    do {
      try p.run()
      let data = pipe.fileHandleForReading.readDataToEndOfFile()
      p.waitUntilExit()
      return ResultText(
        ok: p.terminationStatus == 0,
        text: String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
    } catch { return ResultText(ok: false, text: error.localizedDescription) }
  }
  static func adb(_ args: [String]) -> ResultText {
    guard let path = find("adb") else { return ResultText(ok: false, text: "未找到 adb") }
    return run(path, args)
  }
  static func package(_ file: URL) -> String? {
    guard let path = find("aapt") else { return nil }
    let result = run(path, ["dump", "badging", file.path])
    guard result.ok else { return nil }
    return packageName(result.text)
  }
  static func packageName(_ text: String) -> String? {
    guard
      let line = text.components(separatedBy: .newlines).first(where: {
        $0.hasPrefix("package: name='")
      }),
      let name = line.dropFirst("package: name='".count).split(
        separator: "'", omittingEmptySubsequences: false
      ).first,
      name.range(
        of: "^[a-zA-Z][a-zA-Z0-9_]*(\\.[a-zA-Z][a-zA-Z0-9_]*)+$", options: .regularExpression)
        != nil
    else { return nil }
    return String(name)
  }
}

struct Device: Equatable {
  let id: String
  let state: String
  let model: String
  var ready: Bool { state == "device" }
  var label: String {
    switch state {
    case "device": return model
    case "unauthorized": return "请在手机上允许 USB 调试"
    case "offline": return "设备离线，请重新连接"
    default: return "设备未就绪 · " + state
    }
  }
  static func parse(_ output: String) -> [Device] {
    output.components(separatedBy: .newlines).compactMap { line in

      let cols = line.split(whereSeparator: { $0.isWhitespace }).map(String.init)
      guard cols.count >= 2,
        [
          "device", "unauthorized", "offline", "recovery", "sideload", "bootloader", "authorizing",
          "no",
        ].contains(cols[1]), !line.hasPrefix("*"), !line.hasPrefix("List "), !line.hasPrefix("adb:")
      else { return nil }
      let model = cols.first(where: { $0.hasPrefix("model:") }).map { String($0.dropFirst(6)) }
      return Device(id: cols[0], state: cols[1], model: model ?? cols[0])
    }
  }
}

struct APK: Identifiable, Equatable {
  let id: URL
  let size: Int
  let modified: Date
  let date: Date
  let inode: UInt64
  init?(_ url: URL) {
    guard url.pathExtension.lowercased() == "apk",
      let v = try? url.resourceValues(forKeys: [
        .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .addedToDirectoryDateKey,
        .contentModificationDateKey,
      ]),
      v.isRegularFile == true, v.isSymbolicLink != true, let bytes = v.fileSize, bytes > 0,
      let time = v.contentModificationDate,
      let num = (try? FileManager.default.attributesOfItem(atPath: url.path)[.systemFileNumber])
        as? NSNumber
    else { return nil }
    id = url
    size = bytes
    modified = time
    date = v.addedToDirectoryDate ?? time
    inode = num.uint64Value
  }
  var unchanged: Bool { APK(URL(fileURLWithPath: id.path)) == self }
  static func recent(_ dir: URL, _ limit: Int, recursive: Bool = true) throws -> [APK] {
    var options: FileManager.DirectoryEnumerationOptions = [
      .skipsHiddenFiles, .skipsPackageDescendants,
    ]
    if !recursive { options.insert(.skipsSubdirectoryDescendants) }
    var rootError: Error?
    guard
      let entries = FileManager.default.enumerator(
        at: dir, includingPropertiesForKeys: [], options: options,
        errorHandler: { url, error in
          if url.standardizedFileURL.path == dir.standardizedFileURL.path {
            rootError = error
            return false
          }
          return true
        })
    else { throw CocoaError(.fileReadUnknown) }
    var items = [APK]()
    for case let url as URL in entries {
      if Task.isCancelled { throw CancellationError() }
      if let item = APK(url) { items.append(item) }
    }
    if let rootError { throw rootError }
    return Array(
      items.sorted {
        if $0.date != $1.date { return $0.date > $1.date }
        if $0.modified != $1.modified { return $0.modified > $1.modified }
        return $0.id.path < $1.id.path
      }.prefix(max(0, limit)))
  }
}
