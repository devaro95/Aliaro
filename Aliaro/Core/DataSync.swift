import Foundation
import SwiftData
import Supabase

// MARK: - Remote rows (Supabase) — one per table, flat snake_case shape
// so it matches Postgres's columns exactly.

struct RemoteFamilyMember: FamilySynced {
    static let tableName = "family_members"
    var id: UUID
    var family_id: UUID
    var name: String
    var emoji: String
    var is_creator: Bool
    var joined_at: Date
    var is_admin: Bool = false
    var restricted_permissions: [String] = []
    /// World map color ("RRGGBB"); nil = default.
    var map_color: String?
}

struct RemoteDish: FamilySynced {
    static let tableName = "dishes"
    var id: UUID
    var family_id: UUID
    var name: String
    var created_at: Date
}

struct RemoteRecipe: FamilySynced {
    static let tableName = "recipes"
    var id: UUID
    var family_id: UUID
    var name: String
    var categories: [String]
    var ingredients: [RecipeIngredient]
    var steps: String
    var servings: Int
    var prep_minutes: Int?
    var cook_minutes: Int?
    var photo_path: String?
    var created_at: Date
    var updated_at: Date
    var created_by: UUID?
    var created_by_name: String?
    /// Optional so rows from before the column existed still decode.
    var links: [String]?
    /// Names of the links, same order ("" = none). Optional for older rows.
    var link_names: [String]?
}

/// Dated menu (table `meal_plan_days`). The legacy weekday-based
/// `meal_plan_entries` table is only kept (and bridged server-side) for
/// app versions released before dated menus.
struct RemoteMealPlanEntry: FamilySynced {
    static let tableName = "meal_plan_days"
    var id: UUID
    var family_id: UUID
    /// Postgres `date` ("yyyy-MM-dd"), local day.
    var date: String
    var meal_type: String
    var dish_id: UUID
    var dish_name: String
    var updated_at: Date
    /// Order within the day + meal (several dishes per meal).
    var position: Int?
}

struct RemoteGroceryItem: FamilySynced {
    static let tableName = "grocery_items"
    var id: UUID
    var family_id: UUID
    var name: String
    var created_at: Date
    /// List it belongs to (nil = old product, from before lists had their own).
    var list_id: UUID?
}

struct RemoteShoppingList: FamilySynced {
    static let tableName = "shopping_lists"
    var id: UUID
    var family_id: UUID
    var name: String
    var position: Int
    var created_at: Date
    /// Set = private list, only this member sees it (RLS in Supabase).
    var owner_member_id: UUID?
}

struct RemoteShoppingListEntry: FamilySynced {
    static let tableName = "shopping_list_entries"
    var id: UUID
    var family_id: UUID
    var item_id: UUID
    var list_id: UUID
    var name: String
    var is_checked: Bool
    var added_at: Date
    var checked_at: Date?
    var quantity: String?

    /// Explicit nulls so removing the quantity (or unchecking) also clears
    /// it in Supabase (the synthesized encoder would just omit them).
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(family_id, forKey: .family_id)
        try c.encode(item_id, forKey: .item_id)
        try c.encode(list_id, forKey: .list_id)
        try c.encode(name, forKey: .name)
        try c.encode(is_checked, forKey: .is_checked)
        try c.encode(added_at, forKey: .added_at)
        try c.encode(checked_at, forKey: .checked_at)
        try c.encode(quantity, forKey: .quantity)
    }
}

struct RemoteHouseTask: FamilySynced {
    static let tableName = "house_tasks"
    var id: UUID
    var family_id: UUID
    var name: String
    var interval_days: Int?
    var scheduled_at: Date?
    var for_everyone: Bool
    var member_ids: [UUID]
    var created_by: UUID?
    var created_by_name: String?
    /// Optional so rows from DBs without this column still decode.
    var color: String?
    /// Seconds before `scheduled_at` (nil = default alert at the time).
    var alert_offsets: [Int]?

    /// Explicit nulls for `interval_days`/`scheduled_at`, so removing the
    /// cadence or the schedule when editing also clears it in Supabase
    /// (the synthesized encoder would just omit them).
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(family_id, forKey: .family_id)
        try c.encode(name, forKey: .name)
        try c.encode(interval_days, forKey: .interval_days)
        try c.encode(scheduled_at, forKey: .scheduled_at)
        try c.encode(for_everyone, forKey: .for_everyone)
        try c.encode(member_ids, forKey: .member_ids)
        try c.encode(created_by, forKey: .created_by)
        try c.encode(created_by_name, forKey: .created_by_name)
        try c.encode(color, forKey: .color)
        try c.encodeIfPresent(alert_offsets, forKey: .alert_offsets)
    }
}

struct RemoteHouseTaskLog: FamilySynced {
    static let tableName = "house_task_logs"
    var id: UUID
    var family_id: UUID
    var task_id: UUID
    var task_name: String
    var completed_at: Date
    var note: String?
    var created_by: UUID?
    var created_by_name: String?
}

struct RemoteFamilyEvent: FamilySynced {
    static let tableName = "family_events"
    var id: UUID
    var family_id: UUID
    var title: String
    var note: String?
    var start_date: Date
    var end_date: Date
    var emoji: String
    var created_at: Date
    var created_by: UUID?
    var created_by_name: String?
    var for_everyone: Bool
    var member_ids: [UUID]
    var is_all_day: Bool
    /// Optional so rows from DBs without these columns still decode.
    var repeat_interval: Int?
    var repeat_unit: String?
    /// "" = no color (so clearing it also reaches Supabase).
    var color: String?
    var repeat_until: Date?
    var excluded_dates: [String]?
    /// Seconds before the start (nil = default alert).
    var alert_offsets: [Int]?
    var category_id: UUID?

    /// Explicit null for `repeat_until`, so removing the end date when
    /// editing also clears it in Supabase (the synthesized encoder omits nils).
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(family_id, forKey: .family_id)
        try c.encode(title, forKey: .title)
        try c.encode(note, forKey: .note)
        try c.encode(start_date, forKey: .start_date)
        try c.encode(end_date, forKey: .end_date)
        try c.encode(emoji, forKey: .emoji)
        try c.encode(created_at, forKey: .created_at)
        try c.encode(created_by, forKey: .created_by)
        try c.encode(created_by_name, forKey: .created_by_name)
        try c.encode(for_everyone, forKey: .for_everyone)
        try c.encode(member_ids, forKey: .member_ids)
        try c.encode(is_all_day, forKey: .is_all_day)
        try c.encodeIfPresent(repeat_interval, forKey: .repeat_interval)
        try c.encodeIfPresent(repeat_unit, forKey: .repeat_unit)
        try c.encodeIfPresent(color, forKey: .color)
        try c.encode(repeat_until, forKey: .repeat_until)
        try c.encode(excluded_dates ?? [], forKey: .excluded_dates)
        try c.encodeIfPresent(alert_offsets, forKey: .alert_offsets)
        try c.encodeIfPresent(category_id, forKey: .category_id)
    }
}

struct RemoteEventCategory: FamilySynced {
    static let tableName = "event_categories"
    var id: UUID
    var family_id: UUID
    var name: String
    var color: String
    var default_key: String?
    var position: Int
    var created_at: Date
}

struct RemoteReminder: FamilySynced {
    static let tableName = "reminders"
    var id: UUID
    var family_id: UUID
    var title: String
    var note: String?
    var fire_date: Date
    var notify_everyone: Bool
    var recipient_ids: [UUID]
    var advance_notice_seconds: [Int]
    var notification_id: String
    var created_at: Date
    /// Which alerts (0 = exact time, or seconds of advance notice) the
    /// server already sent. Only the server writes this; the client sends
    /// it empty on every save so delivery gets rescheduled.
    var notified_offsets: [Int]
    var created_by: UUID?
    var created_by_name: String?
    /// Optional so rows decode before the column exists in an environment.
    var is_done: Bool?
    var done_at: Date?
    /// daily | weekly | monthly | yearly, or null (does not repeat).
    var repeat_rule: String?

    enum CodingKeys: String, CodingKey {
        case id, family_id, title, note, fire_date, notify_everyone, recipient_ids,
             advance_notice_seconds, notification_id, created_at, notified_offsets,
             created_by, created_by_name, is_done, done_at, repeat_rule
    }

    /// Explicit nulls for the clearable columns: the synthesized encoder
    /// omits nil, so an upsert would keep the old value (e.g. turning
    /// repetition off would not clear `repeat_rule`).
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(family_id, forKey: .family_id)
        try c.encode(title, forKey: .title)
        try c.encode(note, forKey: .note)
        try c.encode(fire_date, forKey: .fire_date)
        try c.encode(notify_everyone, forKey: .notify_everyone)
        try c.encode(recipient_ids, forKey: .recipient_ids)
        try c.encode(advance_notice_seconds, forKey: .advance_notice_seconds)
        try c.encode(notification_id, forKey: .notification_id)
        try c.encode(created_at, forKey: .created_at)
        try c.encode(notified_offsets, forKey: .notified_offsets)
        try c.encodeIfPresent(created_by, forKey: .created_by)
        try c.encodeIfPresent(created_by_name, forKey: .created_by_name)
        try c.encodeIfPresent(is_done, forKey: .is_done)
        try c.encode(done_at, forKey: .done_at)
        try c.encode(repeat_rule, forKey: .repeat_rule)
    }
}

struct RemoteBoardNote: FamilySynced {
    static let tableName = "board_notes"
    var id: UUID
    var family_id: UUID
    var text: String
    var color_index: Int
    var position: Int
    var for_everyone: Bool
    var member_ids: [UUID]
    var created_at: Date
    var updated_at: Date
    var created_by: UUID?
    var created_by_name: String?
}

struct RemoteCategory: FamilySynced {
    static let tableName = "categories"
    var id: UUID
    var family_id: UUID
    var name: String
    var emoji: String
    var is_default: Bool
    var created_at: Date
}

struct RemoteExpense: FamilySynced {
    static let tableName = "expenses"
    var id: UUID
    var family_id: UUID
    var name: String
    var amount: Double
    var is_income: Bool
    var person_id: UUID
    var person_name: String
    var category_ids: [UUID]
    /// NULL or empty = split equally among everyone (see `Expense.splitMemberIDs`).
    /// Always sent (empty to clear), so an edit can go back to "everyone".
    var split_member_ids: [UUID]?
    var split_amounts: [Double]?
    var occurred_at: Date
    var created_at: Date
}

