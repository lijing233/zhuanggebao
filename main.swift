import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

struct Panel: View {
  @ObservedObject var m: Model
  @AppStorage("recursive") var recursive = true
  @AppStorage("count") var count = 5
  @AppStorage("folder") var folder = ""
  @AppStorage("launch") var launch = true
  @AppStorage("notify") var notify = true
  @AppStorage("cast") var cast = false
  @AppStorage("showMirror") var showMirror = true
  @State private var hovering = false
  var body: some View {
    VStack(alignment: .leading, spacing: 13) {
      HStack {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 27, height: 27)
        Text(m.settings ? "偏好设置" : "装个包").font(.headline)
        Spacer()
        Button {
          m.settings.toggle()
          m.checkAssociation()
        } label: {
          Image(systemName: m.settings ? "chevron.backward.circle" : "gearshape").font(.title3)
        }.buttonStyle(.plain).help(m.settings ? "返回" : "设置")
      }
      if m.settings { preferences } else { home }
      if !m.message.isEmpty {
        HStack(alignment: .top) {
          if m.busy {
            ProgressView().controlSize(.small)
          } else {
            Image(systemName: m.failed ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
              .foregroundStyle(m.failed ? Color.orange : Color.green)
          }
          Text(m.message).font(.callout).lineLimit(3).help(m.message).textSelection(.enabled)
          Spacer(minLength: 0)
          if !m.busy {
            Button {
              m.message = ""
            } label: {
              Image(systemName: "xmark")
            }.buttonStyle(.plain)
          }
        }
      }
      Divider()
      HStack {
        if m.settings {
          Button("完成") { m.settings = false }.buttonStyle(.plain)
        } else {
          Button {
            m.choose()
          } label: {
            Label("选择 APK 或拖入面板…", systemImage: "folder")
          }.buttonStyle(.plain).disabled(m.busy)
        }
        Spacer()
        Button("退出") { NSApp.terminate(nil) }.buttonStyle(.plain).foregroundStyle(.secondary)
          .disabled(m.busy)
      }
    }.padding(17).frame(width: 366).fixedSize(horizontal: false, vertical: true)
      .overlay {
        if hovering {
          RoundedRectangle(cornerRadius: 14).fill(.regularMaterial)
            .overlay(
              RoundedRectangle(cornerRadius: 14).strokeBorder(
                .orange, style: StrokeStyle(lineWidth: 2, dash: [7, 4]))
            )
            .overlay(Label("松开以安装单个 APK", systemImage: "shippingbox.fill").font(.headline))
            .padding(6).allowsHitTesting(false)
        }
      }
      .onDrop(of: [UTType.fileURL], isTargeted: $hovering) { providers in
        guard !m.busy else { return false }
        guard providers.count == 1, let provider = providers.first else {
          m.status("请一次拖入一个 APK。", true)
          return false
        }
        provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
          DispatchQueue.main.async {
            guard let data, let url = URL(dataRepresentation: data, relativeTo: nil), url.isFileURL
            else {
              m.status("无法读取文件，请从 Finder 拖入 APK。", true)
              return
            }
            m.open([url])
          }
        }
        return true
      }
  }
  @ViewBuilder var home: some View {
    VStack(spacing: 12) {
      HStack {
        Image(systemName: "iphone").font(.title2)
        if m.devices.count > 1 {
          Picker(
            "",
            selection: Binding(
              get: { m.selection },
              set: {
                m.selection = $0
                m.explicitSelection = true
              })
          ) {
            Text("选择设备").tag("")
            ForEach(m.devices, id: \.id) { d in
              Text(d.label + " · " + d.id).tag(d.id).disabled(!d.ready)
            }
          }.labelsHidden().disabled(m.busy)
        } else {
          VStack(alignment: .leading, spacing: 3) {
            Text(m.devices.first?.label ?? m.deviceError).fontWeight(.medium).lineLimit(2)
            Text(m.target?.id ?? "请连接手机并开启 USB 调试").font(.caption).foregroundStyle(.secondary)
          }
        }
        Spacer()
        Circle().fill(m.target == nil ? Color.orange : Color.green).frame(width: 8, height: 8)
      }
      if showMirror && m.hasScrcpy {
        Button {
          if let d = m.target { m.project(d) }
        } label: {
          Label(m.mirror == nil ? "开启手机投屏" : "唤起投屏窗口", systemImage: "rectangle.on.rectangle").frame(
            maxWidth: .infinity)
        }.controlSize(.large).buttonStyle(.borderedProminent).tint(.orange).disabled(
          m.target == nil)
      }
    }.padding(12).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    if let file = m.pending {
      HStack {
        Text("待安装").foregroundStyle(.secondary)
        Spacer()
        Button("取消") { m.pending = nil }.buttonStyle(.plain)
      }
      row(file)
    }
    HStack {
      Text("最近下载").font(.headline)
      if m.searching { ProgressView().controlSize(.small) }
      Spacer()
      Button {
        NSWorkspace.shared.open(m.directory)
      } label: {
        Label(m.directory.lastPathComponent, systemImage: "folder").lineLimit(1).truncationMode(
          .middle)
      }.buttonStyle(.plain).font(.callout).foregroundStyle(.secondary).help(m.directory.path)

      Button {
        m.refresh()
      } label: {
        Image(systemName: "arrow.clockwise")
      }.buttonStyle(.plain).help("刷新")
    }
    if m.files.isEmpty {
      Text(m.searching ? "正在查找 APK…" : m.fileError.isEmpty ? "此文件夹中没有 APK，可在设置中更改目录。" : m.fileError)
        .font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 55)
    } else {
      ScrollView {
        VStack(spacing: 0) { ForEach(m.files) { file in row(file).frame(height: 51) } }
      }.frame(height: CGFloat(min(m.files.count, 5) * 51))
    }
    Divider()
    Toggle("安装后自动启动应用", isOn: $launch).toggleStyle(.switch).controlSize(.small)
  }
  func row(_ file: APK) -> some View {
    HStack(spacing: 10) {
      Image(systemName: "shippingbox.fill").foregroundStyle(.orange).font(.title3)
      VStack(alignment: .leading, spacing: 3) {
        Text(file.id.lastPathComponent).lineLimit(1).truncationMode(.middle).help(file.id.path)
        HStack(spacing: 4) {
          Text(ByteCountFormatter.string(fromByteCount: Int64(file.size), countStyle: .file))
          Text("·")
          Text(file.date.formatted(.relative(presentation: .numeric)))
        }.font(.caption).foregroundStyle(.secondary)
      }
      Spacer(minLength: 0)
      Button("安装") { m.install(file) }.disabled(m.busy || m.target == nil)
    }.contextMenu {
      Button("在 Finder 中显示") { NSWorkspace.shared.activateFileViewerSelecting([file.id]) }
    }
  }
  @ViewBuilder var preferences: some View {
    Group {
      Toggle("登录时自动启动", isOn: Binding(get: { m.login }, set: m.startup))
      Toggle("安装后自动启动应用", isOn: $launch)
      Toggle("显示手机投屏按钮", isOn: $showMirror).disabled(!m.hasScrcpy)
      Toggle("安装后自动开启投屏", isOn: $cast).disabled(!m.hasScrcpy)
      Toggle("发送安装结果通知", isOn: $notify)
    }.toggleStyle(.switch).controlSize(.small)
    if !m.hasScrcpy {
      Text("未检测到 scrcpy，已隐藏投屏按钮。安装 scrcpy 后会自动检测，APK 安装不受影响。").font(.caption).foregroundStyle(
        .secondary)
    }
    Divider()
    HStack {
      Text("最近下载")
      Spacer()
      Picker("", selection: $count) {
        ForEach([3, 5, 10, 20], id: \.self) { Text("\($0) 个").tag($0) }
      }.labelsHidden().frame(width: 90).onChange(of: count) { m.refresh() }
    }
    HStack {
      Text(m.directory.path).lineLimit(1).truncationMode(.middle).help(m.directory.path)
      Spacer()
      Button("更改…") { m.choose(folder: true) }
    }
    Divider()
    Toggle("包含子文件夹", isOn: $recursive).toggleStyle(.switch).controlSize(.small).onChange(
      of: recursive
    ) { m.refresh() }
    Button(m.associated ? "已启用双击安装" : "设为 .apk 默认打开方式…") { m.associate() }.disabled(m.associated)
    Text("启用后，双击 APK 将直接安装到已授权的单台设备。要更换打开方式，在 Finder 中选中 APK，按 ⌘I，在“打开方式”中选择应用并点“全部更改”。").font(
      .caption
    ).foregroundStyle(.secondary)
  }
}
// Allow dropping from Finder even before the popover is open.
final class MenuDrop: NSView {
  weak var model: Model?
  override func mouseDown(with event: NSEvent) { (superview as? NSButton)?.performClick(nil) }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  func file(_ info: NSDraggingInfo) -> URL? {
    guard model?.busy == false,
      let files = info.draggingPasteboard.readObjects(
        forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
      files.count == 1, files[0].pathExtension.lowercased() == "apk"
    else { return nil }
    return files[0]
  }
  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    guard file(sender) != nil else { return [] }
    (superview as? NSButton)?.highlight(true)
    return .copy
  }
  override func draggingExited(_ sender: NSDraggingInfo?) {
    (superview as? NSButton)?.highlight(false)
  }
  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    (superview as? NSButton)?.highlight(false)
    guard let url = file(sender) else { return false }
    model?.open([url])
    return true
  }
}
final class Delegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
  let m = Model()
  let pop = NSPopover()
  var item: NSStatusItem!
  var timer: Timer?
  var outsideClick: Any?
  func applicationWillFinishLaunching(_ notification: Notification) {
    m.defaults.register(defaults: ["launch": true, "notify": true, "count": 5])
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = NSImage(
      systemSymbolName: "shippingbox.fill", accessibilityDescription: "装个包")
    if let button = item.button {
      let receiver = MenuDrop(frame: button.bounds)
      receiver.autoresizingMask = [.width, .height]
      receiver.registerForDraggedTypes([.fileURL])
      receiver.model = m
      button.addSubview(receiver)
    }
    item.button?.toolTip = "装个包"
    item.button?.target = self
    item.button?.action = #selector(toggle)
    // A transient popover disappears on mouse-down in Finder, before dragging starts.
    pop.behavior = .applicationDefined
    pop.delegate = self
    let host = NSHostingController(rootView: Panel(m: m))
    host.sizingOptions = [.preferredContentSize, .intrinsicContentSize]
    pop.contentViewController = host
    m.show = { [weak self] in self?.show() }
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    if !m.defaults.bool(forKey: "configured") {
      m.defaults.set(true, forKey: "configured")
      m.startup(true)
      show()
    }
  }
  func application(_ application: NSApplication, open urls: [URL]) { m.open(urls) }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    show()
    return true
  }
  @objc func toggle() { if pop.isShown { pop.performClose(nil) } else { show() } }
  func show() {
    m.login = SMAppService.mainApp.status == .enabled
    m.panelVisibility(true)
    guard !pop.isShown, let button = item.button else { return }
    NSApp.activate(ignoringOtherApps: true)
    pop.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    outsideClick = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseUp, .rightMouseUp]) {
      [weak self] _ in
      guard let self, let window = self.pop.contentViewController?.view.window,
        !window.frame.contains(NSEvent.mouseLocation)
      else { return }
      self.pop.performClose(nil)
    }
    timer?.invalidate()
    timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
      self?.m.scan()
    }
  }
  func popoverDidClose(_ notification: Notification) {
    if let monitor = outsideClick {
      NSEvent.removeMonitor(monitor)
      outsideClick = nil
    }
    timer?.invalidate()
    m.panelVisibility(false)
    timer = nil
  }
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    m.busy ? .terminateCancel : .terminateNow
  }
}
if CommandLine.arguments.dropFirst().first == "--check-tools" {
  for (name, arg) in [("adb", "version"), ("scrcpy", "--version"), ("aapt", "version")] {
    guard let path = Tools.find(name), path.hasPrefix(Bundle.main.bundlePath + "/Contents/MacOS/")
    else { exit(1) }
    let result = Tools.run(path, [arg])
    print(name, result.text.prefix(200))
    guard result.ok else { exit(2) }
    if name == "scrcpy" {
      let env = Tools.process(path, []).environment!
      for key in ["SCRCPY_SERVER_PATH", "ADB", "SCRCPY_ICON_DIR"] {
        guard let value = env[key], FileManager.default.fileExists(atPath: value),
          value.hasPrefix(Bundle.main.bundlePath + "/")
        else { exit(3) }
      }
    }
  }
  exit(0)
}
let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.run()
