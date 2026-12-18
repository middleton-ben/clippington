// Clippington: a menu bar screenshot tool.
// Hover highlights the page (a browser's web content) or the window under the cursor.
// Hold Space to highlight individual UI elements; scroll or use ↑/↓ to widen or narrow.
// Press Option to switch to drawing your own area, and again to switch back.
// Hold Shift to add 16pt of padding in the surrounding background colour.
// Click to capture. Every capture gets a rounded corner, a hairline border and a soft shadow,
// and is saved to the Desktop, Downloads, both or neither, and copied to the clipboard.

import Cocoa
import Carbon.HIToolbox
import ScreenCaptureKit
import ApplicationServices
import UniformTypeIdentifiers
import ServiceManagement

// MARK: - Style

enum Style {
    static let cornerRadius: CGFloat = 12      // points
    static let borderWidth: CGFloat = 1        // points
    static let borderAlpha: CGFloat = 0.10
    static let padding: CGFloat = 24           // transparent margin that holds the shadow
    static let shiftPadding: CGFloat = 16      // background-coloured padding added while Shift is held
    // (y offset, blur, alpha) in points: a tight contact shadow plus a soft ambient one
    static let shadows: [(CGFloat, CGFloat, CGFloat)] = [(1, 3, 0.08), (6, 18, 0.10)]
}

// MARK: - Coordinates
// AX and CGWindowList use a top-left origin on the primary display; AppKit uses bottom-left.

func primaryHeight() -> CGFloat { NSScreen.screens.first?.frame.height ?? 0 }
func cgToNS(_ r: CGRect) -> NSRect { NSRect(x: r.minX, y: primaryHeight() - r.maxY, width: r.width, height: r.height) }
func nsToCG(_ p: NSPoint) -> CGPoint { CGPoint(x: p.x, y: primaryHeight() - p.y) }

// MARK: - Accessibility helpers

func axAttr(_ el: AXUIElement, _ name: String) -> CFTypeRef? {
    var v: CFTypeRef?
    return AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success ? v : nil
}
func axRole(_ el: AXUIElement) -> String? { axAttr(el, kAXRoleAttribute) as? String }
func axParent(_ el: AXUIElement) -> AXUIElement? {
    guard let v = axAttr(el, kAXParentAttribute), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
    return (v as! AXUIElement)
}
func axFrame(_ el: AXUIElement) -> CGRect? {
    guard let p = axAttr(el, kAXPositionAttribute), let s = axAttr(el, kAXSizeAttribute) else { return nil }
    var pt = CGPoint.zero, sz = CGSize.zero
    guard AXValueGetValue(p as! AXValue, .cgPoint, &pt), AXValueGetValue(s as! AXValue, .cgSize, &sz) else { return nil }
    return CGRect(origin: pt, size: sz)
}

struct WindowInfo { let id: CGWindowID; let pid: pid_t; let bounds: CGRect }

func windowUnder(_ p: CGPoint) -> WindowInfo? {
    guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
    let me = getpid()
    for w in list {
        guard (w[kCGWindowLayer as String] as? Int) == 0,
              let pid = w[kCGWindowOwnerPID as String] as? pid_t, pid != me,
              let bd = w[kCGWindowBounds as String],
              let r = CGRect(dictionaryRepresentation: bd as! CFDictionary),
              let num = w[kCGWindowNumber as String] as? CGWindowID else { continue }
        if (w[kCGWindowAlpha as String] as? Double ?? 1) < 0.05 { continue }
        if r.contains(p) { return WindowInfo(id: num, pid: pid, bounds: r) }
    }
    return nil
}

// MARK: - Target resolution

struct Target {
    enum Kind { case window, region }
    let kind: Kind
    let rect: CGRect          // global, top-left origin, points
    let windowID: CGWindowID
    let label: String
    var isElement = false     // a Space-mode element (not the page or a whole window)
}

final class Resolver {
    private var primed = Set<pid_t>()
    private var chain: [(CGRect, String)] = []
    private(set) var depth = 0

    private func app(_ pid: pid_t) -> AXUIElement {
        let a = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(a, 0.25)
        if !primed.contains(pid) {
            // Chrome and Electron only build their accessibility tree when asked.
            AXUIElementSetAttributeValue(a, "AXManualAccessibility" as CFString, kCFBooleanTrue)
            primed.insert(pid)
        }
        return a
    }

    private func element(at p: CGPoint, in w: WindowInfo) -> AXUIElement? {
        var el: AXUIElement?
        // Hit-test inside the owning app only, so our overlay never gets in the way.
        guard AXUIElementCopyElementAtPosition(app(w.pid), Float(p.x), Float(p.y), &el) == .success else { return nil }
        return el
    }

    /// Default mode: the outermost web area under the cursor (the page), else the window.
    func pageTarget(at p: CGPoint) -> Target? {
        guard let w = windowUnder(p) else { return nil }
        var page: CGRect?
        var cur = element(at: p, in: w)
        var n = 0
        while let c = cur, n < 80 {
            let role = axRole(c)
            if role == "AXWindow" || role == "AXApplication" { break }
            if role == "AXWebArea", let f = axFrame(c), f.width > 40, f.height > 40 { page = f }
            cur = axParent(c); n += 1
        }
        if let f = page?.intersection(w.bounds), !f.isEmpty {
            return Target(kind: .region, rect: f.integral, windowID: w.id, label: "Page")
        }
        return Target(kind: .window, rect: w.bounds, windowID: w.id, label: "Window")
    }

    /// Space mode: the element under the cursor, widened `depth` steps up its ancestors.
    func elementTarget(at p: CGPoint) -> Target? {
        guard let w = windowUnder(p) else { return nil }
        var rects: [(CGRect, String)] = []
        var cur = element(at: p, in: w)
        var n = 0
        while let c = cur, n < 80 {
            let role = axRole(c) ?? "AXUnknown"
            if role == "AXWindow" || role == "AXApplication" { break }
            if let f0 = axFrame(c) {
                let f = f0.intersection(w.bounds).integral
                if f.width >= 4, f.height >= 4, f.contains(p) || f0.contains(p),
                   rects.last.map({ !$0.0.equalTo(f) }) ?? true {
                    rects.append((f, role.hasPrefix("AX") ? String(role.dropFirst(2)) : role))
                }
            }
            cur = axParent(c); n += 1
        }
        if rects.last.map({ !$0.0.equalTo(w.bounds) }) ?? true { rects.append((w.bounds, "Window")) }
        if chain.first.map({ !$0.0.equalTo(rects[0].0) }) ?? true { depth = 0 }
        chain = rects
        depth = min(max(depth, 0), chain.count - 1)
        let (r, label) = chain[depth]
        let isWindow = depth == chain.count - 1
        return Target(kind: isWindow ? .window : .region, rect: r, windowID: w.id, label: label, isElement: !isWindow)
    }

    func widen(_ step: Int) { depth = min(max(depth + step, 0), max(chain.count - 1, 0)) }
    func resetDepth() { depth = 0; chain = [] }
}

// MARK: - Overlay

final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

final class OverlayView: NSView {
    var highlight: NSRect?
    var label = ""
    var elementMode = false
    var drawMode = false
    var padding: CGFloat = 0
    weak var controller: Capturer?
    private var scrollAccum: CGFloat = 0

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

    override func draw(_ dirty: NSRect) {
        NSColor.clear.setFill(); bounds.fill()
        let outer = highlight?.insetBy(dx: -padding, dy: -padding)
        let dim = NSBezierPath(rect: bounds)
        if let o = outer { dim.append(NSBezierPath(rect: o)); dim.windingRule = .evenOdd }
        NSColor.black.withAlphaComponent(0.22).setFill(); dim.fill()

        if let h = highlight, let o = outer {
            let accent = NSColor(srgbRed: 0xF2 / 255, green: 0x54 / 255, blue: 0x1B / 255, alpha: 1)       // ember
            // White text on ember is hard to read at label size, so the label sits on the deeper ember.
            let labelBackground = NSColor(srgbRed: 0xC2 / 255, green: 0x41 / 255, blue: 0x0C / 255, alpha: 1)
            accent.withAlphaComponent(0.08).setFill(); o.fill()
            let border = NSBezierPath(rect: o.insetBy(dx: 1, dy: 1)); border.lineWidth = 2
            accent.setStroke(); border.stroke()
            if padding > 0 {
                // The thing itself, dashed, inside the padded area.
                let inner = NSBezierPath(rect: h.insetBy(dx: 0.5, dy: 0.5)); inner.lineWidth = 1
                inner.setLineDash([4, 3], count: 2, phase: 0)
                accent.withAlphaComponent(0.8).setStroke(); inner.stroke()
            }

            let extra = padding > 0 ? "  + \(Int(padding)) padding" : ""
            // While drawing, letting go captures, so the label only needs the size.
            let prompt = drawMode ? "" : "  ·  Click or ⌘ to capture"
            let text = "\(label)\(extra)  \(Int(o.width)) × \(Int(o.height))\(prompt)"
            pill(text, at: NSPoint(x: o.minX, y: min(o.maxY + 6, bounds.maxY - 26)), bg: labelBackground)
        }
        let hint = drawMode
            ? "Drag to capture an area · ⇧ adds padding"
            : elementMode
            ? "Release Space for page · Scroll or ↑↓ to widen/narrow · ⇧ adds padding"
            : "Hold Space for elements · ⇧ adds padding"
        drawHintBar(hint)
    }

