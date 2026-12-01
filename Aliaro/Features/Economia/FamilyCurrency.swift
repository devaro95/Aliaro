import SwiftUI

/// Currency of the family group's finances (`families.currency`, ISO 4217).
/// One per group: every amount is shown in it, and changing it never
/// converts what's already saved.
enum FamilyCurrency {
    static let defaultCode = "EUR"
    /// UserDefaults key, written by `FamilySession.setCurrency`. Read directly
    /// (not through the main-actor session) so any formatter can use it.
    static let defaultsKey = "aliaro.currency"

    /// The group's currency.
    static var current: String {
        UserDefaults.standard.string(forKey: defaultsKey) ?? defaultCode
    }

    /// Currency of this phone's region: what a new group starts with.
    static var device: String { region ?? defaultCode }

    /// Same, but `nil` when the phone's region doesn't say one that can be picked.
    static var region: String? {
        guard let code = Locale.current.currency?.identifier.uppercased(), all.contains(code) else { return nil }
        return code
    }

    /// Currencies without minor units (same list on Android); the rest use 2 decimals.
    private static let withoutDecimals: Set<String> = [
        "BIF", "CLP", "DJF", "GNF", "ISK", "JPY", "KMF", "KRW", "PYG", "RWF", "UGX", "VND", "VUV", "XAF", "XOF", "XPF"
    ]

    static func fractionDigits(_ code: String) -> Int {
        withoutDecimals.contains(code) ? 0 : 2
    }

    /// Symbol in this phone's language ("€", "US$", "Q"…).
    static func symbol(_ code: String) -> String {
        formatter(code).currencySymbol ?? code
    }

    /// Whether amounts show the symbol before the number in this phone's
    /// language and region ("€1.00" in the US, "1,00 €" in Spain).
    static func symbolGoesFirst(_ code: String) -> Bool {
        let text = format(1, code)
        guard let digit = text.firstIndex(where: \.isNumber),
              let symbolRange = text.range(of: symbol(code)) else { return false }
        return symbolRange.lowerBound < digit
    }

    /// Localized name ("Euro", "Quetzal guatemalteco"…).
    static func name(_ code: String) -> String {
        let name = Locale.current.localizedString(forCurrencyCode: code) ?? code
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    static func format(_ amount: Double, _ code: String) -> String {
        formatter(code).string(from: NSNumber(value: amount)) ?? "\(amount) \(code)"
    }

    private static func formatter(_ code: String) -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = code
        let digits = fractionDigits(code)
        formatter.minimumFractionDigits = digits
        formatter.maximumFractionDigits = digits
        return formatter
    }

    /// Currencies in use that can be picked (same list on Android).
    static let all: [String] = """
    AED AFN ALL AMD AOA ARS AUD AWG AZN BAM BBD BDT BHD BIF BMD BND BOB BRL BSD BTN BWP BYN BZD CAD CDF CHF CLP CNY COP CRC
    CUP CVE CZK DJF DKK DOP DZD EGP ERN ETB EUR FJD FKP GBP GEL GHS GIP GMD GNF GTQ GYD HKD HNL HTG HUF IDR ILS INR IQD IRR
    ISK JMD JOD JPY KES KGS KHR KMF KPW KRW KWD KYD KZT LAK LBP LKR LRD LSL LYD MAD MDL MGA MKD MMK MNT MOP MRU MUR MVR MWK
    MXN MYR MZN NAD NGN NIO NOK NPR NZD OMR PAB PEN PGK PHP PKR PLN PYG QAR RON RSD RUB RWF SAR SBD SCR SDG SEK SGD SHP SOS
    SRD SSP STN SYP SZL THB TJS TMT TND TOP TRY TTD TWD TZS UAH UGX USD UYU UZS VES VND VUV WST XAF XCD XOF XPF YER ZAR ZMW
    """.split(whereSeparator: \.isWhitespace).map(String.init)
}

extension Double {
    /// Amount in the group's currency (or in `currency`, for archives, which
    /// keep the one they had), consistent across the whole finances section.
    func formattedAmount(_ currency: String = FamilyCurrency.current) -> String {
        FamilyCurrency.format(self, currency)
    }
}

/// Row that shows a currency and opens the picker.
struct CurrencyRow: View {
    let code: String
    let enabled: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                Image(systemName: "banknote.fill")
                Text(verbatim: "\(FamilyCurrency.name(code)) (\(code))")
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 12, weight: .semibold))
            }
            .font(ALITypography.bodyLarge)
            .foregroundStyle(enabled ? ALIColors.peopleAccent : ALIColors.mutedInk)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

/// One-time notice in Finances ("Do you use a different currency?") for the
/// creator and admins when the group's currency isn't the one of this phone's
/// region (see `FamilySession.showsCurrencyNotice`).
struct CurrencyNotice: View {
    @EnvironmentObject private var familyService: FamilyService
    @EnvironmentObject private var familySession: FamilySession

