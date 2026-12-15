import Foundation
import SwiftUI
import Supabase

/// Family level maths (see docs/claude/aliaro-gamificacion.md).
/// XP to go from level n to n+1 = 50 × n, so the XP needed to reach
/// level N is 25 × N × (N − 1).
enum FamilyLevel {
    static func xpToReach(_ level: Int) -> Int { 25 * level * (level - 1) }

    static func level(for xp: Int) -> Int {
        let xp = max(0, xp)
        var level = Int((1 + (1 + 4 * Double(xp) / 25).squareRoot()) / 2)
        // Guard against floating point rounding at the exact thresholds.
        while xpToReach(level + 1) <= xp { level += 1 }
        while level > 1 && xpToReach(level) > xp { level -= 1 }
        return max(1, level)
    }

    /// One title every 5 levels; from level 50 on it stays the same.
    static let titles: [(from: Int, to: Int?, title: LocalizedStringResource)] = [
        (1, 4, "Just moved in"),
        (5, 9, "Home on the move"),
        (10, 14, "Organized home"),
        (15, 19, "Home team"),
        (20, 24, "Coordinated family"),
        (25, 29, "Model home"),
        (30, 34, "Home masters"),
        (35, 39, "Unstoppable family"),
        (40, 49, "Home legends"),
        (50, nil, "Legendary family")
    ]

    static func title(for level: Int) -> LocalizedStringResource {
        titles.last(where: { level >= $0.from })?.title ?? titles[0].title
    }
}

/// Family XP, streak and XP per day, kept live with realtime. The XP is
/// given by the server (triggers); the app only reads it. Also drives the
/// "+N XP" toast (only for this member's actions) and the level-up
/// celebration (once per level and device).
/// What each action is worth, for the "All levels" sheet. The XP comes from
/// `xp_rules` (the server gives it), so the list never drifts from what is
/// really earned; this only sets sections, order and texts. Actions with no
/// rule or 0 XP are hidden. Same catalog as Android `FamilyXPRules`.
enum FamilyXPRules {
    struct Section {
        let title: LocalizedStringResource
        let actions: [(key: String, label: LocalizedStringResource)]
    }

    /// Text of an action (`xp_rules.action`), nil if the catalog doesn't have it.
    static func label(for action: String) -> LocalizedStringResource? {
        sections.lazy.flatMap(\.actions).first(where: { $0.key == action })?.label
    }

    static let sections: [Section] = [
        Section(title: "Shopping", actions: [
            ("add_item", "Add a product to the list"),
            ("buy_item", "Mark a product as bought"),
            ("create_list", "Create a list"),
            ("list_completed", "Complete a whole list")
        ]),
        Section(title: "House tasks", actions: [
            ("create_task", "Create a task"),
            ("task_done", "Mark a task as done"),
            ("task_on_time", "Bonus: task done on time")
        ]),
        Section(title: "Weekly menu", actions: [
            ("add_dish", "Add a dish to the catalog"),
            ("plan_meal", "Plan a meal in the menu"),
            ("week_planned", "Plan the whole week")
        ]),
        Section(title: "Recipes", actions: [
            ("create_recipe", "Create a recipe"),
            ("recipe_photo", "Bonus: recipe with a photo")
        ]),
        Section(title: "Calendar", actions: [
            ("create_event", "Create a calendar event")
        ]),
        Section(title: "Reminders", actions: [
            ("create_reminder", "Create a reminder"),
            ("reminder_done", "Mark a reminder as done")
        ]),
        Section(title: "Finances", actions: [
            ("add_expense", "Add an expense or income"),
            ("create_recurring", "Create a recurring expense"),
            ("create_category", "Create a category"),
            ("archive_finances", "Archive finances"),
            ("add_settlement", "Record a settlement")
        ]),
        Section(title: "Board", actions: [
            ("board_note", "Post a note on the board")
        ]),
        Section(title: "Other", actions: [
            ("add_place", "Add a place"),
            ("add_wifi", "Set up a Wi-Fi network"),
            ("add_country", "Mark a country as visited")
        ]),
        Section(title: "Family", actions: [
            ("member_joined", "A new member joins"),
            ("first_action", "A new member's first action"),
            ("link_email", "Link an email to your account"),
            ("customize_app", "Customize the home screen")
        ]),
        Section(title: "Streak", actions: [
            ("daily_active", "Active day (at least one action)"),
            ("streak_7", "7-day streak"),
            ("streak_30", "30-day streak"),
            ("all_members_week", "A week where everyone takes part")
        ])
    ]

    /// XP per action (`xp_rules.action` → xp). Empty if it can't be loaded.
    static func fetch() async -> [String: Int] {
        struct Row: Decodable { let action: String; let xp: Int }
        do {
            let rows: [Row] = try await supabase
                .from("xp_rules")
                .select("action,xp")
                .eq("enabled", value: true)
                .execute()
                .value
            return Dictionary(rows.map { ($0.action, $0.xp) }, uniquingKeysWith: { first, _ in first })
        } catch {
            print("⚠️ Could not fetch xp_rules (\(error))")
            return [:]
        }
    }
}

