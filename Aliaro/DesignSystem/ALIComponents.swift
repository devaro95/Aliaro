import SwiftUI

/// Card that opens and closes: icon on an accent tile, title, a one-line
/// summary of its current value and a chevron (App features, member
/// permissions…). Same as `ALICollapsibleCard` on Android.
struct ALICollapsibleCard<Content: View>: View {
    let title: LocalizedStringKey
    let summary: Text
    let systemImage: String
    var accent: Color = ALIColors.primary
    @Binding var isExpanded: Bool
    @ViewBuilder var content: Content

    var body: some View {
        ALICard {
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) { isExpanded.toggle() }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: systemImage)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(ALIColors.onAccent)
                            .frame(width: 38, height: 38)
                            .background(accent)
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title)
                                .font(ALITypography.titleLarge)
                                .foregroundStyle(ALIColors.ink)
                            summary
                                .font(ALITypography.bodyMedium)
                                .foregroundStyle(ALIColors.mutedInk)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(ALIColors.mutedInk)
                            .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if isExpanded {
                    Divider().overlay(ALIColors.outline)
                        .padding(.vertical, 14)
                    content
                        .transition(.opacity)
                }
            }
        }
    }
}

/// Current choice of a picker (start screen, currency…): icon on an accent
/// tile, label in ink and a chevron, so it reads as active (a pale accent
/// text looked disabled).
struct ALISelectionRow<Label: View>: View {
    let systemImage: String
    var accent: Color = ALIColors.primary
    var enabled: Bool = true
    @ViewBuilder var label: Label

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ALIColors.onAccent)
                .frame(width: 32, height: 32)
                .background(enabled ? accent : ALIColors.outline)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            label
                .font(ALITypography.bodyLarge.weight(.semibold))
                .foregroundStyle(enabled ? ALIColors.ink : ALIColors.mutedInk)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(ALIColors.mutedInk)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(ALIColors.surfaceVariant)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
    }
}

/// Rounded card with a soft border — base building block of Aliaro's visual language.
struct ALICard<Content: View>: View {
    var containerColor: Color = ALIColors.surface
    var padding: EdgeInsets = EdgeInsets(top: 20, leading: 20, bottom: 20, trailing: 20)
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(containerColor)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(ALIColors.outline, lineWidth: 1)
        )
    }
}

/// Title for each main screen (tab), with a touch of accent color
/// and an optional slot on the right (e.g. the add button).
struct ALITopBar<Trailing: View>: View {
    let title: LocalizedStringKey
    var accent: Color = ALIColors.primary
    @ViewBuilder var trailing: () -> Trailing

    init(title: LocalizedStringKey, accent: Color = ALIColors.primary, @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }) {
        self.title = title
        self.accent = accent
        self.trailing = trailing
    }

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(accent)
                .frame(width: 10, height: 10)
            Text(title)
                .font(ALITypography.headlineLarge)
                .foregroundStyle(ALIColors.ink)
            Spacer()
            trailing()
        }
        .frame(minHeight: 58)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }
}

/// Primary button: solid pastel fill.
struct ALIPrimaryButton: View {
    let text: LocalizedStringKey
    var enabled: Bool = true
    var accent: Color = ALIColors.primary
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(ALITypography.titleLarge)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
        }
        .frame(minHeight: 54)
        .foregroundStyle(ALIColors.onAccent.opacity(enabled ? 1 : 0.4))
        .background(enabled ? accent : ALIColors.outline)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .disabled(!enabled)
    }
}

/// Secondary button: soft outline.
struct ALISecondaryButton: View {
    let text: LocalizedStringKey
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(ALITypography.titleLarge)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
        }
        .frame(minHeight: 54)
        .foregroundStyle(ALIColors.ink)
        .background(ALIColors.surfaceVariant)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// Text-only button, no background or border.
struct ALITextButton: View {
    let text: LocalizedStringKey
    var color: Color = ALIColors.mutedInk
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(ALITypography.labelLarge)
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }
}

