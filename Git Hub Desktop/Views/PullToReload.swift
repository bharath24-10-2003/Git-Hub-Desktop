import AppKit
import SwiftUI

extension View {
    @ViewBuilder
    func pullToReload(enabled: Bool = true, action: @escaping @MainActor @Sendable () async -> Void) -> some View {
        if #available(macOS 27.0, *) {
            refreshable {
                guard enabled else { return }
                await action()
            }
        } else {
            modifier(LegacyPullToReload(enabled: enabled, action: action))
        }
    }
}

private struct LegacyPullToReload: ViewModifier {
    let enabled: Bool
    let action: @MainActor @Sendable () async -> Void

    @State private var indicator: PullReloadGesture.Indicator = .hidden
    @State private var refreshTask: Task<Void, Never>?

    func body(content: Content) -> some View {
        content
            .background(
                PullReloadMonitor(
                    enabled: enabled && refreshTask == nil,
                    updateIndicator: { indicator = $0 },
                    action: reload
                )
            )
            .overlay(alignment: .top) {
                if refreshTask != nil || (enabled && indicator != .hidden) {
                    Group {
                        if refreshTask != nil {
                            ProgressView()
                                .controlSize(.small)
                                .accessibilityLabel("Refreshing")
                        } else {
                            Image(systemName: indicator == .ready ? "arrow.clockwise" : "arrow.down")
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(indicator == .ready ? Color.accentColor : .secondary)
                                .accessibilityHidden(true)
                        }
                    }
                    .frame(width: 30, height: 30)
                    .background(.regularMaterial, in: Circle())
                    .padding(.top, 6)
                    .allowsHitTesting(false)
                }
            }
            .onChange(of: enabled) { if !enabled { indicator = .hidden } }
            .onDisappear {
                indicator = .hidden
                refreshTask?.cancel()
            }
    }

    private func reload() {
        guard enabled, refreshTask == nil else { return }
        refreshTask = Task {
            defer { refreshTask = nil }
            guard !Task.isCancelled else { return }
            await action()
        }
    }
}

private struct PullReloadGesture {
    enum Indicator { case hidden, pulling, ready }

    private var distance: CGFloat?

    var indicator: Indicator {
        guard let distance, distance >= 12 else { return .hidden }
        return distance >= 64 ? .ready : .pulling
    }

    mutating func begin(atTop: Bool) { distance = atTop ? 0 : nil }

    mutating func move(horizontal: CGFloat, vertical: CGFloat) {
        guard let distance else { return }
        if distance == 0 && (abs(horizontal) > abs(vertical) || vertical < 0) {
            cancel()
        } else {
            self.distance = max(0, distance + vertical)
        }
    }

    mutating func finish() -> Bool {
        let shouldReload = indicator == .ready
        cancel()
        return shouldReload
    }

    mutating func cancel() { distance = nil }
}

private struct PullReloadMonitor: NSViewRepresentable {
    let enabled: Bool
    let updateIndicator: (PullReloadGesture.Indicator) -> Void
    let action: () -> Void

    func makeNSView(context: Context) -> EventView { EventView() }

    func updateNSView(_ view: EventView, context: Context) {
        view.enabled = enabled
        view.updateIndicator = updateIndicator
        view.action = action
    }

    static func dismantleNSView(_ view: EventView, coordinator: ()) {
        view.removeMonitor()
    }

    final class EventView: NSView {
        var enabled = false {
            didSet { if !enabled { gesture.cancel() } }
        }
        var updateIndicator: ((PullReloadGesture.Indicator) -> Void)?
        var action: (() -> Void)?
        private var monitor: Any?
        private var gesture = PullReloadGesture()

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            removeMonitor()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                self?.handleScroll(event)
                return event
            }
        }

        func removeMonitor() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            gesture.cancel()
        }

        private func handleScroll(_ event: NSEvent) {
            guard enabled, let window, window.isKeyWindow, event.window == nil || event.window === window,
                  event.hasPreciseScrollingDeltas, event.momentumPhase.isEmpty else { return }
            let previousIndicator = gesture.indicator
            var shouldReload = false

            if event.phase.contains(.began) {
                let location = event.window == nil ? window.convertPoint(fromScreen: event.locationInWindow) : event.locationInWindow
                gesture.begin(atTop: isAtTop(location))
            }
            if event.phase.contains(.began) || event.phase.contains(.changed) {
                gesture.move(horizontal: event.scrollingDeltaX, vertical: event.scrollingDeltaY)
            } else if event.phase.contains(.ended) {
                shouldReload = gesture.finish()
            } else if event.phase.contains(.cancelled) {
                gesture.cancel()
            }

            if previousIndicator != gesture.indicator { updateIndicator?(gesture.indicator) }
            if shouldReload { action?() }
        }

        private func isAtTop(_ point: NSPoint) -> Bool {
            guard bounds.contains(convert(point, from: nil)), let content = window?.contentView else { return false }
            let hit = content.hitTest(content.superview?.convert(point, from: nil) ?? point)
            guard let scroll = (hit as? NSScrollView) ?? hit?.enclosingScrollView,
                  let document = scroll.documentView, (document as? NSTextView)?.isEditable != true else { return false }
            let visible = scroll.documentVisibleRect
            return document.isFlipped
                ? visible.minY <= document.bounds.minY + 1
                : visible.maxY >= document.bounds.maxY - 1
        }
    }
}
