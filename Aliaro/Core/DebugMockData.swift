import Foundation
import SwiftData

#if DEBUG
/// Fills the local database with realistic sample content so every tab
/// looks good for App Store screenshots. Debug builds only, and purely
/// local (SwiftData) — nothing here is pushed to Supabase, so it never
/// reaches other devices in the group or the real backend.
enum DebugMockData {
    @MainActor
    static func seed(modelContext: ModelContext) {
        let calendar = Calendar.current
        var seededIDs = Set(UserDefaults.standard.stringArray(forKey: seededIDsKey) ?? [])
        func track<T: PersistentModel & DebugMockTrackable>(_ model: T) {
            modelContext.insert(model)
            seededIDs.insert(model.id.uuidString)
        }

        // Extra family members, if there aren't any others yet — nicer
        // for screenshots that show who did what.
        var members = (try? modelContext.fetch(FetchDescriptor<FamilyMember>())) ?? []
        if members.count <= 1 {
            let extras: [(String, String)] = [("Lucía", ALIIcon.user), ("Marcos", ALIIcon.user), ("Nora", ALIIcon.user)]
            for (name, emoji) in extras {
                let member = FamilyMember(name: name, emoji: emoji, isCurrentDevice: false)
                track(member)
                members.append(member)
            }
        }

        // Weekly menu: dishes + a full week of lunch/dinner.
        let dishNames = ["Lentil stew", "Grilled chicken", "Tomato pasta", "Veggie omelette", "Baked salmon", "Rice & beans", "Caesar salad", "Paella", "Chicken curry", "Pumpkin soup"]
        var dishes: [Dish] = []
        for name in dishNames {
            let dish = Dish(name: name)
            track(dish)
            dishes.append(dish)
        }
        for weekday in 0...6 {
            // Stored raw values match Supabase ("comida"/"cena"), not the
            // English `MealType` case names — see `MealType` in
            // WeeklyMenu+Support.swift.
            for mealType in [MealType.lunch.rawValue, MealType.dinner.rawValue] {
                guard let dish = dishes.randomElement() else { continue }
                track(MealPlanEntry(date: MenuCalendar.adding(days: weekday, to: MenuCalendar.startOfWeek(.now)), mealType: mealType, dishID: dish.id, dishName: dish.name))
            }
        }

        // Lists: products of each list + entries (some with quantity).
        let existingLists = ((try? modelContext.fetch(FetchDescriptor<ShoppingList>())) ?? []).sorted { $0.position < $1.position }
        let list: ShoppingList
        if let first = existingLists.first {
            list = first
        } else {
            list = ShoppingList(name: "Shopping list", position: 0)
            track(list)
        }
        let nextPosition = (existingLists.map(\.position).max() ?? 0) + 1
        let pharmacy = ShoppingList(name: "Pharmacy", position: nextPosition)
        track(pharmacy)
        let owner = members.first(where: \.isCurrentDevice) ?? members.first
        let gifts = ShoppingList(name: "Gifts", position: nextPosition + 1, ownerMemberID: owner?.id)
        track(gifts)

        let mockLists: [(ShoppingList, [(String, String?)], Int)] = [
            // (list, products with optional quantity, how many are pending)
            (list, [("Milk", "6"), ("Eggs", "1 dozen"), ("Bread", nil), ("Tomatoes", "1 kg"),
                    ("Chicken breast", nil), ("Rice", nil), ("Olive oil", nil), ("Shampoo", nil)], 4),
            (pharmacy, [("Ibuprofen", nil), ("Plasters", "2 boxes"), ("Sun cream", nil), ("Shampoo", nil)], 3),
            (gifts, [("Book for Ana", nil), ("Headphones", nil)], 2),
        ]
        for (target, products, pendingCount) in mockLists {
            for (index, product) in products.enumerated() {
                let item = GroceryItem(name: product.0, listID: target.id)
                track(item)
                track(ShoppingListEntry(
                    itemID: item.id, listID: target.id, name: item.name,
                    isChecked: index >= pendingCount, quantity: product.1
                ))
            }
        }

        // House tasks + a bit of "done" history.
        let taskDefs: [(String, Int?)] = [("Dishwasher", 1), ("Laundry", 3), ("Vacuum", 4), ("Take out trash", 2), ("Change bedsheets", 7), ("Clean bathroom", 5)]
        for (name, interval) in taskDefs {
            let creator = members.randomElement()
            let task = HouseTask(name: name, intervalDays: interval, createdByID: creator?.id, createdByName: creator?.name)
            track(task)
            for i in 0..<Int.random(in: 1...3) {
                let logger = members.randomElement()
                track(HouseTaskLog(
                    taskID: task.id,
                    taskName: task.name,
                    completedAt: calendar.date(byAdding: .day, value: -(i + 1) * (interval ?? 3), to: .now) ?? .now,
                    createdByID: logger?.id,
                    createdByName: logger?.name
                ))
            }
        }

        // One-off task scheduled in 2 days at 20:00, assigned to one person.
        if let assignee = members.randomElement() {
            let inTwoDays = calendar.date(byAdding: .day, value: 2, to: .now) ?? .now
            track(HouseTask(
                name: "Water the plants",
                scheduledAt: calendar.date(bySettingHour: 20, minute: 0, second: 0, of: inTwoDays),
                forEveryone: false,
                memberIDs: [assignee.id],
                createdByID: members.first?.id,
                createdByName: members.first?.name
            ))
        }

        // Calendar events.
        let eventDefs: [(String, String, Int, Int, Int)] = [
            ("Dentist appointment", ALIIcon.doctor, 1, 9, 10),
            ("Family dinner", ALIIcon.dining, 3, 20, 22),
            ("Mia's birthday", ALIIcon.cake, 6, 0, 24),
            ("Weekend trip", ALIIcon.car, 10, 0, 48),
            ("Parent-teacher meeting", ALIIcon.school, 14, 17, 18)
        ]
        for (title, emoji, daysFromNow, startHourOffset, durationHours) in eventDefs {
            let baseDay = calendar.date(byAdding: .day, value: daysFromNow, to: calendar.startOfDay(for: .now)) ?? .now
            let start = calendar.date(byAdding: .hour, value: startHourOffset, to: baseDay) ?? baseDay
            let end = calendar.date(byAdding: .hour, value: durationHours, to: start) ?? start
            let creator = members.randomElement()
            track(FamilyEvent(title: title, startDate: start, endDate: end, emoji: emoji, createdByID: creator?.id, createdByName: creator?.name))
        }

        // Days with 1…8 short events in different colors, to see the event
        // "pie" ring on the month calendar (one slice per event).
        let pieTitles = ["Swimming", "Piano class", "Groceries", "Vet", "Football", "Haircut", "Call grandma", "Movie night"]
        let pieIcons = [ALIIcon.sport, ALIIcon.school, ALIIcon.cart, ALIIcon.pet, ALIIcon.sport, ALIIcon.heart, ALIIcon.user, ALIIcon.film]
        // Days without the events above, so each one shows exactly `count` slices.
        let pieDays = [2, 4, 5, 7, 8, 9, 12, 13]
        for count in 1...8 {
            let baseDay = calendar.date(byAdding: .day, value: pieDays[count - 1], to: calendar.startOfDay(for: .now)) ?? .now
            let colors = ALIItemColors.palette.shuffled()
            for index in 0..<count {
                let start = calendar.date(byAdding: .hour, value: 8 + index * 2, to: baseDay) ?? baseDay
                let end = calendar.date(byAdding: .hour, value: 1, to: start) ?? start
                let creator = members.randomElement()
                track(FamilyEvent(
                    title: pieTitles[index], startDate: start, endDate: end, emoji: pieIcons[index],
                    createdByID: creator?.id, createdByName: creator?.name, color: colors[index]
                ))
            }
        }

        // Overlapping multi-day events (lanes under the numbers on the month view).
        let spans: [(String, Int, Int, String)] = [
            ("Summer camp", 15, 5, "5DADE2"), ("Grandparents visit", 17, 4, "FFC49B"),
            ("School trip", 18, 2, "A78BFA"), ("Conference", 19, 3, "6BCB77"),
        ]
        for (title, daysFromNow, days, color) in spans {
            let start = calendar.date(byAdding: .day, value: daysFromNow, to: calendar.startOfDay(for: .now)) ?? .now
            let end = (calendar.date(byAdding: .day, value: days, to: start) ?? start).addingTimeInterval(-1)
            let creator = members.randomElement()
            track(FamilyEvent(title: title, startDate: start, endDate: end, emoji: ALIIcon.plane,
                              createdByID: creator?.id, createdByName: creator?.name, isAllDay: true, color: color))
        }

        // A busy day (11 November) for one person: 7 events, several at the
        // same time and one all-day, to see the "by person" view crowded.
        if let busyDay = calendar.date(from: DateComponents(year: calendar.component(.year, from: .now), month: 11, day: 11)) {
            let person = members.first(where: \.isCurrentDevice) ?? members.first
            let busy: [(String, Int, Int, Int, String?)] = [
                // title, start hour, start minute, duration (minutes; 0 = all day), color
                ("Day off", 0, 0, 0, "4ECDC4"),
                ("Gym", 8, 0, 60, "F8B259"),
                ("Dentist", 9, 30, 45, "8FD9C4"),
                ("Call with the bank", 9, 45, 30, "5DADE2"),
                ("Lunch with Ana", 13, 30, 90, "FF8FA3"),
                ("Pick up the kids", 17, 0, 30, "A78BFA"),
                ("Piano class", 17, 15, 60, "D291BC"),
                ("Dinner out", 21, 0, 120, "FFC49B"),
            ]
            for (title, hour, minute, duration, color) in busy {
                let allDay = duration == 0
                let start = allDay ? busyDay : (calendar.date(bySettingHour: hour, minute: minute, second: 0, of: busyDay) ?? busyDay)
                let end = allDay ? busyDay.addingTimeInterval(86_399) : start.addingTimeInterval(TimeInterval(duration * 60))
                track(FamilyEvent(
                    title: title, startDate: start, endDate: end, emoji: ALIIcon.calendar,
                    createdByID: person?.id, createdByName: person?.name,
                    forEveryone: person == nil, memberIDs: person.map { [$0.id] } ?? [],
                    isAllDay: allDay, color: color
                ))
            }
        }

        // Reminders.
        let reminderDefs: [(String, Int)] = [("Take out the recycling", 1), ("Water the plants", 2), ("Pay the rent", 5)]
        for (title, daysFromNow) in reminderDefs {
            let fireDate = calendar.date(byAdding: .day, value: daysFromNow, to: .now) ?? .now
            let creator = members.randomElement()
            track(Reminder(title: title, fireDate: fireDate, notifyEveryone: true, createdByID: creator?.id, createdByName: creator?.name))
        }

        // Board notes.
        let boardDefs: [(String, Int)] = [("Wi-Fi: Aliaro-Home / pastel2026", 0), ("The plumber comes on Thursday morning", 1)]
        for (text, color) in boardDefs {
            let creator = members.randomElement()
            track(BoardNote(text: text, colorIndex: color, createdByID: creator?.id, createdByName: creator?.name))
        }

        // Expense categories (defaults, if missing) + a handful of expenses.
        var categories = (try? modelContext.fetch(FetchDescriptor<ExpenseCategory>())) ?? []
        if categories.isEmpty {
            for preset in ExpenseCategory.defaults {
                let category = ExpenseCategory(name: preset.name, emoji: preset.emoji, isDefault: true)
                track(category)
                categories.append(category)
            }
        }
        let expenseDefs: [(String, Double, Bool, Int)] = [
            ("Supermarket run", 84.30, false, 1),
            ("Electricity bill", 62.10, false, 1),
            ("Movie night", 28.00, false, 2),
            ("Gas", 45.50, false, 1),
            ("New couch", 210.00, false, 2)
        ]
        for (name, amount, isIncome, categoryCount) in expenseDefs {
            let payer = members.randomElement()
            let categoryIDs = Array(categories.shuffled().prefix(categoryCount)).map(\.id)
            track(Expense(
                name: name,
                amount: amount,
                isIncome: isIncome,
                personID: payer?.id ?? UUID(),
                personName: payer?.name ?? "You",
                categoryIDs: categoryIDs,
                occurredAt: calendar.date(byAdding: .day, value: -Int.random(in: 0...10), to: .now) ?? .now
            ))
        }

        // World map: different countries for each member, some shared (stronger color on "Everyone").
        // Countries the member had already marked are left alone, so `clear` never removes real ones.
        let trips: [[String]] = [
            ["ES", "PT", "FR", "IT", "GB", "MA", "US", "MX", "GR", "DE"],
            ["ES", "FR", "IT", "NL", "BE", "CH", "AT", "JP", "TH"],
            ["ES", "PT", "FR", "AR", "BR", "PE", "IE", "NO"],
            ["ES", "IT", "HR", "TR", "EG", "MA", "CA"],
        ]
        let existingVisits = Set(((try? modelContext.fetch(FetchDescriptor<VisitedCountry>())) ?? []).map(\.id))
        for (member, codes) in zip(members, trips) {
            for code in codes where !existingVisits.contains(VisitedCountry.id(for: member.id, code: code)) {
                let daysAgo = Int.random(in: 1...400)
                track(VisitedCountry(memberID: member.id, countryCode: code,
                                     createdAt: calendar.date(byAdding: .day, value: -daysAgo, to: .now) ?? .now))
            }
        }

        // Gifts: a wish list per member (some with link and price) and a few
        // reservations on other people's gifts. Never on mine: the owner
        // never receives reservations of their own gifts.
        let wishLists: [[(String, String, String, Double?)]] = [
            [("Noise-cancelling headphones", "Over-ear, black or grey.", "www.amazon.es", 249),
             ("Cookbook", "Something with Asian recipes.", "", 30),
             ("Running shoes", "Size 42.", "", 120)],
            [("Board game", "Wingspan or Catan.", "www.amazon.es", 45),
             ("Wool scarf", "", "", nil),
             ("Concert tickets", "Any indie band, two tickets.", "", 80),
             ("Plant for the balcony", "", "", 20)],
            [("Lego set", "The botanical collection.", "www.lego.com", 60),
             ("Watercolour paints", "", "", 25)],
            [("Kindle", "The basic one is fine.", "www.amazon.es", 110),
             ("Pyjamas", "Size M, something warm.", "", nil),
             ("Perfume", "The one from last year.", "", 70)],
        ]
        let currentMember = members.first(where: \.isCurrentDevice)
        for (member, wishes) in zip(members, wishLists) {
            for (index, wish) in wishes.enumerated() {
                let gift = Gift(
                    ownerID: member.id, name: wish.0, details: wish.1, url: wish.2, estimatedPrice: wish.3,
                    position: index, createdAt: calendar.date(byAdding: .day, value: -(index + 1) * 3, to: .now) ?? .now,
                    createdByName: member.name
                )
                track(gift)
                guard member.id != currentMember?.id, index < 2 else { continue }
                // First gift reserved by me (if I'm not the owner), second by someone else.
                let reserver = index == 0
                    ? currentMember
                    : members.first { $0.id != member.id && $0.id != currentMember?.id }
                if let reserver {
                    track(GiftReservation(giftID: gift.id, reservedByID: reserver.id, reservedByName: reserver.name))
                }
            }
        }

        // Wi-Fi networks (after any the family already has).
        let wifiStart = (((try? modelContext.fetch(FetchDescriptor<WifiNetwork>())) ?? []).map(\.position).max() ?? -1) + 1
        let wifiDefs: [(String, String, String)] = [
            ("Home", "Aliaro-Home", "pastel2026"),
            ("Beach house", "SeaBreeze-5G", "sunnydays24"),
        ]
        for (index, (label, ssid, password)) in wifiDefs.enumerated() {
            let creator = members.randomElement()
            track(WifiNetwork(label: label, ssid: ssid, password: password, position: wifiStart + index,
                              createdByID: creator?.id, createdByName: creator?.name))
        }

        // Places map: family spots around central Madrid (the map opens on the user).
        for def in mockPlaces {
            let creator = members.randomElement()
            track(FamilyPlace(
                name: def.name, category: def.category.rawValue, latitude: def.latitude, longitude: def.longitude,
                address: def.address, notes: def.notes,
                createdAt: calendar.date(byAdding: .day, value: -Int.random(in: 1...120), to: .now) ?? .now,
                createdByID: creator?.id, createdByName: creator?.name
            ))
        }

        try? modelContext.save()
        UserDefaults.standard.set(Array(seededIDs), forKey: seededIDsKey)
    }

