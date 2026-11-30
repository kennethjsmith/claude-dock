import AppKit
import Combine
import SwiftUI

@MainActor
final class DockUIState: ObservableObject {
    @Published var panelVisible = false
    @Published var peekVisible = false
    @Published var hoveredID: String?
    @Published var maxRows = 30
}

/// Borderless, never takes focus, floats over everything (full-screen apps included), on every Space.
final class DockPanel: NSPanel {
    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .statusBar
        isOpaque = false
        backgroundColor = .clear
        hidesOnDeactivate = false
        isMovable = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Lets the first click on an inactive panel go straight to its buttons.
final class ClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Menu item that runs a closure.
final class ActionItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, checked: Bool = false, _ handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
        state = checked ? .on : .off
    }

    required init(coder: NSCoder) { fatalError("not used") }

    @objc private func fire() { handler() }
}

/// Owns the two windows: the full panel (slides out when the mouse touches the left edge) and the
/// peek strip (tabs for sessions that need you, shown while the panel is tucked away).
@MainActor
final class DockController {
    private let store: SessionStore
    private let prefs: Prefs
    let ui = DockUIState()
    private let panel = DockPanel()
    private let peek = DockPanel()
    private var timer: Timer?
    private var edgeSince: Date?
    private var lastInside = Date.distantPast
    private var menuOpen = false
    private var bag = Set<AnyCancellable>()
    private var monitor: Any?

    init(store: SessionStore, prefs: Prefs) {
        self.store = store
        self.prefs = prefs
    }

    private var screen: NSScreen? { NSScreen.screens.first }
    private var metrics: Metrics { Metrics(skin: prefs.skin, large: prefs.large) }
    private var rows: [Session] { Array(store.sessions.prefix(ui.maxRows)) }

