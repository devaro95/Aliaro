import Foundation

/// Balance maths shared by the live Finances screen and archives.
enum FinanceBalances {
    /// What each member pays of an expense/income: equal parts among
    /// everyone when `splitIDs` is empty, equal parts among `splitIDs`
    /// when `splitAmounts` is empty, or exactly `splitAmounts`.
    static func shares(amount: Double, splitIDs: [UUID], splitAmounts: [Double], members: [FamilyMember]) -> [UUID: Double] {
        if splitIDs.isEmpty {
            guard !members.isEmpty else { return [:] }
            let share = amount / Double(members.count)
            return Dictionary(members.map { ($0.id, share) }, uniquingKeysWith: { a, _ in a })
        }
        if splitAmounts.count == splitIDs.count {
            return Dictionary(zip(splitIDs, splitAmounts).map { ($0, $1) }, uniquingKeysWith: +)
        }
        let share = amount / Double(splitIDs.count)
        return Dictionary(splitIDs.map { ($0, share) }, uniquingKeysWith: +)
    }

    static func shares(of expense: Expense, members: [FamilyMember]) -> [UUID: Double] {
        shares(amount: expense.amount, splitIDs: expense.splitMemberIDs, splitAmounts: expense.splitAmounts, members: members)
    }

    /// Net balance for each member: whoever paid an expense (or received an
    /// income) is owed it, and each one in its split owes their share.
    /// Positive = owed to them, negative = owes the group. Members who left
    /// don't count (neither as payers nor in a split).
    /// Reimbursements ("X pays Y") move money straight from one member to
    /// the other: the payer's balance goes up and the receiver's goes down.
    static func balances(expenses: [Expense], reimbursements: [ExpenseSettlement] = [], members: [FamilyMember]) -> [UUID: Double] {
        guard members.count > 1 else { return [:] }
        var result: [UUID: Double] = [:]
        for member in members { result[member.id] = 0 }
        for expense in expenses {
            let sign: Double = expense.isIncome ? -1 : 1
            if result[expense.personID] != nil { result[expense.personID]! += sign * expense.amount }
            for (id, share) in shares(of: expense, members: members) where result[id] != nil {
                result[id]! -= sign * share
            }
        }
        for reimbursement in reimbursements {
            if result[reimbursement.fromMemberID] != nil { result[reimbursement.fromMemberID]! += reimbursement.amount }
            if result[reimbursement.toMemberID] != nil { result[reimbursement.toMemberID]! -= reimbursement.amount }
        }
        return result
    }

    /// Pairs debtors with creditors to settle all balances with the
    /// fewest possible transfers.
    static func settlements(expenses: [Expense], reimbursements: [ExpenseSettlement] = [], members: [FamilyMember]) -> [(from: FamilyMember, to: FamilyMember, amount: Double)] {
        let balances = balances(expenses: expenses, reimbursements: reimbursements, members: members)
        var creditors: [(FamilyMember, Double)] = []
        var debtors: [(FamilyMember, Double)] = []
        for member in members {
            let balance = balances[member.id] ?? 0
            if balance > 0.01 { creditors.append((member, balance)) }
            else if balance < -0.01 { debtors.append((member, -balance)) }
        }
        creditors.sort { $0.1 > $1.1 }
        debtors.sort { $0.1 > $1.1 }

        var result: [(from: FamilyMember, to: FamilyMember, amount: Double)] = []
        var i = 0, j = 0
        while i < debtors.count, j < creditors.count {
            let amount = min(debtors[i].1, creditors[j].1)
            result.append((from: debtors[i].0, to: creditors[j].0, amount: amount))
            debtors[i].1 -= amount
            creditors[j].1 -= amount
            if debtors[i].1 < 0.01 { i += 1 }
            if creditors[j].1 < 0.01 { j += 1 }
        }
        return result
    }
}
