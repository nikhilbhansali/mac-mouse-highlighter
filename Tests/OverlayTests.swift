import Cocoa

@main
struct OverlayTests {
    static func main() {
        _ = NSApplication.shared
        let controller = OverlayWindowController()
        controller.setupOverlays()
        defer { controller.removeAllOverlays() }

        checkOverlays(controller)
        controller.updateMousePosition(NSPoint(x: 1e6, y: 1e6))
        NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification,
                                        object: NSApp)
        checkOverlays(controller)
        controller.setHighlightsVisible(false)
        controller.updateMousePosition(NSPoint(x: 1e6, y: 1e6))
        controller.setHighlightsVisible(true)
        checkOverlays(controller)
        print("Overlay tests passed on", NSScreen.screens.count, "displays")
    }

    static func checkOverlays(_ controller: OverlayWindowController) {
        let views = NSApp.windows.filter { $0.isVisible }.compactMap { $0.contentView as? HighlightView }
        precondition(views.count == NSScreen.screens.count)
        precondition(views.filter { $0.isMouseOnScreen }.count == 1,
                     "A newly built overlay should track the cursor before it moves")

        for screen in NSScreen.screens {
            let frame = screen.frame
            let view = views.first { $0.window?.frame == frame }!
            let window = view.window!
            precondition(view.frame == NSRect(origin: .zero, size: frame.size))
            for point in [
                NSPoint(x: frame.minX + 1, y: frame.maxY - 1),
                NSPoint(x: frame.midX, y: frame.midY),
                NSPoint(x: frame.maxX - 1, y: frame.minY + 1)
            ] {
                controller.updateMousePosition(point)
                precondition(views.filter { $0.isMouseOnScreen } == [view])
                let expected = view.convert(window.convertPoint(fromScreen: point), from: nil)
                precondition(view.mousePosition == expected)
            }
            print("Passed", frame, "scale", window.backingScaleFactor)
        }
    }
}
