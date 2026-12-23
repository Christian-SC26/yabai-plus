import CoreGraphics

/// The space of the example. It is added for it and removed again afterwards.
@MainActor
final class ExampleSpace {
    private var origin: Space?
    private var id: Int?

    func open() async throws {
        let before = try await Daemon.shared.spaces()
        origin = before.first(where: \.hasFocus)

        do {
            try await Daemon.shared.send(["space", "--create"])
        } catch {
            guard let origin else { throw error }
            try await MissionControl.addSpace(on: Daemon.shared.displayID(origin.display))
        }

        guard let space = await wait(for: { space in !before.contains { $0.id == space.id } }) else {
            throw Daemon.Failure(message: localized("macOS did not add a space.", "macOS не добавила пространство."))
        }

        id = space.id
        try await Daemon.shared.send(["space", String(space.index), "--layout", Layout.scroll.rawValue])
        _ = try? await Daemon.shared.send(["space", String(space.index), "--label", localized("Example", "Пример")])
        await focus(space.id)
    }

    func leave() async {
        if let origin { await focus(origin.id) }
    }

    func remove() async {
        guard let id, let spaces = try? await Daemon.shared.spaces(), let space = spaces.first(where: { $0.id == id }) else { return }
        do {
            try await Daemon.shared.send(["space", String(space.index), "--destroy"])
        } catch {
            let neighbors = spaces.filter { $0.display == space.display }
            guard let position = neighbors.firstIndex(of: space), let display = try? await Daemon.shared.displayID(space.display) else { return }
            try? await MissionControl.removeSpace(at: position, of: neighbors.count, on: display)
        }
    }

    // NOTE: it is refused for as long as Mission Control goes away, and done only a moment after it was accepted.
    private func focus(_ id: Int) async {
        var isAccepted = false
        _ = await wait { space in
            guard space.id == id else { return false }
            if !space.hasFocus, !isAccepted {
                isAccepted = (try? await Daemon.shared.send(["space", "--focus", String(space.index)])) != nil
            }
            return space.hasFocus
        }
    }

    private func wait(for condition: (Space) async -> Bool) async -> Space? {
        for _ in 0..<60 {
            for space in (try? await Daemon.shared.spaces()) ?? [] where await condition(space) {
                return space
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return nil
    }
}
