import SwiftUI
import SwiftData

/// Finances → "Recurring expenses": the group's subscriptions (Netflix, the
/// gym…). The server adds each one to Finances on its charge day and
/// notifies the group; here they're listed, edited, paused and deleted.
/// New ones are created from "New expense" → "Repeat automatically"
/// (also reachable from the + here).
struct RecurringExpensesSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var dataSync: AppDataSyncCoordinator
    @EnvironmentObject private var familySession: FamilySession
    @Query(sort: \RecurringExpense.nextDate) private var allRecurring: [RecurringExpense]
    @Query(sort: \FamilyMember.createdAt) private var members: [FamilyMember]

    @State private var recurringToEdit: RecurringExpense?
    @State private var showAddSheet = false

    private var currentMember: FamilyMember? { members.first(where: \.isCurrentDevice) }
    private var canAdd: Bool { currentMember?.can(.financesAdd) ?? true }
    private var canEdit: Bool { currentMember?.can(.financesEdit) ?? true }
    private var canDelete: Bool { currentMember?.can(.financesDelete) ?? true }

    /// Plain values for the rows (no SwiftData objects inside the `ForEach`).
    private struct RowData: Identifiable {
        let id: UUID
        let name: String
        let amount: Double
        let every: String
        let nextDate: Date
        let personName: String
        let isPaused: Bool
    }

    private var rows: [RowData] {
        // Active first (by next charge), paused at the end.
        allRecurring
            .sorted { ($0.isPaused ? 1 : 0, $0.nextDate) < ($1.isPaused ? 1 : 0, $1.nextDate) }
            .map { RowData(id: $0.id, name: $0.name, amount: $0.amount, every: $0.everyLabel, nextDate: $0.nextDate, personName: $0.personName, isPaused: $0.isPaused) }
    }

    /// What the active ones add up to in an average month.
    private var monthlyTotal: Double {
        allRecurring.filter { !$0.isPaused }.reduce(0) { total, r in
            let perMonth: Double
            switch r.unit {
            case .day: perMonth = 30.44 / Double(r.intervalCount)
            case .week: perMonth = 30.44 / (7 * Double(r.intervalCount))
            case .month: perMonth = 1 / Double(r.intervalCount)
            case .year: perMonth = 1 / (12 * Double(r.intervalCount))
            }
            return total + r.amount * perMonth
        }
    }

    var body: some View {
        trackedBody.trackScreen("finances_recurring")
    }

    @ViewBuilder
    private var trackedBody: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if rows.isEmpty {
                        ALIEmptyState(
                            icon: ALIIcon.receipt,
                            title: "No recurring expenses",
                            subtitle: "Add subscriptions like Netflix or the gym and they're logged on their own."
                        )
                    } else {
                        ALICard {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("About \(FamilyCurrency.format(monthlyTotal, familySession.currency)) a month")
                                    .font(ALITypography.titleLarge)
                                    .foregroundStyle(ALIColors.ink)
                                Text("They're added to Finances on their own on each charge day.")
                                    .font(ALITypography.bodyMedium)
                                    .foregroundStyle(ALIColors.mutedInk)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        ALICard {
                            VStack(spacing: 0) {
                                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                                    rowView(row)
                                    if index < rows.count - 1 {
                                        Divider().overlay(ALIColors.outline)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
            .background(ALIColors.background)
            .navigationTitle("Recurring expenses")
            .navigationBarTitleDisplayMode(.large)
            .presentationDragIndicator(.visible)
            .toolbar {
                if canAdd {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            Track.event("recurring_expense_add_tap", ["count": allRecurring.count])
                            showAddSheet = true
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel("Add")
                    }
                }
            }
            .sheet(isPresented: $showAddSheet) {
                AddExpenseSheet(expenseToEdit: nil, startsRepeating: true)
            }
            .sheet(item: $recurringToEdit) { recurring in
                AddExpenseSheet(expenseToEdit: nil, recurringToEdit: recurring, onDelete: canDelete ? { delete(id: recurring.id) } : nil)
            }
        }
    }

    private func rowView(_ row: RowData) -> some View {
        Button {
            guard canEdit, let live = liveRecurring(id: row.id) else { return }
            Track.event("recurring_expense_open", ["paused": row.isPaused])
            recurringToEdit = live
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(ALIColors.economiaAccent)
                    .frame(width: 24)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.name)
                        .font(ALITypography.bodyLarge)
                        .foregroundStyle(ALIColors.ink)
                        .lineLimit(2)
                    Text(row.every)
                        .font(ALITypography.labelLarge)
                        .foregroundStyle(ALIColors.mutedInk)
                    Text(row.isPaused
                         ? String(localized: "Paused · \(row.personName)")
                         : String(localized: "Next: \(row.nextDate.formatted(.dateTime.day().month(.abbreviated))) · \(row.personName)"))
                        .font(ALITypography.labelLarge)
                        .foregroundStyle(ALIColors.mutedInk)
                }
                Spacer(minLength: 8)
                Text(FamilyCurrency.format(row.amount, familySession.currency))
                    .font(ALITypography.bodyLarge)
                    .foregroundStyle(ALIColors.ink)
                    .fixedSize()
            }
            .padding(.vertical, 10)
            .opacity(row.isPaused ? 0.55 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func liveRecurring(id: UUID) -> RecurringExpense? {
        try? modelContext.fetch(FetchDescriptor<RecurringExpense>(predicate: #Predicate { $0.id == id })).first
    }

    /// Deletes the template only: expenses it already added stay in Finances.
    private func delete(id: UUID) {
        guard let recurring = liveRecurring(id: id) else { return }
        let name = recurring.name
        Track.event("recurring_expense_deleted")
        modelContext.delete(recurring)
        dataSync.deleteRecurringExpense(id: id)
        if let familyID = familySession.familyID {
            dataSync.logActivity(
                entityType: "expense", entityName: name, action: "deleted",
                actorID: familySession.memberID,
                actorName: familySession.memberID.flatMap { modelContext.familyMemberName(id: $0) },
                familyID: familyID, modelContext: modelContext
            )
        }
    }
}