    // Two pills on one row at the bottom: the capture modes as a segmented switch, then what the keys do.
    // Clicking a segment switches to that mode, as ⌥ does.
    private let modeTitles = ["Auto-select", "Draw area"]
    private var segmentRects: [NSRect] = []
    private func drawHintBar(_ hint: String) {
        let dim: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor.white.withAlphaComponent(0.6)]
        let hintText = NSAttributedString(string: hint, attributes: attrs)
        // The mode you're not in shows ⌥ beside its name, as the key that switches to it.
        let labels = modeTitles.enumerated().map { i, title -> NSAttributedString in
            let l = NSMutableAttributedString(string: title, attributes: attrs)
            if (i == 1) != drawMode { l.append(NSAttributedString(string: "  ⌥", attributes: dim)) }
            return l
        }
        let widths = labels.map { $0.size().width + 24 }
        let height: CGFloat = 28, gap: CGFloat = 8
        let switchWidth = 4 + widths.reduce(0, +)
        let hintWidth = hintText.size().width + 24
        let left = max(4, bounds.midX - (switchWidth + gap + hintWidth) / 2)
        let switchBox = NSRect(x: left, y: 28, width: switchWidth, height: height)
        let hintBox = NSRect(x: switchBox.maxX + gap, y: 28, width: hintWidth, height: height)
        NSColor.black.withAlphaComponent(0.75).setFill()
        NSBezierPath(roundedRect: switchBox, xRadius: 8, yRadius: 8).fill()
        NSBezierPath(roundedRect: hintBox, xRadius: 8, yRadius: 8).fill()
        let active = NSColor(srgbRed: 0xC2 / 255, green: 0x41 / 255, blue: 0x0C / 255, alpha: 1)   // the label pill's deep ember
        var x = switchBox.minX + 2
        segmentRects = []
        for (i, label) in labels.enumerated() {
            let r = NSRect(x: x, y: switchBox.minY + 2, width: widths[i], height: height - 4)
            segmentRects.append(r)
            if (i == 1) == drawMode { active.setFill(); NSBezierPath(roundedRect: r, xRadius: 6, yRadius: 6).fill() }
            let t = label.size()
            label.draw(at: NSPoint(x: r.midX - t.width / 2, y: r.midY - t.height / 2))
            x += widths[i]
        }
        hintText.draw(at: NSPoint(x: hintBox.minX + 12, y: hintBox.midY - hintText.size().height / 2))
    }

    private var attrs: [NSAttributedString.Key: Any] {
        [.font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor.white]
    }
    private func pillSize(_ s: String) -> NSSize {
        let t = (s as NSString).size(withAttributes: attrs); return NSSize(width: t.width + 16, height: t.height + 8)
    }
    private func pill(_ s: String, at origin: NSPoint, bg: NSColor) {
        let size = pillSize(s)
        let r = NSRect(origin: NSPoint(x: max(4, min(origin.x, bounds.maxX - size.width - 4)), y: origin.y), size: size)
        bg.setFill(); NSBezierPath(roundedRect: r, xRadius: 6, yRadius: 6).fill()
        (s as NSString).draw(at: NSPoint(x: r.minX + 8, y: r.minY + 4), withAttributes: attrs)
    }

    override func mouseDown(with event: NSEvent) {
        guard let c = controller else { return }
        let p = convert(event.locationInWindow, from: nil)
        if let i = segmentRects.firstIndex(where: { $0.contains(p) }) { c.setDrawing(i == 1); return }
        c.isDrawing ? c.beginDraw() : c.captureCurrent()
    }
    override func mouseDragged(with event: NSEvent) { controller?.updateDraw() }
    override func mouseUp(with event: NSEvent) { controller?.endDraw() }
    override func rightMouseDown(with event: NSEvent) { controller?.cancel() }
    override func scrollWheel(with event: NSEvent) {
        guard elementMode else { return }
        scrollAccum += event.scrollingDeltaY
        let threshold: CGFloat = event.hasPreciseScrollingDeltas ? 18 : 1
        while abs(scrollAccum) >= threshold {
            controller?.widen(scrollAccum > 0 ? 1 : -1)
            scrollAccum -= scrollAccum > 0 ? threshold : -threshold
        }
    }
}

// MARK: - Key handling while the overlay is up (swallows Space/Esc/arrows so the app below never sees them)

private let keyTapCallback: CGEventTapCallBack = { _, type, event, _ in
    let c = Capturer.shared
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let t = c.keyTap { CGEvent.tapEnable(tap: t, enable: true) }
        return Unmanaged.passUnretained(event)
    }
    guard c.isActive else { return Unmanaged.passUnretained(event) }
    let code = Int(event.getIntegerValueField(.keyboardEventKeycode))
    if type == .flagsChanged {
        // Holding either Shift adds padding, and pressing either ⌘ captures. The event still passes through.
        if code == kVK_Shift || code == kVK_RightShift { c.setPadded(event.flags.contains(.maskShift)) }
        if code == kVK_Command || code == kVK_RightCommand { c.setCommand(event.flags.contains(.maskCommand)) }
        if code == kVK_Option || code == kVK_RightOption { c.setOption(event.flags.contains(.maskAlternate)) }
        return Unmanaged.passUnretained(event)
    }
    let down = type == .keyDown
    switch code {
    case kVK_Space: c.setElementMode(down); return nil
    case kVK_Escape: if down { c.cancel() }; return nil
    case kVK_UpArrow: if down { c.widen(1) }; return nil
    case kVK_DownArrow: if down { c.widen(-1) }; return nil
    case kVK_Return: if down { c.captureCurrent() }; return nil
    default: return Unmanaged.passUnretained(event)
    }
}

// MARK: - Capturer

final class Capturer {
    static let shared = Capturer()
    private let resolver = Resolver()
    private var panels: [OverlayPanel] = []
    private var timer: Timer?
    fileprivate var keyTap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    private(set) var isActive = false
    private var elementMode = false
    private var padded = false
    private var commandDown = false
    private var optionDown = false
    /// Draw mode: the user drags out their own area instead of picking the page or an element.
    private(set) var isDrawing = false
    private var drawStart: CGPoint?
    private var drawnRect: CGRect?
    private var current: Target?
    private var lastPoint = CGPoint(x: -1, y: -1)

    func toggle() { isActive ? cancel() : start() }

