#if os(macOS)
  import AppKit
  import PhotosUI
  import UniformTypeIdentifiers

  @main
  final class MacApp: NSObject, NSApplicationDelegate {
    private var window: NSWindow?
    static func main() {
      let app = NSApplication.shared
      let delegate = MacApp()
      app.delegate = delegate
      app.setActivationPolicy(.regular)
      withExtendedLifetime(delegate) { app.run() }
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
      let window = NSWindow(contentViewController: MacController())
      window.title = "LibreYOLO26"
      window.setContentSize(NSSize(width: 760, height: 680))
      window.contentMinSize = NSSize(width: 480, height: 400)
      window.appearance = NSAppearance(named: .darkAqua)
      window.center()
      window.makeKeyAndOrderFront(nil)
      self.window = window
      NSApp.activate()
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
  }
  final class MacController: NSViewController, PHPickerViewControllerDelegate {
    let session = DemoSession()
    let task = NSPopUpButton(), sizes = NSSegmentedControl(), canvas = PreviewCanvas()
    let count = NSTextField(labelWithString: ""), status = NSTextField(labelWithString: ""),
      latency = NSTextField(labelWithString: "")
    let sources = NSStackView()
    lazy var stop = NSButton(title: "Stop", target: self, action: #selector(cancelStream))
    private var input = 0
    override func loadView() {
      view = NSView(frame: NSRect(x: 0, y: 0, width: 760, height: 680))
      view.wantsLayer = true
      view.layer?.backgroundColor =
        NSColor(calibratedRed: 0.036, green: 0.055, blue: 0.079, alpha: 1).cgColor
      let stack = NSStackView()
      stack.orientation = .vertical
      stack.alignment = .leading
      stack.spacing = 14
      view.addSubview(stack)
      stack.translatesAutoresizingMaskIntoConstraints = false
      NSLayoutConstraint.activate([
        stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
        stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
        stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 14),
        stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -14),
      ])
      func add(_ item: NSView) {
        stack.addArrangedSubview(item)
        item.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
      }
      let title = NSTextField(labelWithString: "LibreYOLO26")
      title.font = .boldSystemFont(ofSize: 22)
      add(NSStackView(views: [title, NSView(), count]))
      task.target = self
      task.action = #selector(changeTask)
      let previous = NSButton(title: "‹", target: self, action: #selector(back))
      let next = NSButton(title: "›", target: self, action: #selector(forward))
      add(NSStackView(views: [previous, task, next]))
      sizes.target = self
      sizes.action = #selector(changeSize)
      sizes.segmentDistribution = .fillEqually
      add(sizes)
      canvas.wantsLayer = true
      canvas.layer?.cornerRadius = 18
      canvas.layer?.masksToBounds = true
      add(canvas)
      latency.textColor = .systemMint
      add(NSStackView(views: [status, NSView(), latency]))
      sources.distribution = .fillEqually
      for (i, title) in ["Photo", "Metal", "Video"].enumerated() {
        let popup = NSPopUpButton(frame: .zero, pullsDown: true)
        popup.addItems(withTitles: [title, "Photo Library", "Files"])
        popup.tag = i
        popup.target = self
        popup.action = #selector(pick)
        sources.addArrangedSubview(popup)
      }
      let camera = NSButton(title: "Camera", target: self, action: #selector(live))
      camera.bezelColor = .systemMint
      sources.addArrangedSubview(camera)
      add(sources)
      stop.contentTintColor = .systemRed
      add(stop)
      session.controlsChanged = { [weak self] in self?.controls() }
      session.frameChanged = { [weak self] in self?.display() }
      session.failure = { [weak self] in self?.error($0) }
      controls()
      display()
    }
    private func controls() {
      count.stringValue =
        "\(session.choices.isEmpty ? 0 : session.index+1) / \(session.choices.count)"
      task.removeAllItems()
      task.addItems(withTitles: session.tasks.map { $0.title })
      task.selectItem(withTitle: session.selected.title)
      sizes.segmentCount = session.sizes.count
      for (i, choice) in session.sizes.enumerated() {
        sizes.setLabel(choice.size.rawValue.uppercased(), forSegment: i)
        if choice == session.selected { sizes.selectedSegment = i }
      }
      sources.isHidden = session.streaming
      stop.isHidden = !session.streaming
      enableSources(!session.choices.isEmpty)
    }
    private func enableSources(_ enabled: Bool) {
      for case let b as NSControl in sources.arrangedSubviews { b.isEnabled = enabled }
    }
    private func display() {
      canvas.preview = session.preview?.choice == session.selected ? session.preview : nil
      canvas.placeholder =
        session.choices.isEmpty
        ? "Add models to the Models folder"
        : session.streaming ? session.status : "Choose a photo, video or camera"
      canvas.needsDisplay = true
      status.stringValue = session.status
      latency.stringValue = canvas.preview.map { String(format: "%.1f ms", $0.latency) } ?? ""
    }
    @objc func changeTask() {
      if session.tasks.indices.contains(task.indexOfSelectedItem) {
        session.select(session.tasks[task.indexOfSelectedItem])
      }
    }
    @objc func changeSize() {
      if session.sizes.indices.contains(sizes.selectedSegment) {
        session.select(session.sizes[sizes.selectedSegment])
      }
    }
    @objc func back() { session.step(-1) }
    @objc func forward() { session.step(1) }
    @objc func cancelStream() { session.stop() }
    @objc func live() { session.start(nil) }
    @objc func pick(_ sender: NSPopUpButton) {
      input = sender.tag
      if sender.indexOfSelectedItem == 1 {
        var config = PHPickerConfiguration()
        config.filter = input == 2 ? .videos : .images
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        presentAsSheet(picker)
      } else {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = input == 2 ? [.movie] : [.image]
        if panel.runModal() == .OK, let url = panel.url {
          session.start(url, movie: input == 2, metal: input == 1)
        }
      }
    }
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
      dismiss(picker)
      guard let provider = results.first?.itemProvider else { return }
      enableSources(false)
      status.stringValue = "Loading from Photos…"
      session.importAsset(provider, movie: input == 2, metal: input == 1) { [weak self] in
        self?.enableSources(true)
      }
    }
    private func error(_ message: String) {
      let alert = NSAlert()
      alert.messageText = message
      alert.runModal()
    }
  }
#endif