@MainActor
final class FamilyXPStore: ObservableObject {
    static let shared = FamilyXPStore()

    struct Day: Decodable, Identifiable, Equatable {
        let day: String
        var xp: Int
        /// The family did something that day (`daily_active`).
        var active: Bool?
        var id: String { day }
    }

    @Published private(set) var xp: Int = 0
    @Published private(set) var streak: Int = 0
    /// Last 30 days (Madrid), oldest first.
    @Published private(set) var days: [Day] = []
    @Published private(set) var isLoaded = false
    /// XP earned by this member's last action(s), shown as a toast.
    @Published var toastXP: Int?
    /// Level reached that this device hasn't celebrated yet.
    @Published var pendingCelebration: Int?
    /// The 3-step intro to family levels (once per device).
    @Published var showIntro = false
    /// XP earned for what the family had already done before levels existed
    /// (server backfill), shown once per device as a summary that climbs
    /// level by level.
    @Published var retroSummary: RetroSummary?
    /// Bumped when the intro closes: the Home ring does a little bounce.
    @Published private(set) var ringPulse = 0

    struct RetroSummary: Decodable, Equatable {
        struct Action: Decodable, Equatable, Identifiable {
            let action: String
            let count: Int
            let xp: Int
            var id: String { action }
        }
        /// Family XP now and XP given for the past (`retro_xp`).
        let xp: Int
        let retroXP: Int
        let actions: [Action]

        enum CodingKeys: String, CodingKey { case xp, retroXP = "retro_xp", actions }

        /// XP before the backfill: where the climb starts.
        var startXP: Int { max(0, xp - retroXP) }
    }

    var level: Int { FamilyLevel.level(for: xp) }
    var title: LocalizedStringResource { FamilyLevel.title(for: level) }
    var levelStartXP: Int { FamilyLevel.xpToReach(level) }
    var nextLevelXP: Int { FamilyLevel.xpToReach(level + 1) }
    var progress: Double {
        let span = Double(nextLevelXP - levelStartXP)
        return span > 0 ? Double(xp - levelStartXP) / span : 0
    }

    func isActive(_ day: String) -> Bool { days.first(where: { $0.day == day })?.active ?? false }

    private var familyID: UUID?
    private var memberID: UUID?
    private var channel: RealtimeChannelV2?
    private var listenTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    static let madrid = TimeZone(identifier: "Europe/Madrid") ?? .current

    /// "yyyy-MM-dd" of a date in Madrid (the server's day).
    static func madridKey(_ date: Date) -> String { madridDay.string(from: date) }

    static func madridDate(daysFromToday offset: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = madrid
        return calendar.date(byAdding: .day, value: offset, to: .now) ?? .now
    }

    private static let madridDay: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Europe/Madrid")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private func celebratedKey(_ familyID: UUID) -> String { "aliaro.xp.celebratedLevel.\(familyID.uuidString)" }
    private func retroSeenKey(_ familyID: UUID) -> String { "aliaro.xp.retroSeen.\(familyID.uuidString)" }

    // MARK: Loading

    func refresh(familyID: UUID, memberID: UUID?) async {
        if self.familyID != familyID {
            xp = 0; streak = 0; days = []; isLoaded = false
        }
        self.familyID = familyID
        self.memberID = memberID
        struct Params: Encodable { let p_family: UUID }
        struct Summary: Decodable { let xp: Int?; let streak: Int?; let days: [Day]? }
        do {
            let summary: Summary = try await supabase
                .rpc("family_xp_summary", params: Params(p_family: familyID))
                .execute()
                .value
            xp = summary.xp ?? 0
            streak = summary.streak ?? 0
            days = summary.days ?? []
            isLoaded = true
            await loadRetroSummaryIfNeeded(familyID: familyID)
            checkLevelUp()
        } catch {
            // Best effort: keep the last known values.
        }
    }

    // MARK: Retroactive XP

    private func loadRetroSummaryIfNeeded(familyID: UUID) async {
        guard retroSummary == nil, !UserDefaults.standard.bool(forKey: retroSeenKey(familyID)) else { return }
        struct Params: Encodable { let p_family: UUID }
        do {
            let summary: RetroSummary = try await supabase
                .rpc("family_xp_retro_summary", params: Params(p_family: familyID))
                .execute()
                .value
            if summary.retroXP > 0, !summary.actions.isEmpty {
                retroSummary = summary
            } else {
                // Nothing from the past: never ask again on this device.
                UserDefaults.standard.set(true, forKey: retroSeenKey(familyID))
            }
        } catch {
            // Try again on the next refresh.
        }
    }

