import Foundation
import SwiftUI
import UIKit

/// Loads one endpoint for a screen and keeps the last answer while it reloads. Switching the
/// endpoint (e.g. another model) shows the stored answer of the new one at once; without one the
/// old answer stays (dimmed by the screen) until the new one arrives, and goes when that fails.
@MainActor
final class Loader<T: Decodable>: ObservableObject {
    @Published private(set) var value: T?
    @Published private(set) var error: String?
    @Published private(set) var loading = false
    /// When the server gave the shown answer.
    @Published private(set) var date: Date?
    /// The request failed; the shown answer is the stored one from `date`.
    @Published private(set) var fromCache = false
    /// Why the stored answer is shown (nil = fresh).
    @Published private(set) var problem: FetchProblem?
    @Published private(set) var endpoint: Endpoint?
    /// Endpoint of the shown answer.
    private var shown: Endpoint?

    /// A stored answer younger than this appears without a word while the server is asked.
    private static var quietAge: TimeInterval { 900 }

    init() {}

    func load(_ endpoint: Endpoint) async {
        if endpoint != self.endpoint {
            self.endpoint = endpoint
            error = nil
        }
        // show the stored answer at once (with its own "Stand") while the server is asked
        if value == nil || shown != endpoint, let stored: Fetched<T> = APIClient.cached(endpoint) {
            value = stored.value
            date = stored.date
            shown = endpoint
            fromCache = false
            problem = nil
        }
        loading = true
        // an old answer must not look current when the server takes its time
        let note = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled else { return }
            self?.markOld(endpoint)
        }
        defer {
            note.cancel()
            loading = false
        }
        do {
            let result: Fetched<T> = try await APIClient().fetch(endpoint)
            guard endpoint == self.endpoint else { return }
            value = result.value
            date = result.date
            shown = endpoint
            fromCache = result.fromCache
            problem = result.problem
            error = nil
            if !result.fromCache { Haptics.refreshed() }
        } catch {
            guard endpoint == self.endpoint, !APIClient.isCancellation(error) else { return }
            self.error = error.localizedDescription
            if shown != endpoint {
                // never leave the answer of the previous choice under the new one
                value = nil
                date = nil
                fromCache = false
                problem = nil
            } else {
                fromCache = value != nil
                problem = value == nil ? nil : FetchProblem(error)
            }
        }
    }

    private func markOld(_ endpoint: Endpoint) {
        guard loading, shown == endpoint, let date, Date().timeIntervalSince(date) > Self.quietAge else { return }
        fromCache = true
        problem = .asking
    }

    /// Load only when nothing is shown yet or the answer is older than `maxAge` seconds.
    func loadIfNeeded(_ endpoint: Endpoint, maxAge: TimeInterval = 300) async {
        if endpoint == self.endpoint, value != nil, let date, Date().timeIntervalSince(date) < maxAge, !fromCache { return }
        await load(endpoint)
    }

    func reload() async {
        guard let endpoint else { return }
        await load(endpoint)
    }

    /// Coming back to the app (`reloadOnReturn`): asks again when the answer is older than `maxAge` seconds.
    func reloadIfOld(_ maxAge: TimeInterval) async {
        guard let endpoint else { return }
        await loadIfNeeded(endpoint, maxAge: maxAge)
    }
}

/// Light feedback when fresh data arrived after a pull to refresh.
enum Haptics {
    @MainActor private static var lastRefresh = Date.distantPast
    @MainActor private static var armed = false

    /// Call when the user starts a refresh; the next successful load gives a short tick.
    @MainActor static func armRefresh() {
        armed = true
    }

    @MainActor static func refreshed() {
        guard armed else { return }
        armed = false
        guard Date().timeIntervalSince(lastRefresh) > 1 else { return }
        lastRefresh = Date()
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    @MainActor static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }
}