    /// Places for the promo video (same list on Android).
    private static let mockPlaces: [(name: String, category: PlaceCategory, latitude: Double, longitude: Double, address: String, notes: String)] = [
        ("Retiro Park", .nature, 40.4153, -3.6845, "Plaza de la Independencia, 7, Madrid", "Rowing boats on the lake on Sunday mornings"),
        ("Prado Museum", .culture, 40.4138, -3.6921, "Calle de Ruiz de Alarcón, 23, Madrid", "Free entry every evening from 6 pm"),
        ("Temple of Debod", .culture, 40.4240, -3.7178, "Calle de Ferraz, 1, Madrid", "Best sunset in town"),
        ("San Miguel Market", .restaurant, 40.4154, -3.7089, "Plaza de San Miguel, Madrid", "Try the croquettes and the oysters"),
        ("Pizzeria Bella Napoli", .restaurant, 40.4275, -3.7000, "Calle de Fuencarral, 98, Madrid", "Kids' favourite — book for Friday nights"),
        ("Churros & Chocolate Café", .cafe, 40.4169, -3.7071, "Pasadizo de San Ginés, 5, Madrid", "Hot chocolate after the theatre"),
        ("Madrid Río Playground", .leisure, 40.4005, -3.7190, "Paseo de la Virgen del Puerto, Madrid", "Giant slides by the river"),
        ("Zoo Aquarium", .leisure, 40.4093, -3.7623, "Casa de Campo, Madrid", "Dolphin show at 1 pm"),
        ("Gran Vía Shops", .shopping, 40.4199, -3.7058, "Gran Vía, 32, Madrid", "Back-to-school shopping"),
        ("Hotel for Grandma's visit", .travel, 40.4232, -3.6915, "Paseo de la Castellana, 12, Madrid", "Close to the metro, quiet rooms"),
    ]

