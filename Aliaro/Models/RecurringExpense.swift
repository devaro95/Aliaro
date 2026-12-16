import Foundation
import SwiftData

/// A recurring expense / subscription (Netflix, the gym…): a template the
/// server turns into a regular `Expense` every `intervalCount`
/// `intervalUnit`. Table `recurring_expenses`; a daily pg_cron job
/// (`process_recurring_expenses`) inserts the expense on `nextDate`
/// (Madrid calendar day), moves `nextDate` forward and pushes
/// "🔁 Netflix added" to the whole group. The app only creates, edits,
/// pauses and deletes templates — it never generates expenses itself,
/// except the first one when the template starts today (so it shows up
/// right away instead of at the next cron run).
@Model
final class RecurringExpense {
    var id: UUID
    var name: String
    var amount: Double
    /// Who pays it (reference to `FamilyMember`, name copied).
    var personID: UUID
    var personName: String
    var categoryIDs: [UUID]
    /// Split copied into each expense it generates (see `Expense.splitMemberIDs`).
    var splitMemberIDs: [UUID] = []
    var splitAmounts: [Double] = []
    var intervalCount: Int
    /// Raw value of `FamilyEventRepeatUnit` ("day", "week", "month", "year").
    var intervalUnit: String
    /// Day the next expense is added (start of that day, local calendar).
    var nextDate: Date
    /// Day of the month chosen when it was set up: "every 31st" falls on
    /// the 28th/29th in February and goes back to the 31st in March.
    var anchorDay: Int
    var isPaused: Bool
    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        amount: Double,
        personID: UUID,
        personName: String,
        categoryIDs: [UUID] = [],
        splitMemberIDs: [UUID] = [],
        splitAmounts: [Double] = [],
        intervalCount: Int = 1,
        intervalUnit: String = FamilyEventRepeatUnit.month.rawValue,
        nextDate: Date,
        anchorDay: Int? = nil,
        isPaused: Bool = false,
        createdAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.amount = amount
        self.personID = personID
        self.personName = personName
        self.categoryIDs = categoryIDs
        self.splitMemberIDs = splitMemberIDs
        self.splitAmounts = splitAmounts
        self.intervalCount = intervalCount
        self.intervalUnit = intervalUnit
        self.nextDate = Calendar.current.startOfDay(for: nextDate)
        self.anchorDay = anchorDay ?? Calendar.current.component(.day, from: nextDate)
        self.isPaused = isPaused
        self.createdAt = createdAt
    }

    /// Recurring expenses a group can have without Premium (`recurring_expenses`
    /// in `premium_features`). Only creating more is locked: existing ones keep running.
    static let freeLimit = 2

    var unit: FamilyEventRepeatUnit { FamilyEventRepeatUnit(rawValue: intervalUnit) ?? .month }

    /// "Every month", "Every 2 weeks"…
    var everyLabel: String { unit.everyLabel(intervalCount) }

    /// Same rule as `recurring_expense_next_date` in the database.
    static func advance(_ date: Date, count: Int, unit: FamilyEventRepeatUnit, anchorDay: Int) -> Date {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: date)
        switch unit {
        case .day, .week:
            return calendar.date(byAdding: .day, value: unit == .week ? count * 7 : count, to: day) ?? day
        case .month, .year:
            let months = unit == .year ? count * 12 : count
            var comps = calendar.dateComponents([.year, .month], from: day)
            comps.day = 1
            guard let firstOfMonth = calendar.date(from: comps),
                  let target = calendar.date(byAdding: .month, value: months, to: firstOfMonth),
                  let range = calendar.range(of: .day, in: .month, for: target) else { return day }
            return calendar.date(byAdding: .day, value: min(anchorDay, range.count) - 1, to: target) ?? target
        }
    }

    /// `yyyy-MM-dd` for the `date` column (calendar day, no time zone shift).
    static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
}
