import SwiftUI

/// Home: when the next refill is due, what the person pays, and what the same dose costs elsewhere today.
struct RefillView: View {
    @EnvironmentObject private var book: PriceBook
    @EnvironmentObject private var plan: MyPlan
    let profile: Profile
    @State private var logging = false
    @State private var editing = false

    private var medicine: Medicine? { book.medicine(profile.need.medicine) }
    private var doseLabel: String { medicine?.doses.first { $0.dose == profile.need.dose }?.label ?? "" }

    var body: some View {
        let all = book.sellers(profile.need)
        let monthly = book.sellers(profile.need, monthly: true)
        let ranked = all.filter { $0.cost != nil }
        let first = Array((ranked.isEmpty ? all : ranked).prefix(3))
        let second = Array(monthly.filter { offer in !first.contains { $0.seller.slug == offer.seller.slug } }.prefix(3))
        let linkedShown = (first + second).contains(where: \.linked)
        let options = linkedShown ? [] : book.options(profile.need)

        NavigationStack {
            List {
                Section { due }
                if let paying = profile.payingPer30, let lowest = all.first?.cost { Section { difference(paying, lowest) } }
                if all.isEmpty {
                    Section {
                        ContentUnavailableView("No price for this dose", systemImage: "tag.slash",
                                               description: Text("None of the sellers we read lists this dose for \(book.stateName(profile.need.state)) right now."))
                    }
                }
                if !first.isEmpty {
                    Section {
                        ForEach(first) { offer in NavigationLink(value: offer) { OfferRow(offer: offer) } }
                        if all.count > first.count {
                            NavigationLink(value: profile.need) { Text("See all \(all.count) sellers").font(.body.weight(.medium)).foregroundStyle(Color.brand) }
                        }
                    } header: { Text("\(ranked.isEmpty ? "Prices" : "Lowest") for \(doseLabel) in \(book.stateName(profile.need.state))") }
                }
                if !options.isEmpty { choices("Your best options", options, naming: true) }
                if !second.isEmpty { choices("Month to month, no membership", second, naming: false) }
                Section {} footer: { ListFooter() }
            }
            .listSectionSpacing(.compact)
            .navigationTitle("Your refill")
            .navigationDestination(for: Offer.self) { OfferView(offer: $0) }
            .navigationDestination(for: Need.self) { SellerList(need: $0) }
            .refreshable { await book.refresh(force: true) }
            .sheet(isPresented: $logging) { LogRefill(profile: profile) }
            .sheet(isPresented: $editing) { NavigationStack { PlanForm(profile: profile) } }
        }
    }

    private func choices(_ title: String, _ offers: [Offer], naming: Bool) -> some View {
        Section { ForEach(offers) { offer in NavigationLink(value: offer) { OfferRow(offer: offer, naming: naming) } } } header: { Text(title) }
    }

    private var due: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(headline).font(.title.bold())
                if let next = profile.nextRefill {
                    Text(next.formatted(.dateTime.weekday(.wide).month(.wide).day())).foregroundStyle(Color.secondary)
                }
                Text("\(medicine?.name ?? "Your medicine") \(doseLabel)").foregroundStyle(Color.secondary)
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: 10) {
                if profile.nextRefill != nil {
                    Button("I refilled") { logging = true }.buttonStyle(.borderedProminent)
                } else {
                    Button("Add my refill date") { editing = true }.buttonStyle(.borderedProminent)
                }
                Button("Change") { editing = true }.buttonStyle(.bordered)
            }
        }
        .padding(.vertical, 6)
    }

    private var headline: String {
        guard let next = profile.nextRefill else { return "Today's prices for you" }
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: Date()), to: calendar.startOfDay(for: next)).day ?? 0
        switch days {
        case 0: return "Refill due today"
        case 1: return "Refill due tomorrow"
        case 2...: return "Refill in \(days) days"
        default: return "Refill was due \(-days) \(days == -1 ? "day" : "days") ago"
        }
    }

    private func difference(_ paying: Double, _ lowest: Double) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                figure("You pay", paying)
                Spacer()
                figure("Lowest today", lowest)
                Spacer()
                figure(paying >= lowest ? "Difference" : "You pay less", gap(paying, lowest))
            }
            Text("Each per 30 days. Read what a price commits you to before you switch.").font(.footnote).foregroundStyle(Color.secondary)
        }
        .padding(.vertical, 4)
    }

    private func figure(_ label: String, _ amount: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.footnote).foregroundStyle(Color.secondary)
            Text(usd(amount)).font(.title2.weight(.semibold)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

/// Every seller of one dose in one state, lowest first.
struct SellerList: View {
    @EnvironmentObject private var book: PriceBook
    @EnvironmentObject private var plan: MyPlan
    let need: Need
    @State private var monthly = false

    var body: some View {
        let offers = book.sellers(need, monthly: monthly)
        List {
            Section {
                PlanFilter(monthly: $monthly).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
            }
            SellerSections(offers: offers, mine: plan.profile?.seller)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var title: String {
        guard let medicine = book.medicine(need.medicine) else { return "Prices" }
        return "\(medicine.name) \(medicine.doses.first { $0.dose == need.dose }?.label ?? "")"
    }
}
