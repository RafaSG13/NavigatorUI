import UIKit

/// The `UINavigationController` behind every stack. It owns pop interception (back button and
/// swipe-back), custom transitions, and reports user-driven changes back to its ``Navigator``.
@MainActor
final class StackController: UINavigationController {
    let navigator: Navigator
    var onDismissAttempt: (@MainActor () -> Void)?

    /// One swipe is one touch sequence. The edge and full-width pop recognizers both see it, and
    /// they share one guard answer so a screen's guard runs once per swipe.
    private weak var swipeTouch: UITouch?
    private var swipeDecision: Bool?

    init(navigator: Navigator) {
        self.navigator = navigator
        super.init(nibName: nil, bundle: nil)
        delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("StackController is created in code only")
    }

    var hosts: [RouteHostingController] {
        viewControllers.compactMap { $0 as? RouteHostingController }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            // Its delegate stays UIKit's: UIKit uses it to coordinate the swipe with scroll views.
            interactiveContentPopGestureRecognizer?.addTarget(self, action: #selector(contentPopChanged(_:)))
        }
        #endif
    }

    /// Asks the top screen's guard whether a swipe-back may pop it. Within one touch sequence the
    /// first answer is reused, so the guard (and its `.popBlocked` event) runs once per swipe.
    func swipeAllowed() -> Bool {
        if let swipeDecision, swipeTouch != nil { return swipeDecision }
        let allowed = (topViewController as? RouteHostingController)?.allowsPop() ?? true
        if !allowed { navigator.context.emit(.popBlocked) }
        if swipeTouch != nil { swipeDecision = allowed }
        return allowed
    }

    private func isPopRecognizer(_ recognizer: UIGestureRecognizer) -> Bool {
        if recognizer === interactivePopGestureRecognizer { return true }
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            return recognizer === interactiveContentPopGestureRecognizer
        }
        #endif
        return false
    }

    private var isInteractivePopInProgress: Bool {
        var recognizers = [interactivePopGestureRecognizer]
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            recognizers.append(interactiveContentPopGestureRecognizer)
        }
        #endif
        return recognizers.contains { $0?.state == .began || $0?.state == .changed }
    }

    /// The full-width swipe (iOS 26+) is refused by cancelling it once it begins.
    @objc private func contentPopChanged(_ recognizer: UIGestureRecognizer) {
        guard recognizer.state == .began, !swipeAllowed() else { return }
        // Disabling cancels the gesture, so UIKit cancels the interactive pop.
        recognizer.isEnabled = false
        recognizer.isEnabled = true
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        navigator.controllerDidAppear(self)
    }

    /// UIKit logs warnings and skips work when asked to animate while off screen.
    func canAnimate(_ requested: Bool) -> Bool {
        requested && viewIfLoaded?.window != nil
    }

    /// Calls `completion` once UIKit has applied a stack change and finished its transition.
    ///
    /// UIKit defers a push or pop that is issued in the same run-loop turn as another one: the
    /// call returns, `viewControllers` is unchanged and there is no transition coordinator yet.
    /// Treating that as "done" would let the next operation start too early, so this waits
    /// (bounded; the queue watchdog is the final backstop) until `isApplied` holds.
    func afterApplied(
        animated: Bool,
        _ isApplied: @escaping @MainActor () -> Bool,
        _ completion: @escaping @MainActor () -> Void
    ) {
        waitUntilApplied(isApplied, attemptsLeft: 400) { [weak self] in
            self?.afterTransition(animated: animated, completion) ?? completion()
        }
    }

    private func waitUntilApplied(
        _ isApplied: @escaping @MainActor () -> Bool,
        attemptsLeft: Int,
        _ completion: @escaping @MainActor () -> Void
    ) {
        guard !isApplied(), attemptsLeft > 0 else { return completion() }
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(5)) { [weak self] in
            MainActor.assumeIsolated {
                self?.waitUntilApplied(isApplied, attemptsLeft: attemptsLeft - 1, completion) ?? completion()
            }
        }
    }

    /// Calls `completion` when the transition that was just started ends (immediately when there is none).
    private func afterTransition(animated: Bool, _ completion: @escaping @MainActor () -> Void) {
        guard animated, let coordinator = transitionCoordinator else { return completion() }
        coordinator.animate(alongsideTransition: nil) { _ in
            MainActor.assumeIsolated { completion() }
        }
    }

    func apply(_ presentation: Presentation) {
        switch presentation.kind {
        case .sheet(let detents, let showsGrabber, let isDismissDisabled, let onDismissAttempt):
            modalPresentationStyle = .pageSheet
            if let sheet = sheetPresentationController {
                sheet.detents = detents.map { $0 == .medium ? .medium() : .large() }
                sheet.prefersGrabberVisible = showsGrabber
            }
            isModalInPresentation = isDismissDisabled
            self.onDismissAttempt = onDismissAttempt
        case .fullScreen(let transition):
            modalPresentationStyle = .fullScreen
            switch transition {
            case .coverVertical: modalTransitionStyle = .coverVertical
            case .crossDissolve: modalTransitionStyle = .crossDissolve
            case .flipHorizontal: modalTransitionStyle = .flipHorizontal
            }
        }
        presentationController?.delegate = self
    }
}

extension StackController: UINavigationControllerDelegate {
    func navigationController(
        _ navigationController: UINavigationController,
        didShow viewController: UIViewController,
        animated: Bool
    ) {
        navigator.syncStack()
    }

    func navigationController(
        _ navigationController: UINavigationController,
        animationControllerFor operation: UINavigationController.Operation,
        from fromVC: UIViewController,
        to toVC: UIViewController
    ) -> (any UIViewControllerAnimatedTransitioning)? {
        if isInteractivePopInProgress {
            return nil
        }
        let screen = operation == .push ? toVC : fromVC
        return (screen as? RouteHostingController)?.transition?.animator(operation)
    }
}

extension StackController: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if isPopRecognizer(gestureRecognizer), touch !== swipeTouch {
            swipeTouch = touch
            swipeDecision = nil
        }
        return true
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard isPopRecognizer(gestureRecognizer) else { return true }
        guard viewControllers.count > 1 else { return false }
        return swipeAllowed()
    }
}

extension StackController: UIAdaptivePresentationControllerDelegate {
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        navigator.interactiveDismissDidFinish()
    }

    func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) {
        onDismissAttempt?()
    }
}
