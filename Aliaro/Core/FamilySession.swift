import Foundation

/// Local device identity within a family group in Supabase.
/// One device = one person (no accounts or login). Stored in
/// UserDefaults: not sensitive data, good enough for a household group.
@MainActor
final class FamilySession: ObservableObject {
    static let shared = FamilySession()

    @Published private(set) var deviceID: String
    @Published private(set) var familyID: UUID?
    @Published private(set) var memberID: UUID?
    @Published private(set) var familyName: String?
    /// `AppTab.settingsKey` values the admin has turned off for this
    /// family group — hidden from the Home grid/carousel and the bottom bar.
    /// Cached locally so the bar renders correctly before the network
    /// catches up, kept live via `FamilyService.startSettingsSync`.
    @Published private(set) var disabledTabs: Set<String>
    /// `AppTab.settingsKey` of the tab the app should open on for every
    /// device in the group, chosen by the admin. `nil` means no
    /// preference (falls back to the first visible tab).
    @Published private(set) var startTab: String?
    /// `AppTab.settingsKey` of the (up to 5) features the admin picked for
    /// the bottom bar next to Home, in order. Empty means "not chosen yet"
    /// (the first 3 visible features are used) — resolve with
    /// `AppTab.favorites(stored:excluding:)`.
    @Published private(set) var favoriteTabs: [String]
    /// Currency of the group's finances (`families.currency`, ISO 4217),
    /// chosen by the creator or any admin.
    @Published private(set) var currency: String
    /// Whether `currency` comes from the server (not the default before the first fetch).
    @Published private(set) var isCurrencyKnown = false
    /// Group whose currency notice was already answered on this device.
    @Published private(set) var currencyNoticeFamilyID: UUID?
    /// This member's own order for the Home feature cards (`settingsKey`s).
    /// Personal and device-local — not a family setting: every member can
    /// arrange their Home as they like. Empty = canonical order. Resolve
    /// with `AppTab.ordered(_:by:)`.
    @Published private(set) var homeFeatureOrder: [String]
    /// Whether this family group has an active Aliaro Premium
    /// subscription (from *any* member's device, not just this one) —
    /// `families.is_premium`, synced by `FamilyService` the same way as
    /// `disabledTabs`/`startTab`. Once true, every device in the group
    /// sees premium features unlocked, not just the one that subscribed.
    @Published private(set) var isFamilyPremium: Bool
    /// Member whose subscription gives the group Premium
    /// (`families.premium_member_id`). `nil` if unknown or not premium.
    @Published private(set) var premiumMemberID: UUID?
    /// Whether Finances shows the "Balance between you" (who owes whom),
    /// chosen by the admin for the whole group (`families.show_balance`).
    /// `nil` = not chosen yet: it is shown, and the admin is asked once.
    @Published private(set) var showBalance: Bool?
    /// Whether the one-time welcome carousel (`AppIntroView`) has already
    /// been shown on this device. Independent of family membership: stays
    /// `true` even after leaving a group, so it is only ever shown once.
    @Published private(set) var hasSeenAppIntro: Bool

    /// Set when the family group has just been loaded on this device
    /// (created, joined or restored after logging in): the first time the
    /// tabs appear they open on Home, ignoring the admin's start tab.
    /// In-memory on purpose — later launches honour the start tab.
    var opensOnHomeNext = false

    private enum Keys {
        static let deviceID = "aliaro.deviceID"
        static let familyID = "aliaro.familyID"
        static let memberID = "aliaro.memberID"
        static let familyName = "aliaro.familyName"
        static let disabledTabs = "aliaro.disabledTabs"
        static let startTab = "aliaro.startTab"
        static let favoriteTabs = "aliaro.favoriteTabs"
        static let homeFeatureOrder = "aliaro.homeFeatureOrder"
        static let currencyNoticeFamilyID = "aliaro.currencyNoticeFamilyID"
        static let isFamilyPremium = "aliaro.isFamilyPremium"
        static let premiumMemberID = "aliaro.premiumMemberID"
        static let showBalance = "aliaro.showBalance"
        static let hasSeenAppIntro = "aliaro.hasSeenAppIntro"
    }

    private let defaults = UserDefaults.standard

    var hasJoinedFamily: Bool { familyID != nil && memberID != nil }

    private init() {
        if let existing = defaults.string(forKey: Keys.deviceID) {
            deviceID = existing
        } else {
            let generated = UUID().uuidString
            defaults.set(generated, forKey: Keys.deviceID)
            deviceID = generated
        }
        if let familyIDString = defaults.string(forKey: Keys.familyID) {
            familyID = UUID(uuidString: familyIDString)
        }
        if let memberIDString = defaults.string(forKey: Keys.memberID) {
            memberID = UUID(uuidString: memberIDString)
        }
        familyName = defaults.string(forKey: Keys.familyName)
        disabledTabs = Set(defaults.stringArray(forKey: Keys.disabledTabs) ?? [])
        startTab = defaults.string(forKey: Keys.startTab)
        favoriteTabs = defaults.stringArray(forKey: Keys.favoriteTabs) ?? []
        currency = FamilyCurrency.current
        isCurrencyKnown = defaults.string(forKey: FamilyCurrency.defaultsKey) != nil
        currencyNoticeFamilyID = defaults.string(forKey: Keys.currencyNoticeFamilyID).flatMap(UUID.init(uuidString:))
        homeFeatureOrder = defaults.stringArray(forKey: Keys.homeFeatureOrder) ?? []
        isFamilyPremium = defaults.bool(forKey: Keys.isFamilyPremium)
        premiumMemberID = defaults.string(forKey: Keys.premiumMemberID).flatMap(UUID.init(uuidString:))
        hasSeenAppIntro = defaults.bool(forKey: Keys.hasSeenAppIntro)
        showBalance = defaults.object(forKey: Keys.showBalance) as? Bool
    }