    /// Summary closed: seen on this device, and the levels it climbed count as
    /// celebrated (no second celebration for the same jump).
    func finishRetroSummary() {
        if let familyID {
            UserDefaults.standard.set(true, forKey: retroSeenKey(familyID))
            UserDefaults.standard.set(level, forKey: celebratedKey(familyID))
            Track.event("family_xp_retro_closed", ["level": level])
        }
        retroSummary = nil
        pendingCelebration = nil
        ringPulse += 1
    }

    /// Debug menu: show the summary again (from the server, or a sample).
    func debugShowRetroSummary() {
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            if let familyID {
                UserDefaults.standard.set(false, forKey: retroSeenKey(familyID))
                await loadRetroSummaryIfNeeded(familyID: familyID)
            }
            if retroSummary == nil {
                retroSummary = RetroSummary(xp: 700, retroXP: 700, actions: [
                    .init(action: "task_done", count: 18, xp: 270),
                    .init(action: "member_joined", count: 2, xp: 200),
                    .init(action: "add_expense", count: 16, xp: 80),
                    .init(action: "buy_item", count: 35, xp: 70),
                    .init(action: "add_item", count: 45, xp: 45),
                    .init(action: "create_event", count: 7, xp: 35)
                ])
            }
        }
    }

    func startSync(familyID: UUID, memberID: UUID?) async {
        await stopSync()
        self.familyID = familyID
        self.memberID = memberID
        let newChannel = supabase.channel("family-xp-\(familyID.uuidString)")
        let inserts = newChannel.postgresChange(InsertAction.self, schema: "public", table: "family_xp_events", filter: "family_id=eq.\(familyID.uuidString)")
        await newChannel.subscribe()
        channel = newChannel
        listenTask = Task { [weak self] in
            struct Event: Decodable { let member_id: UUID?; let action: String; let xp: Int; let created_at: Date }
            let decoder = AliaroDateFormatting.decoder()
            for await change in inserts {
                guard let data = try? JSONEncoder().encode(change.record),
                      let event = try? decoder.decode(Event.self, from: data) else { continue }
                await self?.apply(xp: event.xp, action: event.action, memberID: event.member_id, at: event.created_at)
            }
        }
    }

    func stopSync() async {
        listenTask?.cancel()
        listenTask = nil
        if let channel { await supabase.removeChannel(channel) }
        channel = nil
    }

    private func apply(xp delta: Int, action: String, memberID eventMember: UUID?, at date: Date) {
        xp = max(0, xp + delta)
        let key = Self.madridDay.string(from: date)
        let isActivity = action == "daily_active"
        if let index = days.firstIndex(where: { $0.day == key }) {
            days[index].xp += delta
            if isActivity { days[index].active = true }
        } else if delta != 0 {
            days.append(Day(day: key, xp: delta, active: isActivity))
            days = Array(days.suffix(30))
        }
        if action == "daily_active", let familyID {
            Task { await refresh(familyID: familyID, memberID: memberID) }
        }
        if delta > 0, let eventMember, eventMember == memberID {
            showToast(delta)
        }
        checkLevelUp()
    }

    // MARK: Toast

    private func showToast(_ amount: Int) {
        // Several events from one action (task done + on time…) add up.
        toastXP = (toastXP ?? 0) + amount
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            await MainActor.run { withAnimation { self?.toastXP = nil } }
        }
    }

    // MARK: Level up

    private func checkLevelUp() {
        guard isLoaded, let familyID else { return }
        // The retroactive summary shows the climb itself.
        if retroSummary != nil { return }
        let key = celebratedKey(familyID)
        let current = level
        guard let celebrated = UserDefaults.standard.object(forKey: key) as? Int else {
            // First time on this device: nothing to celebrate yet.
            UserDefaults.standard.set(current, forKey: key)
            return
        }
        if current > celebrated { pendingCelebration = current }
    }

    // MARK: Intro

    private static let introSeenKey = "aliaro.xp.introSeen"

    /// The intro was already shown on this device (the retroactive summary waits for it).
    var introSeen: Bool { UserDefaults.standard.bool(forKey: Self.introSeenKey) }

    /// Main tabs on screen and nothing else over them: show the intro if this
    /// device hasn't seen it (both people updating and people who join later).
    func showIntroIfNeeded() {
        guard !showIntro, !UserDefaults.standard.bool(forKey: Self.introSeenKey) else { return }
        Track.event("family_xp_intro_shown")
        showIntro = true
    }

    func finishIntro(completed: Bool) {
        UserDefaults.standard.set(true, forKey: Self.introSeenKey)
        Track.event("family_xp_intro_closed", ["completed": completed])
        showIntro = false
        ringPulse += 1
    }

    /// Debug menu: show it again.
    func debugShowIntro() {
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            showIntro = true
        }
    }

    /// Debug menu: show the level-up celebration for the current level.
    func debugShowLevelUp() {
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            pendingCelebration = max(level, 1)
        }
    }

    func markCelebrated() {
        guard let familyID, let level = pendingCelebration else { return }
        UserDefaults.standard.set(level, forKey: celebratedKey(familyID))
        pendingCelebration = nil
    }
}