    func start() {
        guard Permissions.ensure() else { return }
        isActive = true
        elementMode = false
        padded = NSEvent.modifierFlags.contains(.shift)
        // ⌘ is usually still held from the shortcut (⌘⇧2 unless changed) when the overlay opens. Only a fresh press captures.
        commandDown = NSEvent.modifierFlags.contains(.command)
        optionDown = NSEvent.modifierFlags.contains(.option)
        isDrawing = UserDefaults.standard.string(forKey: "startMode") == "draw"
        drawStart = nil; drawnRect = nil
        resolver.resetDepth()
        for screen in NSScreen.screens {
            let p = OverlayPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.level = .screenSaver
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = false
            p.hidesOnDeactivate = false
            p.isReleasedWhenClosed = false
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            let v = OverlayView(frame: NSRect(origin: .zero, size: screen.frame.size))
            v.controller = self
            p.contentView = v
            p.setFrame(screen.frame, display: false)
            p.orderFrontRegardless()
            panels.append(p)
        }
        if let main = panels.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? panels.first {
            main.makeKey()
        }
        installKeyTap()
        lastPoint = CGPoint(x: -1, y: -1)
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tick() }
        tick()
    }

    func cancel() {
        guard isActive else { return }
        isActive = false
        timer?.invalidate(); timer = nil
        if let t = keyTap { CGEvent.tapEnable(tap: t, enable: false) }
        if let s = tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), s, .commonModes) }
        keyTap = nil; tapSource = nil
        panels.forEach { $0.orderOut(nil) }
        panels.removeAll()
    }

    private func installKeyTap() {
        let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue) | (1 << CGEventType.flagsChanged.rawValue)
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: CGEventMask(mask), callback: keyTapCallback, userInfo: nil) else { return }
        keyTap = tap
        tapSource = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), tapSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private func tick() {
        let p = nsToCG(NSEvent.mouseLocation)
        if p != lastPoint { lastPoint = p; refresh() }
    }

    private func refresh() {
        if isDrawing {
            current = drawnRect.map { Target(kind: .region, rect: $0, windowID: 0, label: "Area", isElement: true) }
        } else {
            current = elementMode ? resolver.elementTarget(at: lastPoint) : resolver.pageTarget(at: lastPoint)
        }
        let global = current.map { cgToNS($0.rect) }
        for p in panels {
            guard let v = p.contentView as? OverlayView else { continue }
            v.elementMode = elementMode
            v.drawMode = isDrawing
            v.padding = padded ? Style.shiftPadding : 0
            v.label = current?.label ?? ""
            v.highlight = global.map { NSRect(x: $0.minX - p.frame.minX, y: $0.minY - p.frame.minY, width: $0.width, height: $0.height) }
            v.needsDisplay = true
        }
    }

    func setElementMode(_ on: Bool) {
        guard on != elementMode, !isDrawing else { return }
        elementMode = on
        resolver.resetDepth()
        refresh()
    }

    func setPadded(_ on: Bool) {
        guard on != padded else { return }
        padded = on
        refresh()
    }

    /// Pressing ⌘ captures, the same as a click.
    func setCommand(_ down: Bool) {
        let pressed = down && !commandDown
        commandDown = down
        if pressed { captureCurrent() }
    }

    /// Pressing ⌥ switches between picking things and drawing an area.
    func setOption(_ down: Bool) {
        let pressed = down && !optionDown
        optionDown = down
        if pressed { setDrawing(!isDrawing) }
    }

    func setDrawing(_ on: Bool) {
        guard on != isDrawing, drawStart == nil else { return }
        isDrawing = on
        elementMode = false
        drawnRect = nil
        resolver.resetDepth()
        refresh()
    }

    func beginDraw() {
        drawStart = nsToCG(NSEvent.mouseLocation)
        drawnRect = nil
        refresh()
    }

    func updateDraw() {
        guard let a = drawStart else { return }
        let b = nsToCG(NSEvent.mouseLocation)
        var r = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y)).integral
        // An area stays on the display where the drag started, since each capture reads one display.
        let start = NSPoint(x: a.x, y: primaryHeight() - a.y)
        if let screen = NSScreen.screens.first(where: { NSMouseInRect(start, $0.frame, false) }) {
            let f = screen.frame
            r = r.intersection(CGRect(x: f.minX, y: primaryHeight() - f.maxY, width: f.width, height: f.height))
        }
        drawnRect = r
        refresh()
    }

    /// Letting go captures the area. A click without a drag starts again rather than capturing a sliver.
    func endDraw() {
        guard drawStart != nil else { return }
        updateDraw()
        drawStart = nil
        if let r = drawnRect, r.width >= 4, r.height >= 4 { captureCurrent() } else { drawnRect = nil; refresh() }
    }

    func widen(_ step: Int) {
        guard elementMode else { return }
        resolver.widen(step)
        refresh()
    }

    func captureCurrent() {
        guard isActive else { return }
        refresh()
        // In draw mode, ⌘ or Return before anything is drawn does nothing, rather than closing the overlay.
        if isDrawing && current == nil { return }
        guard let t = current else { cancel(); return }
        let pad = padded
        cancel()
        Task { await Self.capture(t, padded: pad) }
    }

    private static func scale(for rect: CGRect) -> CGFloat {
        let center = cgToNS(rect)
        let mid = NSPoint(x: center.midX, y: center.midY)
        return (NSScreen.screens.first { $0.frame.contains(mid) } ?? NSScreen.main)?.backingScaleFactor ?? 2
    }

    static func capture(_ t: Target, padded: Bool) async {
        do {
            // Give the overlay a frame to disappear.
            try await Task.sleep(nanoseconds: 60_000_000)
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            let s = scale(for: t.rect)
            let cfg = SCStreamConfiguration()
            cfg.showsCursor = false
            cfg.captureResolution = .best
            var image: CGImage

            if t.kind == .window, let win = content.windows.first(where: { $0.windowID == t.windowID }) {
                cfg.ignoreShadowsSingleWindow = true
                cfg.width = Int((win.frame.width * s).rounded())
                cfg.height = Int((win.frame.height * s).rounded())
                image = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: win), configuration: cfg)
                if padded, let bg = Padder.innerEdgeColor(image) {
                    image = Padder.pad(image, by: Int((Style.shiftPadding * s).rounded()), color: bg)
                }
            } else {
                let mid = CGPoint(x: t.rect.midX, y: t.rect.midY)
                guard let d = content.displays.first(where: { $0.frame.contains(mid) }) ?? content.displays.first else { return }
                let r = t.rect.intersection(d.frame)
                let mine = content.applications.filter { $0.processID == getpid() }
                let filter = SCContentFilter(display: d, excludingApplications: mine, exceptingWindows: [])
                // With padding, grab a slightly larger area so there's background around the element to sample.
                let grab = padded ? r.insetBy(dx: -Style.shiftPadding, dy: -Style.shiftPadding).intersection(d.frame) : r
                cfg.sourceRect = grab.offsetBy(dx: -d.frame.minX, dy: -d.frame.minY)
                cfg.width = Int((grab.width * s).rounded())
                cfg.height = Int((grab.height * s).rounded())
                let big = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
                // Where the element sits inside the grab, in pixels (top-left origin).
                let inner = CGRect(x: ((r.minX - grab.minX) * s).rounded(), y: ((r.minY - grab.minY) * s).rounded(),
                                   width: (r.width * s).rounded(), height: (r.height * s).rounded())
                    .intersection(CGRect(x: 0, y: 0, width: big.width, height: big.height))
                image = big.cropping(to: inner) ?? big
                if padded {
                    // An element sits on the page, so use the colour around it. A page or window has
                    // nothing useful around it (browser chrome, desktop), so extend its own edge colour.
                    let bg = (t.isElement ? Padder.ringColor(big, excluding: inner) : nil) ?? Padder.innerEdgeColor(image)
                    if let bg { image = Padder.pad(image, by: Int((Style.shiftPadding * s).rounded()), color: bg) }
                }
            }

            let styled = Styler.style(image, scale: s)
            let url = try Saver.save(styled, scale: s)
            await MainActor.run { Feedback.captured(url) }
        } catch {
            await MainActor.run {
                let a = NSAlert(); a.messageText = "Couldn't take the screenshot"; a.informativeText = error.localizedDescription; a.runModal()
            }
        }
    }
}

// MARK: - Padding

enum Padder {
    /// Pixels as RGBA, row 0 at the top.
    private static func pixels(_ img: CGImage) -> [UInt8]? {
        let w = img.width, h = img.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let ok = px.withUnsafeMutableBytes { buf -> Bool in
            guard let c = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return ok ? px : nil
    }

    /// The most common opaque colour across the given pixel rects (colours within a few levels count as one).
    private static func dominant(_ img: CGImage, in rects: [CGRect]) -> CGColor? {
        guard let px = pixels(img) else { return nil }
        let w = img.width
        let bounds = CGRect(x: 0, y: 0, width: img.width, height: img.height)
        var buckets: [Int: (n: Int, r: Int, g: Int, b: Int)] = [:]
        for rect in rects {
            let r = rect.intersection(bounds).integral
            guard !r.isEmpty else { continue }
            for y in Int(r.minY)..<Int(r.maxY) {
                for x in Int(r.minX)..<Int(r.maxX) {
                    let i = (y * w + x) * 4
                    guard px[i + 3] >= 250 else { continue }
                    let (cr, cg, cb) = (Int(px[i]), Int(px[i + 1]), Int(px[i + 2]))
                    let key = (cr >> 3) << 10 | (cg >> 3) << 5 | (cb >> 3)
                    let e = buckets[key] ?? (0, 0, 0, 0)
                    buckets[key] = (e.n + 1, e.r + cr, e.g + cg, e.b + cb)
                }
            }
        }
        guard let top = buckets.values.max(by: { $0.n < $1.n }) else { return nil }
        let n = CGFloat(top.n) * 255
        return CGColor(srgbRed: CGFloat(top.r) / n, green: CGFloat(top.g) / n, blue: CGFloat(top.b) / n, alpha: 1)
    }

    /// The background around an element: the band of `img` outside `inner`.
    static func ringColor(_ img: CGImage, excluding inner: CGRect) -> CGColor? {
        let W = CGFloat(img.width), H = CGFloat(img.height)
        let rects = [CGRect(x: 0, y: 0, width: W, height: inner.minY),
                     CGRect(x: 0, y: inner.maxY, width: W, height: H - inner.maxY),
                     CGRect(x: 0, y: inner.minY, width: inner.minX, height: inner.height),
                     CGRect(x: inner.maxX, y: inner.minY, width: W - inner.maxX, height: inner.height)]
        return dominant(img, in: rects.filter { $0.width > 0 && $0.height > 0 })
    }

    /// The colour along the image's own edges (a few pixels in), for extending a page or window outward.
    static func innerEdgeColor(_ img: CGImage) -> CGColor? {
        let W = CGFloat(img.width), H = CGFloat(img.height), b: CGFloat = 4
        return dominant(img, in: [CGRect(x: 0, y: 0, width: W, height: b), CGRect(x: 0, y: H - b, width: W, height: b),
                                  CGRect(x: 0, y: b, width: b, height: H - 2 * b), CGRect(x: W - b, y: b, width: b, height: H - 2 * b)])
    }

    static func pad(_ img: CGImage, by p: Int, color: CGColor) -> CGImage {
        let w = img.width + 2 * p, h = img.height + 2 * p
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return img }
        ctx.setFillColor(color)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.draw(img, in: CGRect(x: p, y: p, width: img.width, height: img.height))
        return ctx.makeImage() ?? img
    }
}

