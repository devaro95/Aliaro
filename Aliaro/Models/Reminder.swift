import Foundation
import SwiftData

/// How often a reminder repeats (`Reminder.repeatRule`, Supabase
/// `reminders.repeat_rule`). The day and time come from `fireDate`; after
/// the exact-time alert the server moves `fireDate` to the next repetition.
enum ReminderRepeat: String, CaseIterable, Identifiable {
    case daily, weekly, monthly, yearly
    var id: String { rawValue }

    var label: LocalizedStringResource {
        switch self {
        case .daily: return "Every day"
        case .weekly: return "Every week"
        case .monthly: return "Every month"
        case .yearly: return "Every year"
        }
    }
}

/// A reminder (one-off, or repeating with `repeatRule`) that sends a push notification to all devices of
/// the recipients (sent by the server). `notifyEveryone` decides whether
/// the alert is for the whole family or just the `recipientIDs` (reference
/// `FamilyMember`, not a SwiftData relationship). `advanceNoticeSeconds`
/// are extra alerts before `fireDate`, in addition to the exact-time
/// alert, which is always sent.
@Model
final class Reminder {
    var id: UUID
    var title: String
    var note: String?
    var fireDate: Date
    var notifyEveryone: Bool
    var recipientIDs: [UUID]
    /// Additional alerts before `fireDate`, in seconds of advance notice
    /// (maximum 2). The exact-time alert is always sent, on top of
    /// these.
    var advanceNoticeSeconds: [Int]
    var notificationID: String
    var createdAt: Date
    /// Who created the reminder (reference to `FamilyMember`, not a
    /// SwiftData relationship). `createdByName` is copied so it stays
    /// readable even if that person leaves the group.
    var createdByID: UUID?
    var createdByName: String?
    /// Marked as done from the list (it moves to the "Done" block). The
    /// server doesn't send pending alerts for done reminders.
    var isDone: Bool = false
    var doneAt: Date? = nil
    /// `ReminderRepeat` raw value, or nil if it does not repeat. A done
    /// reminder stops repeating until it is un-marked.
    var repeatRule: String? = nil

    var repeatKind: ReminderRepeat? { repeatRule.flatMap(ReminderRepeat.init(rawValue:)) }

    init(
        id: UUID = UUID(),
        title: String,
        note: String? = nil,
        fireDate: Date,
        notifyEveryone: Bool = true,
        recipientIDs: [UUID] = [],
        advanceNoticeSeconds: [Int] = [],
        notificationID: String = UUID().uuidString,
        createdAt: Date = .now,
        createdByID: UUID? = nil,
        createdByName: String? = nil,
        isDone: Bool = false,
        doneAt: Date? = nil,
        repeatRule: String? = nil
    ) {
        self.id = id
        self.title = title
        self.note = note
        self.fireDate = fireDate
        self.notifyEveryone = notifyEveryone
        self.recipientIDs = recipientIDs
        self.advanceNoticeSeconds = advanceNoticeSeconds
        self.notificationID = notificationID
        self.createdAt = createdAt
        self.createdByID = createdByID
        self.createdByName = createdByName
        self.isDone = isDone
        self.doneAt = doneAt
        self.repeatRule = repeatRule
    }
}
