import Cocoa
import ServiceManagement

let app = NSApplication.shared
let prefs = UserDefaults.standard
prefs.register(defaults: ["tracking": true, "Sensitivity": 1.0, "Speed": 1.0])
func gaze(_ x: Double, _ y: Double) -> CGPoint {
  let k = prefs.double(forKey: "Sensitivity")
  let a = x * k / 470
  let b = y * k / 330
  let r = sqrt(1 + a * a + b * b)
  return CGPoint(x: moveX * a / r, y: moveY * b / r)
}
final class Hover {
  let container = CALayer()
  let stroke = CAShapeLayer()
  let clip = CAShapeLayer()
  var needsCheck = true
  var inside = false
  var enabled: Bool { stroke.path != nil }
  init() {
    guard let url = Bundle.main.url(forResource: "Hover", withExtension: "json"),
      let data = try? Data(contentsOf: url),
      let points = try? JSONDecoder().decode([[Double]].self, from: data), points.count > 2,
      points.allSatisfy({ $0.count == 2 })
    else { return }
    let path = CGMutablePath()
    path.addLines(between: points.map { CGPoint(x: $0[0], y: sceneHeight - $0[1]) })
    path.closeSubpath()
    let box = path.boundingBoxOfPath.insetBy(dx: -20, dy: -20)
    container.bounds = box
    stroke.frame = box
    var transform = CGAffineTransform(translationX: -box.minX, y: -box.minY)
    stroke.path = path.copy(using: &transform)
    stroke.fillColor = nil
    stroke.strokeColor = NSColor.white.cgColor
    stroke.lineWidth = 4
    stroke.lineJoin = .round
    stroke.lineCap = .round
    stroke.shadowColor = NSColor.white.cgColor
    stroke.shadowRadius = 4
    stroke.shadowOpacity = 0.95
    stroke.shadowOffset = .zero
    container.opacity = 0
    container.addSublayer(stroke)
    // Keep the original symbol untouched, including during the fade.
    clip.frame = box
    let outside = CGMutablePath()
    outside.addRect(stroke.bounds)
    outside.addPath(stroke.path!)
    clip.path = outside
    clip.fillRule = .evenOdd
    container.mask = clip
  }
  func layout(_ size: CGSize, _ scale: Double, _ retina: Double) {
    let b = container.bounds
    container.position = CGPoint(
      x: size.width / 2 + (b.midX - sceneWidth / 2) * scale,
      y: size.height / 2 + (b.midY - sceneHeight / 2) * scale)
    container.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
    stroke.contentsScale = max(1, scale * retina)
    clip.contentsScale = stroke.contentsScale
    needsCheck = true
  }
  func reset() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    inside = false
    needsCheck = true
    container.removeAllAnimations()
    stroke.removeAllAnimations()
    container.opacity = 0
    CATransaction.commit()
  }
  func update(_ p: CGPoint) {
    needsCheck = false
    guard let path = stroke.path else { return }
    let local = stroke.convert(p, from: container.superlayer)
    let hit = stroke.bounds.contains(local) && path.contains(local)
    guard hit != inside else { return }
    inside = hit
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    if hit {
      container.removeAllAnimations()
      stroke.removeAllAnimations()
      container.opacity = 1
      let trace = CABasicAnimation(keyPath: "strokeEnd")
      trace.fromValue = 0
      trace.toValue = 1
      trace.duration = 1.6
      trace.timingFunction = CAMediaTimingFunction(name: .linear)
      stroke.add(trace, forKey: "trace")
    } else {
      let end = stroke.presentation()?.strokeEnd ?? 1
      stroke.removeAllAnimations()
      let freeze = CABasicAnimation(keyPath: "strokeEnd")
      freeze.fromValue = end
      freeze.toValue = end
      freeze.duration = 0.32
      stroke.add(freeze, forKey: "freeze")
      let fade = CABasicAnimation(keyPath: "opacity")
      fade.fromValue = 1
      fade.toValue = 0
      fade.duration = 0.3
      container.opacity = 0
      container.add(fade, forKey: "fade")
    }
    CATransaction.commit()
  }
  func test() {
    guard let path = stroke.path else { return }
    let root = CALayer()
    root.addSublayer(container)
    let b = path.boundingBoxOfPath
    guard
      let point = (1...99).map({ CGPoint(x: b.midX, y: b.minY + b.height * Double($0) / 100) })
        .first(where: { path.contains($0) })
    else { fatalError("Empty contour") }
    for size in [
      CGSize(width: 1470, height: 956), CGSize(width: 1920, height: 1080),
      CGSize(width: 1280, height: 800),
    ] {
      let k = max(size.width / sceneWidth, size.height / sceneHeight)
      layout(size, k, 2)
      update(
        CGPoint(
          x: size.width / 2 + (container.bounds.minX + point.x - sceneWidth / 2) * k,
          y: size.height / 2 + (container.bounds.minY + point.y - sceneHeight / 2) * k))
      precondition(inside && stroke.animation(forKey: "trace")?.duration == 1.6)
      update(CGPoint(x: -100000, y: -100000))
      precondition(!inside && container.animation(forKey: "fade") != nil)
      reset()
    }
    print("Hover tests passed")
  }
}