    /// IDs of everything `seed` inserted, so `clear` removes only mock
    /// content and never real data.
    private static let seededIDsKey = "aliaro.debugMockSeededIDs"

    static var hasSeededData: Bool {
        !(UserDefaults.standard.stringArray(forKey: seededIDsKey) ?? []).isEmpty
    }

    /// Deletes everything previously inserted by `seed`. Local only.
    @MainActor
    static func clear(modelContext: ModelContext) {
        let ids = Set((UserDefaults.standard.stringArray(forKey: seededIDsKey) ?? []).compactMap(UUID.init))
        guard !ids.isEmpty else { return }

        func purge<T: PersistentModel & DebugMockTrackable>(_ type: T.Type) {
            let all = (try? modelContext.fetch(FetchDescriptor<T>())) ?? []
            for model in all where ids.contains(model.id) {
                modelContext.delete(model)
            }
        }

        purge(ShoppingListEntry.self)
        purge(GroceryItem.self)
        purge(ShoppingList.self)
        purge(MealPlanEntry.self)
        purge(Dish.self)
        purge(HouseTaskLog.self)
        purge(HouseTask.self)
        purge(FamilyEvent.self)
        purge(Reminder.self)
        purge(BoardNote.self)
        purge(Expense.self)
        purge(ExpenseCategory.self)
        purge(VisitedCountry.self)
        purge(GiftReservation.self)
        purge(Gift.self)
        purge(WifiNetwork.self)
        purge(FamilyPlace.self)
        purge(FamilyMember.self)

        try? modelContext.save()
        UserDefaults.standard.removeObject(forKey: seededIDsKey)
    }
}

/// Models `DebugMockData` can seed and later remove by `id`.
protocol DebugMockTrackable {
    var id: UUID { get }
}

extension FamilyMember: DebugMockTrackable {}
extension Dish: DebugMockTrackable {}
extension MealPlanEntry: DebugMockTrackable {}
extension GroceryItem: DebugMockTrackable {}
extension ShoppingList: DebugMockTrackable {}
extension ShoppingListEntry: DebugMockTrackable {}
extension HouseTask: DebugMockTrackable {}
extension HouseTaskLog: DebugMockTrackable {}
extension FamilyEvent: DebugMockTrackable {}
extension Reminder: DebugMockTrackable {}
extension BoardNote: DebugMockTrackable {}
extension ExpenseCategory: DebugMockTrackable {}
extension Expense: DebugMockTrackable {}
extension VisitedCountry: DebugMockTrackable {}
extension Gift: DebugMockTrackable {}
extension GiftReservation: DebugMockTrackable {}
extension WifiNetwork: DebugMockTrackable {}
extension FamilyPlace: DebugMockTrackable {}
#endif
