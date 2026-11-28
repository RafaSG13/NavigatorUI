import NavigatorUI
import SwiftUI

/// Collects navigation events and modal callbacks so screens can show them.
@MainActor
final class EventLog: ObservableObject {
    @Published private(set) var lines: [String] = []
    @Published private(set) var onDismissCalls = 0
    @Published private(set) var dismissAttempts = 0

    func recordOnDismiss() { onDismissCalls += 1 }

    func recordDismissAttempt() { dismissAttempts += 1 }

    func record(_ event: NavigationEvent) {
        let line: String
        switch event {
        case .stackChanged(let routes): line = "stack: \(routes.map(\.description).joined(separator: " > "))"
        case .presented(let route): line = "presented \(route)"
        case .dismissed(let route): line = "dismissed \(route.map(\.description) ?? "-")"
        case .popBlocked: line = "pop blocked by guard"
        case .deepLink(let url, let handled): line = "\(handled ? "open" : "unhandled") \(url.absoluteString)"
        case .failure(let message): line = "FAILURE \(message)"
        }
        lines = Array((lines + [line]).suffix(6))
    }
}

/// Set only above `NavigationRoot`; the Lab screen shows whether SwiftUI environment reaches UIKit-hosted screens.
private struct OutsideProbeKey: EnvironmentKey {
    static let defaultValue = "not inherited"
}

extension EnvironmentValues {
    var outsideProbe: String {
        get { self[OutsideProbeKey.self] }
        set { self[OutsideProbeKey.self] = newValue }
    }
}

@main
struct ExampleApp: App {
    @StateObject private var navigator = Navigator()
    @StateObject private var log = EventLog()

    var body: some Scene {
        WindowGroup {
            NavigationRoot(
                navigator: navigator,
                registry: AppNavigation.registry,
                deepLinks: AppNavigation.deepLinks,
                root: AppRoute.home
            )
            // Injected per screen, so it does not depend on environment inheritance through UIKit hosting.
            .decorateScreens { $0.environmentObject(log) }
            // Deliberately not in decorateScreens: the Lab screen shows that it still arrives.
            .environment(\.outsideProbe, "inherited")
            .onAppear { navigator.eventHandler = { log.record($0) } }
        }
    }
}
