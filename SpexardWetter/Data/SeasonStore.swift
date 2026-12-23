import Foundation
import SwiftUI

/// Winter data for the start screen: ice on the roads (October to April) and white Christmas (1 to 26
/// December). Asked only in their season; without an answer the start screen shows nothing.
@MainActor
final class SeasonStore: ObservableObject {
    static let shared = SeasonStore()

    @Published private(set) var road: RoadResponse?
    @Published private(set) var winter: WinterResponse?
    private var roadDate: Date?
    private var winterDate: Date?
    private var loading = false

    private init() {}

    /// Ice or frost on the road from now on (nil = none, out of season, or the hours are over).
    var roadNotice: RoadResponse.Notice? {
        guard let road, road.aktiv != false, let notice = road.hinweis, !notice.isOver(at: road.reference) else { return nil }
        return notice
    }

    /// Example data are of different days: the winter ones only with `-scenario glaette`.
    private static var mockWinter: Bool { APIClient.mockScenario == "glaette" }

    static func roadSeason(_ date: Date = Date()) -> Bool {
        if APIClient.isMock { return mockWinter }
        let month = Fmt.calendar.component(.month, from: date)
        return month >= 10 || month <= 4
    }

    static func christmasSeason(_ date: Date = Date()) -> Bool {
        if APIClient.isMock { return mockWinter }
        let parts = Fmt.calendar.dateComponents([.month, .day], from: date)
        return parts.month == 12 && (parts.day ?? 31) <= 26
    }

    func refresh() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        if Self.roadSeason() {
            if Self.isOld(roadDate, 1800), let r: Fetched<RoadResponse> = try? await APIClient().fetch(.road) {
                // an old answer must not warn as if it were current
                road = r.fromCache && Date().timeIntervalSince(r.date) > 6 * 3600 ? nil : r.value
                roadDate = r.fromCache ? nil : r.date
            }
        } else {
            road = nil
        }
        if Self.christmasSeason() {
            if Self.isOld(winterDate, 3 * 3600), let r: Fetched<WinterResponse> = try? await APIClient().fetch(.winter) {
                winter = r.value
                winterDate = r.fromCache ? nil : r.date
            }
        } else {
            winter = nil
        }
    }

    private static func isOld(_ date: Date?, _ maxAge: TimeInterval) -> Bool {
        guard let date else { return true }
        return Date().timeIntervalSince(date) > maxAge
    }
}
