import AppKit
import Combine
import SwiftUI
import TokenCore

@main
enum TokenLedgerApp {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = MenuBarController()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class MenuBarController: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let store = UsageStore.shared
    private lazy var statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private var observation: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem.autosaveName = "TokenLedger"
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "chart.bar.fill", accessibilityDescription: nil)
            button.imagePosition = .imageLeft
            button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            button.target = self
            button.action = #selector(togglePanel)
        }
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self

        // Measure the dashboard's ideal size independently of the previous popover frame.
        let content = Dashboard(store: store)
            .fixedSize()
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { [weak popover] size in
                let fit = CGSize(width: ceil(size.width), height: ceil(size.height))
                if fit.width > 0, fit.height > 0, popover?.contentSize != fit {
                    popover?.contentSize = fit
                }
            }
        let host = NSHostingController(rootView: content)
        host.sizingOptions = []
        popover.contentViewController = host
        popover.contentSize = host.sizeThatFits(in: .zero)

        observation = store.$snapshot.sink { [weak self] snapshot in
            let total = snapshot?.amount(Period.day.range(Date()))
            let text = total.flatMap { $0.available ? (($0.partial ? "≥" : "") + compactCount($0.value)) : nil } ?? "—"
            self?.statusItem.button?.title = text
            self?.statusItem.button?.setAccessibilityLabel(L10n.text("TokenLedger: %@ tokens recorded today", text))
        }
        store.start()
    }

    @objc private func togglePanel() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
            button.highlight(true)
        }
    }

    func popoverDidClose(_ notification: Notification) {
        statusItem.button?.highlight(false)
    }
}
