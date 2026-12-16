import SwiftUI
import StoreKit
import SwiftData

/// "People" tab: who's in the family group (creator/admins can rename
/// it by tapping its name), the button to invite
/// someone else by showing a QR code, a way into `AppFeaturesSheet`
/// (admin only can actually change it) to pick which tabs show up in
/// everyone's bottom bar and which one opens first, and the group's
/// "History" of who created, edited or deleted what.
struct PeopleScreen: View {
    @EnvironmentObject private var bottomBarScrollTracker: BottomBarScrollTracker
    @EnvironmentObject private var familyService: FamilyService
    @EnvironmentObject private var familySession: FamilySession
    @EnvironmentObject private var authSession: AuthSession
    @EnvironmentObject private var dataSync: AppDataSyncCoordinator
    @EnvironmentObject private var premium: PremiumManager
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \FamilyMember.createdAt) private var members: [FamilyMember]
    @State private var showInviteSheet = false
    @State private var showFeaturesSheet = false
    @State private var showHistorialSheet = false
    @State private var showPaywall = false
    @State private var showManageSubscription = false
    @State private var showPremiumBenefits = false
    @State private var showLeaveConfirmation = false
    @State private var isLeaving = false
    @State private var leaveError: String?
    @State private var memberPendingRemoval: FamilyMember?
    @State private var isRemovingMember = false
    @State private var removeMemberError: String?
    @State private var memberForPermissions: FamilyMember?
    @State private var showAccountScreen = false
    @State private var showNotificationsScreen = false
    @State private var showFeedbackSheet = false
    @State private var isRenamingFamily = false
    @State private var renameFamilyText = ""
    @State private var renameFamilyError: String?

    var body: some View {
        trackedBody.trackScreen("people")
    }

    @ViewBuilder
    private var trackedBody: some View {
        ScrollView {
            Color.clear.frame(height: 0).trackBottomBarScroll(bottomBarScrollTracker)

            VStack(spacing: 16) {
                // No title: the screen opens straight on the family.
                membersSection
                    .padding(.top, 12)

                FamilyLevelSection()

                if premium.subscriptions.isSubscribed {
                    subscriptionCard
                } else if familySession.isFamilyPremium {
                    familyPremiumCard
                }

                appFeaturesCard

                historialCard

                notificationsCard

                feedbackCard

                accountCard
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 100)
        }
        .background(ALIColors.background)
        .task { await familyService.refreshMembers(modelContext: modelContext) }
        .onChange(of: members.count, initial: true) { _, count in
            let me = members.first(where: { $0.isCurrentDevice })
            Track.refreshUserProperties(
                memberCount: count,
                role: me.map { $0.isCreator ? "creator" : ($0.isAdmin ? "admin" : "member") }
            )
        }
        .refreshable { await familyService.refreshMembers(modelContext: modelContext) }
        .sheet(isPresented: $showInviteSheet) {
            InviteQRSheet()
        }
        .fullScreenCover(isPresented: $showFeaturesSheet) {
            AppFeaturesSheet()
        }
        .sheet(isPresented: $showHistorialSheet) {
            HistorialSheet()
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView()
        }
        .fullScreenCover(item: $memberForPermissions) { member in
            MemberPermissionsSheet(member: member)
        }
        .sheet(isPresented: $showAccountScreen) {
            AccountScreen()
        }
        .sheet(isPresented: $showNotificationsScreen) {
            NotificationsScreen()
        }
        .sheet(isPresented: $showFeedbackSheet) {
            FeedbackSheet()
        }
        .alert(
            "Remove \(memberPendingRemoval?.name ?? String(localized: "this person")) from the group?",
            isPresented: Binding(
                get: { memberPendingRemoval != nil },
                set: { if !$0 { memberPendingRemoval = nil } }
            )
        ) {
            Button("Remove", role: .destructive) {
                if let member = memberPendingRemoval {
                    Task { await removeMember(member) }
                }
            }
            Button("Cancel", role: .cancel) { memberPendingRemoval = nil }
        } message: {
            Text("They will no longer see or share this group's menu, shopping, tasks, calendar and reminders.")
        }
        .alert("Couldn't remove", isPresented: .constant(removeMemberError != nil)) {
            Button("OK", role: .cancel) { removeMemberError = nil }
        } message: {
            Text(removeMemberError ?? "")
        }
        .alert(
            "Leave the family group?",
            isPresented: $showLeaveConfirmation
        ) {
            Button("Leave group", role: .destructive) {
                Task { await leaveGroup() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You'll stop seeing and sharing \(familySession.familyName ?? String(localized: "this group"))'s menu, shopping, tasks, calendar and reminders. This action can't be undone.")
        }
        .alert("Rename group", isPresented: $isRenamingFamily) {
            TextField("Name", text: $renameFamilyText)
            Button("Cancel", role: .cancel) {}
            Button("Save") { Task { await renameFamily() } }
        }
        .alert("Couldn't rename the group", isPresented: .constant(renameFamilyError != nil)) {
            Button("OK", role: .cancel) { renameFamilyError = nil }
        } message: {
            Text(renameFamilyError ?? "")
        }
        .alert("Couldn't leave the group", isPresented: .constant(leaveError != nil)) {
            Button("OK", role: .cancel) { leaveError = nil }
        } message: {
            Text(leaveError ?? "")
        }
    }

    /// Beyond 4 members, inviting another one needs a subscription if
    /// `extraMembers` is currently premium.
    private var isInviteLocked: Bool { members.count >= 4 && premium.isLocked(.extraMembers) }

    /// Only the creator can remove others (never themselves: that's
    /// what "Leave group" is for).
    private func canRemove(_ member: FamilyMember) -> Bool {
        guard !member.isCurrentDevice else { return false }
        return members.first(where: { $0.isCurrentDevice })?.isCreator ?? false
    }

    /// Whether the person on this device can open `MemberPermissionsSheet`
    /// for someone else: the creator can, and so can any admin — except
    /// on the creator's own row, whose permissions can never be changed.
    private func canManagePermissions(_ member: FamilyMember) -> Bool {
        guard !member.isCreator else { return false }
        return members.first(where: { $0.isCurrentDevice })?.canManageOthersPermissions ?? false
    }

    /// The creator and admins can rename the group (same people who
    /// manage its settings and permissions).
    private var canRenameFamily: Bool {
        members.first(where: { $0.isCurrentDevice })?.canManageOthersPermissions ?? false
    }

    private func renameFamily() async {
        let name = renameFamilyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != familySession.familyName else { return }
        do {
            try await familyService.renameFamily(String(name.prefix(40)))
        } catch {
            renameFamilyError = error.localizedDescription
        }
    }

    private func removeMember(_ member: FamilyMember) async {
        isRemovingMember = true
        defer { isRemovingMember = false }
        do {
            try await familyService.removeMember(memberID: member.id)
            memberPendingRemoval = nil
        } catch {
            removeMemberError = error.localizedDescription
        }
    }

    private func leaveGroup() async {
        isLeaving = true
        defer { isLeaving = false }
        do {
            try await familyService.leaveFamily(modelContext: modelContext, dataSync: dataSync)
        } catch {
            leaveError = error.localizedDescription
        }
    }

    /// Entry point into `NotificationsScreen`: turn each kind of push on/off.
    private var notificationsCard: some View {
        Button {
            Track.event("notifications_settings_open")
            showNotificationsScreen = true
        } label: {
            ALICard {
                HStack(spacing: 12) {
                    Image(systemName: "bell")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(ALIColors.peopleAccent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Notifications")
                            .font(ALITypography.bodyLarge)
                            .foregroundStyle(ALIColors.ink)
                        Text("Choose which ones you get")
                            .font(ALITypography.labelLarge)
                            .foregroundStyle(ALIColors.mutedInk)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(ALIColors.mutedInk)
                }
            }
        }
        .buttonStyle(.plain)
    }

    /// Entry point into `FeedbackSheet`: send a suggestion or report a bug.
    private var feedbackCard: some View {
        Button {
            Track.event("feedback_open")
            showFeedbackSheet = true
        } label: {
            ALICard {
                HStack(spacing: 12) {
                    Image(systemName: "bubble.left.and.exclamationmark.bubble.right")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(ALIColors.peopleAccent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Suggestions and bugs")
                            .font(ALITypography.bodyLarge)
                            .foregroundStyle(ALIColors.ink)
                        Text("Tell us what to improve or what's failing")
                            .font(ALITypography.labelLarge)
                            .foregroundStyle(ALIColors.mutedInk)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(ALIColors.mutedInk)
                }
            }
        }
        .buttonStyle(.plain)
    }

    /// Entry point into `AccountScreen`: name, password and log out.
    private var accountCard: some View {
        Button {
            Track.event("account_open")
            showAccountScreen = true
        } label: {
            ALICard {
                HStack(spacing: 12) {
                    Image(systemName: "person.crop.circle")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(ALIColors.peopleAccent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Account")
                            .font(ALITypography.bodyLarge)
                            .foregroundStyle(ALIColors.ink)
                        if let email = authSession.email {
                            Text(verbatim: email)
                                .font(ALITypography.labelLarge)
                                .foregroundStyle(ALIColors.mutedInk)
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(ALIColors.mutedInk)
                }
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var membersSection: some View {
        if members.isEmpty {
            ALIEmptyState(
                icon: ALIIcon.wave,
                title: "No one else here yet",
                subtitle: "Tap the + to invite your family with a QR code."
            )
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("Family group (\(members.count))")
                    .font(ALITypography.labelLarge)
                    .foregroundStyle(ALIColors.mutedInk)
                    .padding(.leading, 4)
                ALICard {
                    VStack(spacing: 0) {
                        familyHeader
                            .padding(.bottom, 12)
                        Divider().overlay(ALIColors.outline)
                            .padding(.bottom, 8)
                        ForEach(Array(members.enumerated()), id: \.element.id) { index, member in
                            memberRow(member)
                            if index < members.count - 1 {
                                Divider().overlay(ALIColors.outline)
                            }
                        }
                    }
                }
            }
        }
    }

    private func memberRow(_ member: FamilyMember) -> some View {
        HStack(spacing: 12) {
            Text(member.name)
                .font(ALITypography.bodyLarge)
                .foregroundStyle(ALIColors.ink)
            if member.isCurrentDevice {
                memberBadge("You")
            }
            if member.isCreator {
                memberBadge("Creator")
            } else if member.isAdmin {
                memberBadge("Admin")
            }
            Spacer()
            if canManagePermissions(member) {
                Button {
                    Track.event("member_permissions_open", ["target_is_admin": member.isAdmin])
                    memberForPermissions = member
                } label: {
                    Image(systemName: "lock.shield")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(ALIColors.mutedInk)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if canRemove(member) {
                Button {
                    Track.event("member_remove_tap")
                    memberPendingRemoval = member
                } label: {
                    Image(systemName: "person.crop.circle.badge.minus")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(ALIColors.error)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 10)
    }

    private func memberBadge(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(ALITypography.labelLarge)
            .foregroundStyle(ALIColors.mutedInk)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(ALIColors.surfaceVariant)
            .clipShape(Capsule())
    }

    /// Entry point into `AppFeaturesSheet`. Open to everyone — the sheet
    /// itself is what locks the controls for non-admins.
    /// Only on the device that holds the subscription (the payer): it's
    /// the only one that can manage/cancel it — Apple's own sheet, which
    /// also works for TestFlight/Sandbox purchases.
    private var subscriptionCard: some View {
        Button {
            Track.event("manage_subscription_open")
            showManageSubscription = true
        } label: {
            ALICard {
                HStack(spacing: 12) {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(ALIColors.sun)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Aliaro Premium")
                            .font(ALITypography.bodyLarge)
                            .foregroundStyle(ALIColors.ink)
                        Text("Manage or cancel your subscription")
                            .font(ALITypography.labelLarge)
                            .foregroundStyle(ALIColors.mutedInk)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(ALIColors.mutedInk)
                }
            }
        }
        .buttonStyle(.plain)
        .manageSubscriptionsSheet(isPresented: $showManageSubscription)
    }

    private var premiumPayer: FamilyMember? {
        members.first(where: { $0.id == familySession.premiumMemberID })
    }

    /// Shown to members who get Premium through the group (someone else
    /// pays): tells them who to thank and opens what Premium includes.
    /// Only the payer can manage the subscription.
    private var familyPremiumCard: some View {
        Button {
            Track.event("premium_benefits_open")
            showPremiumBenefits = true
        } label: {
            ALICard {
                HStack(spacing: 12) {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(ALIColors.sun)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Aliaro Premium")
                            .font(ALITypography.bodyLarge)
                            .foregroundStyle(ALIColors.ink)
                        Group {
                            if let payer = premiumPayer {
                                Text("Your family has Premium thanks to \(payer.name)")
                            } else {
                                Text("Your family has Premium")
                            }
                        }
                        .font(ALITypography.labelLarge)
                        .foregroundStyle(ALIColors.mutedInk)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(ALIColors.mutedInk)
                }
            }
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showPremiumBenefits) {
            PremiumBenefitsSheet(payerName: premiumPayer?.name)
        }
    }

    private var appFeaturesCard: some View {
        Button {
            Track.event("app_features_open")
            showFeaturesSheet = true
        } label: {
            ALICard {
                HStack(spacing: 12) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(ALIColors.peopleAccent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("App features")
                            .font(ALITypography.bodyLarge)
                            .foregroundStyle(ALIColors.ink)
                        Text("Features, favorites and start screen")
                            .font(ALITypography.labelLarge)
                            .foregroundStyle(ALIColors.mutedInk)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(ALIColors.mutedInk)
                }
            }
        }
        .buttonStyle(.plain)
    }

    /// Entry point into `HistorialSheet`: everyone in the group can see
    /// who created, edited or deleted what. If History is locked it still
    /// opens, as a premium preview with sample data.
    private var historialCard: some View {
        let isLocked = premium.isLocked(.historial)
        return Button {
            Track.event("history_open", ["locked": premium.isLocked(.historial)])
            showHistorialSheet = true
        } label: {
            ALICard {
                HStack(spacing: 12) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(ALIColors.peopleAccent)
                        .aliPremiumPreviewOverlay(isLocked)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("History")
                            .font(ALITypography.bodyLarge)
                            .foregroundStyle(ALIColors.ink)
                        Text("See who created, edited or deleted what")
                            .font(ALITypography.labelLarge)
                            .foregroundStyle(ALIColors.mutedInk)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(ALIColors.mutedInk)
                }
            }
        }
        .buttonStyle(.plain)
    }

    /// First row of the members card: the group's name, and its two
    /// actions — leave (asks first) and invite someone new.
    private var familyHeader: some View {
        HStack(spacing: 10) {
            if canRenameFamily {
                Button {
                    Track.event("rename_family_tap")
                    renameFamilyText = familySession.familyName ?? ""
                    isRenamingFamily = true
                } label: {
                    HStack(spacing: 6) {
                        familyNameText
                        Image(systemName: "pencil")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(ALIColors.mutedInk)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Rename family group")
            } else {
                familyNameText
            }
            Spacer(minLength: 8)
            leaveGroupButton
            inviteButton
        }
    }

    private var familyNameText: some View {
        Text(familySession.familyName ?? String(localized: "Family group"))
            .font(ALITypography.titleLarge)
            .foregroundStyle(ALIColors.ink)
            .lineLimit(1)
    }

    private var leaveGroupButton: some View {
        Button {
            Track.event("leave_group_tap", ["members": members.count])
            showLeaveConfirmation = true
        } label: {
            Group {
                if isLeaving {
                    ProgressView()
                } else {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(ALIColors.error)
                }
            }
            .frame(width: 38, height: 38)
            .background(ALIColors.error.opacity(0.12))
            .clipShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(isLeaving)
        .accessibilityLabel("Leave family group")
    }

    private var inviteButton: some View {
        Button {
            if isInviteLocked { showPaywall = Track.paywall("invite_member") } else {
                Track.event("invite_tap", ["members": members.count])
                showInviteSheet = true
            }
        } label: {
            Image(systemName: "person.badge.plus")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ALIColors.onAccent)
                .frame(width: 38, height: 38)
                .background(ALIColors.peopleAccent)
                .clipShape(Circle())
                .aliPremiumLockOverlay(isInviteLocked)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Invite")
    }

}