struct RemoteExpenseSettlement: FamilySynced {
    static let tableName = "expense_settlements"
    var id: UUID
    var family_id: UUID
    var from_member_id: UUID
    var from_name: String
    var to_member_id: UUID
    var to_name: String
    var amount: Double
    var occurred_at: Date
    var created_at: Date
}

struct RemoteRecurringExpense: FamilySynced {
    static let tableName = "recurring_expenses"
    var id: UUID
    var family_id: UUID
    var name: String
    var amount: Double
    var person_id: UUID
    var person_name: String
    var category_ids: [UUID]
    var split_member_ids: [UUID]?
    var split_amounts: [Double]?
    var interval_count: Int
    var interval_unit: String
    /// Postgres `date` ("yyyy-MM-dd"): a calendar day, kept as text so no time zone shifts it.
    var next_date: String
    var anchor_day: Int
    var is_paused: Bool
    var created_by: UUID?
    var created_by_name: String?
    var created_at: Date
}

struct RemoteActivityLogEntry: FamilySynced {
    static let tableName = "activity_log_entries"
    var id: UUID
    var family_id: UUID
    var entity_type: String
    var entity_name: String
    var action: String
    var actor_id: UUID?
    var actor_name: String?
    var created_at: Date
}

struct RemoteExpenseArchive: FamilySynced {
    static let tableName = "expense_archives"
    var id: UUID
    var family_id: UUID
    var name: String
    var start_date: Date
    var end_date: Date
    var archived_by_name: String?
    var snapshot: ExpenseArchiveSnapshot
    var created_at: Date
}

struct RemoteWifiNetwork: FamilySynced {
    static let tableName = "wifi_networks"
    var id: UUID
    var family_id: UUID
    var label: String
    var ssid: String
    var password: String
    var security: String
    var position: Int
    var created_at: Date
    var updated_at: Date
    var created_by: UUID?
    var created_by_name: String?
}

struct RemoteGift: FamilySynced {
    static let tableName = "gifts"
    var id: UUID
    var family_id: UUID
    var owner_member_id: UUID
    var name: String
    var description: String
    var url: String
    var estimated_price: Double?
    var position: Int
    var created_at: Date
    var updated_at: Date
    var created_by: UUID?
    var created_by_name: String?
}

/// Only reaches members who are NOT the gift's owner (RLS), so the surprise holds.
struct RemoteGiftReservation: FamilySynced {
    static let tableName = "gift_reservations"
    var id: UUID
    var gift_id: UUID
    var family_id: UUID
    var reserved_by: UUID
    var reserved_by_name: String?
    var created_at: Date
}

struct RemoteFamilyPlace: FamilySynced {
    static let tableName = "family_places"
    var id: UUID
    var family_id: UUID
    var name: String
    var category: String
    var latitude: Double
    var longitude: Double
    var address: String
    var notes: String
    var created_at: Date
    var updated_at: Date
    var created_by: UUID?
    var created_by_name: String?
}

struct RemotePlaceCategory: FamilySynced {
    static let tableName = "place_categories"
    var id: UUID
    var family_id: UUID
    var name: String
    var icon: String
    var color: String
    var created_at: Date
    var updated_at: Date
    var created_by: UUID?
    var created_by_name: String?
}

struct RemoteVisitedCountry: FamilySynced {
    static let tableName = "visited_countries"
    var id: UUID
    var family_id: UUID
    var member_id: UUID
    var country_code: String
    var created_at: Date
    var year: Int?

    /// Always sends `year` (null clears it: the synthesized encoder would leave it out).
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(family_id, forKey: .family_id)
        try c.encode(member_id, forKey: .member_id)
        try c.encode(country_code, forKey: .country_code)
        try c.encode(created_at, forKey: .created_at)
        try c.encode(year, forKey: .year)
    }
}

/// Coordinates syncing all of the app's data (menu, shopping, tasks,
/// calendar, reminders) with Supabase: initial load, real time from any
/// device in the group, and uploading local changes.
/// Each screen calls `push·`/`delete·` right after touching SwiftData;
/// `startAll` is called once when entering the tabs.
@MainActor
final class AppDataSyncCoordinator: ObservableObject {
    /// Last sync error (initial fetch), if any. `nil` doesn't mean every
    /// table loaded fine, only that none of them failed.
    @Published var lastError: String?
    /// Set to `true` when the creator removes this device from the
    /// family group (detected in real time on `family_members`). The
    /// root view observes this to clear the local session.
    @Published var wasRemovedFromFamily = false

    private let familyMembers = RemoteSync<RemoteFamilyMember>()
    private let dishes = RemoteSync<RemoteDish>()
    private let recipes = RemoteSync<RemoteRecipe>()
    private let mealPlanEntries = RemoteSync<RemoteMealPlanEntry>()
    private let groceryItems = RemoteSync<RemoteGroceryItem>()
    private let shoppingLists = RemoteSync<RemoteShoppingList>()
    private let shoppingListEntries = RemoteSync<RemoteShoppingListEntry>()
    private let houseTasks = RemoteSync<RemoteHouseTask>()
    private let houseTaskLogs = RemoteSync<RemoteHouseTaskLog>()
    private let familyEvents = RemoteSync<RemoteFamilyEvent>()
    private let eventCategories = RemoteSync<RemoteEventCategory>()
    private let reminders = RemoteSync<RemoteReminder>()
    private let boardNotes = RemoteSync<RemoteBoardNote>()
    private let categories = RemoteSync<RemoteCategory>()
    private let expenses = RemoteSync<RemoteExpense>()
    private let expenseSettlements = RemoteSync<RemoteExpenseSettlement>()
    private let recurringExpenses = RemoteSync<RemoteRecurringExpense>()
    private let activityLogEntries = RemoteSync<RemoteActivityLogEntry>()
    private let expenseArchives = RemoteSync<RemoteExpenseArchive>()
    private let wifiNetworks = RemoteSync<RemoteWifiNetwork>()
    private let familyPlaces = RemoteSync<RemoteFamilyPlace>()
    private let placeCategories = RemoteSync<RemotePlaceCategory>()
    private let visitedCountries = RemoteSync<RemoteVisitedCountry>()
    private let gifts = RemoteSync<RemoteGift>()
    private let giftReservations = RemoteSync<RemoteGiftReservation>()

    private var started = false
    /// Kept so `refreshWidgetSnapshot()` can be called from places (like
    /// `pushReminder`) that don't receive a `modelContext` themselves.
    private var widgetModelContext: ModelContext?

    private func refreshWidgetSnapshot() {
        guard let modelContext = widgetModelContext else { return }
        WidgetSnapshotWriter.refresh(modelContext: modelContext)
    }

    func startAll(familyID: UUID, currentMemberID: UUID, modelContext: ModelContext) async {
        guard !started else { return }
        started = true
        widgetModelContext = modelContext

        // Before fetching anything, we confirm we're still members of the
        // group: if we were removed while the app was closed, there's no
        // real-time event to catch it, so we check here on startup.
        guard await startFamilyMembers(familyID: familyID, currentMemberID: currentMemberID, modelContext: modelContext) else {
            started = false
            wasRemovedFromFamily = true
            return
        }
        await startDishes(familyID: familyID, modelContext: modelContext)
        await startRecipes(familyID: familyID, modelContext: modelContext)
        await startMealPlanEntries(familyID: familyID, modelContext: modelContext)
        await startGroceryItems(familyID: familyID, modelContext: modelContext)
        await startShoppingLists(familyID: familyID, modelContext: modelContext)
        await startShoppingListEntries(familyID: familyID, modelContext: modelContext)
        await startHouseTasks(familyID: familyID, modelContext: modelContext)
        await startHouseTaskLogs(familyID: familyID, modelContext: modelContext)
        await startEventCategories(familyID: familyID, modelContext: modelContext)
        await startFamilyEvents(familyID: familyID, modelContext: modelContext)
        backfillEventCategories(familyID: familyID, modelContext: modelContext)
        await startReminders(familyID: familyID, modelContext: modelContext)
        await startBoardNotes(familyID: familyID, modelContext: modelContext)
        await startCategories(familyID: familyID, modelContext: modelContext)
        await startExpenses(familyID: familyID, modelContext: modelContext)
        await startExpenseSettlements(familyID: familyID, modelContext: modelContext)
        await startRecurringExpenses(familyID: familyID, modelContext: modelContext)
        await startActivityLogEntries(familyID: familyID, modelContext: modelContext)
        await startExpenseArchives(familyID: familyID, modelContext: modelContext)
        await startWifiNetworks(familyID: familyID, modelContext: modelContext)
        await startFamilyPlaces(familyID: familyID, modelContext: modelContext)
        await startPlaceCategories(familyID: familyID, modelContext: modelContext)
        await startVisitedCountries(familyID: familyID, modelContext: modelContext)
        await startGifts(familyID: familyID, modelContext: modelContext)
        await startGiftReservations(familyID: familyID, modelContext: modelContext)
        refreshWidgetSnapshot()
    }

    /// Deletes local records of `type` that no longer exist on the server:
    /// deletes missed while offline/suspended, or leftovers from another
    /// family. The server is the source of truth after a full fetch.
    private func pruneLocal<M: PersistentModel>(_ type: M.Type, id: KeyPath<M, UUID>, keeping remoteIDs: [UUID], modelContext: ModelContext) {
        let keep = Set(remoteIDs)
        guard let local = try? modelContext.fetch(FetchDescriptor<M>()) else { return }
        for item in local where !keep.contains(item[keyPath: id]) {
            modelContext.delete(item)
        }
    }

    private var isResyncing = false

    /// Re-fetches everything and reconnects the real-time channels when the
    /// app returns from the background: iOS drops the socket while
    /// suspended and changes made in that window are never replayed.
    func resyncAfterBackground(familyID: UUID, currentMemberID: UUID, modelContext: ModelContext) async {
        guard started, !isResyncing else { return }
        isResyncing = true
        defer { isResyncing = false }
        await stopAll()
        await startAll(familyID: familyID, currentMemberID: currentMemberID, modelContext: modelContext)
    }