// MARK: - Styling

enum Styler {
    static func style(_ img: CGImage, scale s: CGFloat) -> CGImage {
        let w = CGFloat(img.width), h = CGFloat(img.height)
        let pad = (Style.padding * s).rounded()
        // An element or window that is already rounded more than the default keeps its own
        // corner, so the clip and border follow its edge instead of leaving a sliver of background.
        // The clip runs slightly wider than the detected curve: macOS windows use continuous
        // corners that meet the straight edges later than a circle does.
        let radii = cornerRadii(img).map { max(Style.cornerRadius * s, $0 > 0 ? ($0 * 1.12 + 2 * s).rounded() : 0) }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(data: nil, width: Int(w + 2 * pad), height: Int(h + 2 * pad), bitsPerComponent: 8, bytesPerRow: 0,
                            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.interpolationQuality = .high
        let rect = CGRect(x: pad, y: pad, width: w, height: h)
        let path = roundedPath(rect, radii)

        for (dy, blur, alpha) in Style.shadows {
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -dy * s), blur: blur * s, color: CGColor(gray: 0, alpha: alpha))
            ctx.addPath(path); ctx.setFillColor(CGColor(gray: 1, alpha: 1)); ctx.fillPath()
            ctx.restoreGState()
        }

        ctx.saveGState()
        ctx.addPath(path); ctx.clip()
        ctx.draw(img, in: rect)
        ctx.restoreGState()

        let bw = Style.borderWidth * s
        let inner = rect.insetBy(dx: bw / 2, dy: bw / 2)
        ctx.addPath(roundedPath(inner, radii.map { max($0 - bw / 2, 0) }))
        ctx.setStrokeColor(CGColor(gray: 0, alpha: Style.borderAlpha))
        ctx.setLineWidth(bw)
        ctx.strokePath()
        return ctx.makeImage()!
    }

    /// A rectangle with its own radius per corner, given as [top-left, top-right, bottom-right, bottom-left]
    /// in image terms (the context's y axis points up).
    static func roundedPath(_ r: CGRect, _ radii: [CGFloat]) -> CGPath {
        let lim = min(r.width, r.height) / 2
        let (tl, tr, br, bl) = (min(radii[0], lim), min(radii[1], lim), min(radii[2], lim), min(radii[3], lim))
        let p = CGMutablePath()
        p.move(to: CGPoint(x: r.minX + tl, y: r.maxY))
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.maxX, y: r.minY), radius: tr)
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.minX, y: r.minY), radius: br)
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.minX, y: r.maxY), radius: bl)
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.maxX, y: r.maxY), radius: tl)
        p.closeSubpath()
        return p
    }

    typealias RGBA = (Int, Int, Int, Int)

    /// Estimates how rounded each corner of the captured thing already is, in pixels
    /// ([top-left, top-right, bottom-right, bottom-left]; 0 where it isn't visibly rounded).
    /// Works for transparent window corners and for a card's corner showing the page behind it.
    static func cornerRadii(_ img: CGImage) -> [CGFloat] {
        let w = img.width, h = img.height
        let n = min(w / 2, h / 2, 240)
        guard n > 8 else { return [0, 0, 0, 0] }
        // Crop each corner, then flip coordinates so (0, 0) is always the outermost pixel.
        let corners = [(0, 0, false, false), (w - n, 0, true, false), (w - n, h - n, true, true), (0, h - n, false, true)]
        return corners.map { ox, oy, fx, fy in
            guard let crop = img.cropping(to: CGRect(x: ox, y: oy, width: n, height: n)) else { return 0 }
            var px = [UInt8](repeating: 0, count: n * n * 4)
            let ok = px.withUnsafeMutableBytes { buf -> Bool in
                guard let c = CGContext(data: buf.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
                c.draw(crop, in: CGRect(x: 0, y: 0, width: n, height: n))   // memory row 0 = top row
                return true
            }
            guard ok else { return 0 }
            let at: (Int, Int) -> RGBA = { x, y in
                let i = ((fy ? n - 1 - y : y) * n + (fx ? n - 1 - x : x)) * 4
                return (Int(px[i]), Int(px[i + 1]), Int(px[i + 2]), Int(px[i + 3]))
            }
            return detectRadius(at, n)
        }
    }

    private static func detectRadius(_ at: (Int, Int) -> RGBA, _ n: Int) -> CGFloat {
        let c0 = at(0, 0)
        func differs(_ a: RGBA) -> Bool { abs(a.0 - c0.0) + abs(a.1 - c0.1) + abs(a.2 - c0.2) + abs(a.3 - c0.3) > 30 }
        // Walking in along the diagonal, a circular corner of radius r is reached at r·(1 − 1/√2).
        guard let d = (0..<n).first(where: { differs(at($0, $0)) }), d >= 2 else { return 0 }
        let r = Int((Double(d) / (1 - 1 / 2.0.squareRoot())).rounded())
        guard r + 2 < n else { return 0 }
        // Only trust it if it looks like a corner: the top and left edges are still background
        // close to the corner and have become the element's edge past r.
        guard differs(at(r + 2, 0)), differs(at(0, r + 2)), !differs(at(r / 3, 0)), !differs(at(0, r / 3)) else { return 0 }
        return CGFloat(r)
    }
}

// MARK: - Saving

enum Saver {
    // Desktop and Downloads each have their own switch. Before they did, one setting chose between the
    // two, so its value decides where a screenshot goes until either switch is first changed.
    static var toDesktop: Bool { UserDefaults.standard.object(forKey: "saveToDesktop") as? Bool ?? (UserDefaults.standard.string(forKey: "saveLocation") != "downloads") }
    static var toDownloads: Bool { UserDefaults.standard.object(forKey: "saveToDownloads") as? Bool ?? (UserDefaults.standard.string(forKey: "saveLocation") == "downloads") }
    static var keepsFile: Bool { toDesktop || toDownloads }
    /// With both folders off, the image only goes on the clipboard, so the clipboard can't be switched off too.
    static var copies: Bool { !keepsFile || (UserDefaults.standard.object(forKey: "copyToClipboard") as? Bool ?? true) }

