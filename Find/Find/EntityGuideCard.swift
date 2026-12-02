import SwiftUI

/// A guide in regular search ("gifts seattle", "clothing charlotte"; web:
/// find-guide-card): the guide's own words and its first few shops, with the
/// full guide and the usual results one tap away. Guides list independent
/// shops only, so the search is never replaced, only led by the guide. A
/// shop's name searches it in Find (guide shops get their store page);
/// Full guide opens the app's own Guides screen on this guide.
struct EntityGuideCard: View {
    let entity: FindEntity
    let fetch: @Sendable (String) async -> Data?
    let onSearch: (String) -> Void
    let onOpenGuide: (String) -> Void
    @StateObject private var sections = EntitySections()
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL

    /// Shops on the card; the rest are in the full guide.
    private static let shopsOnCard = 6

    private var guide: FindGuide? { sections.value("guide", as: FindGuide.self) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                EntityTagChips(tags: [FindEntityTag(text: "16Ahead guide", tone: "violet")]
                    + [guide?.category, guide?.countLabel].compactMap { $0 }.filter { !$0.isEmpty }.map { FindEntityTag(text: $0, tone: "plain") })
                EntityIdentityRow(name: guide?.title ?? entity.name, meta: guide.map { ["Independent only", $0.reviewed.isEmpty ? nil : "Reviewed \($0.reviewed)"].compactMap { $0 }.joined(separator: " · ") } ?? "") {
                    logo
                }
            }

            if sections.isLoading("guide") {
                EntitySkeleton(height: 260, radius: 20)
            } else if let guide {
                if !guide.intro.isEmpty {
                    Text(guide.intro)
                        .font(Theme.font(17))
                        .foregroundStyle(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(spacing: 10) {
                    ForEach(Array(guide.shops.prefix(Self.shopsOnCard))) { shop in
                        shopRow(shop, guide: guide)
                    }
                }
                EntityActionTiles(actions: actions(guide))
            } else {
                Text("The guide couldn't be loaded. More results has other shops.")
                    .font(Theme.font(15))
                    .foregroundStyle(Theme.muted)
            }
        }
        .task { await sections.load(["guide"], fetch: fetch) }
    }

    private var logo: some View {
        let tint = guide.map { FindGuideTint($0.colors, scheme: scheme) }
        return Text(guide?.emoji ?? "🗺️")
            .font(.system(size: 34))
            .frame(width: 64, height: 64)
            .background(tint?.background ?? Theme.surface2, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .accessibilityHidden(true)
    }

    private func actions(_ guide: FindGuide) -> [EntityAction] {
        let more = max(0, guide.shops.count - Self.shopsOnCard)
        return [
            EntityAction(more > 0 ? "Full guide · \(more) more" : "Full guide", systemImage: "map.fill") { onOpenGuide(guide.path) },
            EntityAction("Add your shop", systemImage: "storefront", url: guide.addShopUrl),
        ].compactMap { $0 }
    }

    private func shopRow(_ shop: FindGuideShop, guide: FindGuide) -> some View {
        HStack(spacing: 0) {
            Button { onSearch("\(shop.name) \(shop.city.isEmpty ? guide.city : shop.city)") } label: {
                HStack(spacing: 12) {
                    photo(shop.imageUrl, emoji: guide.emoji)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(shop.name)
                            .font(Theme.font(16, weight: .bold))
                            .foregroundStyle(Theme.text)
                            .lineLimit(2)
                        Text(shop.summary)
                            .font(Theme.font(14))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Find \(shop.name)")

            if let url = URL(string: shop.url) {
                Button { openURL(url) } label: {
                    Image(systemName: "arrow.up.right.square")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                        .frame(width: 48)
                        .frame(maxHeight: .infinity)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(shop.name) website")
            }
        }
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func photo(_ link: String?, emoji: String) -> some View {
        Theme.surface2
            .frame(width: 64, height: 64)
            .overlay {
                AsyncImage(url: link.flatMap { URL(string: $0) }) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        Text(emoji).font(.system(size: 24))
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