    /// Closes all real-time channels (when leaving the family group).
    func stopAll() async {
        guard started else { return }
        started = false
        await familyMembers.stop()
        await dishes.stop()
        await recipes.stop()
        await mealPlanEntries.stop()
        await groceryItems.stop()
        await shoppingLists.stop()
        await shoppingListEntries.stop()
        await houseTasks.stop()
        await houseTaskLogs.stop()
        await familyEvents.stop()
        await eventCategories.stop()
        await reminders.stop()
        await boardNotes.stop()
        await categories.stop()
        await expenses.stop()
        await expenseSettlements.stop()
        await activityLogEntries.stop()
        await expenseArchives.stop()
        await wifiNetworks.stop()
        await familyPlaces.stop()
        await placeCategories.stop()
        await visitedCountries.stop()
        await gifts.stop()
        await giftReservations.stop()
    }

    // MARK: FamilyMembers

    /// Fetches the member list and starts its real-time channel. Returns
    /// `false` if, after the fetch, our own `currentMemberID` no longer
    /// appears in the group (we were removed at some point while the app
    /// wasn't listening) — in that case we don't subscribe or sync the
    /// rest of the tables.
    @discardableResult
    private func startFamilyMembers(familyID: UUID, currentMemberID: UUID, modelContext: ModelContext) async -> Bool {
        var stillMember = true
        do {
            let remote = try await familyMembers.fetchAll(familyID: familyID)
            // Empty = RLS saw no session (a real member always sees at least
            // their own row): we can't tell, so don't treat it as removed
            // nor purge the local members.
            guard !remote.isEmpty else { throw CancellationError() }
            stillMember = remote.contains { $0.id == currentMemberID }
            let remoteIDs = Set(remote.map(\.id))
            for r in remote { applyFamilyMember(r, currentMemberID: currentMemberID, modelContext: modelContext) }
            // Purges local members that no longer exist in the remote
            // group: leftovers from a previous family that was never
            // properly left (e.g. deleted by hand in Supabase, or the
            // device was reinstalled without going through "leave group").
            if let localMembers = try? modelContext.fetch(FetchDescriptor<FamilyMember>()) {
                for local in localMembers where !remoteIDs.contains(local.id) {
                    modelContext.delete(local)
                }
            }
        } catch {
            lastError = error.localizedDescription
        }
        guard stillMember else { return false }

        await familyMembers.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyFamilyMember(r, currentMemberID: currentMemberID, modelContext: modelContext) },
            onDelete: { [weak self] id in
                let descriptor = FetchDescriptor<FamilyMember>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                }
                // If the deleted member is us, the creator has removed
                // us from the group (or we've left from another
                // device): the local session needs to be cleared.
                if id == currentMemberID {
                    self?.wasRemovedFromFamily = true
                }
            }
        )
        return true
    }

    private func applyFamilyMember(_ remote: RemoteFamilyMember, currentMemberID: UUID, modelContext: ModelContext) {
        let descriptor = FetchDescriptor<FamilyMember>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.name = remote.name
            existing.emoji = remote.emoji
            existing.isCreator = remote.is_creator
            existing.isCurrentDevice = remote.id == currentMemberID
            existing.isAdmin = remote.is_admin
            existing.restrictedPermissions = remote.restricted_permissions
            existing.mapColor = remote.map_color
        } else {
            let member = FamilyMember(
                id: remote.id, name: remote.name, emoji: remote.emoji,
                createdAt: remote.joined_at, isCurrentDevice: remote.id == currentMemberID,
                isCreator: remote.is_creator, isAdmin: remote.is_admin,
                restrictedPermissions: remote.restricted_permissions
            )
            member.mapColor = remote.map_color
            modelContext.insert(member)
        }
    }

    // MARK: Dishes

    private func startDishes(familyID: UUID, modelContext: ModelContext) async {
        do {
            let remote = try await dishes.fetchAll(familyID: familyID)
            for r in remote { applyDish(r, modelContext: modelContext) }
            pruneLocal(Dish.self, id: \.id, keeping: remote.map(\.id), modelContext: modelContext)
        } catch {
            lastError = error.localizedDescription
        }
        await dishes.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyDish(r, modelContext: modelContext) },
            onDelete: { id in
                let descriptor = FetchDescriptor<Dish>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                }
            }
        )
    }

    private func applyDish(_ remote: RemoteDish, modelContext: ModelContext) {
        let descriptor = FetchDescriptor<Dish>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.name = remote.name
        } else {
            modelContext.insert(Dish(id: remote.id, name: remote.name, createdAt: remote.created_at))
        }
    }

    func pushDish(_ dish: Dish, familyID: UUID) {
        let record = RemoteDish(id: dish.id, family_id: familyID, name: dish.name, created_at: dish.createdAt)
        Task { try? await dishes.push(record) }
    }

    func deleteDish(id: UUID) {
        Task { try? await dishes.remove(id: id) }
    }

    // MARK: Recipes

    /// Storage bucket for recipe photos; objects live at `<family_id>/<recipe_id>-<random>.jpg`.
    private static let recipePhotosBucket = "recipe-photos"

    private func startRecipes(familyID: UUID, modelContext: ModelContext) async {
        do {
            let remote = try await recipes.fetchAll(familyID: familyID)
            for r in remote { applyRecipe(r, modelContext: modelContext) }
            pruneLocal(Recipe.self, id: \.id, keeping: remote.map(\.id), modelContext: modelContext)
        } catch {
            lastError = error.localizedDescription
        }
        await recipes.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyRecipe(r, modelContext: modelContext) },
            onDelete: { id in
                let descriptor = FetchDescriptor<Recipe>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                }
            }
        )
    }

    private func applyRecipe(_ remote: RemoteRecipe, modelContext: ModelContext) {
        let descriptor = FetchDescriptor<Recipe>(predicate: #Predicate { $0.id == remote.id })
        let recipe: Recipe
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.name = remote.name
            existing.categories = remote.categories
            existing.ingredients = remote.ingredients
            existing.steps = remote.steps
            existing.servings = remote.servings
            existing.prepMinutes = remote.prep_minutes
            existing.cookMinutes = remote.cook_minutes
            existing.updatedAt = remote.updated_at
            existing.createdByID = remote.created_by
            existing.createdByName = remote.created_by_name
            existing.links = remote.links ?? []
            existing.linkNames = remote.link_names ?? []
            if existing.photoPath != remote.photo_path {
                existing.photoPath = remote.photo_path
                existing.photoData = nil
            }
            recipe = existing
        } else {
            recipe = Recipe(
                id: remote.id, name: remote.name, categories: remote.categories,
                ingredients: remote.ingredients, steps: remote.steps, servings: remote.servings,
                prepMinutes: remote.prep_minutes, cookMinutes: remote.cook_minutes, photoPath: remote.photo_path,
                createdAt: remote.created_at, updatedAt: remote.updated_at,
                createdByID: remote.created_by, createdByName: remote.created_by_name,
                links: remote.links ?? [],
                linkNames: remote.link_names ?? []
            )
            modelContext.insert(recipe)
        }
        if recipe.photoData == nil, let path = recipe.photoPath {
            downloadRecipePhoto(recipe, path: path)
        }
    }

    private func downloadRecipePhoto(_ recipe: Recipe, path: String) {
        Task {
            guard let data = try? await supabase.storage.from(Self.recipePhotosBucket).download(path: path) else { return }
            // Skip if the photo changed again while downloading.
            if recipe.photoPath == path { recipe.photoData = data }
        }
    }

    /// Saves a recipe. With `newPhoto`, uploads it first (a fresh path per
    /// upload, so other devices notice the change) and removes the old
    /// file; with `removePhoto`, clears it.
    func pushRecipe(_ recipe: Recipe, familyID: UUID, newPhoto: Data? = nil, removePhoto: Bool = false) {
        let oldPath = recipe.photoPath
        if let newPhoto {
            let path = "\(familyID.uuidString.lowercased())/\(recipe.id.uuidString.lowercased())-\(UUID().uuidString.prefix(8).lowercased()).jpg"
            recipe.photoData = newPhoto
            recipe.photoPath = path
            Task {
                do {
                    _ = try await supabase.storage.from(Self.recipePhotosBucket).upload(
                        path, data: newPhoto, options: FileOptions(contentType: "image/jpeg", upsert: true)
                    )
                } catch {
                    lastError = error.localizedDescription
                }
                try? await recipes.push(remoteRecipe(recipe, familyID: familyID))
                if let oldPath { _ = try? await supabase.storage.from(Self.recipePhotosBucket).remove(paths: [oldPath]) }
            }
            return
        }
        if removePhoto {
            recipe.photoData = nil
            recipe.photoPath = nil
        }
        let record = remoteRecipe(recipe, familyID: familyID)
        Task {
            try? await recipes.push(record)
            if removePhoto, let oldPath { _ = try? await supabase.storage.from(Self.recipePhotosBucket).remove(paths: [oldPath]) }
        }
    }

    func deleteRecipe(id: UUID, photoPath: String?) {
        Task {
            try? await recipes.remove(id: id)
            if let photoPath { _ = try? await supabase.storage.from(Self.recipePhotosBucket).remove(paths: [photoPath]) }
        }
    }

    private func remoteRecipe(_ recipe: Recipe, familyID: UUID) -> RemoteRecipe {
        RemoteRecipe(
            id: recipe.id, family_id: familyID, name: recipe.name, categories: recipe.categories,
            ingredients: recipe.ingredients, steps: recipe.steps, servings: recipe.servings,
            prep_minutes: recipe.prepMinutes, cook_minutes: recipe.cookMinutes, photo_path: recipe.photoPath,
            created_at: recipe.createdAt, updated_at: recipe.updatedAt,
            created_by: recipe.createdByID, created_by_name: recipe.createdByName,
            links: recipe.links,
            link_names: recipe.linkNames
        )
    }

    // MARK: MealPlanEntries

    private func startMealPlanEntries(familyID: UUID, modelContext: ModelContext) async {
        do {
            // First launch of this version in the family: the server fills
            // the current week with the weekly template the family has today
            // (idempotent, a no-op afterwards). See `meal_plan_activate`.
            struct ActivateParams: Encodable { let p_family: UUID }
            // Best-effort: if it fails it simply runs again on the next launch.
            _ = try? await supabase.rpc("meal_plan_activate", params: ActivateParams(p_family: familyID)).execute()

            let remote = try await mealPlanEntries.fetchAll(familyID: familyID)
            for r in remote { applyMealPlanEntry(r, modelContext: modelContext) }
            // Anything not on the server anymore (deleted while the app was
            // closed, or rows from the old weekday model) goes away locally.
            let remoteIDs = Set(remote.map(\.id))
            for entry in (try? modelContext.fetch(FetchDescriptor<MealPlanEntry>())) ?? [] where !remoteIDs.contains(entry.id) {
                modelContext.delete(entry)
            }
            refreshWidgetSnapshot()
        } catch {
            lastError = error.localizedDescription
        }
        await mealPlanEntries.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyMealPlanEntry(r, modelContext: modelContext) },
            onDelete: { [weak self] id in
                let descriptor = FetchDescriptor<MealPlanEntry>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                }
                self?.refreshWidgetSnapshot()
            }
        )
    }

    private func applyMealPlanEntry(_ remote: RemoteMealPlanEntry, modelContext: ModelContext) {
        guard let date = MenuCalendar.date(fromKey: remote.date) else { return }
        let descriptor = FetchDescriptor<MealPlanEntry>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.date = date
            existing.mealType = remote.meal_type
            existing.dishID = remote.dish_id
            existing.dishName = remote.dish_name
            existing.updatedAt = remote.updated_at
            existing.position = remote.position ?? 0
        } else {
            modelContext.insert(MealPlanEntry(
                id: remote.id,
                date: date,
                mealType: remote.meal_type,
                dishID: remote.dish_id,
                dishName: remote.dish_name,
                updatedAt: remote.updated_at,
                position: remote.position ?? 0
            ))
        }
        refreshWidgetSnapshot()
    }

    func pushMealPlanEntry(_ entry: MealPlanEntry, familyID: UUID) {
        let record = RemoteMealPlanEntry(
            id: entry.id, family_id: familyID, date: MenuCalendar.key(entry.date), meal_type: entry.mealType,
            dish_id: entry.dishID, dish_name: entry.dishName, updated_at: entry.updatedAt,
            position: entry.position
        )
        Task {
            do {
                try await mealPlanEntries.push(record)
            } catch let error as PostgrestError where error.code == "23505" {
                // Another device already filled this slot (day + meal) with a
                // different id: adopt that row's id and overwrite its dish.
                await resolveMealSlotConflict(record, localEntry: entry)
            } catch {
                lastError = error.localizedDescription
            }
        }
        refreshWidgetSnapshot()
    }

    private func resolveMealSlotConflict(_ record: RemoteMealPlanEntry, localEntry: MealPlanEntry) async {
        do {
            let existing: RemoteMealPlanEntry = try await supabase
                .from(RemoteMealPlanEntry.tableName)
                .select()
                .eq("family_id", value: record.family_id)
                .eq("date", value: record.date)
                .eq("meal_type", value: record.meal_type)
                .single()
                .execute()
                .value
            var merged = record
            merged.id = existing.id
            merged.updated_at = .now
            try await mealPlanEntries.push(merged)
            localEntry.id = existing.id
            localEntry.updatedAt = merged.updated_at
            refreshWidgetSnapshot()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func deleteMealPlanEntry(id: UUID) {
        Task { try? await mealPlanEntries.remove(id: id) }
        refreshWidgetSnapshot()
    }

    // MARK: GroceryItems

    private func startGroceryItems(familyID: UUID, modelContext: ModelContext) async {
        do {
            let remote = try await groceryItems.fetchAll(familyID: familyID)
            for r in remote { applyGroceryItem(r, modelContext: modelContext) }
            pruneLocal(GroceryItem.self, id: \.id, keeping: remote.map(\.id), modelContext: modelContext)
        } catch {
            lastError = error.localizedDescription
        }
        await groceryItems.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyGroceryItem(r, modelContext: modelContext) },
            onDelete: { id in
                let descriptor = FetchDescriptor<GroceryItem>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                }
            }
        )
    }

    private func applyGroceryItem(_ remote: RemoteGroceryItem, modelContext: ModelContext) {
        let descriptor = FetchDescriptor<GroceryItem>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.name = remote.name
            existing.listID = remote.list_id
        } else {
            modelContext.insert(GroceryItem(id: remote.id, name: remote.name, listID: remote.list_id, createdAt: remote.created_at))
        }
    }

    func pushGroceryItem(_ item: GroceryItem, familyID: UUID) {
        let record = RemoteGroceryItem(id: item.id, family_id: familyID, name: item.name, created_at: item.createdAt, list_id: item.listID)
        Task { try? await groceryItems.push(record) }
    }

    func deleteGroceryItem(id: UUID) {
        Task { try? await groceryItems.remove(id: id) }
    }

    // MARK: ShoppingLists

    private func startShoppingLists(familyID: UUID, modelContext: ModelContext) async {
        do {
            let remote = try await shoppingLists.fetchAll(familyID: familyID)
            for r in remote { applyShoppingList(r, modelContext: modelContext) }
            pruneLocal(ShoppingList.self, id: \.id, keeping: remote.map(\.id), modelContext: modelContext)
        } catch {
            lastError = error.localizedDescription
        }
        await shoppingLists.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyShoppingList(r, modelContext: modelContext) },
            onDelete: { id in
                let descriptor = FetchDescriptor<ShoppingList>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                }
            }
        )
    }

    private func applyShoppingList(_ remote: RemoteShoppingList, modelContext: ModelContext) {
        let descriptor = FetchDescriptor<ShoppingList>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.name = remote.name
            existing.position = remote.position
            existing.ownerMemberID = remote.owner_member_id
        } else {
            modelContext.insert(ShoppingList(
                id: remote.id, name: remote.name, position: remote.position,
                ownerMemberID: remote.owner_member_id, createdAt: remote.created_at
            ))
        }
    }

    func pushShoppingList(_ list: ShoppingList, familyID: UUID) {
        let record = RemoteShoppingList(
            id: list.id, family_id: familyID, name: list.name, position: list.position,
            created_at: list.createdAt, owner_member_id: list.ownerMemberID
        )
        Task { try? await shoppingLists.push(record) }
    }

    func deleteShoppingList(id: UUID) {
        Task { try? await shoppingLists.remove(id: id) }
    }

    // MARK: ShoppingListEntries

    private func startShoppingListEntries(familyID: UUID, modelContext: ModelContext) async {
        do {
            let remote = try await shoppingListEntries.fetchAll(familyID: familyID)
            for r in remote { applyShoppingListEntry(r, modelContext: modelContext) }
            pruneLocal(ShoppingListEntry.self, id: \.id, keeping: remote.map(\.id), modelContext: modelContext)
        } catch {
            lastError = error.localizedDescription
        }
        await shoppingListEntries.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyShoppingListEntry(r, modelContext: modelContext) },
            onDelete: { id in
                let descriptor = FetchDescriptor<ShoppingListEntry>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                }
            }
        )
    }

    private func applyShoppingListEntry(_ remote: RemoteShoppingListEntry, modelContext: ModelContext) {
        let descriptor = FetchDescriptor<ShoppingListEntry>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.itemID = remote.item_id
            existing.listID = remote.list_id
            existing.name = remote.name
            existing.isChecked = remote.is_checked
            existing.addedAt = remote.added_at
            existing.checkedAt = remote.checked_at
            existing.quantity = remote.quantity
        } else {
            modelContext.insert(ShoppingListEntry(
                id: remote.id, itemID: remote.item_id, listID: remote.list_id, name: remote.name,
                isChecked: remote.is_checked, addedAt: remote.added_at, checkedAt: remote.checked_at,
                quantity: remote.quantity
            ))
        }
    }

    func pushShoppingListEntry(_ entry: ShoppingListEntry, familyID: UUID) {
        let record = RemoteShoppingListEntry(
            id: entry.id, family_id: familyID, item_id: entry.itemID, list_id: entry.listID, name: entry.name,
            is_checked: entry.isChecked, added_at: entry.addedAt, checked_at: entry.checkedAt,
            quantity: entry.quantity
        )
        Task { try? await shoppingListEntries.push(record) }
    }

    func deleteShoppingListEntry(id: UUID) {
        Task { try? await shoppingListEntries.remove(id: id) }
    }

    // MARK: HouseTasks

    private func startHouseTasks(familyID: UUID, modelContext: ModelContext) async {
        do {
            let remote = try await houseTasks.fetchAll(familyID: familyID)
            for r in remote { applyHouseTask(r, modelContext: modelContext) }
            pruneLocal(HouseTask.self, id: \.id, keeping: remote.map(\.id), modelContext: modelContext)
        } catch {
            lastError = error.localizedDescription
        }
        await houseTasks.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyHouseTask(r, modelContext: modelContext) },
            onDelete: { id in
                let descriptor = FetchDescriptor<HouseTask>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                }
            }
        )
    }

    private func applyHouseTask(_ remote: RemoteHouseTask, modelContext: ModelContext) {
        let descriptor = FetchDescriptor<HouseTask>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.name = remote.name
            existing.intervalDays = remote.interval_days
            existing.scheduledAt = remote.scheduled_at
            existing.forEveryone = remote.for_everyone
            existing.memberIDs = remote.member_ids
            existing.createdByID = remote.created_by
            existing.createdByName = remote.created_by_name
            existing.color = remote.color
            existing.alertOffsets = remote.alert_offsets
        } else {
            modelContext.insert(HouseTask(
                id: remote.id, name: remote.name, intervalDays: remote.interval_days,
                scheduledAt: remote.scheduled_at, forEveryone: remote.for_everyone, memberIDs: remote.member_ids,
                createdByID: remote.created_by, createdByName: remote.created_by_name, color: remote.color,
                alertOffsets: remote.alert_offsets
            ))
        }
    }

    func pushHouseTask(_ task: HouseTask, familyID: UUID) {
        let record = RemoteHouseTask(
            id: task.id, family_id: familyID, name: task.name, interval_days: task.intervalDays,
            scheduled_at: task.scheduledAt, for_everyone: task.forEveryone, member_ids: task.memberIDs,
            created_by: task.createdByID, created_by_name: task.createdByName, color: task.color,
            alert_offsets: task.alertOffsets
        )
        Task { try? await houseTasks.push(record) }
    }

    func deleteHouseTask(id: UUID) {
        Task { try? await houseTasks.remove(id: id) }
    }

    // MARK: HouseTaskLogs

    private func startHouseTaskLogs(familyID: UUID, modelContext: ModelContext) async {
        do {
            let remote = try await houseTaskLogs.fetchAll(familyID: familyID)
            for r in remote { applyHouseTaskLog(r, modelContext: modelContext) }
            pruneLocal(HouseTaskLog.self, id: \.id, keeping: remote.map(\.id), modelContext: modelContext)
        } catch {
            lastError = error.localizedDescription
        }
        await houseTaskLogs.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyHouseTaskLog(r, modelContext: modelContext) },
            onDelete: { id in
                let descriptor = FetchDescriptor<HouseTaskLog>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                }
            }
        )
    }

    private func applyHouseTaskLog(_ remote: RemoteHouseTaskLog, modelContext: ModelContext) {
        let descriptor = FetchDescriptor<HouseTaskLog>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.taskID = remote.task_id
            existing.taskName = remote.task_name
            existing.completedAt = remote.completed_at
            existing.note = remote.note
            existing.createdByID = remote.created_by
            existing.createdByName = remote.created_by_name
        } else {
            modelContext.insert(HouseTaskLog(
                id: remote.id, taskID: remote.task_id, taskName: remote.task_name,
                completedAt: remote.completed_at, note: remote.note,
                createdByID: remote.created_by, createdByName: remote.created_by_name
            ))
        }
    }

    func pushHouseTaskLog(_ log: HouseTaskLog, familyID: UUID) {
        let record = RemoteHouseTaskLog(
            id: log.id, family_id: familyID, task_id: log.taskID, task_name: log.taskName,
            completed_at: log.completedAt, note: log.note,
            created_by: log.createdByID, created_by_name: log.createdByName
        )
        Task { try? await houseTaskLogs.push(record) }
    }

    func deleteHouseTaskLog(id: UUID) {
        Task { try? await houseTaskLogs.remove(id: id) }
    }

    // MARK: FamilyEvents

    private func startFamilyEvents(familyID: UUID, modelContext: ModelContext) async {
        do {
            let remote = try await familyEvents.fetchAll(familyID: familyID)
            for r in remote { applyFamilyEvent(r, modelContext: modelContext) }
            pruneLocal(FamilyEvent.self, id: \.id, keeping: remote.map(\.id), modelContext: modelContext)
        } catch {
            lastError = error.localizedDescription
        }
        await familyEvents.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyFamilyEvent(r, modelContext: modelContext) },
            onDelete: { [weak self] id in
                let descriptor = FetchDescriptor<FamilyEvent>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                }
                self?.refreshWidgetSnapshot()
            }
        )
    }

    private func applyFamilyEvent(_ remote: RemoteFamilyEvent, modelContext: ModelContext) {
        let descriptor = FetchDescriptor<FamilyEvent>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.title = remote.title
            existing.note = remote.note
            existing.startDate = remote.start_date
            existing.endDate = remote.end_date
            existing.emoji = remote.emoji
            existing.createdByID = remote.created_by
            existing.createdByName = remote.created_by_name
            existing.forEveryone = remote.for_everyone
            existing.memberIDs = remote.member_ids
            existing.isAllDay = remote.is_all_day
            existing.repeatInterval = remote.repeat_interval ?? 0
            existing.repeatUnit = remote.repeat_unit ?? FamilyEventRepeatUnit.week.rawValue
            existing.color = remote.color.flatMap { $0.isEmpty ? nil : $0 }
            existing.repeatUntil = remote.repeat_until
            existing.excludedDates = remote.excluded_dates ?? []
            existing.alertOffsets = remote.alert_offsets
            existing.categoryID = remote.category_id
        } else {
            modelContext.insert(FamilyEvent(
                id: remote.id, title: remote.title, note: remote.note,
                startDate: remote.start_date, endDate: remote.end_date,
                emoji: remote.emoji, createdAt: remote.created_at,
                createdByID: remote.created_by, createdByName: remote.created_by_name,
                forEveryone: remote.for_everyone, memberIDs: remote.member_ids,
                isAllDay: remote.is_all_day,
                repeatInterval: remote.repeat_interval ?? 0,
                repeatUnit: remote.repeat_unit ?? FamilyEventRepeatUnit.week.rawValue,
                color: remote.color.flatMap { $0.isEmpty ? nil : $0 },
                repeatUntil: remote.repeat_until,
                excludedDates: remote.excluded_dates ?? [],
                alertOffsets: remote.alert_offsets,
                categoryID: remote.category_id
            ))
        }
        refreshWidgetSnapshot()
    }

    func pushFamilyEvent(_ event: FamilyEvent, familyID: UUID) {
        let record = RemoteFamilyEvent(
            id: event.id, family_id: familyID, title: event.title, note: event.note,
            start_date: event.startDate, end_date: event.endDate, emoji: event.emoji, created_at: event.createdAt,
            created_by: event.createdByID, created_by_name: event.createdByName,
            for_everyone: event.forEveryone, member_ids: event.memberIDs,
            is_all_day: event.isAllDay,
            repeat_interval: event.repeatInterval, repeat_unit: event.repeatUnit,
            color: event.color ?? "",
            repeat_until: event.repeatUntil, excluded_dates: event.excludedDates,
            alert_offsets: event.alertOffsets,
            category_id: event.categoryID
        )
        Task { try? await familyEvents.push(record) }
        refreshWidgetSnapshot()
    }

    // MARK: EventCategories

    /// Events from before categories (no `category_id`, an old icon) get the
    /// default category of their icon, once per family and device, and its
    /// color (replacing the color they had). Idempotent, so several devices
    /// doing it is harmless.
    private func backfillEventCategories(familyID: UUID, modelContext: ModelContext) {
        let key = "aliaro.eventCategories.backfilled.\(familyID.uuidString)"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        let categories = (try? modelContext.fetch(FetchDescriptor<EventCategory>())) ?? []
        guard !categories.isEmpty else { return } // categories not loaded yet: next time
        let events = (try? modelContext.fetch(FetchDescriptor<FamilyEvent>())) ?? []
        for event in events where event.categoryID == nil {
            guard let id = event.resolvedCategoryID(familyID: familyID),
                  let category = categories.first(where: { $0.id == id }) else { continue }
            event.categoryID = category.id
            event.color = category.color
            pushFamilyEvent(event, familyID: familyID)
        }
        try? modelContext.save()
        UserDefaults.standard.set(true, forKey: key)
    }

    private func startEventCategories(familyID: UUID, modelContext: ModelContext) async {
        do {
            let remote = try await eventCategories.fetchAll(familyID: familyID)
            for r in remote { applyEventCategory(r, modelContext: modelContext) }
            let remoteIDs = Set(remote.map(\.id))
            let local = (try? modelContext.fetch(FetchDescriptor<EventCategory>())) ?? []
            for category in local where !remoteIDs.contains(category.id) { modelContext.delete(category) }
            // The default categories (the old icons) are created once, when the
            // family has none yet; after that they can be deleted like any
            // other. Fixed ids: two devices doing it at once write the same rows.
            let seededKey = "aliaro.eventCategories.seeded.\(familyID.uuidString)"
            let seedDefaults = remote.isEmpty && !UserDefaults.standard.bool(forKey: seededKey)
            UserDefaults.standard.set(true, forKey: seededKey)
            for (index, preset) in EventCategory.defaults.enumerated() where seedDefaults {
                let category = EventCategory(
                    id: EventCategory.defaultID(familyID: familyID, key: preset.key),
                    name: preset.name, color: preset.color, defaultKey: preset.key, position: index
                )
                if !local.contains(where: { $0.id == category.id }) { modelContext.insert(category) }
                pushEventCategory(category, familyID: familyID)
            }
        } catch {
            lastError = error.localizedDescription
        }
        await eventCategories.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyEventCategory(r, modelContext: modelContext) },
            onDelete: { id in
                let descriptor = FetchDescriptor<EventCategory>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                }
            }
        )
    }

    private func applyEventCategory(_ remote: RemoteEventCategory, modelContext: ModelContext) {
        let descriptor = FetchDescriptor<EventCategory>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.name = remote.name
            existing.color = remote.color
            existing.defaultKey = remote.default_key
            existing.position = remote.position
        } else {
            modelContext.insert(EventCategory(
                id: remote.id, name: remote.name, color: remote.color, defaultKey: remote.default_key,
                position: remote.position, createdAt: remote.created_at
            ))
        }
    }

    func pushEventCategory(_ category: EventCategory, familyID: UUID) {
        let record = RemoteEventCategory(
            id: category.id, family_id: familyID, name: category.name, color: category.color,
            default_key: category.defaultKey, position: category.position, created_at: category.createdAt
        )
        Task { try? await eventCategories.push(record) }
    }

    func deleteEventCategory(id: UUID) {
        Task { try? await eventCategories.remove(id: id) }
    }

    func deleteFamilyEvent(id: UUID) {
        Task { try? await familyEvents.remove(id: id) }
        refreshWidgetSnapshot()
    }

    // MARK: Reminders

    private func startReminders(familyID: UUID, modelContext: ModelContext) async {
        do {
            let remote = try await reminders.fetchAll(familyID: familyID)
            for r in remote { applyReminder(r, modelContext: modelContext) }
            pruneLocal(Reminder.self, id: \.id, keeping: remote.map(\.id), modelContext: modelContext)
        } catch {
            lastError = error.localizedDescription
        }
        await reminders.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyReminder(r, modelContext: modelContext) },
            onDelete: { [weak self] id in
                let descriptor = FetchDescriptor<Reminder>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                }
                self?.refreshWidgetSnapshot()
            }
        )
    }

    private func applyReminder(_ remote: RemoteReminder, modelContext: ModelContext) {
        let descriptor = FetchDescriptor<Reminder>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.title = remote.title
            existing.note = remote.note
            existing.fireDate = remote.fire_date
            existing.notifyEveryone = remote.notify_everyone
            existing.recipientIDs = remote.recipient_ids
            existing.advanceNoticeSeconds = remote.advance_notice_seconds
            existing.notificationID = remote.notification_id
            existing.createdByID = remote.created_by
            existing.createdByName = remote.created_by_name
            existing.isDone = remote.is_done ?? false
            existing.doneAt = remote.done_at
            existing.repeatRule = remote.repeat_rule
        } else {
            modelContext.insert(Reminder(
                id: remote.id, title: remote.title, note: remote.note, fireDate: remote.fire_date,
                notifyEveryone: remote.notify_everyone, recipientIDs: remote.recipient_ids,
                advanceNoticeSeconds: remote.advance_notice_seconds,
                notificationID: remote.notification_id, createdAt: remote.created_at,
                createdByID: remote.created_by, createdByName: remote.created_by_name,
                isDone: remote.is_done ?? false, doneAt: remote.done_at,
                repeatRule: remote.repeat_rule
            ))
        }
        refreshWidgetSnapshot()
    }

    func pushReminder(_ reminder: Reminder, familyID: UUID) {
        let record = RemoteReminder(
            id: reminder.id, family_id: familyID, title: reminder.title, note: reminder.note,
            fire_date: reminder.fireDate, notify_everyone: reminder.notifyEveryone,
            recipient_ids: reminder.recipientIDs, advance_notice_seconds: reminder.advanceNoticeSeconds,
            notification_id: reminder.notificationID, created_at: reminder.createdAt,
            // Reset on every save: an edited reminder (e.g. the time is
            // changed) should notify again even if it had already notified before.
            notified_offsets: [],
            created_by: reminder.createdByID, created_by_name: reminder.createdByName,
            is_done: reminder.isDone, done_at: reminder.doneAt,
            repeat_rule: reminder.repeatRule
        )
        Task { try? await reminders.push(record) }
        refreshWidgetSnapshot()
    }

    /// Marks a reminder as done / pending. Only updates `is_done` and
    /// `done_at` (not a full upsert) so `notified_offsets` is kept and
    /// un-marking it doesn't resend alerts that already went out.
    func setReminderDone(_ reminder: Reminder) {
        struct DonePatch: Encodable, Sendable {
            let is_done: Bool
            let done_at: Date?
            func encode(to encoder: Encoder) throws {
                var c = encoder.container(keyedBy: CodingKeys.self)
                try c.encode(is_done, forKey: .is_done)
                try c.encode(done_at, forKey: .done_at) // explicit null when un-marked
            }
            enum CodingKeys: String, CodingKey { case is_done, done_at }
        }
        let patch = DonePatch(is_done: reminder.isDone, done_at: reminder.doneAt)
        Task { try? await reminders.update(id: reminder.id, values: patch) }
        refreshWidgetSnapshot()
    }

    func deleteReminder(id: UUID) {
        Task { try? await reminders.remove(id: id) }
        refreshWidgetSnapshot()
    }

    // MARK: BoardNotes

    private func startBoardNotes(familyID: UUID, modelContext: ModelContext) async {
        do {
            let remote = try await boardNotes.fetchAll(familyID: familyID)
            for r in remote { applyBoardNote(r, modelContext: modelContext) }
            // Notes deleted from another device while this one was offline.
            let remoteIDs = Set(remote.map(\.id))
            let local = (try? modelContext.fetch(FetchDescriptor<BoardNote>())) ?? []
            for note in local where !remoteIDs.contains(note.id) { modelContext.delete(note) }
        } catch {
            lastError = error.localizedDescription
        }
        await boardNotes.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyBoardNote(r, modelContext: modelContext) },
            onDelete: { id in
                let descriptor = FetchDescriptor<BoardNote>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                }
            }
        )
    }

    private func applyBoardNote(_ remote: RemoteBoardNote, modelContext: ModelContext) {
        let descriptor = FetchDescriptor<BoardNote>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.text = remote.text
            existing.colorIndex = remote.color_index
            existing.position = remote.position
            existing.forEveryone = remote.for_everyone
            existing.memberIDs = remote.member_ids
            existing.updatedAt = remote.updated_at
            existing.createdByID = remote.created_by
            existing.createdByName = remote.created_by_name
        } else {
            modelContext.insert(BoardNote(
                id: remote.id, text: remote.text, colorIndex: remote.color_index, position: remote.position,
                forEveryone: remote.for_everyone, memberIDs: remote.member_ids,
                createdAt: remote.created_at, updatedAt: remote.updated_at,
                createdByID: remote.created_by, createdByName: remote.created_by_name
            ))
        }
    }

    func pushBoardNote(_ note: BoardNote, familyID: UUID) {
        let record = RemoteBoardNote(
            id: note.id, family_id: familyID, text: note.text, color_index: note.colorIndex, position: note.position,
            for_everyone: note.forEveryone, member_ids: note.memberIDs,
            created_at: note.createdAt, updated_at: note.updatedAt,
            created_by: note.createdByID, created_by_name: note.createdByName
        )
        Task { try? await boardNotes.push(record) }
    }

    func deleteBoardNote(id: UUID) {
        Task { try? await boardNotes.remove(id: id) }
    }

    // MARK: WifiNetworks

    private func startWifiNetworks(familyID: UUID, modelContext: ModelContext) async {
        do {
            let remote = try await wifiNetworks.fetchAll(familyID: familyID)
            for r in remote { applyWifiNetwork(r, modelContext: modelContext) }
            // Also purged on fetch: deletes made while the app was closed.
            let remoteIDs = Set(remote.map(\.id))
            let local = (try? modelContext.fetch(FetchDescriptor<WifiNetwork>())) ?? []
            for network in local where !remoteIDs.contains(network.id) { modelContext.delete(network) }
        } catch {
            lastError = error.localizedDescription
        }
        await wifiNetworks.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyWifiNetwork(r, modelContext: modelContext) },
            onDelete: { id in
                let descriptor = FetchDescriptor<WifiNetwork>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                }
            }
        )
    }

    // MARK: VisitedCountries (World map)

    private func startVisitedCountries(familyID: UUID, modelContext: ModelContext) async {
        do {
            let remote = try await visitedCountries.fetchAll(familyID: familyID)
            for r in remote { applyVisitedCountry(r, modelContext: modelContext) }
            // Also purged on fetch: deletes made while the app was closed.
            let remoteIDs = Set(remote.map(\.id))
            let local = (try? modelContext.fetch(FetchDescriptor<VisitedCountry>())) ?? []
            for visit in local where !remoteIDs.contains(visit.id) { modelContext.delete(visit) }
        } catch {
            lastError = error.localizedDescription
        }
        await visitedCountries.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyVisitedCountry(r, modelContext: modelContext) },
            onDelete: { id in
                let descriptor = FetchDescriptor<VisitedCountry>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                }
            }
        )
    }

    private func applyWifiNetwork(_ remote: RemoteWifiNetwork, modelContext: ModelContext) {
        let descriptor = FetchDescriptor<WifiNetwork>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.label = remote.label
            existing.ssid = remote.ssid
            existing.password = remote.password
            existing.security = remote.security
            existing.position = remote.position
            existing.updatedAt = remote.updated_at
            existing.createdByID = remote.created_by
            existing.createdByName = remote.created_by_name
        } else {
            modelContext.insert(WifiNetwork(
                id: remote.id, label: remote.label, ssid: remote.ssid, password: remote.password,
                security: WifiNetwork.Security(rawValue: remote.security) ?? .wpa, position: remote.position,
                createdAt: remote.created_at, updatedAt: remote.updated_at,
                createdByID: remote.created_by, createdByName: remote.created_by_name
            ))
        }
    }

    func pushWifiNetwork(_ network: WifiNetwork, familyID: UUID) {
        let record = RemoteWifiNetwork(
            id: network.id, family_id: familyID, label: network.label, ssid: network.ssid, password: network.password,
            security: network.security, position: network.position, created_at: network.createdAt,
            updated_at: network.updatedAt, created_by: network.createdByID, created_by_name: network.createdByName
        )
        Task { try? await wifiNetworks.push(record) }
    }

    func deleteWifiNetwork(id: UUID) {
        Task { try? await wifiNetworks.remove(id: id) }
    }

    // MARK: Gifts (wish lists)

    private func startGifts(familyID: UUID, modelContext: ModelContext) async {
        do {
            let remote = try await gifts.fetchAll(familyID: familyID)
            for r in remote { applyGift(r, modelContext: modelContext) }
            // Also purged on fetch: deletes made while the app was closed.
            pruneLocal(Gift.self, id: \.id, keeping: remote.map(\.id), modelContext: modelContext)
        } catch {
            lastError = error.localizedDescription
        }
        await gifts.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyGift(r, modelContext: modelContext) },
            onDelete: { id in
                let descriptor = FetchDescriptor<Gift>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                }
                // The server deletes its reservation in cascade; that delete doesn't always arrive.
                let reservations = FetchDescriptor<GiftReservation>(predicate: #Predicate { $0.giftID == id })
                for reservation in (try? modelContext.fetch(reservations)) ?? [] { modelContext.delete(reservation) }
            }
        )
    }

    private func applyGift(_ remote: RemoteGift, modelContext: ModelContext) {
        let descriptor = FetchDescriptor<Gift>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.ownerID = remote.owner_member_id
            existing.name = remote.name
            existing.details = remote.description
            existing.url = remote.url
            existing.estimatedPrice = remote.estimated_price
            existing.position = remote.position
            existing.updatedAt = remote.updated_at
            existing.createdByName = remote.created_by_name
        } else {
            modelContext.insert(Gift(
                id: remote.id, ownerID: remote.owner_member_id, name: remote.name, details: remote.description,
                url: remote.url, estimatedPrice: remote.estimated_price, position: remote.position,
                createdAt: remote.created_at, updatedAt: remote.updated_at, createdByName: remote.created_by_name
            ))
        }
    }

    func pushGift(_ gift: Gift, familyID: UUID) {
        let record = RemoteGift(
            id: gift.id, family_id: familyID, owner_member_id: gift.ownerID, name: gift.name, description: gift.details,
            url: gift.url, estimated_price: gift.estimatedPrice, position: gift.position, created_at: gift.createdAt,
            updated_at: gift.updatedAt, created_by: gift.ownerID, created_by_name: gift.createdByName
        )
        Task { try? await gifts.push(record) }
    }

    func deleteGift(id: UUID) {
        Task { try? await gifts.remove(id: id) }
    }

    private func startGiftReservations(familyID: UUID, modelContext: ModelContext) async {
        do {
            let remote = try await giftReservations.fetchAll(familyID: familyID)
            for r in remote { applyGiftReservation(r, modelContext: modelContext) }
            pruneLocal(GiftReservation.self, id: \.id, keeping: remote.map(\.id), modelContext: modelContext)
        } catch {
            lastError = error.localizedDescription
        }
        await giftReservations.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyGiftReservation(r, modelContext: modelContext) },
            onDelete: { id in
                let descriptor = FetchDescriptor<GiftReservation>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                }
            }
        )
    }

    private func applyGiftReservation(_ remote: RemoteGiftReservation, modelContext: ModelContext) {
        // One per gift: drop any local one with another id (e.g. someone else reserved it first).
        let giftID = remote.gift_id
        let sameGift = FetchDescriptor<GiftReservation>(predicate: #Predicate { $0.giftID == giftID })
        for other in (try? modelContext.fetch(sameGift)) ?? [] where other.id != remote.id { modelContext.delete(other) }
        let descriptor = FetchDescriptor<GiftReservation>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.reservedByID = remote.reserved_by
            existing.reservedByName = remote.reserved_by_name
        } else {
            modelContext.insert(GiftReservation(
                id: remote.id, giftID: remote.gift_id, reservedByID: remote.reserved_by,
                reservedByName: remote.reserved_by_name, createdAt: remote.created_at
            ))
        }
    }

    /// Reserves a gift for the current member. Plain insert (not upsert): if
    /// someone else got there first, the unique gift_id makes it fail and
    /// `onFailure` runs so the screen can undo the optimistic reservation.
    func pushGiftReservation(_ reservation: GiftReservation, familyID: UUID, onFailure: @escaping @MainActor () -> Void) {
        let record = RemoteGiftReservation(
            id: reservation.id, gift_id: reservation.giftID, family_id: familyID, reserved_by: reservation.reservedByID,
            reserved_by_name: reservation.reservedByName, created_at: reservation.createdAt
        )
        Task {
            do {
                try await supabase.from(RemoteGiftReservation.tableName).insert(record).execute()
            } catch {
                onFailure()
            }
        }
    }

    func deleteGiftReservation(id: UUID) {
        Task { try? await giftReservations.remove(id: id) }
    }

    // MARK: FamilyPlaces (Places map)

    private func startFamilyPlaces(familyID: UUID, modelContext: ModelContext) async {
        do {
            let remote = try await familyPlaces.fetchAll(familyID: familyID)
            for r in remote { applyFamilyPlace(r, modelContext: modelContext) }
            // Also purged on fetch: deletes made while the app was closed.
            let remoteIDs = Set(remote.map(\.id))
            let local = (try? modelContext.fetch(FetchDescriptor<FamilyPlace>())) ?? []
            for place in local where !remoteIDs.contains(place.id) { modelContext.delete(place) }
        } catch {
            lastError = error.localizedDescription
        }
        await familyPlaces.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyFamilyPlace(r, modelContext: modelContext) },
            onDelete: { id in
                let descriptor = FetchDescriptor<FamilyPlace>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                }
            }
        )
    }

    private func applyFamilyPlace(_ remote: RemoteFamilyPlace, modelContext: ModelContext) {
        let descriptor = FetchDescriptor<FamilyPlace>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.name = remote.name
            existing.category = remote.category
            existing.latitude = remote.latitude
            existing.longitude = remote.longitude
            existing.address = remote.address
            existing.notes = remote.notes
            existing.updatedAt = remote.updated_at
            existing.createdByID = remote.created_by
            existing.createdByName = remote.created_by_name
        } else {
            modelContext.insert(FamilyPlace(
                id: remote.id, name: remote.name, category: remote.category,
                latitude: remote.latitude, longitude: remote.longitude, address: remote.address, notes: remote.notes,
                createdAt: remote.created_at, updatedAt: remote.updated_at,
                createdByID: remote.created_by, createdByName: remote.created_by_name
            ))
        }
    }

    func pushFamilyPlace(_ place: FamilyPlace, familyID: UUID) {
        let record = RemoteFamilyPlace(
            id: place.id, family_id: familyID, name: place.name, category: place.category,
            latitude: place.latitude, longitude: place.longitude, address: place.address, notes: place.notes,
            created_at: place.createdAt, updated_at: place.updatedAt,
            created_by: place.createdByID, created_by_name: place.createdByName
        )
        Task { try? await familyPlaces.push(record) }
    }

    func deleteFamilyPlace(id: UUID) {
        Task { try? await familyPlaces.remove(id: id) }
    }

    // MARK: PlaceCategories (family-made place categories)

    private func startPlaceCategories(familyID: UUID, modelContext: ModelContext) async {
        do {
            let remote = try await placeCategories.fetchAll(familyID: familyID)
            for r in remote { applyPlaceCategory(r, modelContext: modelContext) }
            let remoteIDs = Set(remote.map(\.id))
            let local = (try? modelContext.fetch(FetchDescriptor<PlaceCustomCategory>())) ?? []
            for category in local where !remoteIDs.contains(category.id) { modelContext.delete(category) }
        } catch {
            lastError = error.localizedDescription
        }
        await placeCategories.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyPlaceCategory(r, modelContext: modelContext) },
            onDelete: { id in
                let descriptor = FetchDescriptor<PlaceCustomCategory>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                }
            }
        )
    }

    private func applyPlaceCategory(_ remote: RemotePlaceCategory, modelContext: ModelContext) {
        let descriptor = FetchDescriptor<PlaceCustomCategory>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.name = remote.name
            existing.icon = remote.icon
            existing.color = remote.color
            existing.updatedAt = remote.updated_at
        } else {
            modelContext.insert(PlaceCustomCategory(
                id: remote.id, name: remote.name, icon: remote.icon, color: remote.color,
                createdAt: remote.created_at, updatedAt: remote.updated_at,
                createdByID: remote.created_by, createdByName: remote.created_by_name
            ))
        }
    }

    func pushPlaceCategory(_ category: PlaceCustomCategory, familyID: UUID) {
        let record = RemotePlaceCategory(
            id: category.id, family_id: familyID, name: category.name, icon: category.icon, color: category.color,
            created_at: category.createdAt, updated_at: category.updatedAt,
            created_by: category.createdByID, created_by_name: category.createdByName
        )
        Task { try? await placeCategories.push(record) }
    }

    func deletePlaceCategory(id: UUID) {
        Task { try? await placeCategories.remove(id: id) }
    }

    private func applyVisitedCountry(_ remote: RemoteVisitedCountry, modelContext: ModelContext) {
        let descriptor = FetchDescriptor<VisitedCountry>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            if existing.year != remote.year { existing.year = remote.year }
            return
        }
        modelContext.insert(VisitedCountry(
            id: remote.id, memberID: remote.member_id, countryCode: remote.country_code, createdAt: remote.created_at, year: remote.year
        ))
    }

    func pushVisitedCountry(_ visit: VisitedCountry, familyID: UUID) {
        let record = RemoteVisitedCountry(
            id: visit.id, family_id: familyID, member_id: visit.memberID,
            country_code: visit.countryCode, created_at: visit.createdAt, year: visit.year
        )
        Task { try? await visitedCountries.push(record) }
    }

    func deleteVisitedCountry(id: UUID) {
        Task { try? await visitedCountries.remove(id: id) }
    }

    // MARK: Categories

    private func startCategories(familyID: UUID, modelContext: ModelContext) async {
        do {
            let remote = try await categories.fetchAll(familyID: familyID)
            for r in remote { applyCategory(r, modelContext: modelContext) }
            pruneLocal(ExpenseCategory.self, id: \.id, keeping: remote.map(\.id), modelContext: modelContext)
        } catch {
            lastError = error.localizedDescription
        }
        await categories.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyCategory(r, modelContext: modelContext) },
            onDelete: { id in
                let descriptor = FetchDescriptor<ExpenseCategory>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                }
            }
        )
    }

    private func applyCategory(_ remote: RemoteCategory, modelContext: ModelContext) {
        let descriptor = FetchDescriptor<ExpenseCategory>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.name = remote.name
            existing.emoji = remote.emoji
            existing.isDefault = remote.is_default
        } else {
            modelContext.insert(ExpenseCategory(
                id: remote.id, name: remote.name, emoji: remote.emoji,
                isDefault: remote.is_default, createdAt: remote.created_at
            ))
        }
    }

    func pushCategory(_ category: ExpenseCategory, familyID: UUID) {
        let record = RemoteCategory(
            id: category.id, family_id: familyID, name: category.name, emoji: category.emoji,
            is_default: category.isDefault, created_at: category.createdAt
        )
        Task { try? await categories.push(record) }
    }

    func deleteCategory(id: UUID) {
        Task { try? await categories.remove(id: id) }
    }

    // MARK: Expenses

    private func startExpenses(familyID: UUID, modelContext: ModelContext) async {
        do {
            let remote = try await expenses.fetchAll(familyID: familyID)
            for r in remote { applyExpense(r, modelContext: modelContext) }
            pruneLocal(Expense.self, id: \.id, keeping: remote.map(\.id), modelContext: modelContext)
        } catch {
            lastError = error.localizedDescription
        }
        await expenses.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyExpense(r, modelContext: modelContext) },
            onDelete: { id in
                let descriptor = FetchDescriptor<Expense>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                    try? modelContext.save()
                }
            }
        )
    }

    private func applyExpense(_ remote: RemoteExpense, modelContext: ModelContext) {
        let descriptor = FetchDescriptor<Expense>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.name = remote.name
            existing.amount = remote.amount
            existing.isIncome = remote.is_income
            existing.personID = remote.person_id
            existing.personName = remote.person_name
            existing.categoryIDs = remote.category_ids
            existing.splitMemberIDs = remote.split_member_ids ?? []
            existing.splitAmounts = remote.split_amounts ?? []
            existing.occurredAt = remote.occurred_at
        } else {
            modelContext.insert(Expense(
                id: remote.id, name: remote.name, amount: remote.amount, isIncome: remote.is_income,
                personID: remote.person_id, personName: remote.person_name,
                categoryIDs: remote.category_ids,
                splitMemberIDs: remote.split_member_ids ?? [], splitAmounts: remote.split_amounts ?? [],
                occurredAt: remote.occurred_at, createdAt: remote.created_at
            ))
        }
    }

    func pushExpense(_ expense: Expense, familyID: UUID) {
        let record = RemoteExpense(
            id: expense.id, family_id: familyID, name: expense.name, amount: expense.amount,
            is_income: expense.isIncome, person_id: expense.personID, person_name: expense.personName,
            category_ids: expense.categoryIDs,
            split_member_ids: expense.splitMemberIDs, split_amounts: expense.splitAmounts,
            occurred_at: expense.occurredAt, created_at: expense.createdAt
        )
        Task { try? await expenses.push(record) }
    }

    func deleteExpense(id: UUID) {
        Task { try? await expenses.remove(id: id) }
    }

    // MARK: ExpenseSettlements (reimbursements between members)

    private func startExpenseSettlements(familyID: UUID, modelContext: ModelContext) async {
        do {
            let remote = try await expenseSettlements.fetchAll(familyID: familyID)
            for r in remote { applyExpenseSettlement(r, modelContext: modelContext) }
            pruneLocal(ExpenseSettlement.self, id: \.id, keeping: remote.map(\.id), modelContext: modelContext)
        } catch {
            lastError = error.localizedDescription
        }
        await expenseSettlements.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyExpenseSettlement(r, modelContext: modelContext) },
            onDelete: { id in
                let descriptor = FetchDescriptor<ExpenseSettlement>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                    try? modelContext.save()
                }
            }
        )
    }

    private func applyExpenseSettlement(_ remote: RemoteExpenseSettlement, modelContext: ModelContext) {
        let descriptor = FetchDescriptor<ExpenseSettlement>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.fromMemberID = remote.from_member_id
            existing.fromName = remote.from_name
            existing.toMemberID = remote.to_member_id
            existing.toName = remote.to_name
            existing.amount = remote.amount
            existing.occurredAt = remote.occurred_at
        } else {
            modelContext.insert(ExpenseSettlement(
                id: remote.id, fromMemberID: remote.from_member_id, fromName: remote.from_name,
                toMemberID: remote.to_member_id, toName: remote.to_name, amount: remote.amount,
                occurredAt: remote.occurred_at, createdAt: remote.created_at
            ))
        }
    }

    func pushExpenseSettlement(_ settlement: ExpenseSettlement, familyID: UUID) {
        let record = RemoteExpenseSettlement(
            id: settlement.id, family_id: familyID,
            from_member_id: settlement.fromMemberID, from_name: settlement.fromName,
            to_member_id: settlement.toMemberID, to_name: settlement.toName,
            amount: settlement.amount, occurred_at: settlement.occurredAt, created_at: settlement.createdAt
        )
        Task { try? await expenseSettlements.push(record) }
    }

    func deleteExpenseSettlement(id: UUID) {
        Task { try? await expenseSettlements.remove(id: id) }
    }

    // MARK: RecurringExpenses (subscriptions; the server generates the expenses)

    private func startRecurringExpenses(familyID: UUID, modelContext: ModelContext) async {
        do {
            let remote = try await recurringExpenses.fetchAll(familyID: familyID)
            for r in remote { applyRecurringExpense(r, modelContext: modelContext) }
            pruneLocal(RecurringExpense.self, id: \.id, keeping: remote.map(\.id), modelContext: modelContext)
        } catch {
            lastError = error.localizedDescription
        }
        await recurringExpenses.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyRecurringExpense(r, modelContext: modelContext) },
            onDelete: { id in
                let descriptor = FetchDescriptor<RecurringExpense>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                    try? modelContext.save()
                }
            }
        )
    }

    private func applyRecurringExpense(_ remote: RemoteRecurringExpense, modelContext: ModelContext) {
        let nextDate = RecurringExpense.dayFormatter.date(from: remote.next_date) ?? .now
        let descriptor = FetchDescriptor<RecurringExpense>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.name = remote.name
            existing.amount = remote.amount
            existing.personID = remote.person_id
            existing.personName = remote.person_name
            existing.categoryIDs = remote.category_ids
            existing.splitMemberIDs = remote.split_member_ids ?? []
            existing.splitAmounts = remote.split_amounts ?? []
            existing.intervalCount = remote.interval_count
            existing.intervalUnit = remote.interval_unit
            existing.nextDate = nextDate
            existing.anchorDay = remote.anchor_day
            existing.isPaused = remote.is_paused
        } else {
            modelContext.insert(RecurringExpense(
                id: remote.id, name: remote.name, amount: remote.amount,
                personID: remote.person_id, personName: remote.person_name,
                categoryIDs: remote.category_ids,
                splitMemberIDs: remote.split_member_ids ?? [], splitAmounts: remote.split_amounts ?? [],
                intervalCount: remote.interval_count, intervalUnit: remote.interval_unit,
                nextDate: nextDate, anchorDay: remote.anchor_day,
                isPaused: remote.is_paused, createdAt: remote.created_at
            ))
        }
    }

    func pushRecurringExpense(_ recurring: RecurringExpense, familyID: UUID, createdBy: UUID?, createdByName: String?) {
        let record = RemoteRecurringExpense(
            id: recurring.id, family_id: familyID, name: recurring.name, amount: recurring.amount,
            person_id: recurring.personID, person_name: recurring.personName,
            category_ids: recurring.categoryIDs,
            split_member_ids: recurring.splitMemberIDs, split_amounts: recurring.splitAmounts,
            interval_count: recurring.intervalCount, interval_unit: recurring.intervalUnit,
            next_date: RecurringExpense.dayFormatter.string(from: recurring.nextDate),
            anchor_day: recurring.anchorDay, is_paused: recurring.isPaused,
            created_by: createdBy, created_by_name: createdByName,
            created_at: recurring.createdAt
        )
        Task { try? await recurringExpenses.push(record) }
    }

    func deleteRecurringExpense(id: UUID) {
        Task { try? await recurringExpenses.remove(id: id) }
    }

    // MARK: ExpenseArchives (archived finances)

    private func startExpenseArchives(familyID: UUID, modelContext: ModelContext) async {
        do {
            let remote = try await expenseArchives.fetchAll(familyID: familyID)
            for r in remote { applyExpenseArchive(r, modelContext: modelContext) }
            pruneLocal(ExpenseArchive.self, id: \.id, keeping: remote.map(\.id), modelContext: modelContext)
        } catch {
            lastError = error.localizedDescription
        }
        await expenseArchives.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyExpenseArchive(r, modelContext: modelContext) },
            onDelete: { id in
                let descriptor = FetchDescriptor<ExpenseArchive>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                }
            }
        )
    }

    private func applyExpenseArchive(_ remote: RemoteExpenseArchive, modelContext: ModelContext) {
        let descriptor = FetchDescriptor<ExpenseArchive>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.name = remote.name
            existing.startDate = remote.start_date
            existing.endDate = remote.end_date
            existing.archivedByName = remote.archived_by_name
            existing.snapshotData = (try? JSONEncoder().encode(remote.snapshot)) ?? existing.snapshotData
        } else {
            modelContext.insert(ExpenseArchive(
                id: remote.id, name: remote.name, startDate: remote.start_date, endDate: remote.end_date,
                archivedByName: remote.archived_by_name, snapshot: remote.snapshot, createdAt: remote.created_at
            ))
        }
    }

    /// Uploads the archive and, only once it's safely stored, deletes the
    /// archived transactions from the live list (other devices drop them
    /// through the `expenses` real-time channel). Throws so the UI can keep
    /// everything as it was if either step fails.
    func archiveExpenses(_ archive: ExpenseArchive, expenseIDs: [UUID], familyID: UUID) async throws {
        let record = RemoteExpenseArchive(
            id: archive.id, family_id: familyID, name: archive.name,
            start_date: archive.startDate, end_date: archive.endDate,
            archived_by_name: archive.archivedByName, snapshot: archive.snapshot,
            created_at: archive.createdAt
        )
        try await expenseArchives.push(record)
        guard !expenseIDs.isEmpty else { return }
        try await supabase
            .from(RemoteExpense.tableName)
            .delete()
            .eq("family_id", value: familyID)
            .in("id", values: expenseIDs.map(\.uuidString))
            .execute()
    }

    func deleteExpenseArchive(id: UUID) {
        Task { try? await expenseArchives.remove(id: id) }
    }

    // MARK: ActivityLogEntries ("History")

    private func startActivityLogEntries(familyID: UUID, modelContext: ModelContext) async {
        do {
            let remote = try await activityLogEntries.fetchAll(familyID: familyID)
            for r in remote { applyActivityLogEntry(r, modelContext: modelContext) }
            pruneLocal(ActivityLogEntry.self, id: \.id, keeping: remote.map(\.id), modelContext: modelContext)
        } catch {
            lastError = error.localizedDescription
        }
        await activityLogEntries.start(
            familyID: familyID,
            onUpsert: { [weak self] r in self?.applyActivityLogEntry(r, modelContext: modelContext) },
            onDelete: { id in
                let descriptor = FetchDescriptor<ActivityLogEntry>(predicate: #Predicate { $0.id == id })
                if let existing = try? modelContext.fetch(descriptor).first {
                    modelContext.delete(existing)
                }
            }
        )
    }

    private func applyActivityLogEntry(_ remote: RemoteActivityLogEntry, modelContext: ModelContext) {
        let descriptor = FetchDescriptor<ActivityLogEntry>(predicate: #Predicate { $0.id == remote.id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.entityType = remote.entity_type
            existing.entityName = remote.entity_name
            existing.action = remote.action
            existing.actorID = remote.actor_id
            existing.actorName = remote.actor_name
        } else {
            modelContext.insert(ActivityLogEntry(
                id: remote.id, entityType: remote.entity_type, entityName: remote.entity_name,
                action: remote.action, actorID: remote.actor_id, actorName: remote.actor_name,
                createdAt: remote.created_at
            ))
        }
    }

    /// Records a create/update/delete on a shared item for the group's
    /// "History": who did what, and when. Call right after the
    /// corresponding `push·`/`delete·`. Weekly menu and shopping lists
    /// are excluded on purpose, same as the app's rule against showing
    /// authorship for those.
    func logActivity(
        entityType: String,
        entityName: String,
        action: String,
        actorID: UUID?,
        actorName: String?,
        familyID: UUID,
        modelContext: ModelContext
    ) {
        // Analytics: every create/update/delete that goes through History
        // (tasks, task logs, events, reminders, expenses, archives) is
        // also an event, e.g. `expense_created`, `house_task_log_deleted`.
        // Names only for chores (product data), never for personal items.
        let chore = entityType == "house_task" || entityType == "house_task_log"
        Track.event("\(entityType)_\(action)", ["task_name": chore ? entityName : nil])
        // Creating things (or completing a task: a new task log) is a good
        // moment to ask for a rating.
        if action == "created" { ReviewPrompt.shared.registerPositiveAction(entityType) }

        let entry = ActivityLogEntry(
            entityType: entityType, entityName: entityName, action: action,
            actorID: actorID, actorName: actorName
        )
        modelContext.insert(entry)
        try? modelContext.save()
        let record = RemoteActivityLogEntry(
            id: entry.id, family_id: familyID, entity_type: entityType, entity_name: entityName,
            action: action, actor_id: actorID, actor_name: actorName, created_at: entry.createdAt
        )
        Task { try? await activityLogEntries.push(record) }
    }
}
