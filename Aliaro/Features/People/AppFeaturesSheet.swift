import SwiftUI
import SwiftData

/// Full-screen "App features": lets the family group choose which features are
/// available to everyone, which (up to 5) are favorites in the bottom bar (next
/// to Home), which screen the app opens on and the Finances settings, split
/// into collapsible categories. Anyone in the group can open
/// this to see the current setup, but only the group's creator and its
/// admins can change it — everyone else gets every control locked,
/// with a banner explaining why.
struct AppFeaturesSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var familyService: FamilyService
    @EnvironmentObject private var familySession: FamilySession

    @Query(sort: \FamilyMember.createdAt) private var members: [FamilyMember]

    @State private var disabledTabsDraft: Set<String> = []
    @State private var startTabDraft: String?
    @State private var favoriteTabsDraft: [String] = []
    @State private var showCurrencyPicker = false
    /// Picked currency waiting for confirmation (amounts aren't converted).
    @State private var pendingCurrency: String?
    @State private var showBalanceDraft = true
    @State private var isSaving = false
    @State private var errorMessage: String?
    /// Categories currently open (all closed on entry).
    @State private var expanded: Set<Category> = []

    /// The creator or any admin can change everything here.
    private var isAdmin: Bool {
        members.first(where: { $0.isCurrentDevice }).map { $0.isCreator || $0.isAdmin } ?? false
    }

    /// The currency can be changed by the creator or any admin.
    private var canChangeCurrency: Bool {
        members.first(where: { $0.isCurrentDevice }).map { $0.isCreator || $0.isAdmin } ?? false
    }

    /// No currency card while Finances is hidden.
    private var showsCurrency: Bool { !disabledTabsDraft.contains(AppTab.economia.settingsKey) }

    /// The balance can be shown/hidden by the creator or any admin.
    private var canChangeBalance: Bool {
        members.first(where: { $0.isCurrentDevice }).map { $0.isCreator || $0.isAdmin } ?? false
    }

    /// Screens that can be picked as the group's start screen: Home or
    /// any visible feature — never "People" (that's where this setting
    /// lives) and never one that's currently hidden.
    private var availableStartTabs: [AppTab] {
        [.home] + AppTab.visibleFeatures(excluding: disabledTabsDraft)
    }

    private var selectedStartTab: AppTab {
        AppTab.start(stored: startTabDraft, excluding: disabledTabsDraft)
    }

    /// Favorites currently in effect (the stored choice, or the default
    /// first 3 visible features when nothing is stored yet).
    private var effectiveFavorites: [AppTab] {
        AppTab.favorites(stored: favoriteTabsDraft, excluding: disabledTabsDraft)
    }

    var body: some View {
        trackedBody.trackScreen("app_features")
    }

    @ViewBuilder
    private var trackedBody: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if !isAdmin {
                        ALICard(containerColor: ALIColors.surfaceVariant) {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "lock.fill")
                                    .foregroundStyle(ALIColors.mutedInk)
                                Text("Only the group's creator and admins can change these settings")
                                    .font(ALITypography.bodyMedium)
                                    .foregroundStyle(ALIColors.mutedInk)
                            }
                        }
                    }

                    ForEach(Category.allCases) { category in
                        categoryCard(category)
                    }
                }
                .padding(20)
            }
            .background(ALIColors.background)
            .navigationTitle("App features")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .tint(ALIColors.ink)
        .task {
            disabledTabsDraft = familySession.disabledTabs
            startTabDraft = familySession.startTab
            favoriteTabsDraft = familySession.favoriteTabs
            showBalanceDraft = familySession.showBalance != false
        }
        .onChange(of: familySession.showBalance) { _, newValue in
            showBalanceDraft = newValue != false
        }
        .onChange(of: familySession.disabledTabs) { _, newValue in
            disabledTabsDraft = newValue
        }
        .onChange(of: familySession.startTab) { _, newValue in
            startTabDraft = newValue
        }
        .onChange(of: familySession.favoriteTabs) { _, newValue in
            favoriteTabsDraft = newValue
        }
        .sheet(isPresented: $showCurrencyPicker) {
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
            Button("Change") { setCurrency(code) }
        } message: { _ in
            Text("Amounts aren't converted: only the currency they're shown in changes.")
        }
        .alert("Couldn't save", isPresented: .constant(errorMessage != nil)) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: - Categories

    /// Collapsible blocks the screen is split into (same on Android).
    enum Category: String, CaseIterable, Identifiable {
        /// `startScreen` also holds the bottom-bar favorites.
        case features, startScreen, finances
        var id: String { rawValue }

        var title: LocalizedStringKey {
            switch self {
            case .features: "Features"
            case .startScreen: "Start screen"
            case .finances: "Finances"
            }
        }

        var systemImage: String {
            switch self {
            case .features: "square.grid.2x2.fill"
            case .startScreen: "house.fill"
            case .finances: "banknote.fill"
            }
        }

        var accent: Color {
            switch self {
            case .features: ALIColors.boardAccent
            case .startScreen: ALIColors.familyAccent
            case .finances: ALIColors.economiaAccent
            }
        }
    }

    /// Current value shown under each category's title while it's closed.
    private func summary(_ category: Category) -> Text {
        switch category {
        case .features:
            let active = AppTab.features.filter { !disabledTabsDraft.contains($0.settingsKey) }.count
            return Text("\(active) active")
        case .startScreen:
            return Text(selectedStartTab.label)
        case .finances:
            return Text(verbatim: "\(FamilyCurrency.name(familySession.currency)) (\(familySession.currency))")
        }
    }

    private func categoryCard(_ category: Category) -> some View {
        ALICollapsibleCard(
            title: category.title,
            summary: summary(category),
            systemImage: category.systemImage,
            accent: category.accent,
            isExpanded: Binding(
                get: { expanded.contains(category) },
                set: { if $0 { expanded.insert(category) } else { expanded.remove(category) } }
            )
        ) {
            categoryContent(category)
        }
    }

    @ViewBuilder
    private func categoryContent(_ category: Category) -> some View {
        switch category {
        case .features: featuresContent
        case .startScreen:
            VStack(alignment: .leading, spacing: 14) {
                startScreenContent
                Divider().overlay(ALIColors.outline)
                favoritesContent
            }
        case .finances: financesContent
        }
    }

    private var featuresContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Choose which features everyone in the group can use.")
                .font(ALITypography.bodyMedium)
                .foregroundStyle(ALIColors.mutedInk)

            VStack(spacing: 10) {
                ForEach(AppTab.features) { tab in
                    Toggle(isOn: Binding(
                        get: { !disabledTabsDraft.contains(tab.settingsKey) },
                        set: { isOn in toggleFeature(tab, isOn: isOn) }
                    )) {
                        Label(tab.label, systemImage: tab.systemImage)
                            .font(ALITypography.bodyLarge)
                            .foregroundStyle(isAdmin ? ALIColors.ink : ALIColors.mutedInk)
                    }
                    .tint(tab.accent)
                    .disabled(!isAdmin || isSaving)
                }
            }
        }
    }

    private var startScreenContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Choose which screen opens first for everyone in the group.")
                .font(ALITypography.bodyMedium)
                .foregroundStyle(ALIColors.mutedInk)

            Menu {
                ForEach(availableStartTabs) { tab in
                    Button {
                        setStartTab(tab.settingsKey)
                    } label: {
                        Label(tab.label, systemImage: tab.systemImage)
                    }
                }
            } label: {
                ALISelectionRow(
                    systemImage: selectedStartTab.systemImage,
                    accent: selectedStartTab.accent,
                    enabled: isAdmin && !isSaving
                ) {
                    Text(selectedStartTab.label)
                }
            }
            .disabled(!isAdmin || isSaving)
        }
    }

    private var financesContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Choose whether Finances shows who owes whom.")
                .font(ALITypography.bodyMedium)
                .foregroundStyle(ALIColors.mutedInk)
            Toggle(isOn: Binding(
                get: { showBalanceDraft },
                set: { setShowBalance($0) }
            )) {
                Label("Balance between you", systemImage: "scalemass")
                    .font(ALITypography.bodyLarge)
                    .foregroundStyle(canChangeBalance ? ALIColors.ink : ALIColors.mutedInk)
            }
            .tint(ALIColors.economiaAccent)
            .disabled(!canChangeBalance || isSaving)

            if showsCurrency {
                Divider().overlay(ALIColors.outline)
                Text("Choose the currency Finances uses for everyone in the group.")
                    .font(ALITypography.bodyMedium)
                    .foregroundStyle(ALIColors.mutedInk)
                CurrencyRow(code: familySession.currency, enabled: canChangeCurrency && !isSaving) {
                    showCurrencyPicker = true
                }
            }
        }
    }

    /// Pick up to `AppTab.maxFavorites` features for the bottom bar; Home
    /// is always there first. Order = the order they were picked.
    private var favoritesContent: some View {
        let favorites = effectiveFavorites
        let isFull = favorites.count >= AppTab.maxFavorites
        return VStack(alignment: .leading, spacing: 14) {
                Text("Pick up to 5 favorites for the bottom bar. Home is always first; everything else is on Home.")
                    .font(ALITypography.bodyMedium)
                    .foregroundStyle(ALIColors.mutedInk)

                VStack(spacing: 4) {
                    ForEach(AppTab.visibleFeatures(excluding: disabledTabsDraft)) { tab in
                        let position = favorites.firstIndex(of: tab)
                        // At least one favorite always stays (clearing them all would
                        // silently bring back the defaults).
                        let canPick = position != nil ? favorites.count > 1 : !isFull
                        Button {
                            toggleFavorite(tab)
                        } label: {
                            HStack(spacing: 10) {
                                Label(tab.label, systemImage: tab.systemImage)
                                    .font(ALITypography.bodyLarge)
                                    .foregroundStyle(isAdmin && canPick ? ALIColors.ink : ALIColors.mutedInk)
                                Spacer(minLength: 4)
                                if let position {
                                    Text("\(position + 1)")
                                        .font(ALITypography.labelLarge.weight(.bold))
                                        .foregroundStyle(ALIColors.onAccent)
                                        .frame(width: 24, height: 24)
                                        .background(tab.accent)
                                        .clipShape(Circle())
                                } else {
                                    Circle()
                                        .stroke(ALIColors.outline, lineWidth: 1.5)
                                        .frame(width: 24, height: 24)
                                }
                            }
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(!isAdmin || isSaving || !canPick)
                    }
                }
            }
    }

    private func toggleFavorite(_ tab: AppTab) {
        let previous = favoriteTabsDraft
        var updated = effectiveFavorites.map(\.settingsKey)
        if let index = updated.firstIndex(of: tab.settingsKey) {
            guard updated.count > 1 else { return }
            updated.remove(at: index)
        } else if updated.count < AppTab.maxFavorites {
            updated.append(tab.settingsKey)
        } else {
            return
        }
        favoriteTabsDraft = updated
        Task {
            isSaving = true
            defer { isSaving = false }
            do {
                try await familyService.updateFavoriteTabs(updated)
            } catch {
                errorMessage = error.localizedDescription
                favoriteTabsDraft = previous // revert on failure
            }
        }
    }

    private func toggleFeature(_ tab: AppTab, isOn: Bool) {
        var updated = disabledTabsDraft
        if isOn {
            updated.remove(tab.settingsKey)
        } else {
            updated.insert(tab.settingsKey)
        }
        disabledTabsDraft = updated
        Task {
            isSaving = true
            defer { isSaving = false }
            do {
                try await familyService.updateDisabledTabs(updated)
            } catch {
                errorMessage = error.localizedDescription
                disabledTabsDraft = familySession.disabledTabs // revert on failure
            }
        }
    }

    private func setCurrency(_ code: String) {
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

    private func setShowBalance(_ show: Bool) {
        showBalanceDraft = show
        Task {
            isSaving = true
            defer { isSaving = false }
            do {
                try await familyService.updateShowBalance(show)
            } catch {
                errorMessage = error.localizedDescription
                showBalanceDraft = familySession.showBalance != false // revert on failure
            }
        }
    }

    private func setStartTab(_ tab: String) {
        let previous = startTabDraft
        startTabDraft = tab
        Task {
            isSaving = true
            defer { isSaving = false }
            do {
                try await familyService.updateStartTab(tab)
            } catch {
                errorMessage = error.localizedDescription
                startTabDraft = previous // revert on failure
            }
        }
    }
}
