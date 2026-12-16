import SwiftUI
import SwiftData

/// Visual root of the app: shows the one-time welcome carousel on first
/// launch, then log in / create account (skipped when already signed in),
/// then prompts to create/join a family group before showing the tabs if
/// this account does not yet belong to one.
struct ContentView: View {
    @EnvironmentObject private var familySession: FamilySession
    @EnvironmentObject private var familyService: FamilyService
    @EnvironmentObject private var dataSync: AppDataSyncCoordinator
    @EnvironmentObject private var authSession: AuthSession
    @EnvironmentObject private var pendingInvite: PendingInvite
    @Environment(\.modelContext) private var modelContext

    @State private var showSplash = true
    /// Invite link opened while this account already belongs to a group.
    @State private var inviteForOtherGroup: String?

    var body: some View {
        Group {
            if showSplash || !authSession.hasResolvedSession {
                SplashView { showSplash = false }
            } else if dataSync.wasRemovedFromFamily {
                RemovedFromFamilyLoadingView()
            } else if familyService.isCreatingFamily {
                // Shown ahead of `hasJoinedFamily`, which flips to true the
                // moment the group is created remotely — well before its
                // default data and sync are actually set up.
                CreatingFamilyGroupView()
            } else if familyService.isRestoringFamily || familyService.isJoiningFamily {
                // Same idea, right after signing in with email and
                // recovering an existing group — see `restoreMembership(showingProgress:)`
                // — or right after asking to join one by QR/code — see
                // `startJoiningFamily`.
                RestoringFamilyGroupView()
            } else if familyService.needsInitialSetup && familySession.hasJoinedFamily {
                // Right after creating a group: the admin picks features
                // and bottom-bar favorites before landing on Home.
                FamilySetupView()
            } else if !familySession.hasSeenAppIntro {
                AppIntroView {
                    familySession.markAppIntroSeen()
                    // Ask for notification permission right as onboarding
                    // ends (skip or last page), not at cold launch.
                    PushNotificationManager.shared.requestAuthorizationAndRegister()
                }
            } else if !authSession.isSignedIn {
                AuthWelcomeView()
            } else if authSession.displayName == nil {
                // The account name is mandatory and is the one used in the
                // family group — never asked when creating/joining one.
                CompleteNameView()
            } else if familySession.hasJoinedFamily {
                MainTabContainer()
            } else {
                FamilyOnboardingView()
            }
        }
        .background(ALIColors.background)
        // Shown once, after the onboarding invite sheet that follows
        // `FamilySetupView` (see `FamilyService.showsOnboardingPaywall`).
        .sheet(isPresented: $familyService.showsOnboardingPaywall) {
            PaywallView()
        }
        // Right after `FamilySetupView`, before the paywall: how the rest
        // of the family can join (see `FamilyService.showsOnboardingInvite`).
        .sheet(isPresented: $familyService.showsOnboardingInvite, onDismiss: familyService.finishOnboardingInvite) {
            InviteQRSheet(isOnboarding: true)
        }
        #if DEBUG
        .debugMenuOnShake()
        #endif
        .onChange(of: dataSync.wasRemovedFromFamily) { _, removed in
            guard removed else { return }
            Task { await familyService.handleRemovedFromFamily(modelContext: modelContext, dataSync: dataSync) }
        }
        // RLS is scoped to family_members.auth_user_id — this self-heals
        // that column for a group this device already had locally (see
        // FamilyService.linkAuthIfNeeded doc comment).
        .onChange(of: authSession.isSignedIn, initial: true) { _, signedIn in
            guard authSession.hasResolvedSession else { return }
            if signedIn {
                Task { await familyService.linkAuthIfNeeded() }
                Track.refreshUserProperties()
            } else if familySession.hasJoinedFamily {
                // Session ended outside the app's own "Log out" (expired or
                // revoked): don't leave the previous account's group cached
                // for whoever logs in next on this device.
                Task { await familyService.signOut(modelContext: modelContext, dataSync: dataSync) }
            }
        }
        // Push token → Supabase: re-register each time this device's member
        // changes (created/joined/restored a group) and at launch.
        .onChange(of: familySession.memberID, initial: true) { _, memberID in
            guard memberID != nil else { return }
            PushNotificationManager.shared.refreshRegistrationIfAuthorized()
        }
        .onChange(of: authSession.hasResolvedSession) { _, resolved in
            guard resolved else { return }
            if authSession.isSignedIn {
                Task { await familyService.linkAuthIfNeeded() }
            } else if familySession.hasJoinedFamily {
                // Group cached from a previous session but nobody signed in:
                // clear it now so logging in goes straight to the right
                // screen (Home or create/join) with no flash in between.
                Task { await familyService.clearLocalFamily(modelContext: modelContext, dataSync: dataSync) }
            }
        }
        // An invite link (QR scanned with the iPhone Camera) is only for
        // accounts without a group — FamilyOnboardingView consumes it. If
        // this account already has one, drop it: silently when it's for
        // that same group, with an explanation otherwise.
        .onChange(of: pendingInvite.token, initial: true) { _, _ in discardInviteIfAlreadyInGroup() }
        .onChange(of: familySession.hasJoinedFamily) { _, _ in discardInviteIfAlreadyInGroup() }
        .alert("You already belong to a family group", isPresented: Binding(
            get: { inviteForOtherGroup != nil },
            set: { if !$0 { inviteForOtherGroup = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("To join \"\(inviteForOtherGroup ?? "")\", first leave your current group from People.")
        }
        .alert("Couldn't create family group", isPresented: Binding(
            get: { familyService.createFamilyError != nil },
            set: { if !$0 { familyService.createFamilyError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(familyService.createFamilyError ?? "")
        }
        .alert("Couldn't join family group", isPresented: Binding(
            get: { familyService.joinFamilyError != nil },
            set: { if !$0 { familyService.joinFamilyError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(familyService.joinFamilyError ?? "")
        }
    }
}

extension ContentView {
    fileprivate func discardInviteIfAlreadyInGroup() {
        guard let token = pendingInvite.token,
              familySession.hasJoinedFamily,
              !familyService.isJoiningFamily else { return }
        pendingInvite.clear()
        let currentFamilyName = familySession.familyName
        Task {
            guard let invitedFamilyName = try? await familyService.inviteInfo(token: token),
                  invitedFamilyName != currentFamilyName else { return }
            inviteForOtherGroup = invitedFamilyName
        }
    }
}

/// Shown briefly right after detecting in real time that we've been
/// removed from the group, while the session and local data are cleared
/// (before moving on to "Welcome to Aliaro"), so the screen doesn't look
/// frozen without explanation.
private struct RemovedFromFamilyLoadingView: View {
    var body: some View {
        VStack(spacing: 16) {
            ProgressView()
            Text("Leaving family group…")
                .font(ALITypography.bodyMedium)
                .foregroundStyle(ALIColors.mutedInk)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ALIColors.background)
    }
}

/// Shown right after signing in with email while an existing family
/// group (if any) is fetched and synced back onto this device — see
/// `FamilyService.isRestoringFamily` — and reused right after asking to
/// join a group by QR or by code, while its data is fetched and synced
/// for the first time — see `FamilyService.isJoiningFamily`.
private struct RestoringFamilyGroupView: View {
    var body: some View {
        FamilyGroupProgressView(message: "Loading your family group…")
    }
}

/// Shown right after the family group is created remotely, while its
/// default data (shopping list, categories) is seeded and sync starts up
/// behind the scenes — see `FamilyService.isCreatingFamily`.
private struct CreatingFamilyGroupView: View {
    var body: some View {
        FamilyGroupProgressView(message: "Creating your family group…")
    }
}

/// Splash-style progress screen shared by the "creating" and "loading your
/// family group" screens: the same wordmark entrance as the splash, after
/// which the dot keeps bouncing on the "i" until the group is ready.
private struct FamilyGroupProgressView: View {
    let message: LocalizedStringKey
    @State private var showsMessage = false

    var body: some View {
        VStack(spacing: 28) {
            AliaroWordmark(size: 48, animated: true, looping: true)

            Text(message)
                .font(ALITypography.bodyMedium)
                .foregroundStyle(ALIColors.mutedInk)
                .multilineTextAlignment(.center)
                .opacity(showsMessage ? 1 : 0)
                .animation(.easeOut(duration: 0.4).delay(1.2), value: showsMessage)
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ALIColors.background)
        .onAppear { showsMessage = true }
    }
}
