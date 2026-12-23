import CoreSpotlight
import Foundation
import UniformTypeIdentifiers

/// Pages and glossary entries in the search of the iPhone ("Satellit", "CAPE").
enum SpotlightIndex {
    private static let versionKey = "spotlightStand"
    private static let termPrefix = "begriff:"

    /// Written again only when the app or the number of entries changed.
    @MainActor
    static func update() async {
        guard !APIClient.isMock, CSSearchableIndex.isIndexingAvailable() else { return }
        let entries = Glossary.shared.entries
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        let version = "\(build)/\(entries.count)"
        guard UserDefaults.standard.string(forKey: versionKey) != version else { return }

        var items: [CSSearchableItem] = [
            item(id: "spexardwetter://radar", domain: "seiten", title: "Regenradar", text: "Radar und Prognose für zwei Stunden", words: ["Regen", "Radar"]),
            item(id: "spexardwetter://bericht", domain: "seiten", title: "Wetterbericht", text: "Heute, Wochenende und Woche", words: ["Bericht", "Vorhersage"]),
            item(id: "spexardwetter://wetter", domain: "seiten", title: "Rennrad-Fenster", text: "Die besten Stunden heute und morgen, auf der Startseite", words: ["Rennrad", "Fahrrad", "Radfahren"]),
        ]
        for page in MoreDestination.allCases {
            items.append(item(id: "spexardwetter://\(page.rawValue)", domain: "seiten", title: page.title, text: page.subtitle, words: ["Wetter", page.title] + page.searchWords))
        }
        for entry in entries {
            items.append(item(id: termPrefix + entry.id, domain: "lexikon", title: entry.begriff, text: entry.kurz, words: [entry.begriff] + (entry.aliase ?? [])))
        }
        let index = CSSearchableIndex.default()
        do {
            try await index.deleteAllSearchableItems()
            try await index.indexSearchableItems(items)
            UserDefaults.standard.set(version, forKey: versionKey)
        } catch {
            // the search is an extra: the next start tries again
        }
    }

    private static func item(id: String, domain: String, title: String, text: String, words: [String]) -> CSSearchableItem {
        let attributes = CSSearchableItemAttributeSet(contentType: UTType.text)
        attributes.title = title
        attributes.contentDescription = text
        attributes.keywords = words
        return CSSearchableItem(uniqueIdentifier: id, domainIdentifier: domain, attributeSet: attributes)
    }

    /// Glossary id of a tapped hit, nil for a page.
    static func term(_ identifier: String) -> String? {
        identifier.hasPrefix(termPrefix) ? String(identifier.dropFirst(termPrefix.count)) : nil
    }
}
