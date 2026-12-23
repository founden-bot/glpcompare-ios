import Charts
import SwiftUI

/// Any medicine, dose and state: what each dose costs at its lowest, and every seller of the one picked.
struct CompareView: View {
    @EnvironmentObject private var book: PriceBook
    @EnvironmentObject private var plan: MyPlan
    @State private var need: Need
    @State private var monthly = false

    init(start: Need) { _need = State(initialValue: start) }

    var body: some View {
        let offers = book.sellers(need, monthly: monthly)
        let ladder = book.ladder(need)
        NavigationStack {
            List {
                Section {
                    Picker("Medicine", selection: medicine) { ForEach(book.medicines) { Text($0.name).tag($0.key) } }
                    if let picked = book.medicine(need.medicine) {
                        Picker("Dose", selection: $need.dose) { ForEach(picked.doses) { Text("\($0.label) \(picked.rhythm)").tag($0.dose) } }
                    }
                    Picker("State", selection: $need.state) { ForEach(book.states) { Text($0.name).tag($0.code) } }
                }
                if ladder.count > 1 {
                    Section("Lowest price at each dose, 30 days") {
                        Chart(ladder, id: \.dose.dose) { step in
                            BarMark(x: .value("Dose", step.dose.label), y: .value("Dollars", step.cost), width: .ratio(0.6))
                                .foregroundStyle(step.dose.dose == need.dose ? Color.brand : Color.brand.opacity(0.35))
                                .cornerRadius(4)
                                .annotation(position: .top) { Text(usd(step.cost)).font(.caption).monospacedDigit() }
                        }
                        .chartYAxis(.hidden)
                        .chartYScale(domain: 0...((ladder.map(\.cost).max() ?? 1) * 1.15))
                        .frame(height: 170)
                        .padding(.vertical, 8)
                    }
                }
                Section {
                    PlanFilter(monthly: $monthly).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                }
                SellerSections(offers: offers)
            }
            .listSectionSpacing(.compact)
            .navigationTitle("Compare")
            .navigationDestination(for: Offer.self) { OfferView(offer: $0) }
            .refreshable { await book.refresh(force: true) }
        }
    }

    /// A new medicine keeps the dose where it has the same one, else starts at its lowest.
    private var medicine: Binding<String> {
        Binding(get: { need.medicine }, set: { key in
            guard let picked = book.medicine(key) else { return }
            need = Need(medicine: key, dose: picked.doses.contains { $0.dose == need.dose } ? need.dose : picked.doses.first?.dose ?? "", state: need.state)
        })
    }
}