class Controller: NSObject, NSApplicationDelegate, NSMenuDelegate {
  let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  let window = NSWindow(
    contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
  let hover = Hover()
  let eyes = CALayer()
  var timer: Timer?, last = CGPoint.zero, origin = CGPoint.zero, pos = CGPoint.zero
  var scale = 1.0, time = 0.0, blocked = Set<String>()
  let login = NSMenuItem(
    title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")
  func applicationDidFinishLaunching(_ notification: Notification) {
    status.button?.image = NSImage(systemSymbolName: "eye", accessibilityDescription: "Nightwatch")
    let menu = NSMenu()
    menu.delegate = self
    let on = menu.addItem(withTitle: "Eye Tracking", action: #selector(toggle), keyEquivalent: "")
    on.target = self
    on.state = prefs.bool(forKey: "tracking") ? .on : .off
    for key in ["Sensitivity", "Speed"] {
      menu.addItem(
        withTitle: key == "Speed" ? "Animation Speed" : key, action: nil, keyEquivalent: "")
      let slider = NSSlider(
        value: prefs.double(forKey: key), minValue: 0.4, maxValue: 2, target: self,
        action: #selector(change(_:)))
      slider.identifier = NSUserInterfaceItemIdentifier(key)
      slider.frame = NSRect(x: 16, y: 3, width: 170, height: 22)
      let row = NSMenuItem()
      row.view = NSView(frame: NSRect(x: 0, y: 0, width: 205, height: 28))
      row.view!.addSubview(slider)
      menu.addItem(row)
    }
    login.target = self
    menu.addItem(login)
    menu.addItem(.separator())
    menu.addItem(
      withTitle: "Quit Nightwatch", action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q")
    status.menu = menu
    window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
    window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
    window.ignoresMouseEvents = true
    window.hasShadow = false
    window.animationBehavior = .none
    window.isReleasedWhenClosed = false
    let root = CALayer()
    root.contents = NSImage(named: "scene")!.cgImage(forProposedRect: nil, context: nil, hints: nil)
    root.contentsGravity = .resizeAspectFill
    window.contentView!.layer = root
    window.contentView!.wantsLayer = true
    eyes.bounds = CGRect(x: 0, y: 0, width: eyeWidth, height: eyeHeight)
    for name in ["0", "1"] {
      let l = CALayer()
      l.frame = eyes.bounds
      l.contents = NSImage(named: name)!.cgImage(forProposedRect: nil, context: nil, hints: nil)
      eyes.addSublayer(l)
    }
    root.addSublayer(eyes)
    root.addSublayer(hover.container)
    NotificationCenter.default.addObserver(
      self, selector: #selector(layout), name: NSApplication.didChangeScreenParametersNotification,
      object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(refresh), name: NSWindow.didChangeOcclusionStateNotification,
      object: window)
    func observe(_ c: NotificationCenter, _ name: Notification.Name, _ key: String, _ stop: Bool) {
      _ = c.addObserver(forName: name, object: nil, queue: .main) { [self] _ in
        if stop { blocked.insert(key) } else { blocked.remove(key) }
        if blocked.isEmpty {
          layout()
        } else {
          window.orderOut(nil)
          refresh()
        }
      }
    }
    let c = NSWorkspace.shared.notificationCenter
    for (a, b, key) in [
      (NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification, "display"),
      (NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification, "sleep"),
      (
        NSWorkspace.sessionDidResignActiveNotification,
        NSWorkspace.sessionDidBecomeActiveNotification, "session"
      ),
    ] {
      observe(c, a, key, true)
      observe(c, b, key, false)
    }
    for locked in [true, false] {
      observe(
        DistributedNotificationCenter.default(),
        Notification.Name("com.apple.screenIs" + (locked ? "Locked" : "Unlocked")), "lock", locked)
    }
    layout()
  }
  @objc func layout() {
    guard let s = NSScreen.screens.first, blocked.isEmpty else { return }
    let f = s.frame
    scale = max(f.width / sceneWidth, f.height / sceneHeight)
    origin = CGPoint(x: f.width / 2 + offsetX * scale, y: f.height / 2 + offsetY * scale)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    window.setFrame(f, display: true)
    eyes.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
    hover.layout(f.size, scale, s.backingScaleFactor)
    pos = .zero
    eyes.position = origin
    CATransaction.commit()
    window.orderFrontRegardless()
    refresh()
  }
  @objc func refresh() {
    timer?.invalidate()
    timer = nil
    guard blocked.isEmpty, window.occlusionState.contains(.visible),
      hover.enabled || prefs.bool(forKey: "tracking")
    else {
      hover.reset()
      return
    }
    schedule(0.08)
  }
  func schedule(_ dt: Double) {
    timer?.invalidate()
    timer = Timer.scheduledTimer(withTimeInterval: dt, repeats: true) { [weak self] _ in
      self?.tick()
    }
    timer?.tolerance = dt * 0.15
  }
  func tick() {
    let p = NSEvent.mouseLocation
    if p != last || hover.needsCheck { hover.update(window.convertPoint(fromScreen: p)) }
    guard prefs.bool(forKey: "tracking") else {
      last = p
      return
    }
    let t = ProcessInfo.processInfo.systemUptime
    if p != last {
      last = p
      time = t
    }
    let idle = t - time > 2.5
    let goal =
      idle
      ? CGPoint.zero : gaze(p.x - window.frame.minX - origin.x, p.y - window.frame.minY - origin.y)
    let k = 1 - exp(-timer!.timeInterval * prefs.double(forKey: "Speed") / (idle ? 0.24 : 0.09))
    let done = hypot(goal.x - pos.x, goal.y - pos.y) < 0.04
    if !done || pos != goal {
      pos = done ? goal : CGPoint(x: pos.x + (goal.x - pos.x) * k, y: pos.y + (goal.y - pos.y) * k)
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      eyes.position = CGPoint(x: origin.x + scale * pos.x, y: origin.y + scale * pos.y)
      CATransaction.commit()
    }
    let dt = done ? 0.08 : 1.0 / 60
    if abs(timer!.timeInterval - dt) > 0.001 { schedule(dt) }
  }
  @objc func toggle(_ item: NSMenuItem) {
    item.state = item.state == .on ? .off : .on
    prefs.set(item.state == .on, forKey: "tracking")
    layout()
  }
  @objc func change(_ slider: NSSlider) {
    prefs.set(slider.doubleValue, forKey: slider.identifier!.rawValue)
  }
  func menuWillOpen(_ menu: NSMenu) {
    login.state = SMAppService.mainApp.status == .enabled ? .on : .off
  }
  @objc func toggleLogin() {
    do {
      let service = SMAppService.mainApp
      if service.status == .enabled {
        try service.unregister()
      } else if service.status == .requiresApproval {
        SMAppService.openSystemSettingsLoginItems()
      } else {
        try service.register()
      }
    } catch { NSAlert(error: error).runModal() }
  }
}
if CommandLine.arguments.contains("--test") {
  for x in [-900.0, 0, 900] {
    for y in [-700.0, 0, 700] {
      let p = gaze(x, y)
      precondition(abs(p.x) < moveX && abs(p.y) < moveY && p.x * x >= 0 && p.y * y >= 0)
      print(p)
    }
  }
  Hover().test()
  exit(0)
}
let controller = Controller()
app.delegate = controller
app.run()
