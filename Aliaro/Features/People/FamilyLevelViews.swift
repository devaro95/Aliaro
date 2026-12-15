import SwiftUI

// Gamification UI: family level card (Home), level section (People),
// all levels sheet, "+N XP" toast and level-up celebration.
// See docs/claude/aliaro-gamificacion.md.

/// Round badge with the level number.
struct FamilyLevelBadge: View {
    let level: Int
    var size: CGFloat = 52

    var body: some View {
        ZStack {
            Circle()
                .fill(ALIColors.sun)
            Circle()
                .stroke(ALIColors.onAccent.opacity(0.12), lineWidth: 3)
            Text("\(level)")
                .font(.system(size: size * 0.42, weight: .black, design: .rounded))
                .foregroundStyle(ALIColors.onAccent)
                .minimumScaleFactor(0.5)
        }
        .frame(width: size, height: size)
    }
}

/// Level, title and progress to the next level.
struct FamilyLevelHeader: View {
    @ObservedObject var store: FamilyXPStore = .shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                FamilyLevelBadge(level: store.level)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Level \(store.level)")
                        .font(ALITypography.labelLarge)
                        .foregroundStyle(ALIColors.mutedInk)
                    Text(store.title)
                        .font(ALITypography.titleLarge)
                        .foregroundStyle(ALIColors.ink)
                }
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 6) {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(ALIColors.surfaceVariant)
                        Capsule()
                            .fill(ALIColors.sun)
                            .frame(width: max(8, proxy.size.width * min(1, max(0, store.progress))))
                    }
                }
                .frame(height: 10)
                .animation(.spring(response: 0.5, dampingFraction: 0.8), value: store.progress)
                Text("\(store.nextLevelXP - store.xp) XP to level \(store.level + 1)")
                    .font(ALITypography.labelLarge)
                    .foregroundStyle(ALIColors.mutedInk)
            }
        }
    }
}

/// Home block "Family level".
struct FamilyLevelHomeCard: View {
    var body: some View {
        ALICard {
            FamilyLevelHeader()
        }
        .padding(.horizontal, 20)
    }
}

/// People: level, streak (the week around today) and all levels.
struct FamilyLevelSection: View {
    @ObservedObject private var store: FamilyXPStore = .shared
    @State private var showLevels = false

