import Cocoa

@main
struct OverlayTests {
    static func verify(_ view: NSView, frame: NSRect, scale: CGFloat) {
        let window = view.window!
        precondition(window.frame == frame)
        precondition(view.frame == NSRect(origin: .zero, size: frame.size))
        precondition(view.bounds == view.frame && !view.isFlipped)
        // Sample just inside the half-open display edges, in logical points.
        let inset = 1 / scale
        for global in [
            NSPoint(x: frame.minX + inset, y: frame.maxY - inset),
            NSPoint(x: frame.midX, y: frame.midY),
            NSPoint(x: frame.maxX - inset, y: frame.minY + inset)
        ] {
            let local = view.convert(window.convertPoint(fromScreen: global), from: nil)
            precondition(local == Geometry.localPoint(global: global, screenOrigin: frame.origin))
            precondition(window.convertPoint(toScreen: view.convert(local, to: nil)) == global)
        }
        print("Passed", frame, "scale", scale)
    }

    static func main() {
        _ = NSApplication.shared
        print("Simulated arrangements and sample scales with a real borderless window")
        let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        let view = window.contentView!
        for frame in [
            NSRect(x: 0, y: 0, width: 1440, height: 900),
            NSRect(x: -271, y: 900, width: 1920, height: 1080),
            NSRect(x: 0, y: -1080, width: 1920, height: 1080),
            NSRect(x: -1280, y: -180, width: 1280, height: 1024),
            NSRect(x: 1440, y: 80, width: 2560, height: 1440)
        ] {
            window.setFrame(frame, display: false)
            for scale: CGFloat in [1, 2] {
                verify(view, frame: frame, scale: scale)
            }
        }

        // A displaced view cannot be mapped by screen-origin subtraction alone.
        let child = NSView(frame: NSRect(x: 12, y: 23, width: 200, height: 200))
        view.addSubview(child)
        let global = window.convertPoint(toScreen: NSPoint(x: 42, y: 63))
        precondition(child.convert(window.convertPoint(fromScreen: global), from: nil) == NSPoint(x: 30, y: 40))

        print("Actual overlay windows on connected screens before and after simulated notification")
        let controller = OverlayWindowController()
        controller.setupOverlays()
        defer { controller.removeAllOverlays() }
        var missing = 0
        func checkStationaryCursor(_ phase: String) {
            let views = NSApp.windows.filter { $0.isVisible }.compactMap { $0.contentView as? HighlightView }
            precondition(!views.isEmpty && views.count == NSScreen.screens.count)
            let active = views.filter { Mirror(reflecting: $0).descendant("isMouseOnScreen") as? Bool == true }
            if active.count != 1 {
                print("No unique active overlay before movement: \\(phase)")
                missing += 1
            }
        }
        checkStationaryCursor("startup")
        let outside = NSPoint(x: 1e6, y: 1e6)
        for pass in 0...3 {
            if pass > 0 {
                controller.updateMousePosition(outside)
                NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
                checkStationaryCursor("display change")
            }
            let windows = NSApp.windows.filter { $0.isVisible && $0.contentView is HighlightView }
            precondition(windows.count == NSScreen.screens.count)
            // Inspect the actual controller output without exposing private state in production.
            let views = windows.compactMap { $0.contentView as? HighlightView }
            for screen in NSScreen.screens {
                let overlay = windows.first { $0.frame == screen.frame }!
                precondition(overlay.backingScaleFactor == screen.backingScaleFactor)
                verify(overlay.contentView!, frame: screen.frame, scale: screen.backingScaleFactor)
                let target = overlay.contentView as! HighlightView
                let f = screen.frame
                for p in [NSPoint(x: f.midX, y: f.midY),
                          NSPoint(x: f.minX + 1, y: f.maxY - 1),
                          NSPoint(x: f.maxX - 1, y: f.minY + 1)] {
                    controller.updateMousePosition(p)
                    for candidate in views {
                        let state = Mirror(reflecting: candidate)
                        let active = state.descendant("isMouseOnScreen") as? Bool
                        precondition(active == (candidate === target), "Wrong active overlay at \\(p)")
                        if candidate === target {
                            let local = state.descendant("mousePosition") as? NSPoint
                            let expected = target.convert(overlay.convertPoint(fromScreen: p), from: nil)
                            precondition(local == expected, "Incorrect local position at \\(p)")
                        }
                    }
                }
            }
        }
        controller.setHighlightsVisible(false)
        controller.updateMousePosition(outside)
        controller.setHighlightsVisible(true)
        checkStationaryCursor("re-enable")
        // Distinguish stale cursor state from compilation or setup failures.
        if missing > 0 { exit(Int32(40 + missing)) }
        print("Stationary cursor and display geometry checks passed")
    }
}