    /// The folders a new screenshot is saved to. With both switched off, the file still goes in a private
    /// temporary folder, because the corner thumbnail needs a file to open, drag out, mark up or share.
    /// Dragging the thumbnail into a folder is how to keep one after all.
    static var directories: [URL] {
        let fm = FileManager.default
        var dirs: [URL] = []
        if toDesktop { dirs.append(fm.urls(for: .desktopDirectory, in: .userDomainMask)[0]) }
        if toDownloads { dirs.append(fm.urls(for: .downloadsDirectory, in: .userDomainMask)[0]) }
        if !dirs.isEmpty { return dirs }
        let tmp = fm.temporaryDirectory.appendingPathComponent("Clippington", isDirectory: true)
        try? fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        // Clear out unsaved screenshots older than a day. Newer ones may still be on screen as a thumbnail.
        let old = Date().addingTimeInterval(-86400)
        for f in (try? fm.contentsOfDirectory(at: tmp, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] {
            if let d = try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, d < old { try? fm.removeItem(at: f) }
        }
        return [tmp]
    }

    /// A screenshot saved to both folders is shown, opened and edited through its Desktop copy. This maps
    /// that copy to its Downloads twin, so deleting or marking up one does the same to the other.
    private static var twins: [URL: [URL]] = [:]
    static func copies(of url: URL) -> [URL] { [url] + (twins[url.standardizedFileURL] ?? []) }
    /// Copies an edited file over its twins, after Markup writes its changes back.
    static func syncTwins(of url: URL) {
        for twin in twins[url.standardizedFileURL] ?? [] {
            try? FileManager.default.removeItem(at: twin)
            try? FileManager.default.copyItem(at: url, to: twin)
        }
    }

    static func save(_ img: CGImage, scale: CGFloat) throws -> URL {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let base = "Screenshot \(f.string(from: Date()))"
        // One name for every folder, so the Desktop and Downloads copies match.
        let dirs = directories
        var name = "\(base).png", i = 2
        while dirs.contains(where: { FileManager.default.fileExists(atPath: $0.appendingPathComponent(name).path) }) {
            name = "\(base) \(i).png"; i += 1
        }
        let urls = dirs.map { $0.appendingPathComponent(name) }
        let url = urls[0]
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw NSError(domain: "Clippington", code: 1, userInfo: [NSLocalizedDescriptionKey: "Couldn't encode PNG"])
        }
        // DPI metadata so a 2x capture opens at its on-screen size in Preview, Figma, Keynote, etc.
        let props = [kCGImagePropertyDPIWidth: 72 * scale, kCGImagePropertyDPIHeight: 72 * scale] as CFDictionary
        CGImageDestinationAddImage(dest, img, props)
        guard CGImageDestinationFinalize(dest) else {
            throw NSError(domain: "Clippington", code: 2, userInfo: [NSLocalizedDescriptionKey: "Couldn't encode PNG"])
        }
        for u in urls { try (data as Data).write(to: u) }
        if urls.count > 1 { twins[url.standardizedFileURL] = Array(urls.dropFirst()) }
        if copies {
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setData(data as Data, forType: .png)
        }
        return url
    }
}

enum Feedback {
    static var lastURL: URL?
    static func captured(_ url: URL) {
        lastURL = url
        let sound = "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/Screen Capture.aif"
        (NSSound(contentsOfFile: sound, byReference: true) ?? NSSound(named: "Pop"))?.play()
        if UserDefaults.standard.object(forKey: "showThumbnail") as? Bool ?? true { Thumbnail.show(url) }
    }
}

// MARK: - Thumbnail

/// A preview of the last screenshot in the bottom-right corner, like the one macOS shows. It slides
/// away after a few seconds unless the pointer is over it. Click it to open the file, drag it
/// into another app to drop the file there, or right-click it for Copy and Delete, Markup, Share and more.
final class Thumbnail: NSView, NSDraggingSource {
    private static var panel: NSPanel?
    private static var hideTimer: Timer?
    private static let margin: CGFloat = 16
    private static let visibleFor: TimeInterval = 6

    private let url: URL
    private let image: NSImage
    private var hovering = false
    private var downAt: NSPoint?

    init(url: URL, image: NSImage, frame: NSRect) {
        self.url = url; self.image = image
        super.init(frame: frame)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    required init?(coder: NSCoder) { fatalError() }

    static func show(_ url: URL) {
        guard let image = NSImage(contentsOf: url), image.size.width > 0, image.size.height > 0 else { return }
        dismiss(animated: false)
        // The saved image already carries its own rounded corners and shadow, so it is shown as it is.
        let fit = min(240 / image.size.width, 180 / image.size.height, 1)
        let size = NSSize(width: (image.size.width * fit).rounded(), height: (image.size.height * fit).rounded())
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main ?? NSScreen.screens[0]
        let area = screen.visibleFrame
        let target = NSRect(x: area.maxX - margin - size.width, y: area.minY + margin, width: size.width, height: size.height)

        let p = NSPanel(contentRect: target, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .floating
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        p.contentView = Thumbnail(url: url, image: image, frame: NSRect(origin: .zero, size: size))
        p.alphaValue = 0
        p.setFrame(target.offsetBy(dx: size.width / 3, dy: 0), display: false)
        p.orderFrontRegardless()
        panel = p
        NSAnimationContext.runAnimationGroup { c in
            c.duration = 0.25
            c.timingFunction = CAMediaTimingFunction(name: .easeOut)
            p.animator().setFrame(target, display: true)
            p.animator().alphaValue = 1
        }
        scheduleHide()
    }

    private static func scheduleHide() {
        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: visibleFor, repeats: false) { _ in dismiss(animated: true) }
    }

    static func dismiss(animated: Bool) {
        hideTimer?.invalidate(); hideTimer = nil
        guard let p = panel else { return }
        panel = nil
        guard animated else { p.orderOut(nil); return }
        NSAnimationContext.runAnimationGroup({ c in
            c.duration = 0.2
            c.timingFunction = CAMediaTimingFunction(name: .easeIn)
            p.animator().setFrame(p.frame.offsetBy(dx: p.frame.width / 3, dy: 0), display: true)
            p.animator().alphaValue = 0
        }, completionHandler: { p.orderOut(nil) })
    }

    override func draw(_ dirty: NSRect) {
        image.draw(in: bounds)
        guard hovering else { return }
        // A close button in the top-left corner while the pointer is over the thumbnail.
        let r = closeRect
        NSColor.black.withAlphaComponent(0.6).setFill(); NSBezierPath(ovalIn: r).fill()
        let x = NSBezierPath(); x.lineWidth = 1.5; x.lineCapStyle = .round
        let c = NSPoint(x: r.midX, y: r.midY), d: CGFloat = 3.5
        x.move(to: NSPoint(x: c.x - d, y: c.y - d)); x.line(to: NSPoint(x: c.x + d, y: c.y + d))
        x.move(to: NSPoint(x: c.x - d, y: c.y + d)); x.line(to: NSPoint(x: c.x + d, y: c.y - d))
        NSColor.white.setStroke(); x.stroke()
    }
    private var closeRect: NSRect { NSRect(x: 6, y: bounds.maxY - 26, width: 20, height: 20) }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) {
        hovering = true; needsDisplay = true
        Self.hideTimer?.invalidate()
    }
    override func mouseExited(with event: NSEvent) {
        hovering = false; needsDisplay = true
        if Self.panel?.contentView === self { Self.scheduleHide() }
    }
    override func mouseDown(with event: NSEvent) { downAt = convert(event.locationInWindow, from: nil) }
    override func mouseDragged(with event: NSEvent) {
        guard let start = downAt else { return }
        let now = convert(event.locationInWindow, from: nil)
        guard hypot(now.x - start.x, now.y - start.y) > 4 else { return }
        downAt = nil
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        item.setDraggingFrame(bounds, contents: image)
        beginDraggingSession(with: [item], event: event, source: self)
    }
    override func mouseUp(with event: NSEvent) {
        guard let start = downAt else { return }
        downAt = nil
        if closeRect.contains(start) { Self.dismiss(animated: true); return }
        NSWorkspace.shared.open(url)
        Self.dismiss(animated: true)
    }

