import AppKit
import Core
import SwiftUI

@MainActor
final class AppWindowCoordinator: WindowCoordinator {
    private weak var model: AppModel?
    private let onboardingFlowController: OnboardingFlowWindowController
    private let breakOverlayController: BreakOverlayWindowController
    private let panelController: PanelController<StackPanelID>
    private let contextualHintController = ContextualHintController()
    private(set) var currentBreakOverlaySessionID: UUID?

    init(
        model: AppModel,
        onboardingFlowController: OnboardingFlowWindowController,
        breakOverlayController: BreakOverlayWindowController,
        panelController: PanelController<StackPanelID>
        ) {
        self.model = model
        self.onboardingFlowController = onboardingFlowController
        self.breakOverlayController = breakOverlayController
        self.panelController = panelController
    }

    func show(_ route: WindowRoute) {
        switch route {
        case .onboardingFlow:
            showOnboardingFlow()
        case .settings:
            break
        case let .wellnessReminder(kind):
            guard !onboardingFlowController.isVisible,
                  model?.latestState.activeBreak == nil,
                  let event = model?.pendingWellnessEvent,
                  event.kind == kind
            else { return }
            contextualHintController.hide()
            panelController.show(
                id: .wellness(event.kind),
                title: event.title,
                body: event.body,
                duration: event.panelDuration.seconds,
                countdownDate: nil
            )
        case let .breakHint(breakDate, kind):
            guard !onboardingFlowController.isVisible,
                  model?.latestState.activeBreak == nil,
                  model?.pendingBreakHintDate == breakDate
            else { return }
            contextualHintController.hide()
            panelController.show(
                id: .breakHint(breakDate),
                title: kind == .long ? "Long break starting soon" : "Short break starting soon",
                body: "Finish what you are doing. This app will become unavailable during your break.",
                duration: 10,
                countdownDate: breakDate
            )
        case let .contextualHint(kind):
            guard !onboardingFlowController.isVisible else { return }
            if model?.pendingWellnessEvent != nil {
                for kind in WellnessReminderKind.allCases {
                    panelController.hide(id: .wellness(kind))
                }
            }
            contextualHintController.show(kind: kind)
        case let .breakOverlay(session):
            guard !onboardingFlowController.isVisible else { return }
            panelController.hideAll()
            contextualHintController.hide()
            breakOverlayController.show(session: session)
        }
    }

    func hide(_ route: WindowRoute) {
        switch route {
        case .onboardingFlow:
            onboardingFlowController.hide()
        case .settings:
            break
        case let .wellnessReminder(kind):
            panelController.hide(id: .wellness(kind))
        case let .breakHint(breakDate, _):
            panelController.hide(id: .breakHint(breakDate))
        case .contextualHint:
            contextualHintController.hide()
        case .breakOverlay:
            breakOverlayController.hide()
        }
    }

    func hideAllTransientWindows() {
        panelController.hideAll()
        contextualHintController.hide()
        hideBreakOverlay()
    }

    func isVisible(_ route: WindowRoute) -> Bool {
        switch route {
        case .onboardingFlow:
            onboardingFlowController.isVisible
        case .settings:
            false
        case let .wellnessReminder(kind):
            panelController.isVisible(id: .wellness(kind))
        case let .breakHint(breakDate, _):
            panelController.isVisible(id: .breakHint(breakDate))
        case .contextualHint:
            contextualHintController.isVisible
        case .breakOverlay:
            false
        }
    }

    func showBreakOverlay(session: BreakSession) {
        guard !onboardingFlowController.isVisible else { return }
        panelController.hideAll()
        contextualHintController.hide()
        breakOverlayController.show(session: session)
        currentBreakOverlaySessionID = session.id
    }

    func hideBreakOverlay() {
        hideBreakOverlay(completion: {})
    }

    func hideBreakOverlay(completion: @escaping @MainActor () -> Void) {
        // The controller calls this completion only after the fade-out finished
        // and the window was ordered out and released.
        breakOverlayController.hide { [weak self] in
            self?.model?.handleBreakOverlayDismissalCompleted()
            completion()
        }
        currentBreakOverlaySessionID = nil
    }

    var isBreakOverlayVisible: Bool {
        breakOverlayController.isVisible
    }

    private func showOnboardingFlow() {
        hideAllTransientWindows()
        onboardingFlowController.show { [weak self] preset in
            self?.model?.finishOnboardingFlow(preset: preset)
        }
    }
}

@MainActor
final class ContextualHintController {
    private var panel: NSPanel?
    private var hideTask: Task<Void, Never>?

    func show(kind: HintKind) {
        hideTask?.cancel()
        let panel = panel ?? makePanel()
        let screen = activeScreen.visibleFrame
        let margin: CGFloat = 20
        panel.setFrameOrigin(NSPoint(
            x: screen.maxX - panel.frame.width - margin,
            y: screen.maxY - panel.frame.height - margin
        ))
        panel.contentView = NSHostingView(rootView: ContextualHintView(kind: kind))
        panel.orderFrontRegardless()
        self.panel = panel
        hideTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(5))
            self?.hide()
        }
    }

    func hide() {
        hideTask?.cancel()
        hideTask = nil
        panel?.orderOut(nil)
    }

    var isVisible: Bool {
        panel?.isVisible == true
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 280, height: 140),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.collectionBehavior = [.canJoinAllSpaces, .transient]
        return panel
    }
}

private struct ContextualHintView: View {
    let kind: HintKind

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(kind.title, systemImage: kind.symbolName)
                .font(.headline)
            Text(kind.body)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(8)
    }
}