    func setMembership(familyID: UUID, memberID: UUID, familyName: String) {
        self.familyID = familyID
        self.memberID = memberID
        self.familyName = familyName
        defaults.set(familyID.uuidString, forKey: Keys.familyID)
        defaults.set(memberID.uuidString, forKey: Keys.memberID)
        defaults.set(familyName, forKey: Keys.familyName)
    }

    /// Updates the group's name (after renaming it here, or when another
    /// device renames it — real time `families` UPDATE).
    func setFamilyName(_ name: String) {
        guard !name.isEmpty, familyID != nil else { return }
        familyName = name
        defaults.set(name, forKey: Keys.familyName)
    }

    /// Updates which tabs are hidden from the bottom bar for this family
    /// group. Called from `FamilyService` after fetching/pushing/receiving
    /// (real time) the family's settings.
    func setDisabledTabs(_ tabs: Set<String>) {
        disabledTabs = tabs
        defaults.set(Array(tabs), forKey: Keys.disabledTabs)
    }

    /// Updates the group's chosen start tab (`nil` clears the preference).
    /// Called from `FamilyService` after fetching/pushing/receiving (real
    /// time) the family's settings.
    func setStartTab(_ tab: String?) {
        startTab = tab
        if let tab {
            defaults.set(tab, forKey: Keys.startTab)
        } else {
            defaults.removeObject(forKey: Keys.startTab)
        }
    }

    /// Updates the group's bottom-bar favorites (called by `FamilyService`
    /// after fetching/pushing/receiving — real time — the family's settings).
    func setFavoriteTabs(_ tabs: [String]) {
        favoriteTabs = tabs
        defaults.set(tabs, forKey: Keys.favoriteTabs)
    }

    /// Updates the currency of the group's finances. Stored before publishing:
    /// `FamilyCurrency.current` reads it from UserDefaults.
    func setCurrency(_ code: String) {
        defaults.set(code, forKey: FamilyCurrency.defaultsKey)
        if currency != code { currency = code }
        if !isCurrencyKnown { isCurrencyKnown = true }
    }

    /// Whether Finances asks if the group uses a different currency: it isn't the
    /// one of this phone's region and the notice hasn't been answered.
    var showsCurrencyNotice: Bool {
        guard isCurrencyKnown, let familyID, currencyNoticeFamilyID != familyID,
              let region = FamilyCurrency.region else { return false }
        return region != currency
    }

    /// The notice never shows again on this device for this group.
    func dismissCurrencyNotice() {
        currencyNoticeFamilyID = familyID
        defaults.set(familyID?.uuidString, forKey: Keys.currencyNoticeFamilyID)
    }

    /// Saves this member's personal order of the Home feature cards.
    func setHomeFeatureOrder(_ keys: [String]) {
        homeFeatureOrder = keys
        defaults.set(keys, forKey: Keys.homeFeatureOrder)
    }

    /// Updates whether this family group currently has an active Aliaro
    /// Premium subscription (called by `FamilyService` after
    /// fetching/pushing/receiving — real time — the family's settings).
    func setFamilyPremium(_ isPremium: Bool) {
        isFamilyPremium = isPremium
        defaults.set(isPremium, forKey: Keys.isFamilyPremium)
    }

    /// Updates which member pays the group's Premium (see `premiumMemberID`).
    func setPremiumMemberID(_ id: UUID?) {
        premiumMemberID = id
        defaults.set(id?.uuidString, forKey: Keys.premiumMemberID)
    }

    /// Updates whether the group shows the balance between members (see `showBalance`).
    func setShowBalance(_ value: Bool?) {
        showBalance = value
        if let value {
            defaults.set(value, forKey: Keys.showBalance)
        } else {
            defaults.removeObject(forKey: Keys.showBalance)
        }
    }

    /// Marks the welcome carousel as seen, so it never shows again on this device.
    func markAppIntroSeen() {
        hasSeenAppIntro = true
        defaults.set(true, forKey: Keys.hasSeenAppIntro)
    }

    /// Clears this device's family group membership (when leaving the group).
    func clearMembership() {
        familyID = nil
        memberID = nil
        familyName = nil
        disabledTabs = []
        startTab = nil
        favoriteTabs = []
        defaults.removeObject(forKey: FamilyCurrency.defaultsKey)
        currency = FamilyCurrency.defaultCode
        isCurrencyKnown = false
        homeFeatureOrder = []
        isFamilyPremium = false
        premiumMemberID = nil
        showBalance = nil
        defaults.removeObject(forKey: Keys.showBalance)
        defaults.removeObject(forKey: Keys.familyID)
        defaults.removeObject(forKey: Keys.memberID)
        defaults.removeObject(forKey: Keys.familyName)
        defaults.removeObject(forKey: Keys.disabledTabs)
        defaults.removeObject(forKey: Keys.startTab)
        defaults.removeObject(forKey: Keys.favoriteTabs)
        defaults.removeObject(forKey: Keys.homeFeatureOrder)
        defaults.removeObject(forKey: Keys.isFamilyPremium)
        defaults.removeObject(forKey: Keys.premiumMemberID)
    }
}