    override func rightMouseDown(with event: NSEvent) {
        Self.hideTimer?.invalidate()
        let menu = NSMenu()
        func add(_ title: String, _ action: Selector) { menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self }
        add("Copy and Delete", #selector(copyAndDelete))
        add("Markup", #selector(markup))
        let share = NSMenuItem(title: "Share", action: nil, keyEquivalent: "")
        let services = NSMenu()
        for service in NSSharingService.sharingServices(forItems: [url]) {
            let item = services.addItem(withTitle: service.title, action: #selector(shareWith(_:)), keyEquivalent: "")
            item.image = service.image; item.representedObject = service; item.target = self
        }
        share.submenu = services
        menu.addItem(share)
        if Saver.keepsFile {
            add("Show in Finder", #selector(showInFinder))
            menu.addItem(.separator())
            add("Move to Trash", #selector(trash))
        }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
        // The menu runs its own loop, so by now it is closed. Start the countdown again if nothing closed the thumbnail.
        if Self.panel?.contentView === self, !hovering { Self.scheduleHide() }
    }

    /// Puts the image on the clipboard and moves the file to the Trash, for a screenshot that only
    /// needs pasting once. Only the image goes on the clipboard: a link to the file would point at the Trash.
    @objc private func copyAndDelete() {
        guard let data = try? Data(contentsOf: url) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(data, forType: .png)
        trash()
    }
    @objc private func markup() {
        Self.dismiss(animated: true)
        if !ShareHelper.perform("com.apple.MarkupUI.Markup", url: url) {
            // Without the system Markup panel, Preview has the same tools under Tools → Annotate.
            NSWorkspace.shared.open([url], withApplicationAt: URL(fileURLWithPath: "/System/Applications/Preview.app"), configuration: NSWorkspace.OpenConfiguration())
        }
    }
    @objc private func shareWith(_ sender: NSMenuItem) {
        guard let service = sender.representedObject as? NSSharingService else { return }
        Self.dismiss(animated: true)
        ShareHelper.perform(service, url: url)
    }
    @objc private func showInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([url])
        Self.dismiss(animated: true)
    }
    @objc private func trash() {
        NSWorkspace.shared.recycle(Saver.copies(of: url)) { _, _ in }
        if Feedback.lastURL == url { Feedback.lastURL = nil }
        Self.dismiss(animated: true)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy] : []
    }
    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        if operation != [] { Self.dismiss(animated: true) }
    }
}

/// Runs a share service on a screenshot, and saves the result back to the file when the service
/// returns an edited copy, as Markup does when you click Done.
final class ShareHelper: NSObject, NSSharingServiceDelegate {
    // The thumbnail is gone by the time a service finishes, so the helper keeps itself alive here.
    private static var active: ShareHelper?
    private let url: URL
    private init(url: URL) { self.url = url }

    @discardableResult
    static func perform(_ name: String, url: URL) -> Bool {
        guard let service = NSSharingService(named: NSSharingService.Name(name)), service.canPerform(withItems: [url]) else { return false }
        perform(service, url: url)
        return true
    }

    static func perform(_ service: NSSharingService, url: URL) {
        let helper = ShareHelper(url: url)
        active = helper
        service.delegate = helper
        // A menu bar app is never frontmost on its own, and the service's window would open behind others.
        NSApp.activate(ignoringOtherApps: true)
        service.perform(withItems: [url])
    }

    func sharingService(_ service: NSSharingService, didShareItems items: [Any]) {
        defer { Self.active = nil }
        for item in items {
            if let edited = item as? URL, edited.standardizedFileURL != url.standardizedFileURL {
                try? FileManager.default.removeItem(at: url)
                try? FileManager.default.copyItem(at: edited, to: url)
                Saver.syncTwins(of: url)
            } else if let image = item as? NSImage, let tiff = image.tiffRepresentation,
                      let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                try? png.write(to: url)
                Saver.syncTwins(of: url)
            } else if let provider = item as? NSItemProvider, provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                let target = url
                provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { tmp, _ in
                    guard let tmp else { return }
                    try? FileManager.default.removeItem(at: target)
                    try? FileManager.default.copyItem(at: tmp, to: target)
                    Saver.syncTwins(of: target)
                }
            }
        }
    }
    func sharingService(_ service: NSSharingService, didFailToShareItems items: [Any], error: Error) { Self.active = nil }
}

// MARK: - Permissions

enum Permissions {
    static func ensure() -> Bool {
        let ax = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        let screen = CGPreflightScreenCaptureAccess()
        if !screen { CGRequestScreenCaptureAccess() }
        if ax && screen { return true }
        var missing: [String] = []
        if !ax { missing.append("Accessibility (to find elements under the cursor and read Space/Esc)") }
        if !screen { missing.append("Screen & System Audio Recording (to capture pixels)") }
        let a = NSAlert()
        a.messageText = "Clippington needs permission"
        a.informativeText = "Turn on Clippington in System Settings → Privacy & Security for:\n\n• " + missing.joined(separator: "\n• ")
            + "\n\nScreen Recording only takes effect after you quit and reopen Clippington."
        a.addButton(withTitle: "Open System Settings")
        a.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        if a.runModal() == .alertFirstButtonReturn {
            let pane = !ax ? "Privacy_Accessibility" : "Privacy_ScreenCapture"
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
        }
        return false
    }
}

// MARK: - Shortcut

/// The key combination that starts a capture from any app. It is ⌘⇧2 until the person records
/// another in the Capture Shortcut window, and is saved as a key code plus modifier keys.
struct Shortcut: Equatable {
    var keyCode: UInt32
    var modifiers: NSEvent.ModifierFlags

    static let standard = Shortcut(keyCode: UInt32(kVK_ANSI_2), modifiers: [.command, .shift])
    static let relevant: NSEvent.ModifierFlags = [.command, .shift, .option, .control]

    static var current: Shortcut {
        get {
            let d = UserDefaults.standard
            guard let key = d.object(forKey: "shortcutKey") as? Int, let mods = d.object(forKey: "shortcutModifiers") as? UInt else { return .standard }
            return Shortcut(keyCode: UInt32(key), modifiers: NSEvent.ModifierFlags(rawValue: mods).intersection(relevant))
        }
        set {
            UserDefaults.standard.set(Int(newValue.keyCode), forKey: "shortcutKey")
            UserDefaults.standard.set(newValue.modifiers.rawValue, forKey: "shortcutModifiers")
        }
    }

    private static let named: [Int: String] = [
        kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "⎋",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8",
        kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15",
        kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
    ]
    private static let functionKeys: [Int: Int] = [
        kVK_F1: NSF1FunctionKey, kVK_F2: NSF2FunctionKey, kVK_F3: NSF3FunctionKey, kVK_F4: NSF4FunctionKey,
        kVK_F5: NSF5FunctionKey, kVK_F6: NSF6FunctionKey, kVK_F7: NSF7FunctionKey, kVK_F8: NSF8FunctionKey,
        kVK_F9: NSF9FunctionKey, kVK_F10: NSF10FunctionKey, kVK_F11: NSF11FunctionKey, kVK_F12: NSF12FunctionKey,
        kVK_LeftArrow: NSLeftArrowFunctionKey, kVK_RightArrow: NSRightArrowFunctionKey, kVK_UpArrow: NSUpArrowFunctionKey,
        kVK_DownArrow: NSDownArrowFunctionKey, kVK_Home: NSHomeFunctionKey, kVK_End: NSEndFunctionKey,
        kVK_PageUp: NSPageUpFunctionKey, kVK_PageDown: NSPageDownFunctionKey, kVK_ForwardDelete: NSDeleteFunctionKey,
    ]

    /// The character the key types on the current keyboard layout with no modifiers, such as "2" or "a".
    /// Uses the layout rather than a fixed table, so the shortcut shows correctly on AZERTY and other keyboards.
    private var typedCharacter: String? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
        return data.withUnsafeBytes { raw -> String? in
            guard let layout = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return nil }
            var dead: UInt32 = 0, length = 0
            var chars = [UniChar](repeating: 0, count: 4)
            let status = UCKeyTranslate(layout, UInt16(keyCode), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                                        OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, chars.count, &length, &chars)
            guard status == noErr, length > 0 else { return nil }
            let s = String(utf16CodeUnits: chars, count: length).trimmingCharacters(in: .whitespacesAndNewlines)
            return s.isEmpty ? nil : s
        }
    }

    var keyName: String { Self.named[Int(keyCode)] ?? typedCharacter?.uppercased() ?? "Key \(keyCode)" }

    /// The shortcut written the way macOS menus write one, such as ⌘⇧2.
    var display: String {
        var s = ""
        if modifiers.contains(.control) { s += "⌃" }
        if modifiers.contains(.option) { s += "⌥" }
        if modifiers.contains(.shift) { s += "⇧" }
        if modifiers.contains(.command) { s += "⌘" }
        return s + keyName
    }

    /// The menu item's key equivalent, so the Capture item shows the shortcut beside it. Empty for a key
    /// a menu can't show, which only leaves the item without a hint.
    var menuKey: String {
        if let f = Self.functionKeys[Int(keyCode)], let u = UnicodeScalar(f) { return String(Character(u)) }
        if Self.named[Int(keyCode)] != nil { return Int(keyCode) == kVK_Space ? " " : "" }
        return typedCharacter?.lowercased() ?? ""
    }

    /// A shortcut must use ⌘, ⌃ or ⌥, or be a function key, so it can't fire while someone is typing.
    var isUsable: Bool {
        // F-key codes aren't in order (F1 is 122, F20 is 90), so they are listed rather than given as a range.
        let fKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
                     kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20]
        let isFunctionKey = fKeys.contains(Int(keyCode))
        return isFunctionKey || !modifiers.intersection([.command, .control, .option]).isEmpty
    }

    /// macOS's own screenshot shortcuts. macOS takes them before any app sees them, so they would never reach Clippington.
    var isMacScreenshotShortcut: Bool {
        let keys = [kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6].map(UInt32.init)
        return keys.contains(keyCode) && modifiers.contains([.command, .shift])
    }

    var carbonModifiers: UInt32 {
        var m: Int = 0
        if modifiers.contains(.command) { m |= cmdKey }
        if modifiers.contains(.shift) { m |= shiftKey }
        if modifiers.contains(.option) { m |= optionKey }
        if modifiers.contains(.control) { m |= controlKey }
        return UInt32(m)
    }
}

