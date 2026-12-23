import SwiftUI

/// Card that leads from one page of "Mehr" to another, with a sentence of its own if there is one.
struct PageLinkRow: View {
    let page: MoreDestination
    var title: String?
    var text: String?

    init(_ page: MoreDestination, title: String? = nil, text: String? = nil) {
        self.page = page
        self.title = title
        self.text = text
    }

    var body: some View {
        NavigationLink(value: page) {
            HStack(spacing: 12) {
                Image(systemName: page.systemImage).font(.title3).frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title ?? page.title).font(.subheadline.weight(.semibold))
                    Text(Fmt.keepUnits(text ?? page.subtitle)).font(.footnote).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).opacity(0.6)
            }
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
        .card()
    }
}
