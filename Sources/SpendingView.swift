import Charts
import StoreKit
import SwiftUI
import UniformTypeIdentifiers

/// Refills and what they cost, with a list for an HSA or FSA.
struct SpendingView: View {
    @EnvironmentObject private var plan: MyPlan
    let profile: Profile
    @State private var logging = false

    private var year: Int { Calendar.current.component(.year, from: Date()) }
    private var thisYear: Double { plan.refills.filter { Calendar.current.component(.year, from: $0.date) == year }.reduce(0) { $0 + $1.amount } }

    var body: some View {
        NavigationStack {
            Group {
                if plan.refills.isEmpty {
                    ContentUnavailableView {
                        Label("No refills yet", systemImage: "list.bullet.rectangle")
                    } description: {
                        Text("Write down each refill to see what your treatment costs over the year, and to have the list ready for your HSA or FSA.")
                    } actions: {
                        Button("Add a refill") { logging = true }.buttonStyle(.borderedProminent)
                    }
                } else {
                    List {
                        Section {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(usd(thisYear)).font(.largeTitle.bold()).monospacedDigit()
                                Text("Spent in \(String(year))").foregroundStyle(Color.secondary)
                            }
                            .accessibilityElement(children: .combine)
                            chart
                        }
                        Section {
                            ForEach(plan.refills) { refill in line(refill) }
                                .onDelete { at in at.map { plan.refills[$0].id }.forEach(plan.removeRefill) }
                        } header: { Text("Refills") } footer: { Text("Kept on this iPhone only. Swipe a refill to remove it.") }
                        Section {
                            ShareLink(item: RefillSheet(refills: plan.refills), preview: SharePreview("GLP-1 refills")) {
                                Label("Export for HSA or FSA", systemImage: "square.and.arrow.up")
                            }
                        } footer: { Text("A spreadsheet of your refills. Your plan may also ask for the seller's receipt.") }
                    }
                }
            }
            .navigationTitle("Spending")
            .toolbar { ToolbarItem(placement: .primaryAction) { Button { logging = true } label: { Label("Add a refill", systemImage: "plus") } } }
            .sheet(isPresented: $logging) { LogRefill(profile: profile) }
        }
    }

    private var chart: some View {
        let calendar = Calendar.current
        let thisMonth = calendar.dateInterval(of: .month, for: Date())!.start
        let months = (0..<6).reversed().compactMap { calendar.date(byAdding: .month, value: -$0, to: thisMonth) }
        let totals = months.map { month in
            (month: month, spent: plan.refills.filter { calendar.isDate($0.date, equalTo: month, toGranularity: .month) }.reduce(0) { $0 + $1.amount })
        }
        return Chart(totals, id: \.month) { step in
            BarMark(x: .value("Month", step.month.formatted(.dateTime.month(.abbreviated))), y: .value("Spent", step.spent), width: .ratio(0.6))
                .foregroundStyle(Color.brand)
                .cornerRadius(4)
                .annotation(position: .top) { if step.spent > 0 { Text(usd(step.spent)).font(.caption).monospacedDigit() } }
        }
        .chartYAxis(.hidden)
        .chartYScale(domain: 0...(max(totals.map(\.spent).max() ?? 1, 1) * 1.2))
        .frame(height: 160)
        .padding(.vertical, 8)
    }

    private func line(_ refill: Refill) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(refill.date.formatted(.dateTime.month(.wide).day().year())).font(.body.weight(.medium))
                Text("\(refill.medicine) \(refill.dose), \(refill.days) days").font(.footnote).foregroundStyle(Color.secondary)
                if !refill.seller.isEmpty { Text(refill.seller).font(.footnote).foregroundStyle(Color.secondary) }
            }
            Spacer()
            Text(usd(refill.amount)).font(.body.weight(.semibold)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

/// Writes one refill down.
struct LogRefill: View {
    @EnvironmentObject private var book: PriceBook
    @EnvironmentObject private var plan: MyPlan
    @Environment(\.dismiss) private var dismiss
    @Environment(\.requestReview) private var requestReview
    let profile: Profile
    @State private var date = Date()
    @State private var amount: Double?
    @State private var days = 28
    @State private var seller = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Refilled on", selection: $date, in: ...Date(), displayedComponents: .date)
                    AmountField(title: "You paid", amount: $amount)
                    DaysPicker(days: $days)
                    LabeledContent("Seller") { TextField("Optional", text: $seller).multilineTextAlignment(.trailing) }
                } footer: {
                    let next = Calendar.current.date(byAdding: .day, value: days, to: date) ?? date
                    Text("Your next refill will be due on \(next.formatted(.dateTime.month(.wide).day())).")
                }
            }
            .navigationTitle("Add a refill")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(amount == nil) }
            }
            .onAppear {
                amount = profile.paying
                days = profile.days
                seller = book.file.sellers.first { $0.slug == profile.seller }?.name ?? profile.seller ?? ""
            }
        }
    }

    private func save() {
        let medicine = book.medicine(profile.need.medicine)
        let known = book.file.sellers.first { $0.name.caseInsensitiveCompare(seller) == .orderedSame }
        let newest = plan.refills.first.map { date >= $0.date } ?? true
        plan.log(Refill(date: date, medicine: medicine?.name ?? "GLP-1", dose: medicine?.doses.first { $0.dose == profile.need.dose }?.label ?? "",
                        seller: known?.name ?? seller, days: days, amount: amount ?? 0), next: newest)
        if newest, let known, var profile = plan.profile {
            profile.seller = known.slug
            plan.set(profile)
        }
        Count.add(.refillLogged)
        dismiss()
        // Whoever comes back to write down a second refill has used the app for what it is for. iOS decides whether to show the question.
        if plan.refills.count == 2, !Launch.isRehearsal {
            Task {
                try? await Task.sleep(for: .seconds(1))
                requestReview()
            }
        }
    }
}

/// The refills as a spreadsheet file.
struct RefillSheet: Transferable {
    let refills: [Refill]

    var text: String {
        func cell(_ words: String) -> String { "\"" + words.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        let lines = refills.sorted { $0.date < $1.date }.map { refill in
            [refill.date.formatted(.iso8601.year().month().day()), cell(refill.medicine), cell(refill.dose), cell(refill.seller), String(refill.days), String(format: "%.2f", refill.amount)].joined(separator: ",")
        }
        return (["Date,Medicine,Dose,Seller,Days,Amount paid (USD)"] + lines).joined(separator: "\n") + "\n"
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { Data($0.text.utf8) }.suggestedFileName("GLP-1 refills.csv")
    }
}
