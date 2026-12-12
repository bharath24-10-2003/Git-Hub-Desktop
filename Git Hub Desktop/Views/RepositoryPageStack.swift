import AppKit
import SwiftUI

struct RepositoryPageStack<Item, Root: View, Detail: View>: View {
    @Binding var selection: Item?
    let title: (Item) -> String
    var allowsBackNavigation = true
    var onBack: (() -> Void)? = nil
    @ViewBuilder let root: () -> Root
    @ViewBuilder let detail: (Item) -> Detail

    var body: some View {
        PageController(
            root: root(),
            detail: selection.map(detail),
            allowsBackNavigation: allowsBackNavigation && onBack == nil,
            didPop: { selection = nil }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(selection.map(title) ?? "Git Hub Desktop")
        .toolbar {
            if selection != nil {
                ToolbarItem(placement: .navigation) {
                    Button("Back", systemImage: "chevron.backward") {
                        if let onBack { onBack() } else { selection = nil }
                    }
                    .labelStyle(.iconOnly)
                    .keyboardShortcut("[", modifiers: .command)
                    .disabled(!allowsBackNavigation)
                }
            }
        }
    }
}

private struct PageController<Root: View, Detail: View>: NSViewControllerRepresentable {
    let root: Root
    let detail: Detail?
    let allowsBackNavigation: Bool
    let didPop: () -> Void

    func makeNSViewController(context: Context) -> Controller {
        Controller(root: root)
    }

    func updateNSViewController(_ controller: Controller, context: Context) {
        controller.update(root: root, detail: detail, allowsBackNavigation: allowsBackNavigation, didPop: didPop)
    }

    final class Controller: NSViewController, NSPageControllerDelegate {
        private let pages = BackPageController()
        private let hostingController: NSHostingController<HostedPage>
        private var didPop: (() -> Void)?
        private var pendingPage: HostedPage?
        private var isTransitioning = false

        init(root: Root) {
            hostingController = NSHostingController(rootView: HostedPage(root: root, detail: nil))
            super.init(nibName: nil, bundle: nil)
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) is unavailable")
        }

        override func loadView() {
            view = NSView()
            pages.view = NSView()
            pages.view.wantsLayer = true
            pages.transitionStyle = .stackHistory
            pages.delegate = self

            addChild(pages)
            pin(pages.view, to: view)
            pages.addChild(hostingController)
            hostingController.sizingOptions = []
            pin(hostingController.view, to: pages.view)
            pages.navigateForward(to: "list")
        }

        func update(root: Root, detail: Detail?, allowsBackNavigation: Bool, didPop: @escaping () -> Void) {
            self.didPop = didPop
            pages.allowsBackNavigation = allowsBackNavigation
            let page = HostedPage(root: root, detail: detail)
            if isTransitioning {
                pendingPage = page
                return
            }
            show(page)
        }

        func pageControllerWillStartLiveTransition(_ pageController: NSPageController) {
            isTransitioning = true
        }

        func pageControllerDidEndLiveTransition(_ pageController: NSPageController) {
            let returnedToList = pageController.selectedIndex == 0
            var page = pendingPage ?? hostingController.rootView
            pendingPage = nil
            if returnedToList {
                page.detail = nil
            }
            hostingController.rootView = page
            pageController.completeTransition()
            isTransitioning = false
            if returnedToList {
                didPop?()
            } else if page.detail == nil {
                // A Back request during a cancelled swipe still needs to clear the detail page.
                pageController.selectedIndex = 0
            }
        }

        private func show(_ page: HostedPage) {
            if page.detail != nil && pages.selectedIndex == 0 {
                pages.view.layoutSubtreeIfNeeded()
                pages.navigateForward(to: "detail")
            } else if page.detail == nil && pages.selectedIndex > 0 {
                pendingPage = page
                pages.navigateBack(nil)
                return
            }
            hostingController.rootView = page
        }

        private func pin(_ child: NSView, to parent: NSView) {
            child.translatesAutoresizingMaskIntoConstraints = false
            parent.addSubview(child)
            NSLayoutConstraint.activate([
                child.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
                child.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
                child.topAnchor.constraint(equalTo: parent.topAnchor),
                child.bottomAnchor.constraint(equalTo: parent.bottomAnchor)
            ])
        }
    }

    private struct HostedPage: View {
        let root: Root
        var detail: Detail?

        var body: some View {
            ZStack {
                root
                    .opacity(detail == nil ? 1 : 0)
                    .allowsHitTesting(detail == nil)
                    .accessibilityHidden(detail != nil)

                if let detail {
                    detail
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .windowBackgroundColor))
        }
    }

    private final class BackPageController: NSPageController {
        var allowsBackNavigation = true

        override func wantsScrollEventsForSwipeTracking(on axis: NSEvent.GestureAxis) -> Bool {
            allowsBackNavigation && selectedIndex > 0 && super.wantsScrollEventsForSwipeTracking(on: axis)
        }

        override func scrollWheel(with event: NSEvent) {
            if selectedIndex > 0 {
                super.scrollWheel(with: event)
            } else {
                nextResponder?.scrollWheel(with: event)
            }
        }
    }
}