/// Text field with a rounded border, consistent with the rest of the app.
struct ALITextField: View {
    let placeholder: LocalizedStringKey
    @Binding var text: String
    var onSubmit: (() -> Void)? = nil

    var body: some View {
        TextField(placeholder, text: $text)
            .submitLabel(.done)
            .onSubmit { onSubmit?() }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .foregroundStyle(ALIColors.ink)
            .background(ALIColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(ALIColors.outline, lineWidth: 1)
            )
    }
}

/// Password field matching `ALITextField`, with a show/hide toggle.
struct ALISecureField: View {
    let placeholder: LocalizedStringKey
    @Binding var text: String
    var isNewPassword: Bool = false
    var onSubmit: (() -> Void)? = nil

    @State private var isRevealed = false

    var body: some View {
        HStack(spacing: 8) {
            Group {
                if isRevealed {
                    TextField(placeholder, text: $text)
                } else {
                    SecureField(placeholder, text: $text)
                }
            }
            .textContentType(isNewPassword ? .newPassword : .password)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.done)
            .onSubmit { onSubmit?() }

            Button {
                isRevealed.toggle()
            } label: {
                Image(systemName: isRevealed ? "eye.slash" : "eye")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(ALIColors.mutedInk)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .foregroundStyle(ALIColors.ink)
        .background(ALIColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(ALIColors.outline, lineWidth: 1)
        )
    }
}

/// Round floating primary action button ("+").
struct ALIFloatingButton: View {
    var accent: Color = ALIColors.primary
    var systemImage: String = "plus"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(ALIColors.onAccent)
                .frame(width: 58, height: 58)
                .background(accent)
                .clipShape(Circle())
                .shadow(color: accent.opacity(0.45), radius: 12, y: 6)
        }
    }
}

/// Friendly empty state, reusable across any tab.
struct ALIEmptyState: View {
    let icon: String
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey

    var body: some View {
        VStack(spacing: 10) {
            ALIIconView(icon: icon, size: 42, color: ALIColors.mutedInk)
                .padding(.bottom, 4)
            Text(title)
                .font(ALITypography.titleLarge)
                .foregroundStyle(ALIColors.ink)
            Text(subtitle)
                .font(ALITypography.bodyMedium)
                .foregroundStyle(ALIColors.mutedInk)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 48)
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity)
    }
}

/// "Are you sure you want to delete this?" dialog — same pattern across the app.
struct ALIDeleteConfirmDialog: ViewModifier {
    @Binding var isPresented: Bool
    let itemName: String
    let onConfirm: () -> Void

    func body(content: Content) -> some View {
        content.alert("Delete \"\(itemName)\"?", isPresented: $isPresented) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive, action: onConfirm)
        } message: {
            Text("This action cannot be undone.")
        }
    }
}

extension View {
    func aliDeleteConfirmDialog(
        isPresented: Binding<Bool>,
        itemName: String,
        onConfirm: @escaping () -> Void
    ) -> some View {
        modifier(ALIDeleteConfirmDialog(isPresented: isPresented, itemName: itemName, onConfirm: onConfirm))
    }
}

/// Small crown badge overlaid (top-trailing) on a premium-gated
/// control, so it's visually obvious before tapping that it needs a
/// subscription.
struct ALIPremiumLockBadge: View {
    /// Same crown as `ALIPremiumPreviewBadge`: every premium marker in the
    /// app uses the crown, never a padlock.
    var body: some View { ALIPremiumPreviewBadge() }
}

/// Crown badge marking anything premium.
struct ALIPremiumPreviewBadge: View {
    var body: some View {
        Image(systemName: "crown.fill")
            .font(.system(size: 8, weight: .bold))
            .foregroundStyle(ALIColors.onAccent)
            .frame(width: 16, height: 16)
            .background(ALIColors.sun)
            .clipShape(Circle())
            .overlay(Circle().stroke(ALIColors.background, lineWidth: 1.5))
    }
}

extension View {
    /// Overlays `ALIPremiumPreviewBadge` in the top-trailing corner when `locked` is true.
    @ViewBuilder
    func aliPremiumPreviewOverlay(_ locked: Bool) -> some View {
        if locked {
            overlay(alignment: .topTrailing) { ALIPremiumPreviewBadge().offset(x: 4, y: -4) }
        } else {
            self
        }
    }

