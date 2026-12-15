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
    /// XP per action from `xp_rules`, listed below the levels.
    @State private var xpRules: [String: Int] = [:]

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
                    if !xpRules.isEmpty {
                        xpPerAction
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
        .task { xpRules = await FamilyXPRules.fetch() }
    }

    /// What each action is worth, by section (only actions that give XP).
    private var xpPerAction: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("XP per action")
                .font(ALITypography.titleLarge)
                .foregroundStyle(ALIColors.ink)
                .padding(.top, 8)
            ForEach(Array(FamilyXPRules.sections.enumerated()), id: \.offset) { _, section in
                let actions = section.actions.filter { (xpRules[$0.key] ?? 0) > 0 }
                if !actions.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(section.title)
                            .font(ALITypography.labelLarge)
                            .foregroundStyle(ALIColors.mutedInk)
                        ALICard {
                            VStack(spacing: 0) {
                                ForEach(Array(actions.enumerated()), id: \.offset) { index, action in
                                    HStack(spacing: 12) {
                                        Text(action.label)
                                            .font(ALITypography.bodyLarge)
                                            .foregroundStyle(ALIColors.ink)
                                            .fixedSize(horizontal: false, vertical: true)
                                        Spacer()
                                        Text("+\(xpRules[action.key] ?? 0) XP")
                                            .font(.system(size: 14, weight: .bold, design: .rounded))
                                            .foregroundStyle(ALIColors.onAccent)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(ALIColors.sun)
                                            .clipShape(Capsule())
                                    }
                                    .padding(.vertical, 10)
                                    if index < actions.count - 1 {
                                        Divider().overlay(ALIColors.outline)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Text("Some actions have a daily limit.")
                .font(ALITypography.bodyMedium)
                .foregroundStyle(ALIColors.mutedInk)
        }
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

/// Full screen celebration when the family reaches a new level: the badge
/// starts on the previous level, its ring fills up, the number rolls over to
/// the new level with a pop, a flash and confetti, then the texts come in.
struct FamilyLevelUpView: View {
    let level: Int
    let onClose: () -> Void

    @State private var cardShown = false
    @State private var ringFill: CGFloat = 0
    @State private var shownLevel: Int
    @State private var pop = false
    @State private var flash = false
    @State private var burst = false
    @State private var confettiFaded = false
    @State private var textsShown = false
    @State private var pieces = ConfettiPiece.make(count: 28)

    private let badgeSize: CGFloat = 110

    init(level: Int, onClose: @escaping () -> Void) {
        self.level = level
        self.onClose = onClose
        _shownLevel = State(initialValue: max(1, level - 1))
    }

    var body: some View {
        ZStack {
            Color.black.opacity(cardShown ? 0.45 : 0).ignoresSafeArea()
                .onTapGesture(perform: onClose)
            VStack(spacing: 18) {
                badge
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
                .opacity(textsShown ? 1 : 0)
                .offset(y: textsShown ? 0 : 12)
                ALIPrimaryButton(text: "Great!", accent: ALIColors.sun, action: onClose)
                    .opacity(textsShown ? 1 : 0)
            }
            .padding(28)
            .frame(maxWidth: .infinity)
            .background(ALIColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .padding(.horizontal, 32)
            .scaleEffect(cardShown ? 1 : 0.85)
            .opacity(cardShown ? 1 : 0)
        }
        .task { await play() }
    }

    private var badge: some View {
        ZStack {
            // Confetti, flying out from the badge.
            ForEach(pieces) { piece in
                RoundedRectangle(cornerRadius: 2)
                    .fill(piece.color)
                    .frame(width: piece.width, height: piece.width * 1.8)
                    .rotationEffect(.degrees(burst ? piece.spin : 0))
                    .offset(burst ? piece.target : .zero)
                    .scaleEffect(burst ? 1 : 0.2)
                    .opacity(burst && !confettiFaded ? 1 : 0)
            }
            // Flash ring.
            Circle()
                .stroke(ALIColors.sun, lineWidth: 6)
                .frame(width: badgeSize + 24, height: badgeSize + 24)
                .scaleEffect(flash ? 1.7 : 1)
                .opacity(flash ? 0 : (pop ? 0.9 : 0))
            // Progress ring towards the new level.
            Circle()
                .stroke(ALIColors.surfaceVariant, lineWidth: 7)
                .frame(width: badgeSize + 24, height: badgeSize + 24)
            Circle()
                .trim(from: 0, to: ringFill)
                .stroke(ALIColors.sun, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: badgeSize + 24, height: badgeSize + 24)
            ZStack {
                Circle().fill(ALIColors.sun)
                Circle().stroke(ALIColors.onAccent.opacity(0.12), lineWidth: 3)
                Text("\(shownLevel)")
                    .font(.system(size: badgeSize * 0.42, weight: .black, design: .rounded))
                    .foregroundStyle(ALIColors.onAccent)
                    .contentTransition(.numericText(value: Double(shownLevel)))
            }
            .frame(width: badgeSize, height: badgeSize)
            .scaleEffect(pop ? 1 : 0.92)
        }
        .frame(width: badgeSize + 40, height: badgeSize + 40)
    }

    private func play() async {
        Track.event("family_level_up_shown", ["level": level])
        withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) { cardShown = true }
        try? await Task.sleep(for: .milliseconds(350))
        withAnimation(.easeInOut(duration: 0.9)) { ringFill = 1 }
        try? await Task.sleep(for: .milliseconds(950))
        // Level change.
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.5)) {
            shownLevel = level
            pop = true
        }
        withAnimation(.easeOut(duration: 0.7)) { flash = true }
        withAnimation(.easeOut(duration: 1.1)) { burst = true }
        try? await Task.sleep(for: .milliseconds(250))
        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { textsShown = true }
        withAnimation(.easeIn(duration: 0.6).delay(0.3)) { confettiFaded = true }
        // The ring starts over for the next level.
        try? await Task.sleep(for: .milliseconds(400))
        withAnimation(.easeOut(duration: 0.3)) { ringFill = 0 }
    }
}

/// One confetti piece of `FamilyLevelUpView`.
private struct ConfettiPiece: Identifiable {
    let id: Int
    let color: Color
    let width: CGFloat
    let target: CGSize
    let spin: Double

    static func make(count: Int) -> [ConfettiPiece] {
        let colors = [ALIColors.sun, ALIPalette.coral, ALIPalette.mint, ALIPalette.sky, ALIPalette.lavender, ALIPalette.blush]
        return (0..<count).map { index in
            let angle = Double(index) / Double(count) * 2 * .pi + Double.random(in: -0.15...0.15)
            let distance = CGFloat.random(in: 90...150)
            return ConfettiPiece(
                id: index,
                color: colors[index % colors.count],
                width: CGFloat.random(in: 5...8),
                target: CGSize(width: cos(angle) * distance, height: sin(angle) * distance + 30),
                spin: Double.random(in: -360...360)
            )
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

/// XP for what the family had already done before levels existed: the badge
/// climbs from the level before to the current one (every level takes the same
/// time, with a pop and a haptic each), the XP counts up and the reasons come
/// in one by one, biggest first. Once per device; ends with confetti.
struct FamilyXPRetroView: View {
    let summary: FamilyXPStore.RetroSummary
    let onClose: () -> Void

    @State private var shownXP: Int
    @State private var shownLevel: Int
    @State private var rowsShown = 0
    @State private var pop = false
    @State private var flash = false
    @State private var burst = false
    @State private var confettiFaded = false
    @State private var finished = false
    @State private var pieces = ConfettiPiece.make(count: 32)

    private let badgeSize: CGFloat = 116

    /// Only actions with a text in the catalog (biggest XP first, from the server).
    private var rows: [(action: FamilyXPStore.RetroSummary.Action, label: LocalizedStringResource)] {
        summary.actions.compactMap { action in FamilyXPRules.label(for: action.action).map { (action, $0) } }
    }

    init(summary: FamilyXPStore.RetroSummary, onClose: @escaping () -> Void) {
        self.summary = summary
        self.onClose = onClose
        _shownXP = State(initialValue: summary.startXP)
        _shownLevel = State(initialValue: FamilyLevel.level(for: summary.startXP))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button(action: close) {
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

            VStack(spacing: 6) {
                Text("Everything you've done counts")
                    .font(ALITypography.headlineLarge)
                    .foregroundStyle(ALIColors.ink)
                Text("Your family earns XP for what you had already done in Aliaro.")
                    .font(ALITypography.bodyLarge)
                    .foregroundStyle(ALIColors.mutedInk)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 32)

            badge
                .padding(.top, 18)

            VStack(spacing: 4) {
                Text(FamilyLevel.title(for: shownLevel))
                    .font(ALITypography.titleLarge)
                    .foregroundStyle(ALIColors.ink)
                    // A new title pops in when the climb reaches it.
                    .id(FamilyLevel.titles.lastIndex(where: { shownLevel >= $0.from }) ?? 0)
                    .transition(.scale.combined(with: .opacity))
                Text("+\(shownXP - summary.startXP) XP")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(ALIColors.mutedInk)
            }
            .padding(.top, 4)

            ScrollView {
                VStack(spacing: 8) {
                    ForEach(Array(rows.enumerated()), id: \.element.action.id) { index, row in
                        reasonRow(row.action, label: row.label)
                            .opacity(rowsShown > index ? 1 : 0)
                            .offset(y: rowsShown > index ? 0 : 16)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
            }
            .scrollIndicators(.hidden)

            ALIPrimaryButton(text: finished ? "Great!" : "Skip", accent: ALIColors.sun) {
                if finished { close() } else { finish() }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .background(ALIColors.background.ignoresSafeArea())
        .trackScreen("family_xp_retro")
        .task { await play() }
    }

    private var badge: some View {
        let start = FamilyLevel.xpToReach(shownLevel)
        let span = Double(FamilyLevel.xpToReach(shownLevel + 1) - start)
        let fill = CGFloat(Double(shownXP - start) / span)
        return ZStack {
            ForEach(pieces) { piece in
                RoundedRectangle(cornerRadius: 2)
                    .fill(piece.color)
                    .frame(width: piece.width, height: piece.width * 1.8)
                    .rotationEffect(.degrees(burst ? piece.spin : 0))
                    .offset(burst ? piece.target : .zero)
                    .scaleEffect(burst ? 1 : 0.2)
                    .opacity(burst && !confettiFaded ? 1 : 0)
            }
            Circle()
                .stroke(ALIColors.sun, lineWidth: 6)
                .frame(width: badgeSize + 26, height: badgeSize + 26)
                .scaleEffect(flash ? 1.6 : 1)
                .opacity(flash ? 0 : (pop ? 0.9 : 0))
            Circle()
                .stroke(ALIColors.surfaceVariant, lineWidth: 8)
                .frame(width: badgeSize + 26, height: badgeSize + 26)
            Circle()
                .trim(from: 0, to: min(1, max(0, fill)))
                .stroke(ALIColors.sun, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: badgeSize + 26, height: badgeSize + 26)
            ZStack {
                Circle().fill(ALIColors.sun)
                Circle().stroke(ALIColors.onAccent.opacity(0.12), lineWidth: 3)
                Text("\(shownLevel)")
                    .font(.system(size: badgeSize * 0.42, weight: .black, design: .rounded))
                    .foregroundStyle(ALIColors.onAccent)
                    .contentTransition(.numericText(value: Double(shownLevel)))
            }
            .frame(width: badgeSize, height: badgeSize)
            .scaleEffect(pop ? 1.12 : 1)
        }
        .frame(width: badgeSize + 44, height: badgeSize + 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Level \(shownLevel)"))
    }

    private func reasonRow(_ action: FamilyXPStore.RetroSummary.Action, label: LocalizedStringResource) -> some View {
        HStack(spacing: 12) {
            Text(label)
                .font(ALITypography.bodyLarge)
                .foregroundStyle(ALIColors.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Text(verbatim: "×\(action.count)")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(ALIColors.mutedInk)
            Text("+\(action.xp) XP")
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
    }

    /// Level as a decimal (level + progress towards the next one), so the
    /// climb gives every level the same time.
    private static func levelPosition(_ xp: Int) -> Double {
        let level = FamilyLevel.level(for: xp)
        let start = FamilyLevel.xpToReach(level)
        return Double(level) + Double(xp - start) / Double(FamilyLevel.xpToReach(level + 1) - start)
    }

    private static func xp(atPosition position: Double) -> Int {
        let level = Int(position)
        let start = FamilyLevel.xpToReach(level)
        return start + Int((position - Double(level)) * Double(FamilyLevel.xpToReach(level + 1) - start))
    }

    private func play() async {
        Track.event("family_xp_retro_shown", ["retro_xp": summary.retroXP, "level": FamilyLevel.level(for: summary.xp)])
        let from = Self.levelPosition(summary.startXP)
        let to = Self.levelPosition(summary.xp)
        let duration = min(7.0, max(2.5, 1.2 + (to - from) * 0.75))
        try? await Task.sleep(for: .milliseconds(500))
        guard !finished else { return }
        // Reasons come in over the first 80% of the climb.
        let rowCount = rows.count
        for index in 0..<rowCount {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.8).delay(Double(index) * duration * 0.8 / Double(max(1, rowCount)))) {
                rowsShown = max(rowsShown, index + 1)
            }
        }
        let begin = Date.now
        while !finished, !Task.isCancelled {
            let t = min(1, Date.now.timeIntervalSince(begin) / duration)
            let eased = t * t * (3 - 2 * t)
            show(xp: t >= 1 ? summary.xp : Self.xp(atPosition: from + (to - from) * eased))
            if t >= 1 { break }
            try? await Task.sleep(for: .milliseconds(16))
        }
        if !finished { finish() }
    }

    private func show(xp: Int) {
        shownXP = xp
        let level = FamilyLevel.level(for: xp)
        guard level > shownLevel else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) {
            shownLevel = level
            pop = true
        }
        withAnimation(.easeOut(duration: 0.6)) { flash = true }
        Task {
            try? await Task.sleep(for: .milliseconds(180))
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { pop = false }
            // Ready for the next level's flash (invisible while not popping).
            try? await Task.sleep(for: .milliseconds(420))
            flash = false
        }
    }

    /// End of the climb (or Skip): final numbers, every reason and confetti.
    private func finish() {
        guard !finished else { return }
        finished = true
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
            shownXP = summary.xp
            shownLevel = FamilyLevel.level(for: summary.xp)
            rowsShown = rows.count
        }
        withAnimation(.easeOut(duration: 1.1)) { burst = true }
        withAnimation(.easeIn(duration: 0.6).delay(0.9)) { confettiFaded = true }
    }

    private func close() { onClose() }
}
