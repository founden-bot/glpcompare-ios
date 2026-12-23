import SwiftUI

/// One seller's price: what it is, what it ties the person to, how it compares with what they pay, and the way to the seller.
struct OfferView: View {
    @EnvironmentObject private var book: PriceBook
    @EnvironmentObject private var plan: MyPlan
    @Environment(\.openURL) private var openURL
    let offer: Offer
    @State private var showingOptions = false

    private var need: Need { Need(medicine: offer.medicine.key, dose: offer.dose, state: plan.profile?.need.state ?? "") }
    private var others: [Offer] { book.prices(need).filter { $0.seller.slug == offer.seller.slug && $0.id != offer.id } }

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    SellerMark(seller: offer.seller, size: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(offer.seller.name).font(.headline)
                        Text("\(offer.medicine.name) \(offer.doseLabel)").font(.subheadline).foregroundStyle(Color.secondary)
                    }
                }
                .padding(.vertical, 4)
                VStack(alignment: .leading, spacing: 4) {
                    Text(offer.row.price).font(.title2.weight(.semibold))
                    if let cost = offer.cost { Text("About \(usd(cost)) per 30 days").font(.subheadline) }
                    if let words = against { Text(words).font(.subheadline) }
                    Text("Read on \(offer.row.source), \(dayWords(offer.row.read))").font(.footnote).foregroundStyle(Color.secondary)
                }
                .padding(.vertical, 4)
            }
            Section {
                WideButton(title: offer.linked ? "See this offer" : "See your options") {
                    if offer.linked { open(offer) } else {
                        Count.add(.optionsShown)
                        showingOptions = true
                    }
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } footer: {
                if offer.linked { Text("Opens this price on glpcompare.co in your browser, with the way on to \(offer.seller.name). You order from the seller, not in this app.") }
            }
            Section("Before you order") {
                if let plan = offer.plan { LabeledContent("Plan", value: plan) }
                LabeledContent(book.stateName(need.state), value: offer.service == .yes ? "Served" : "Seller does not say")
                if let months = offer.row.months, months > 1, let cost = offer.cost {
                    // A plan's month is four weekly doses, or thirty tablets: $125 a month for 3 months is $375, as its seller bills it.
                    LabeledContent("Whole plan", value: "About \(usd(cost / 30 * (offer.medicine.isTablet ? 30 : 28) * months))")
                }
                if !offer.terms.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("What the price depends on")
                        Text(offer.terms.prefix(1).uppercased() + offer.terms.dropFirst()).font(.subheadline).foregroundStyle(Color.secondary)
                    }
                }
                if !offer.medicine.approved {
                    Text("Compounded medicine is mixed by a pharmacy for each prescription. FDA does not approve it or check it before it is sold.").font(.subheadline)
                }
                Text("You need a prescription. A licensed clinician decides whether to prescribe, and at which dose. Talk to yours before you change seller, medicine or dose.").font(.subheadline)
            }
            if !others.isEmpty {
                Section("More plans at \(offer.seller.name)") {
                    ForEach(others) { other in NavigationLink(value: other) { OfferRow(offer: other) } }
                }
            }
        }
        .navigationTitle(offer.seller.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if var profile = plan.profile, profile.need == need {
                Button(profile.seller == offer.seller.slug ? "You buy here" : "I buy here") {
                    profile.seller = profile.seller == offer.seller.slug ? nil : offer.seller.slug
                    plan.set(profile)
                }
            }
        }
        .sheet(isPresented: $showingOptions) {
            OptionsSheet(offer: offer, options: book.options(need, besides: offer.seller.slug)) { picked in
                showingOptions = false
                open(picked)
            }
        }
    }

    private var against: String? {
        guard let profile = plan.profile, profile.need == need, let paying = profile.payingPer30, let cost = offer.cost, gap(paying, cost) >= 1 else { return nil }
        return cost < paying ? "\(usd(gap(paying, cost))) less than you pay now" : "\(usd(gap(paying, cost))) more than you pay now"
    }

    private func open(_ offer: Offer) {
        Count.add(.offerOpened)
        openURL(Site.offer(offer))
    }
}

/// What a person can go on to when glpcompare.co has no link to the seller they picked.
struct OptionsSheet: View {
    let offer: Offer
    let options: [Offer]
    let open: (Offer) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if options.isEmpty {
                    Section {
                        Text("We read this price on \(offer.row.source). Look for \(offer.medicine.name) there, and check the total before you pay.")
                    } header: { Text("Where to find it") }
                } else {
                    Section {
                        ForEach(options) { option in
                            Button { open(option) } label: { OfferRow(offer: option, naming: true).foregroundStyle(Color.primary) }
                        }
                    } header: { Text("Your best options for \(offer.doseLabel)") } footer: {
                        Text(options.contains { $0.medicine != offer.medicine }
                             ? "Compounded medicine is a different product from \(offer.medicine.name). Ask your prescriber which is right for you."
                             : "\(offer.seller.name)'s own price is on \(offer.row.source).")
                    }
                }
            }
            .navigationTitle(offer.seller.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}
