import AppKit
import Foundation
import SwiftUI

@MainActor
final class PanelController<ID: Hashable> {
    private final class PanelEntry {
        let entryID: UUID
        let id: ID
        let panel: NSPanel
        let hostingController: NSHostingController<PanelView>
        var dismissTask: Task<Void, Never>?

        init(
            entryID: UUID,
            id: ID,
            panel: NSPanel,
            hostingController: NSHostingController<PanelView>
        ) {
            self.entryID = entryID
            self.id = id
            self.panel = panel
            self.hostingController = hostingController
        }
    }

    private var entries: [PanelEntry] = []

    func show(
        id: ID,
        title: String,
        body: String,
        duration: TimeInterval?,
        countdownDate: Date?
    ) {
        let entryID = UUID()
        let hostingController = NSHostingController(
            rootView: PanelView(
                title: title,
                bodyText: body,
                countdownDate: countdownDate,
                onDismiss: { [weak self] in
                    self?.dismissPanel(entryID: entryID)
                }
            )
        )
        hostingController.sizingOptions = []

        let contentView = NSView(frame: NSRect(x: 0, y: 0, width: 340, height: 100))
        let hostedView = hostingController.view
        hostedView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(hostedView)
        NSLayoutConstraint.activate([
            hostedView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            hostedView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            hostedView.topAnchor.constraint(equalTo: contentView.topAnchor),
            hostedView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
        ])

        let panel = makePanel()
        panel.contentView = contentView
        let fittedSize = hostingController.sizeThatFits(in: CGSize(width: 340, height: CGFloat.greatestFiniteMagnitude))
        panel.setContentSize(NSSize(width: 340, height: ceil(fittedSize.height) + 2))

        let screen = activeScreen.visibleFrame
        let margin: CGFloat = 20
        panel.setFrameOrigin(NSPoint(
            x: screen.maxX - panel.frame.width - margin,
            y: screen.maxY - panel.frame.height - margin
        ))

        let entry = PanelEntry(
            entryID: entryID,
            id: id,
            panel: panel,
            hostingController: hostingController
        )
        entries.append(entry)
        panel.orderFrontRegardless()

        if let duration {
            entry.dismissTask = Task { @MainActor [weak self] in
                do {
                    try await Task.sleep(for: .seconds(duration))
                } catch {
                    return
                }
                self?.dismissPanel(entryID: entryID)
            }
        }
    }

    func hideAll() {
        let removed = entries
        entries.removeAll()
        for entry in removed {
            entry.dismissTask?.cancel()
            entry.dismissTask = nil
            entry.panel.orderOut(nil)
        }
    }

    func hide(id: ID) {
        dismissEntries { entry in
            entry.id == id
        }
    }

    func isVisible(id: ID) -> Bool {
        entries.contains { $0.id == id && $0.panel.isVisible }
    }

    private func dismissEntries(where predicate: (PanelEntry) -> Bool) {
        for entry in entries.filter(predicate) {
            dismissPanel(entryID: entry.entryID)
        }
    }

    private func dismissPanel(entryID: UUID) {
        guard let index = entries.firstIndex(where: { $0.entryID == entryID }) else { return }
        let entry = entries.remove(at: index)
        entry.dismissTask?.cancel()
        entry.dismissTask = nil
        entry.panel.orderOut(nil)
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 100),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.becomesKeyOnlyIfNeeded = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        return panel
    }
}

private struct PanelView: View {
    let title: String
    let bodyText: String
    let countdownDate: Date?
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.title2)
                Spacer(minLength: 8)
                if let countdownDate {
                    TimelineView(.periodic(from: Date(), by: 1)) { context in
                        Text(Self.countdownText(to: countdownDate, at: context.date))
                            .font(.title3.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                } else {
                    TimelineView(.everyMinute) { context in
                        Text(context.date, format: .dateTime.hour().minute())
                            .font(.title3.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Text(bodyText)
                .font(.body)
                .foregroundStyle(.secondary)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(8)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onTapGesture(perform: onDismiss)
    }

    private static func countdownText(to date: Date, at now: Date) -> String {
        let seconds = max(Int(ceil(date.timeIntervalSince(now))), 0)
        return String(format: "%02d sec", seconds)
    }
}