    /// Overlays `ALIPremiumLockBadge` in the top-trailing corner when `locked` is true.
    @ViewBuilder
    func aliPremiumLockOverlay(_ locked: Bool) -> some View {
        if locked {
            overlay(alignment: .topTrailing) { ALIPremiumLockBadge().offset(x: 4, y: -4) }
        } else {
            self
        }
    }
}

/// Banner shown over a premium screen opened as a preview: explains that
/// what's on screen is sample data and leads to the paywall.
struct ALIPremiumPreviewBanner: View {
    /// Which explanation to show; see `messageText`.
    var message: Message = .familyData
    let buttonTitle: LocalizedStringKey
    /// Border and button color (the feature's accent).
    var accent: Color = ALIColors.primary
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    enum Message {
        case familyData, tasksCalendar, peopleCalendar, menuMonth
    }

    /// Message with the "Aliaro" wordmark (salmon-dot "i") inlined.
    private var messageText: Text {
        let wordmark = Text(AliaroWordmark.inlineImage(size: 15, colorScheme: colorScheme))
            .baselineOffset(AliaroWordmark.inlineBaselineOffset(size: 15))
        switch message {
        case .familyData:
            return Text("This is a preview with sample data. Get \(wordmark) Premium to see your family's real data.")
        case .tasksCalendar:
            return Text("This is a preview with sample data. Get \(wordmark) Premium to see your tasks in a calendar.")
        case .peopleCalendar:
            return Text("This is a preview with sample data. Get \(wordmark) Premium to see your family's day by person.")
        case .menuMonth:
            return Text("This is a preview with sample data. Get \(wordmark) Premium to plan your menu month by month.")
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(ALIColors.onAccent)
                    .frame(width: 34, height: 34)
                    .background(ALIColors.sun)
                    .clipShape(Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text("Premium feature")
                        .font(ALITypography.titleLarge)
                        .foregroundStyle(ALIColors.ink)
                    messageText
                        .font(ALITypography.bodyMedium)
                        .foregroundStyle(ALIColors.mutedInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            ALIPrimaryButton(text: buttonTitle, accent: accent, action: action)
        }
        .padding(18)
        .background(ALIColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        // Accent border so it stands out over the blurred preview.
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(accent, lineWidth: 2)
        )
        .shadow(color: .black.opacity(0.12), radius: 16, y: 4)
    }
}

extension View {
    /// Premium preview: blurs the (sample) content and makes it
    /// non-interactive while `locked`. Pair with `ALIPremiumPreviewBanner`.
    func aliPremiumPreview(_ locked: Bool) -> some View {
        self
            // Touches pass straight through to the parent ScrollView: no
            // press highlights on the inert content and no nested scroll
            // views fighting the vertical scroll.
            .allowsHitTesting(!locked)
            // Flatten into a single layer so the blur is applied once to
            // the composite instead of per subview on every scroll frame.
            .compositingGroup()
            .blur(radius: locked ? 3 : 0, opaque: false)
            .accessibilityHidden(locked)
    }

    /// Premium preview for a full screen: `aliPremiumPreview` on the
    /// content plus the banner pinned to the bottom.
    @ViewBuilder
    func aliPremiumPreviewBanner(_ locked: Bool, buttonTitle: LocalizedStringKey, accent: Color = ALIColors.primary, action: @escaping () -> Void) -> some View {
        safeAreaInset(edge: .bottom) {
            if locked {
                ALIPremiumPreviewBanner(buttonTitle: buttonTitle, accent: accent, action: action)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
        }
    }
}

// MARK: - Home

/// Summary card for the Home carousel: a feature's icon + name on top, the
/// headline fact of the day, and an optional supporting line. Tapping it
/// opens the feature (the action is handled by the caller's `Button`).
struct ALIHomeSummaryCard: View {
    let title: LocalizedStringKey
    let systemImage: String
    let accent: Color
    let headline: String
    var detail: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(ALIColors.onAccent)
                    .frame(width: 28, height: 28)
                    .background(accent)
                    .clipShape(Circle())
                Text(title)
                    .font(ALITypography.labelLarge)
                    .foregroundStyle(ALIColors.mutedInk)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(ALIColors.mutedInk)
            }

            Spacer(minLength: 0)

            Text(headline)
                .font(ALITypography.headlineMedium)
                .foregroundStyle(ALIColors.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .multilineTextAlignment(.leading)

            if let detail {
                Text(detail)
                    .font(ALITypography.bodyMedium)
                    .foregroundStyle(ALIColors.mutedInk)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 150, maxHeight: .infinity, alignment: .topLeading)
        .background(
            LinearGradient(
                colors: [accent.opacity(0.28), ALIColors.surface],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .background(ALIColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(ALIColors.outline, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

/// Square-ish shortcut tile for the Home feature grid: icon + name + a
/// short stat line ("12 recipes"). The stat line always takes its space so
/// every tile in the grid keeps the same height.
struct ALIFeatureTile: View {
    let title: LocalizedStringKey
    let systemImage: String
    let accent: Color
    var detail: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: systemImage)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(ALIColors.onAccent)
                .frame(width: 44, height: 44)
                .background(accent)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(ALITypography.titleLarge)
                    .foregroundStyle(ALIColors.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(detail ?? " ")
                    .font(ALITypography.labelLarge)
                    .foregroundStyle(ALIColors.mutedInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ALIColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(ALIColors.outline, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// A feature as an app-style icon with its name below (Home "Icons" style).
struct ALIFeatureIcon: View {
    let title: LocalizedStringKey
    let systemImage: String
    let accent: Color
    /// Premium crown on the icon's corner (not the cell's, which is wider).
    var premium: Bool = false

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(ALIColors.onAccent)
                .frame(width: 60, height: 60)
                .background(accent)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .aliPremiumLockOverlay(premium)
            Text(title)
                .font(ALITypography.labelLarge)
                .foregroundStyle(ALIColors.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

/// Round avatar button used on the Home top bar to open People: the
/// first letter of the member's name, or a generic icon if there's no name.
struct ALIAvatarButton: View {
    let name: String?
    var accent: Color = ALIColors.peopleAccent
    let action: () -> Void

    private var initial: String? {
        guard let first = name?.trimmingCharacters(in: .whitespacesAndNewlines).first else { return nil }
        return String(first).uppercased()
    }

    var body: some View {
        Button(action: action) {
            Group {
                if let initial {
                    Text(initial)
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(ALIColors.onAccent)
                } else {
                    ALIIconView(icon: ALIIcon.user, size: 20, color: ALIColors.onAccent, fallback: ALIIcon.user)
                }
            }
                .frame(width: 44, height: 44)
                .background(accent.opacity(0.55))
                .clipShape(Circle())
                .overlay(Circle().stroke(ALIColors.outline, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// Card with the 30 item colors (see `ALIItemColors`). Tapping the selected
/// one again clears it (back to the default accent).
struct ALIColorPickerCard: View {
    @Binding var selection: String?
    var enabled: Bool = true

    var body: some View {
        ALICard {
            VStack(alignment: .leading, spacing: 14) {
                Text("Color")
                    .font(ALITypography.labelLarge)
                    .foregroundStyle(ALIColors.mutedInk)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 10) {
                    ForEach(ALIItemColors.palette, id: \.self) { hex in
                        let isSelected = selection == hex
                        Button {
                            selection = isSelected ? nil : hex
                        } label: {
                            Circle()
                                .fill(ALIItemColors.color(hex, fallback: .clear))
                                .frame(width: 34, height: 34)
                                .overlay(Circle().stroke(ALIColors.ink, lineWidth: isSelected ? 2.5 : 0).padding(-4))
                                .overlay {
                                    if isSelected {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundStyle(.white)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .disabled(!enabled)
                        .accessibilityLabel("#\(hex)")
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }
}

// MARK: - What's new

struct ALIWhatsNewItem: Identifiable {
    let id = UUID()
    let systemImage: String
    let title: LocalizedStringKey
    let text: LocalizedStringKey
    /// Dot color in the timeline style (nil = the sheet's accent).
    var color: Color? = nil
}

/// One-off "What's new" sheet: sparkle header, a strip of the item colors,
/// one row per feature and a tip at the bottom.
struct ALIWhatsNewSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: LocalizedStringKey
    let accent: Color
    let items: [ALIWhatsNewItem]
    var tip: LocalizedStringKey? = nil
    /// Title as ready-made `Text` (e.g. with the Aliaro wordmark inlined);
    /// used instead of `title` when set.
    var titleText: Text? = nil
    /// Sparkles badge and "What's new" label above the title. Off = just
    /// the title, bigger.
    var showsBadge: Bool = true
    /// Warm closing line under everything (a heart + the message).
    var closing: Text? = nil
    /// Strip of item colors under the title (for color-related news).
    var showsColors: Bool = true
    /// Items as a timeline (a dot per item joined by a line) instead of cards.
    var timeline: Bool = false

    @State private var appeared = false

    /// Title size without the badge (also for an inlined wordmark).
    static let bigTitleSize: CGFloat = 32

    private let stripColors = Array(ALIItemColors.palette.enumerated().filter { $0.offset % 3 == 0 }.map(\.element))

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(spacing: 14) {
                    if showsBadge {
                    ZStack {
                        Circle()
                            .fill(LinearGradient(colors: [accent, accent.opacity(0.45)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 84, height: 84)
                        Image(systemName: "sparkles")
                            .font(.system(size: 36, weight: .semibold))
                            .foregroundStyle(ALIColors.onAccent)
                            .symbolEffect(.bounce, value: appeared)
                    }
                    .scaleEffect(appeared ? 1 : 0.6)
                    .opacity(appeared ? 1 : 0)

                    Text("What's new")
                        .font(ALITypography.labelLarge)
                        .foregroundStyle(ALIColors.mutedInk)
                        .textCase(.uppercase)
                    }
                    (titleText ?? Text(title))
                        .font(.system(size: showsBadge ? 24 : ALIWhatsNewSheet.bigTitleSize, weight: showsBadge ? .bold : .black, design: .rounded))
                        .foregroundStyle(ALIColors.ink)
                        .multilineTextAlignment(.center)
                        .opacity(appeared || showsBadge ? 1 : 0)
                        .offset(y: appeared || showsBadge ? 0 : 12)

                    if showsColors {
                    HStack(spacing: 6) {
                        ForEach(Array(stripColors.enumerated()), id: \.offset) { index, hex in
                            Circle()
                                .fill(ALIItemColors.color(hex, fallback: accent))
                                .frame(width: 14, height: 14)
                                .scaleEffect(appeared ? 1 : 0)
                                .animation(.spring(response: 0.4, dampingFraction: 0.55).delay(0.15 + Double(index) * 0.05), value: appeared)
                        }
                    }
                    }
                }
                .padding(.top, 12)

                if timeline {
                    timelineList
                } else {
                VStack(spacing: 12) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        ALICard {
                            HStack(alignment: .top, spacing: 14) {
                                Image(systemName: item.systemImage)
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(ALIColors.onAccent)
                                    .frame(width: 42, height: 42)
                                    .background(accent)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.title)
                                        .font(ALITypography.bodyLarge.weight(.semibold))
                                        .foregroundStyle(ALIColors.ink)
                                    Text(item.text)
                                        .font(ALITypography.bodyMedium)
                                        .foregroundStyle(ALIColors.mutedInk)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                            }
                        }
                        .offset(y: appeared ? 0 : 24)
                        .opacity(appeared ? 1 : 0)
                        .animation(.spring(response: 0.5, dampingFraction: 0.8).delay(0.25 + Double(index) * 0.1), value: appeared)
                    }
                }
                }

                if let tip {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "lightbulb.fill")
                            .foregroundStyle(ALIColors.sun)
                        Text(tip)
                            .font(ALITypography.bodyMedium)
                            .foregroundStyle(ALIColors.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .background(ALIColors.sun.opacity(0.18))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .opacity(appeared ? 1 : 0)
                    .animation(.easeOut(duration: 0.4).delay(0.5), value: appeared)
                }

                if let closing {
                    VStack(spacing: 8) {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(ALIPalette.coral.gradient)
                            .symbolEffect(.bounce, value: appeared)
                        closing
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                            .italic()
                            .foregroundStyle(ALIColors.mutedInk)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 12)
                    .padding(.top, 4)
                    .opacity(appeared ? 1 : 0)
                    .animation(.easeOut(duration: 0.5).delay(0.7), value: appeared)
                }

                ALIPrimaryButton(text: "Got it", accent: accent) { dismiss() }
            }
            .padding(20)
        }
        .background(ALIColors.background)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { appeared = true }
        }
    }

    /// One row per item: a colored dot with its icon on the left, joined to
    /// the next one by a line, and the title and text beside it.
    private var timelineList: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                let isLast = index == items.count - 1
                let color = item.color ?? accent
                HStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 0) {
                        Image(systemName: item.systemImage)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(ALIColors.onAccent)
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(color.gradient))
                            .overlay(Circle().stroke(ALIColors.background, lineWidth: 3))
                            .shadow(color: color.opacity(0.35), radius: 6, y: 2)
                            .scaleEffect(appeared ? 1 : 0.3)
                            .animation(.spring(response: 0.45, dampingFraction: 0.6).delay(0.2 + Double(index) * 0.12), value: appeared)
                        if !isLast {
                            LinearGradient(colors: [color.opacity(0.6), (items[index + 1].color ?? accent).opacity(0.6)], startPoint: .top, endPoint: .bottom)
                                .frame(width: 3)
                                .frame(maxHeight: .infinity)
                                .clipShape(Capsule())
                                .padding(.vertical, 4)
                                .scaleEffect(x: 1, y: appeared ? 1 : 0, anchor: .top)
                                .animation(.easeOut(duration: 0.35).delay(0.3 + Double(index) * 0.12), value: appeared)
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title)
                            .font(ALITypography.bodyLarge.weight(.semibold))
                            .foregroundStyle(ALIColors.ink)
                        Text(item.text)
                            .font(ALITypography.bodyMedium)
                            .foregroundStyle(ALIColors.mutedInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 8)
                    .padding(.bottom, isLast ? 0 : 24)
                    .opacity(appeared ? 1 : 0)
                    .offset(x: appeared ? 0 : 16)
                    .animation(.spring(response: 0.5, dampingFraction: 0.8).delay(0.25 + Double(index) * 0.12), value: appeared)
                    Spacer(minLength: 0)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 4)
    }
}

/// Shows something only once per install: returns true the first time
/// (and marks it as seen right away, however it's then dismissed).
enum ALIShowOnce {
    /// "New in Finances" (currency).
    static let financesCurrency = "whats_new_finances_currency_v1"

    /// Debug (Dev) builds use their own key round, so bumping it shows the
    /// dialogs again to every Dev tester without touching production.
    #if DEBUG
    private static let debugRound = "_dev2"
    #else
    private static let debugRound = ""
    #endif

    static func consume(_ baseKey: String) -> Bool {
        let key = baseKey + debugRound
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: key) else { return false }
        defaults.set(true, forKey: key)
        return true
    }
}

// MARK: - Sheet header buttons

/// Round icon of a sheet header button ("xmark", "ellipsis", "plus"). Use it as a
/// `Menu` label; for plain actions use `ALISheetIconButton`. Same look as Android.
struct ALISheetIconLabel: View {
    let systemImage: String

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(ALIColors.ink)
            .frame(width: 32, height: 32)
            .background(Circle().fill(ALIColors.surfaceVariant))
    }
}

/// Round button for a sheet header. Sheets close by swiping down, so an X only
/// goes on untitled sheets and the paywall.
struct ALISheetIconButton: View {
    let systemImage: String
    let label: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ALISheetIconLabel(systemImage: systemImage)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }
}