    func start() {
        let panelView = ClickHostingView(rootView: PanelHost(
            store: store, prefs: prefs, ui: ui,
            onMenu: { [weak self] in self?.showMenu() },
            onAllow: { Self.openAutomationSettings() }))
        panelView.sizingOptions = []
        panel.contentView = panelView
        panel.hasShadow = true

        let peekView = ClickHostingView(rootView: PeekHost(store: store, prefs: prefs, ui: ui))
        peekView.sizingOptions = []
        peek.contentView = peekView
        peek.hasShadow = false

        relayout()

        store.$sessions.sink { [weak self] _ in self?.relayoutSoon() }.store(in: &bag)
        prefs.objectWillChange.sink { [weak self] _ in self?.relayoutSoon() }.store(in: &bag)

        let nc = NotificationCenter.default
        nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.relayout() }
        }
        nc.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.menuOpen = true }
        }
        nc.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.menuOpen = false
                self?.lastInside = Date()
            }
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] e in
            MainActor.assumeIsolated { () -> NSEvent? in
                guard let self else { return e }
                return self.handle(e)
            }
        }

        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    // MARK: Mouse

    private func tick() {
        guard let screen else { return }
        let p = NSEvent.mouseLocation
        let sf = screen.frame
        let now = Date()
        // Touching the left edge (not while dragging something) reveals the panel, like the Dock.
        let atEdge = p.x <= sf.minX + 1 && p.y >= sf.minY && p.y <= sf.maxY && NSEvent.pressedMouseButtons == 0

        if ui.panelVisible {
            if menuOpen || atEdge || panel.frame.insetBy(dx: -24, dy: -24).contains(p) {
                lastInside = now
            } else if now.timeIntervalSince(lastInside) > 0.45 {
                hide()
            }
            var hovered: String?
            let local = CGPoint(x: p.x - panel.frame.minX, y: panel.frame.maxY - p.y)
            if local.x >= 0, local.x <= panel.frame.width, let i = metrics.rowIndex(atY: local.y), i < rows.count {
                hovered = rows[i].id
            }
            if ui.hoveredID != hovered { ui.hoveredID = hovered }
        } else if atEdge {
            if edgeSince == nil { edgeSince = now }
            if let since = edgeSince, now.timeIntervalSince(since) >= 0.12 {
                edgeSince = nil
                show()
            }
        } else {
            edgeSince = nil
        }
        updatePeek()
    }

    private func handle(_ e: NSEvent) -> NSEvent? {
        let m = metrics
        if e.window === panel {
            if e.type == .rightMouseDown {
                showMenu()
                return nil
            }
            let p = e.locationInWindow
            let y = panel.frame.height - p.y
            if p.x >= m.pad, p.x <= panel.frame.width - m.pad, let i = m.rowIndex(atY: y), i < rows.count {
                store.focus(rows[i])
                hide()
                return nil
            }
            return e
        }
        if e.window === peek {
            if e.type == .rightMouseDown {
                showMenu(in: peek)
                return nil
            }
            let items = store.peekSessions
            let y = peek.frame.height - e.locationInWindow.y - m.peekPad
            if y >= 0 {
                let i = Int(y / (m.peekH + m.peekGap))
                if i < items.count {
                    store.focus(items[i])
                    return nil
                }
            }
        }
        return e
    }

    // MARK: Showing and hiding

    private func show() {
        guard !ui.panelVisible, screen != nil else { return }
        ui.hoveredID = nil
        ui.panelVisible = true
        lastInside = Date()
        peek.orderOut(nil)
        ui.peekVisible = false
        let target = panelFrame(shown: true)
        panel.setFrame(panelFrame(shown: false), display: true)
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(target, display: true)
        }
    }

    private func hide() {
        guard ui.panelVisible else { return }
        ui.panelVisible = false
        ui.hoveredID = nil
        let target = panelFrame(shown: false)
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.14
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(target, display: true)
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.ui.panelVisible else { return }
                self.panel.orderOut(nil)
                self.updatePeek()
            }
        })
    }

    private func panelFrame(shown: Bool) -> NSRect {
        guard let screen else { return .zero }
        let m = metrics
        let vf = screen.visibleFrame
        let h = m.height(rows: rows.count)
        let y = (vf.midY - h / 2).rounded()
        let x = shown ? screen.frame.minX : screen.frame.minX - m.width - 30
        return NSRect(x: x, y: y, width: m.width, height: h)
    }

    /// The peek strip drifts slowly up and down so nothing sits still on screen long enough to burn in.
    private func peekFrame(count: Int) -> NSRect {
        guard let screen else { return .zero }
        let m = metrics
        let h = CGFloat(count) * m.peekH + CGFloat(max(0, count - 1)) * m.peekGap + m.peekPad * 2
        let vf = screen.visibleFrame
        let t = Date().timeIntervalSinceReferenceDate
        let drift = 0.65 * sin(t / 41) + 0.35 * sin(t / 97 + 1.3)
        let range = max(0, min(180, (vf.height - h) / 2 - 20))
        let y = (vf.midY - h / 2 + CGFloat(drift) * range).rounded()
        return NSRect(x: screen.frame.minX, y: y, width: m.peekW + m.peekPad, height: h)
    }

    private func updatePeek() {
        let items = store.peekSessions
        if prefs.peek && !ui.panelVisible && !items.isEmpty && screen != nil {
            let f = peekFrame(count: items.count)
            if peek.frame != f { peek.setFrame(f, display: true) }
            if !peek.isVisible { peek.orderFrontRegardless() }
            if !ui.peekVisible { ui.peekVisible = true }
        } else if peek.isVisible || ui.peekVisible {
            peek.orderOut(nil)
            ui.peekVisible = false
        }
    }

    private func relayoutSoon() {
        // @Published fires before the value changes; lay out on the next turn of the run loop.
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.relayout() }
        }
    }

    private func relayout() {
        guard let screen else { return }
        let maxRows = metrics.maxRows(fitting: screen.visibleFrame.height - 40)
        if ui.maxRows != maxRows { ui.maxRows = maxRows }
        if ui.panelVisible {
            panel.setFrame(panelFrame(shown: true), display: true)
        } else if !panel.isVisible {
            panel.setFrame(panelFrame(shown: false), display: false)
        }
        panel.invalidateShadow()
        updatePeek()
    }

    // MARK: Menu

    private func showMenu(in window: NSWindow? = nil) {
        let win = window ?? panel
        guard let view = win.contentView else { return }
        let menu = NSMenu()
        let skins = NSMenu()
        skins.addItem(NSMenuItem.sectionHeader(title: "Retro"))
        for s in Skin.all where s.family == .retro {
            skins.addItem(ActionItem(s.name, checked: prefs.skinID == s.id) { [weak self] in self?.prefs.skinID = s.id })
        }
        skins.addItem(NSMenuItem.sectionHeader(title: "Modern"))
        for s in Skin.all where s.family == .modern {
            skins.addItem(ActionItem(s.name, checked: prefs.skinID == s.id) { [weak self] in self?.prefs.skinID = s.id })
        }
        let skinItem = NSMenuItem(title: "Skin", action: nil, keyEquivalent: "")
        skinItem.submenu = skins
        menu.addItem(skinItem)
        menu.addItem(ActionItem("Large size", checked: prefs.large) { [weak self] in self?.prefs.large.toggle() })
        menu.addItem(ActionItem("Peek out when Claude needs you", checked: prefs.peek) { [weak self] in self?.prefs.peek.toggle() })
        if Bundle.main.bundleIdentifier != nil {
            menu.addItem(ActionItem("Open at login", checked: LoginItem.isEnabled) { LoginItem.set(!LoginItem.isEnabled) })
        }
        menu.addItem(.separator())
        menu.addItem(ActionItem("Quit Claude Dock") { NSApp.terminate(nil) })
        let p = win.convertPoint(fromScreen: NSEvent.mouseLocation)
        menu.popUp(positioning: nil, at: view.convert(p, from: nil), in: view)
    }

    static func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }
}
