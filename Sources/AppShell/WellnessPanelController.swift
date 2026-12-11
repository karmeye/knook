import AppKit
import Core
import SwiftUI

@MainActor
final class WellnessPanelController {
    private var panel: NSPanel?
    private var dismissTask: Task<Void, Never>?
    private var hostingController: NSHostingController<WellnessPanelView>?

    func show(event: WellnessReminderEvent) {
        guard !isVisible else { return }

        dismissTask?.cancel()
        dismissTask = nil

        let panel = panel ?? makePanel()
        let hostingController = NSHostingController(rootView: WellnessPanelView(event: event) { [weak self] in
            self?.hide()
        })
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
        panel.contentView = contentView
        let fittedSize = hostingController.sizeThatFits(in: CGSize(width: 340, height: CGFloat.greatestFiniteMagnitude))
        panel.setContentSize(NSSize(width: 340, height: ceil(fittedSize.height) + 2))
        self.hostingController = hostingController
        self.panel = panel

        let screen = activeScreen.visibleFrame
        let margin: CGFloat = 20
        panel.setFrameOrigin(NSPoint(
            x: screen.maxX - panel.frame.width - margin,
            y: screen.maxY - panel.frame.height - margin
        ))
        panel.orderFrontRegardless()

        if let seconds = event.panelDuration.seconds {
            dismissTask = Task { @MainActor [weak self] in
                do {
                    try await Task.sleep(for: .seconds(seconds))
                } catch {
                    return
                }
                self?.hide()
            }
        }
    }

    func hide() {
        dismissTask?.cancel()
        dismissTask = nil
        panel?.orderOut(nil)
    }

    var isVisible: Bool {
        panel?.isVisible == true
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

private struct WellnessPanelView: View {
    let event: WellnessReminderEvent
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label(event.title, systemImage: event.kind == .posture ? "figure.seated.side" : "eye")
                    .font(.title2)
                Spacer(minLength: 8)
                TimelineView(.everyMinute) { context in
                    Text(context.date, format: .dateTime.hour().minute())
                        .font(.title3.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            Text(event.body)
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
}
