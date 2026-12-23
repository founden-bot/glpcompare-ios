import SwiftUI
import UIKit

extension Color {
    /// The site's button blue. Named, since the system's own blue stands in for the catalogue's accent on some versions of iOS.
    static let brand = Color("AccentColor")
}

/// The seller's own mark on a white tile: from the app, else from glpcompare.co, else its first letters.
struct SellerMark: View {
    let seller: Seller
    var size: CGFloat = 40

    private var letters: String {
        seller.name.split { " ./-(".contains($0) }.prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
    }

    var body: some View {
        Group {
            if let image = UIImage(named: "logo-\(seller.slug).png") {
                tile(Image(uiImage: image))
            } else if seller.logo {
                AsyncImage(url: Site.logo(seller.slug)) { phase in
                    if let image = phase.image { tile(image) } else { monogram }
                }
            } else {
                monogram
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous).strokeBorder(Color(.separator), lineWidth: 0.5))
        .accessibilityHidden(true)
    }

    private func tile(_ image: Image) -> some View {
        image.resizable().scaledToFit().padding(size * 0.1).frame(width: size, height: size).background(Color.white)
    }

    private var monogram: some View {
        Text(letters).font(.system(size: size * 0.36, weight: .semibold)).foregroundStyle(Color.secondary)
            .frame(width: size, height: size).background(Color(.tertiarySystemFill))
    }
}

/// One seller's line: who, what it charges in its own words, and what 30 days come to.
struct OfferRow: View {
    let offer: Offer
    /// Set where a list mixes medicines, or stands beside another one.
    var naming = false
    var mine = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            SellerMark(seller: offer.seller)
            VStack(alignment: .leading, spacing: 2) {
                Text(offer.seller.name).font(.body.weight(.semibold))
                if naming {
                    Text(offer.medicine.approved ? offer.medicine.name : "\(offer.medicine.name), not FDA-approved").font(.footnote).foregroundStyle(Color.secondary)
                }
                if let plan = offer.plan { Text(plan).font(.footnote).foregroundStyle(Color.secondary) }
                if mine { Text("You buy here").font(.footnote.weight(.medium)) }
                if offer.service == .unknown { Text("Ask if it serves your state").font(.footnote).foregroundStyle(Color.secondary) }
            }
            Spacer(minLength: 4)
            if let cost = offer.cost {
                VStack(alignment: .trailing, spacing: 1) {
                    Text(usd(cost)).font(.title3.weight(.semibold)).monospacedDigit()
                    Text("30 days").font(.caption).foregroundStyle(Color.secondary)
                }
            } else {
                Text(offer.shortPrice).font(.subheadline.weight(.semibold)).multilineTextAlignment(.trailing).frame(maxWidth: 110, alignment: .trailing)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

/// Every seller of a dose: those whose price says what 30 days cost, lowest first, then those whose price leaves that open.
struct SellerSections: View {
    let offers: [Offer]
    var mine: String?

    var body: some View {
        let ranked = offers.filter { $0.cost != nil }
        let open = offers.filter { $0.cost == nil }
        if !ranked.isEmpty || open.isEmpty {
            Section {
                rows(ranked)
                if ranked.isEmpty { Text("No seller we read lists this dose with these choices.").foregroundStyle(Color.secondary) }
            } header: { Text("\(ranked.count) \(ranked.count == 1 ? "seller" : "sellers"), lowest first") } footer: { if open.isEmpty { ListFooter() } }
        }
        if !open.isEmpty {
            Section { rows(open) } header: { Text("Full cost not stated") } footer: {
                VStack(alignment: .leading, spacing: 8) {
                    Text("These prices leave out a fee, or do not say how long the plan is.")
                    ListFooter()
                }
            }
        }
    }

    private func rows(_ offers: [Offer]) -> some View {
        ForEach(offers) { offer in NavigationLink(value: offer) { OfferRow(offer: offer, mine: offer.seller.slug == mine) } }
    }
}

/// Every plan, or only those billed month to month with no membership fee.
struct PlanFilter: View {
    @Binding var monthly: Bool

    var body: some View {
        Picker("Plans", selection: $monthly) {
            Text("Every plan").tag(false)
            Text("Month to month").tag(true)
        }
        .pickerStyle(.segmented)
    }
}

/// The one line the app says about partner links, under a list of sellers.
struct ListFooter: View {
    @EnvironmentObject private var book: PriceBook

    var body: some View {
        Text("Prices read on each seller's own page, newest \(dayWords(book.file.checked)). \(book.file.disclosure)")
    }
}

/// A big button across the screen.
struct WideButton: View {
    let title: String
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) { Text(title).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6) }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(disabled)
    }
}
