import Observation

@MainActor
@Observable
final class WelcomeModel {
    private(set) var hasAccess = app_has_access()
    private(set) var hasSeparateSpaces = app_has_separate_spaces()

    var isReady: Bool { hasAccess && hasSeparateSpaces }

    func update() {
        hasAccess = app_has_access()
        hasSeparateSpaces = app_has_separate_spaces()
    }
}