// MARK: - Hotkey

var hotKeyRef: EventHotKeyRef?
private var hotKeyHandlerInstalled = false

/// Registers the saved shortcut with macOS, replacing any earlier one. Returns false if macOS refuses it,
/// which happens when another app has already registered the same combination.
@discardableResult
func registerHotKey(_ shortcut: Shortcut = .current) -> Bool {
    if !hotKeyHandlerInstalled {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { Capturer.shared.toggle() }
            return noErr
        }, 1, &spec, nil, nil)
        hotKeyHandlerInstalled = true
    }
    unregisterHotKey()
    let id = EventHotKeyID(signature: OSType(0x434C_4652), id: 1)
    return RegisterEventHotKey(shortcut.keyCode, shortcut.carbonModifiers, id, GetApplicationEventTarget(), 0, &hotKeyRef) == noErr
}

func unregisterHotKey() {
    if let ref = hotKeyRef { UnregisterEventHotKey(ref); hotKeyRef = nil }
}

// MARK: - Shortcut window

/// A small window for changing the capture shortcut. While it is open the shortcut is switched off, so
/// pressing the current combination records it instead of starting a capture.
final class ShortcutWindow: NSObject, NSWindowDelegate {
    static let shared = ShortcutWindow()
    private var window: NSPanel?
    private var monitor: Any?
    private let keys = NSTextField(labelWithString: "")
    private let message = NSTextField(wrappingLabelWithString: "")
    private var pending = Shortcut.current

    func show() {
        if window == nil { build() }
        pending = .current
        unregisterHotKey()
        update(note: "Press a new key combination. It needs ⌘ Command, ⌃ Control or ⌥ Option, unless it's a function key.")
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.window else { return event }
            self.record(event)
            return nil
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.center()
        window?.makeKeyAndOrderFront(nil)
    }

    private func build() {
        let w = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 196), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = "Capture Shortcut"
        w.isReleasedWhenClosed = false
        w.delegate = self
        w.hidesOnDeactivate = false

        let box = NSBox()
        box.boxType = .custom
        box.cornerRadius = 10
        box.borderColor = .separatorColor
        box.fillColor = .controlBackgroundColor
        box.borderWidth = 1
        box.translatesAutoresizingMaskIntoConstraints = false
        keys.font = .systemFont(ofSize: 26, weight: .medium)
        keys.alignment = .center
        keys.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(keys)

        message.font = .systemFont(ofSize: 12)
        message.textColor = .secondaryLabelColor
        message.alignment = .center
        message.translatesAutoresizingMaskIntoConstraints = false

        let reset = NSButton(title: "Use \(Shortcut.standard.display)", target: self, action: #selector(resetToStandard))
        let done = NSButton(title: "Done", target: self, action: #selector(finish))
        done.keyEquivalent = "\r"
        let buttons = NSStackView(views: [reset, done])
        buttons.spacing = 8
        buttons.translatesAutoresizingMaskIntoConstraints = false

        let v = w.contentView!
        [box, message, buttons].forEach(v.addSubview)
        NSLayoutConstraint.activate([
            box.topAnchor.constraint(equalTo: v.topAnchor, constant: 20),
            box.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 20),
            box.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -20),
            box.heightAnchor.constraint(equalToConstant: 64),
            keys.centerXAnchor.constraint(equalTo: box.centerXAnchor),
            keys.centerYAnchor.constraint(equalTo: box.centerYAnchor),
            message.topAnchor.constraint(equalTo: box.bottomAnchor, constant: 12),
            message.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 24),
            message.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -24),
            buttons.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -20),
            buttons.bottomAnchor.constraint(equalTo: v.bottomAnchor, constant: -16),
        ])
        window = w
    }

    private func update(note: String, warning: Bool = false) {
        keys.stringValue = pending.display
        message.stringValue = note
        message.textColor = warning ? .systemRed : .secondaryLabelColor
    }

    private func record(_ event: NSEvent) {
        let mods = event.modifierFlags.intersection(Shortcut.relevant)
        // Return with no modifiers confirms, and Escape closes, as in any macOS dialog.
        if mods.isEmpty, Int(event.keyCode) == kVK_Return { finish(); return }
        if mods.isEmpty, Int(event.keyCode) == kVK_Escape { cancel(); return }
        let candidate = Shortcut(keyCode: UInt32(event.keyCode), modifiers: mods)
        if !candidate.isUsable {
            update(note: "\(candidate.display) would fire while you type. Add ⌘ Command, ⌃ Control or ⌥ Option.", warning: true)
        } else if candidate.isMacScreenshotShortcut {
            update(note: "macOS uses \(candidate.display) for its own screenshots. Choose another.", warning: true)
        } else if !registerHotKey(candidate) {
            update(note: "Another app already uses \(candidate.display). Choose another.", warning: true)
        } else {
            // It registered, which proves it is free. Switch it off again until Done, so it can still be re-recorded.
            unregisterHotKey()
            pending = candidate
            update(note: "Click Done to use \(candidate.display), or press another combination.")
        }
    }

    @objc private func resetToStandard() {
        pending = .standard
        update(note: "Click Done to go back to \(Shortcut.standard.display).")
    }

    @objc private func finish() {
        if registerHotKey(pending) {
            Shortcut.current = pending
        } else {
            registerHotKey(.current)
        }
        close()
    }

    private func cancel() {
        registerHotKey(.current)
        close()
    }

    private func close() {
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
        window?.orderOut(nil)
    }

    /// Closing with the red button keeps the shortcut as it was.
    func windowWillClose(_ notification: Notification) {
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
        if hotKeyRef == nil { registerHotKey(.current) }
    }
}

// MARK: - Menu bar icon

