import SwiftUI

// Gamification UI: family level ring (Home top bar), level section (People),
// all levels sheet, "+N XP" toast, level-up celebration and the intro.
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

/// Home top bar (in place of the avatar): the family level with a ring that
/// fills with the XP earned towards the next level. Opens People.
struct FamilyLevelRingButton: View {
    @ObservedObject private var store: FamilyXPStore = .shared
    let action: () -> Void
    @State private var bounce = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(ALIColors.surface)
                Circle()
                    .stroke(ALIColors.surfaceVariant, lineWidth: 4)
                Circle()
                    .trim(from: 0, to: min(1, max(0, store.progress)))
                    .stroke(ALIColors.sun, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.spring(response: 0.6, dampingFraction: 0.8), value: store.progress)
                Text("\(store.level)")
                    .font(.system(size: 17, weight: .black, design: .rounded))
                    .foregroundStyle(ALIColors.ink)
                    .minimumScaleFactor(0.6)
                    .padding(6)
            }
            .frame(width: 44, height: 44)
            .scaleEffect(bounce ? 1.2 : 1)
        }
        .buttonStyle(.plain)
        // After the intro closes: a little bounce so people find it.
        .onChange(of: store.ringPulse) { _, _ in
            withAnimation(.spring(response: 0.3, dampingFraction: 0.45)) { bounce = true }
            Task {
                try? await Task.sleep(for: .milliseconds(350))
                withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { bounce = false }
            }
        }
        .accessibilityLabel(Text("Level \(store.level)"))
        .accessibilityValue(Text("\(store.nextLevelXP - store.xp) XP to level \(store.level + 1)"))
    }
}

/// People, compact (two lines): level badge, title, XP left and progress
/// bar; below, the streak as the week around today (3 days before, today,
/// 3 after) with a tick or an X per past day. Tapping it opens all levels.
struct FamilyLevelSection: View {
    @ObservedObject private var store: FamilyXPStore = .shared
    @State private var showLevels = false

    var body: some View {
        Button {
            Track.event("family_levels_open")
            showLevels = true
        } label: {
            ALICard(padding: EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16)) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        FamilyLevelBadge(level: store.level, size: 40)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Text(store.title)
                                    .font(ALITypography.titleLarge)
                                    .foregroundStyle(ALIColors.ink)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                Text("\(store.nextLevelXP - store.xp) XP to \(store.level + 1)")
                                    .font(ALITypography.labelLarge)
                                    .foregroundStyle(ALIColors.mutedInk)
                                    .lineLimit(1)
                            }
                            GeometryReader { proxy in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(ALIColors.surfaceVariant)
                                    Capsule()
                                        .fill(ALIColors.sun)
                                        .frame(width: max(8, proxy.size.width * min(1, max(0, store.progress))))
                                }
                            }
                            .frame(height: 8)
                            .animation(.spring(response: 0.5, dampingFraction: 0.8), value: store.progress)
                        }
                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(ALIColors.mutedInk)
                    }
                    FamilyStreakRow()
                }
            }
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showLevels) { FamilyLevelsSheet() }
    }
}

/// Streak in one line: flame + days in a row, then 7 small days with today
/// in the middle. Past days: tick (the family did something) or X; today a
/// tick once there's activity (ringed); the days ahead are empty.
struct FamilyStreakRow: View {
    @ObservedObject private var store: FamilyXPStore = .shared

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "flame.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(ALIColors.primary)
            Text("\(store.streak) days")
                .font(ALITypography.labelLarge)
                .foregroundStyle(ALIColors.mutedInk)
            Spacer(minLength: 8)
            ForEach(-3...3, id: \.self) { offset in
                dot(offset)
            }
        }
    }

    private func dot(_ offset: Int) -> some View {
        let active = offset <= 0 && store.isActive(FamilyXPStore.madridKey(FamilyXPStore.madridDate(daysFromToday: offset)))
        return ZStack {
            Circle()
                .fill(active ? ALIColors.success : ALIColors.surfaceVariant)
                .opacity(offset > 0 ? 0.5 : 1)
            if offset == 0 {
                Circle().stroke(ALIColors.sun, lineWidth: 2)
            }
            if active {
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .heavy))
                    .foregroundStyle(ALIColors.onAccent)
            } else if offset < 0 {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .heavy))
                    .foregroundStyle(ALIColors.error)
            }
        }
        .frame(width: 20, height: 20)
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

/// Intro to family levels, 3 steps, once per device (people updating and
/// people who join later): the family has a level, everything counts, keep
/// the streak going. Closing it bounces the Home ring.
struct FamilyXPIntroView: View {
    @ObservedObject private var store: FamilyXPStore = .shared
    /// `true` when closed from the last step, `false` when skipped.
    let onClose: (Bool) -> Void
    @State private var page = 0
    @State private var ringFill: CGFloat = 0
    @State private var rowsShown = 0
    @State private var daysFilled = 0