    var body: some View {
        ALICard {
            VStack(alignment: .leading, spacing: 18) {
                FamilyLevelHeader()

                FamilyStreakWeek()

                Button {
                    Track.event("family_levels_open")
                    showLevels = true
                } label: {
                    HStack {
                        Text("All levels")
                            .font(ALITypography.bodyLarge)
                            .foregroundStyle(ALIColors.ink)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(ALIColors.mutedInk)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .sheet(isPresented: $showLevels) { FamilyLevelsSheet() }
    }
}

/// Streak: 7 days with today in the middle (3 before, 3 after). Past days
/// show a tick (the family did something) or an X; today a tick once
/// there's activity; the days ahead are still empty.
struct FamilyStreakWeek: View {
    @ObservedObject private var store: FamilyXPStore = .shared

    private static let weekdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeZone = FamilyXPStore.madrid
        formatter.setLocalizedDateFormatFromTemplate("EEEEE")
        return formatter
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(ALIColors.primary)
                Text("Day streak")
                    .font(ALITypography.titleLarge)
                    .foregroundStyle(ALIColors.ink)
                Spacer()
                Text("\(store.streak) days")
                    .font(ALITypography.labelLarge)
                    .foregroundStyle(ALIColors.mutedInk)
            }
            HStack(spacing: 0) {
                ForEach(-3...3, id: \.self) { offset in
                    dayView(offset)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func dayView(_ offset: Int) -> some View {
        let date = FamilyXPStore.madridDate(daysFromToday: offset)
        let active = offset <= 0 && store.isActive(FamilyXPStore.madridKey(date))
        let isToday = offset == 0
        return VStack(spacing: 6) {
            Text(Self.weekdayFormatter.string(from: date).capitalized)
                .font(ALITypography.labelLarge.weight(isToday ? .bold : .medium))
                .foregroundStyle(isToday ? ALIColors.ink : ALIColors.mutedInk)
            ZStack {
                Circle()
                    .fill(active ? ALIColors.success : ALIColors.surfaceVariant)
                    .opacity(offset > 0 ? 0.5 : 1)
                if isToday {
                    Circle().stroke(ALIColors.sun, lineWidth: 3)
                }
                if active {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(ALIColors.onAccent)
                } else if offset < 0 {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(ALIColors.error)
                }
            }
            .frame(width: 34, height: 34)
        }
    }
}

/// Every title with its levels: reached, current and locked.
struct FamilyLevelsSheet: View {
    @ObservedObject private var store: FamilyXPStore = .shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Text("Every action in Aliaro earns XP for the whole family.")
                        .font(ALITypography.bodyMedium)
                        .foregroundStyle(ALIColors.mutedInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ALICard {
                        VStack(spacing: 0) {
                            ForEach(Array(FamilyLevel.titles.enumerated()), id: \.offset) { index, tier in
                                row(tier)
                                if index < FamilyLevel.titles.count - 1 {
                                    Divider().overlay(ALIColors.outline)
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
            .background(ALIColors.background)
            .navigationTitle("All levels")
            .navigationBarTitleDisplayMode(.large)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .trackScreen("family_levels")
    }

    private func row(_ tier: (from: Int, to: Int?, title: LocalizedStringResource)) -> some View {
        let reached = store.level >= tier.from
        let isCurrent = reached && (tier.to.map { store.level <= $0 } ?? true)
        return HStack(spacing: 12) {
            FamilyLevelBadge(level: tier.from, size: 36)
                .opacity(reached ? 1 : 0.4)
            VStack(alignment: .leading, spacing: 2) {
                Text(tier.title)
                    .font(ALITypography.bodyLarge)
                    .foregroundStyle(reached ? ALIColors.ink : ALIColors.mutedInk)
                Group {
                    if let to = tier.to {
                        Text("Levels \(tier.from)–\(to)")
                    } else {
                        Text("Level \(tier.from)+")
                    }
                }
                .font(ALITypography.labelLarge)
                .foregroundStyle(ALIColors.mutedInk)
            }
            Spacer()
            if isCurrent {
                Text("Current")
                    .font(ALITypography.labelLarge)
                    .foregroundStyle(ALIColors.onAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(ALIColors.sun)
                    .clipShape(Capsule())
            } else if reached {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(ALIColors.success)
            } else {
                Image(systemName: "lock.fill")
                    .foregroundStyle(ALIColors.mutedInk)
            }
        }
        .padding(.vertical, 12)
    }
}

/// "+N XP" pill shown for a moment after this member's actions.
struct FamilyXPToast: View {
    let amount: Int

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
            Text("+\(amount) XP")
        }
        .font(.system(size: 15, weight: .bold, design: .rounded))
        .foregroundStyle(ALIColors.onAccent)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(ALIColors.sun)
        .clipShape(Capsule())
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
    }
}

/// Full screen celebration when the family reaches a new level.
struct FamilyLevelUpView: View {
    let level: Int
    let onClose: () -> Void
    @State private var appeared = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
                .onTapGesture(perform: onClose)
            VStack(spacing: 18) {
                FamilyLevelBadge(level: level, size: 110)
                    .scaleEffect(appeared ? 1 : 0.4)
                    .rotationEffect(.degrees(appeared ? 0 : -25))
                VStack(spacing: 6) {
                    Text("New level!")
                        .font(ALITypography.headlineLarge)
                        .foregroundStyle(ALIColors.ink)
                    Text("Your family is now level \(level)")
                        .font(ALITypography.bodyLarge)
                        .foregroundStyle(ALIColors.mutedInk)
                    Text(FamilyLevel.title(for: level))
                        .font(ALITypography.titleLarge)
                        .foregroundStyle(ALIColors.ink)
                        .padding(.top, 4)
                }
                .multilineTextAlignment(.center)
                ALIPrimaryButton(text: "Great!", accent: ALIColors.sun, action: onClose)
            }
            .padding(28)
            .background(ALIColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .padding(.horizontal, 32)
            .scaleEffect(appeared ? 1 : 0.85)
            .opacity(appeared ? 1 : 0)
        }
        .onAppear {
            Track.event("family_level_up_shown", ["level": level])
            withAnimation(.spring(response: 0.45, dampingFraction: 0.65)) { appeared = true }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }
}