/// The menu bar icon: a bow tie whose knot is the glass square from the app icon. It is 24 points
/// wide, wider than the usual square, so the wings have room to read as a bow tie at this size.
/// It is a template image, so macOS colours it for light and dark menu bars and for the highlight
/// while the menu is open.
func menuBarImage() -> NSImage {
    let width: CGFloat = 24, cy: CGFloat = 9, knotSize: CGFloat = 8
    let image = NSImage(size: NSSize(width: width, height: 18), flipped: true) { _ in
        guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
        let knot = CGRect(x: width / 2 - knotSize / 2, y: cy - knotSize / 2, width: knotSize, height: knotSize)
        func wing(_ dir: CGFloat) -> CGPath {
            // Narrow beside the knot, wide at the outside, with a gently curved outer edge.
            let inner = width / 2 + dir * (knotSize / 2 + 1.4), outer = width / 2 + dir * (width / 2 - 1.3)
            let p = CGMutablePath()
            p.move(to: CGPoint(x: inner, y: cy - 1.6))
            p.addLine(to: CGPoint(x: outer, y: cy - 4.4))
            p.addQuadCurve(to: CGPoint(x: outer, y: cy + 4.4), control: CGPoint(x: outer - dir * 1.5, y: cy))
            p.addLine(to: CGPoint(x: inner, y: cy + 1.6))
            p.closeSubpath()
            // A thin stroke joined to the wing rounds off its points, as on the app icon.
            return p.union(p.copy(strokingWithWidth: 0.9, lineCap: .round, lineJoin: .round, miterLimit: 10))
        }
        ctx.setFillColor(NSColor.black.cgColor)
        ctx.addPath(wing(-1)); ctx.addPath(wing(1)); ctx.fillPath()

        // The knot fades from solid at the top left, which reads as glass once macOS tints it.
        ctx.addPath(CGPath(roundedRect: knot, cornerWidth: 2.2, cornerHeight: 2.2, transform: nil))
        ctx.clip()
        let fade = CGGradient(colorsSpace: nil, colors: [CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 0.35)] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(fade, start: CGPoint(x: knot.minX, y: knot.minY), end: CGPoint(x: knot.maxX, y: knot.maxY), options: [])
        return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "Clippington"
    return image
}

// MARK: - Update check

/// Asks GitHub once a day whether a newer release of Clippington exists. It sends nothing but the
/// request itself, and never downloads or installs anything: a newer release only adds an
/// "Update Available" item to the menu, which opens the release page.
final class Updater {
    static let shared = Updater()
    static let releasesAPI = URL(string: "https://api.github.com/repos/middleton-ben/clippington/releases/latest")!

    struct Release { let version: String; let page: URL }
    private(set) var available: Release?
    private var timer: Timer?

    var currentVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }

    func start() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { self.check() }
        timer = Timer.scheduledTimer(withTimeInterval: 24 * 60 * 60, repeats: true) { _ in self.check() }
    }

    /// `done` runs on the main thread with the newer release, or nil if there isn't one or the check failed.
    func check(done: ((Release?, Bool) -> Void)? = nil) {
        var request = URLRequest(url: Self.releasesAPI, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Clippington/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { data, _, error in
            var newer: Release?
            let ok = error == nil && data != nil
            if let data, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let tag = json["tag_name"] as? String, let page = (json["html_url"] as? String).flatMap(URL.init(string:)) {
                let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
                if Self.isNewer(version, than: self.currentVersion) { newer = Release(version: version, page: page) }
            }
            DispatchQueue.main.async {
                if ok { self.available = newer }
                done?(newer, ok)
            }
        }.resume()
    }

    /// Compares dotted version numbers part by part, so 1.0.10 is newer than 1.0.9.
    static func isNewer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p > q }
        }
        return false
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var item: NSStatusItem!

    func applicationDidFinishLaunching(_ n: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)   // the icon is wider than a square
        item.button?.image = menuBarImage()
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        registerHotKey()
        _ = Permissions.ensure()
        Updater.shared.start()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if let update = Updater.shared.available {
            menu.addItem(withTitle: "Update Available: Clippington \(update.version)…", action: #selector(openUpdate), keyEquivalent: "")
            menu.addItem(.separator())
        }
        let shortcut = Shortcut.current
        let cap = NSMenuItem(title: "Capture", action: #selector(capture), keyEquivalent: shortcut.menuKey)
        cap.keyEquivalentModifierMask = shortcut.modifiers
        menu.addItem(cap)
        if Feedback.lastURL != nil, Saver.keepsFile { menu.addItem(withTitle: "Show Last Screenshot", action: #selector(showLast), keyEquivalent: "") }
        menu.addItem(.separator())
        let drawFirst = UserDefaults.standard.string(forKey: "startMode") == "draw"
        menu.addItem(withTitle: "Start in Auto-select", action: #selector(startAuto), keyEquivalent: "").state = drawFirst ? .off : .on
        menu.addItem(withTitle: "Start in Draw Area", action: #selector(startDraw), keyEquivalent: "").state = drawFirst ? .on : .off
        menu.addItem(.separator())
        menu.addItem(withTitle: "Save to Desktop", action: #selector(toggleDesktop), keyEquivalent: "").state = Saver.toDesktop ? .on : .off
        menu.addItem(withTitle: "Save to Downloads", action: #selector(toggleDownloads), keyEquivalent: "").state = Saver.toDownloads ? .on : .off
        let copy = menu.addItem(withTitle: "Copy to Clipboard", action: Saver.keepsFile ? #selector(toggleCopy) : nil, keyEquivalent: "")
        copy.state = Saver.copies ? .on : .off
        let thumb = menu.addItem(withTitle: "Show Thumbnail", action: #selector(toggleThumbnail), keyEquivalent: "")
        thumb.state = (UserDefaults.standard.object(forKey: "showThumbnail") as? Bool ?? true) ? .on : .off
        menu.addItem(.separator())
        menu.addItem(withTitle: "Change Shortcut…", action: #selector(changeShortcut), keyEquivalent: "")
        let login = menu.addItem(withTitle: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        switch SMAppService.mainApp.status {
        case .enabled: login.state = .on
        case .requiresApproval: login.state = .mixed   // registered, but switched off in System Settings
        default: login.state = .off
        }
        menu.addItem(withTitle: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "")
        menu.addItem(withTitle: "Quit Clippington", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.items.forEach { if $0.action != #selector(NSApplication.terminate(_:)) { $0.target = self } }
    }

    @objc func capture() { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { Capturer.shared.start() } }
    @objc func changeShortcut() { ShortcutWindow.shared.show() }
    @objc func showLast() { if let u = Feedback.lastURL { NSWorkspace.shared.activateFileViewerSelecting([u]) } }
    @objc func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't change Launch at Login"
            alert.informativeText = "\(error.localizedDescription)\n\nYou can add Clippington yourself in System Settings → General → Login Items & Extensions."
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
        // macOS can need the person to switch Clippington on in System Settings before it opens at login.
        if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
    @objc func openUpdate() { if let u = Updater.shared.available { NSWorkspace.shared.open(u.page) } }
    @objc func checkForUpdates() {
        Updater.shared.check { newer, ok in
            let alert = NSAlert()
            if let newer {
                alert.messageText = "Clippington \(newer.version) is available"
                alert.informativeText = "You have version \(Updater.shared.currentVersion). The download page explains how to update."
                alert.addButton(withTitle: "Open Download Page"); alert.addButton(withTitle: "Later")
            } else if ok {
                alert.messageText = "Clippington is up to date"
                alert.informativeText = "Version \(Updater.shared.currentVersion) is the newest release."
            } else {
                alert.messageText = "Couldn't check for updates"
                alert.informativeText = "Clippington couldn't reach GitHub. Check your internet connection and try again."
            }
            NSApp.activate(ignoringOtherApps: true)
            if alert.runModal() == .alertFirstButtonReturn, let newer { NSWorkspace.shared.open(newer.page) }
        }
    }
    @objc func toggleDesktop() { UserDefaults.standard.set(!Saver.toDesktop, forKey: "saveToDesktop") }
    @objc func toggleDownloads() { UserDefaults.standard.set(!Saver.toDownloads, forKey: "saveToDownloads") }
    @objc func startAuto() { UserDefaults.standard.set("element", forKey: "startMode") }
    @objc func startDraw() { UserDefaults.standard.set("draw", forKey: "startMode") }
    @objc func toggleThumbnail() {
        let on = UserDefaults.standard.object(forKey: "showThumbnail") as? Bool ?? true
        UserDefaults.standard.set(!on, forKey: "showThumbnail")
    }
    @objc func toggleCopy() {
        let on = UserDefaults.standard.object(forKey: "copyToClipboard") as? Bool ?? true
        UserDefaults.standard.set(!on, forKey: "copyToClipboard")
    }
}

// Two command-line modes for testing the image pipeline without taking a screenshot:
//   Clippington --style in.png out.png [scale]   applies the corner, border and shadow styling
//   Clippington --pad in.png out.png             treats the outer 32px as the surroundings and pads with their colour
//   Clippington --check-update                   asks GitHub for the newest release, as the daily check does
//   Clippington --thumbnail in.png               shows the corner thumbnail for that file, then quits
let args = CommandLine.arguments
if args.count >= 2, args[1] == "--check-update" {
    // Test: asks GitHub as the app does, and reports what it found.
    Updater.shared.check { newer, ok in
        print(ok ? "this is \(Updater.shared.currentVersion); newer release: \(newer.map { "\($0.version) at \($0.page)" } ?? "none")" : "check failed")
        exit(ok ? 0 : 1)
    }
    RunLoop.main.run()
}
if args.count >= 3, args[1] == "--thumbnail" {
    NSApplication.shared.setActivationPolicy(.accessory)
    Thumbnail.show(URL(fileURLWithPath: args[2]))
    DispatchQueue.main.asyncAfter(deadline: .now() + 8) { exit(0) }
    NSApplication.shared.run()
}
if args.count >= 4, args[1] == "--pad" {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[2]) as CFURL, nil),
          let big = CGImageSourceCreateImageAtIndex(src, 0, nil) else { print("can't read \(args[2])"); exit(1) }
    let inner = CGRect(x: 32, y: 32, width: big.width - 64, height: big.height - 64)
    let el = big.cropping(to: inner)!
    let bg = Padder.ringColor(big, excluding: inner)!
    let out = Styler.style(Padder.pad(el, by: 32, color: bg), scale: 2)
    let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: args[3]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, out, nil)
    CGImageDestinationFinalize(dest)
    print("wrote \(args[3]), background \(bg.components!.map { Int(($0 * 255).rounded()) })")
    exit(0)
}
if args.count >= 4, args[1] == "--style" {
    let s = args.count >= 5 ? CGFloat(Double(args[4]) ?? 2) : 2
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[2]) as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { print("can't read \(args[2])"); exit(1) }
    let out = Styler.style(img, scale: s)
    let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: args[3]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, out, nil)
    CGImageDestinationFinalize(dest)
    print("wrote \(args[3]) \(out.width)×\(out.height), detected corner radii \(Styler.cornerRadii(img))")
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