    private let rows: [(icon: String, color: Color, text: LocalizedStringKey, xp: Int)] = [
        ("checkmark.circle.fill", ALIColors.houseTasksAccent, "Do a task", 15),
        ("cart.fill", ALIColors.shoppingAccent, "Buy a product", 2),
        ("creditcard.fill", ALIColors.economiaAccent, "Add an expense", 5),
        ("person.badge.plus", ALIColors.peopleAccent, "Someone joins the family", 100)
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button { onClose(false) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(ALIColors.mutedInk)
                        .frame(width: 36, height: 36)
                        .background(ALIColors.surfaceVariant)
                        .clipShape(Circle())
                }
                .accessibilityLabel(Text("Skip"))
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)

            TabView(selection: $page) {
                levelPage.tag(0)
                countsPage.tag(1)
                streakPage.tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { index in
                    Capsule()
                        .fill(index == page ? ALIColors.sun : ALIColors.outline)
                        .frame(width: index == page ? 22 : 8, height: 8)
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: page)
            .padding(.bottom, 20)

            ALIPrimaryButton(text: page < 2 ? "Next" : "Let's go!", accent: ALIColors.sun) {
                if page < 2 {
                    withAnimation { page += 1 }
                } else {
                    onClose(true)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .background(ALIColors.background.ignoresSafeArea())
        .onAppear { animate(page) }
        .onChange(of: page) { _, new in animate(new) }
        .trackScreen("family_xp_intro")
    }

    private func animate(_ page: Int) {
        switch page {
        case 0:
            ringFill = 0
            withAnimation(.easeOut(duration: 1.2).delay(0.2)) { ringFill = 0.7 }
        case 1:
            rowsShown = 0
            for index in rows.indices {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.75).delay(0.15 + Double(index) * 0.15)) {
                    rowsShown = index + 1
                }
            }
        default:
            daysFilled = 0
            for day in 0..<7 {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.6).delay(0.2 + Double(day) * 0.12)) {
                    daysFilled = day + 1
                }
            }
        }
    }

    private func introPage<Content: View>(@ViewBuilder _ art: () -> Content, title: LocalizedStringKey, text: Text) -> some View {
        VStack(spacing: 22) {
            Spacer(minLength: 0)
            art()
            VStack(spacing: 10) {
                Text(title)
                    .font(ALITypography.headlineLarge)
                    .foregroundStyle(ALIColors.ink)
                text
                    .font(ALITypography.bodyLarge)
                    .foregroundStyle(ALIColors.mutedInk)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 32)
            Spacer(minLength: 0)
        }
    }

    private var levelPage: some View {
        introPage({
            ZStack {
                Circle()
                    .stroke(ALIColors.surfaceVariant, lineWidth: 12)
                Circle()
                    .trim(from: 0, to: ringFill)
                    .stroke(ALIColors.sun, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                FamilyLevelBadge(level: store.level, size: 112)
            }
            .frame(width: 168, height: 168)
        }, title: "Your family now has a level", text: Text("Every action in Aliaro earns XP for the whole family."))
    }

    private var countsPage: some View {
        introPage({
            VStack(spacing: 10) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    HStack(spacing: 12) {
                        Image(systemName: row.icon)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(ALIColors.onAccent)
                            .frame(width: 36, height: 36)
                            .background(row.color)
                            .clipShape(Circle())
                        Text(row.text)
                            .font(ALITypography.bodyLarge)
                            .foregroundStyle(ALIColors.ink)
                        Spacer()
                        Text("+\(row.xp) XP")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(ALIColors.onAccent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(ALIColors.sun)
                            .clipShape(Capsule())
                    }
                    .padding(12)
                    .background(ALIColors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(ALIColors.outline, lineWidth: 1))
                    .opacity(rowsShown > index ? 1 : 0)
                    .offset(x: rowsShown > index ? 0 : 40)
                }
            }
            .padding(.horizontal, 24)
        }, title: "Everything counts", text: Text("Every action in Aliaro earns XP for the whole family."))
    }

    private var streakPage: some View {
        let first = String(localized: FamilyLevel.titles.first!.title)
        let last = String(localized: FamilyLevel.titles.last!.title)
        return introPage({
            VStack(spacing: 18) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(ALIColors.primary)
                    .scaleEffect(daysFilled == 7 ? 1.1 : 1)
                HStack(spacing: 8) {
                    ForEach(0..<7, id: \.self) { day in
                        ZStack {
                            Circle()
                                .fill(daysFilled > day ? ALIColors.success : ALIColors.surfaceVariant)
                            if daysFilled > day {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 13, weight: .heavy))
                                    .foregroundStyle(ALIColors.onAccent)
                                    .transition(.scale)
                            }
                        }
                        .frame(width: 32, height: 32)
                        .scaleEffect(daysFilled > day ? 1 : 0.85)
                    }
                }
            }
        }, title: "Keep the streak going",
           text: Text("Every day someone does something, the streak grows. 7 days in a row: +50 XP.") + Text(verbatim: "\n\n") + Text("From “\(first)” to “\(last)”."))
    }
}