    @State private var showPicker = false
    /// Picked currency waiting for confirmation (amounts aren't converted).
    @State private var pendingCurrency: String?
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        ALICard(containerColor: ALIColors.surfaceVariant) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "banknote.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(ALIColors.ink)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Do you use a different currency?")
                        .font(ALITypography.bodyLarge)
                        .foregroundStyle(ALIColors.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        Track.event("currency_notice_change_tap", ["currency": familySession.currency, "region": FamilyCurrency.device])
                        showPicker = true
                    } label: {
                        Text("Choose another")
                            .font(ALITypography.labelLarge)
                            .foregroundStyle(ALIColors.onAccent)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(ALIColors.economiaAccent)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(isSaving)
                }
                Spacer(minLength: 4)
                Button {
                    Track.event("currency_notice_dismissed", ["currency": familySession.currency, "region": FamilyCurrency.device])
                    withAnimation { familySession.dismissCurrencyNotice() }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(ALIColors.mutedInk)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isSaving)
                .accessibilityLabel("Close")
            }
        }
        .sheet(isPresented: $showPicker) {
            CurrencyPickerSheet(selected: familySession.currency) { code in
                // After the picker is gone: an alert can't appear while it's closing.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { pendingCurrency = code }
            }
        }
        .alert(
            "Change currency to \(pendingCurrency.map(FamilyCurrency.name) ?? "")?",
            isPresented: Binding(get: { pendingCurrency != nil }, set: { if !$0 { pendingCurrency = nil } }),
            presenting: pendingCurrency
        ) { code in
            Button("Cancel", role: .cancel) {}
            Button("Change") { change(to: code) }
        } message: { _ in
            Text("Amounts aren't converted: only the currency they're shown in changes.")
        }
        .alert("Couldn't save", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func change(to code: String) {
        Task {
            isSaving = true
            defer { isSaving = false }
            do {
                try await familyService.updateCurrency(code)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

/// Every currency with a search field; the likely ones go first.
struct CurrencyPickerSheet: View {
    @Environment(\.dismiss) private var dismiss

    let selected: String
    let onPick: (String) -> Void

    @State private var searchText = ""

    /// (code, localized name), sorted by name.
    private let currencies: [(code: String, name: String)] = FamilyCurrency.all
        .map { (code: $0, name: FamilyCurrency.name($0)) }
        .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }

    init(selected: String, onPick: @escaping (String) -> Void) {
        self.selected = selected
        self.onPick = onPick
    }

    /// Current one, the phone's, euro and dollar (no repeats).
    private var suggested: [String] {
        var list: [String] = []
        for code in [selected, FamilyCurrency.device, "EUR", "USD"] where !list.contains(code) {
            list.append(code)
        }
        return list
    }

    private var filtered: [(code: String, name: String)] {
        let query = searchText.trimmed
        guard !query.isEmpty else { return currencies }
        return currencies.filter {
            $0.name.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
                || $0.code.range(of: query, options: .caseInsensitive) != nil
        }
    }

    var body: some View {
        trackedBody.trackScreen("currency_picker")
    }

    @ViewBuilder
    private var trackedBody: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ALITextField(placeholder: "Search currency…", text: $searchText)
                        .padding(.bottom, 12)

                    if searchText.trimmed.isEmpty {
                        sectionTitle("Suggested")
                        ForEach(suggested, id: \.self) { code in
                            row(code, FamilyCurrency.name(code))
                        }
                        sectionTitle("All currencies")
                            .padding(.top, 20)
                    }
                    ForEach(filtered, id: \.code) { currency in
                        row(currency.code, currency.name)
                    }
                }
                .padding(20)
            }
            .background(ALIColors.background)
            .navigationTitle("Currency")
            .navigationBarTitleDisplayMode(.inline)
            .presentationDragIndicator(.visible)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
    }

    private func sectionTitle(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(ALITypography.labelLarge)
            .foregroundStyle(ALIColors.mutedInk)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ code: String, _ name: String) -> some View {
        VStack(spacing: 0) {
            Button {
                dismiss()
                if code != selected { onPick(code) }
            } label: {
                HStack(spacing: 12) {
                    Text(verbatim: code)
                        .font(ALITypography.labelLarge)
                        .foregroundStyle(ALIColors.mutedInk)
                        .frame(width: 44, alignment: .leading)
                    Text(verbatim: name)
                        .font(ALITypography.bodyLarge)
                        .foregroundStyle(ALIColors.ink)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    if code == selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(ALIColors.economiaAccent)
                    }
                }
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Divider().overlay(ALIColors.outline)
        }
    }
}
