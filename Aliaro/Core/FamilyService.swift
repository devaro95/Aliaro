import Foundation
import SwiftData
import Supabase

/// Coordinates the remote family group (Supabase) with the local cache
/// (`FamilyMember` in SwiftData) and with the device session.
@MainActor
final class FamilyService: ObservableObject {
    @Published private(set) var isLoading = false
    @Published var lastError: String?
    /// True from the moment the remote family group has been created until
    /// the rest of the setup (local member, default data, sync) finishes
    /// AND at least `minimumCreatingDuration` has elapsed. `ContentView`
    /// shows a friendly "creating your group" screen for as long as this
    /// is true, ahead of `FamilySession.hasJoinedFamily` (which flips to
    /// true immediately, well before that setup is done).
    @Published private(set) var isCreatingFamily = false

    /// Set when `startCreatingFamily` fails. `ContentView` surfaces this
    /// as an alert on top of the "creating your group" screen; once
    /// dismissed, `isCreatingFamily` is already false so the UI falls
    /// back to `FamilyOnboardingView`.
    @Published var createFamilyError: String?

    /// True right after this device creates a brand-new family group, until
    /// the admin finishes (or skips) `FamilySetupView`: picking which
    /// features the group uses and the (up to 5) favorites in the bottom bar.
    /// In-memory on purpose — if the app is killed mid-setup the group
    /// simply keeps the defaults, editable later from People → App features.
    @Published private(set) var needsInitialSetup = false

    /// True right after the creator finishes (or skips) `FamilySetupView`,
    /// when the group has no Premium yet: `ContentView` then shows the
    /// paywall once, on top of Home. In-memory on purpose — it's offered
    /// only at that moment, never again on later launches.
    @Published var showsOnboardingPaywall = false
    /// Shown once, right after `FamilySetupView`: the QR + code to invite
    /// the rest of the family. The onboarding paywall comes after it.
    @Published var showsOnboardingInvite = false

    /// Minimum time the "creating your group" screen stays up, regardless
    /// of how fast the setup above actually finishes.
    private static let minimumCreatingDuration: Duration = .seconds(5)

    /// True while recovering an existing family group right after signing
    /// in with email (`restoreMembership(showingProgress: true)`), so `ContentView`
    /// can show a "loading your family group" screen instead of flashing
    /// the onboarding buttons underneath.
    @Published private(set) var isRestoringFamily = false

    /// Minimum time the "loading your family group" screen stays up,
    /// regardless of how fast the restore actually finishes.
    private static let minimumRestoringDuration: Duration = .seconds(3)

    /// True from the moment this device asks to join a family group (by QR
    /// token or by short code) until the rest of the setup (local member,
    /// members list, settings, sync) finishes AND at least
    /// `minimumJoiningDuration` has elapsed. `ContentView` reuses the same
    /// "loading your family group" screen as `isRestoringFamily` for this,
    /// ahead of `FamilySession.hasJoinedFamily` (which flips to true as
    /// soon as membership is confirmed, well before that setup is done).
    @Published private(set) var isJoiningFamily = false

    /// Set when joining fails. `ContentView` surfaces this as an alert;
    /// once dismissed, `isJoiningFamily` is already false so the UI falls
    /// back to `FamilyOnboardingView`.
    @Published var joinFamilyError: String?

    /// Minimum time the "loading your family group" screen stays up after
    /// joining, regardless of how fast the setup actually finishes.
    private static let minimumJoiningDuration: Duration = .seconds(5)

    let session: FamilySession

    private var settingsChannel: RealtimeChannelV2?
    private var settingsListenTask: Task<Void, Never>?

    init(session: FamilySession) {
        self.session = session
    }

    // MARK: - Create / join

    private struct CreateFamilyResponse: Decodable {
        let familyId: UUID
        let familyName: String
        let memberId: UUID
        /// Optional: an older backend doesn't return it.
        let currency: String?
    }

    /// Kicks off family-group creation and returns immediately:
    /// `isCreatingFamily` flips to `true` synchronously, right here,
    /// before any network call — so the UI can switch to the "creating
    /// your group" screen straight away, and every call below (including
    /// the initial `create-family` request) happens behind that screen
    /// instead of on the name-entry sheet. On failure, `isCreatingFamily`
    /// is cleared and the error is published via `createFamilyError`.
    func startCreatingFamily(familyName: String, myName: String, modelContext: ModelContext, dataSync: AppDataSyncCoordinator) {
        isCreatingFamily = true
        createFamilyError = nil
        Track.event("family_create_start")
        Task {
            do {
                try await createFamily(familyName: familyName, myName: myName, modelContext: modelContext, dataSync: dataSync)
                Track.event("family_created")
                Track.refreshUserProperties(memberCount: 1, role: "creator")
            } catch {
                Track.event("family_create_error", ["error": String(describing: error)])
                isCreatingFamily = false
                createFamilyError = error.localizedDescription
            }
        }
    }

    private func createFamily(familyName: String, myName: String, modelContext: ModelContext, dataSync: AppDataSyncCoordinator) async throws {
        // A new group starts with the currency of this phone's region; it can be changed in `FamilySetupView`.
        struct Body: Encodable { let name: String; let deviceId: String; let familyName: String; let currency: String }
        let response: CreateFamilyResponse = try await invokeEdgeFunction(
            "create-family",
            options: FunctionInvokeOptions(body: Body(name: myName, deviceId: session.deviceID, familyName: familyName, currency: FamilyCurrency.device))
        )
        // isCreatingFamily is already true (set by startCreatingFamily
        // before this call began). Keep the screen up for a minimum
        // duration while the rest of the setup below happens behind it.
        async let minimumWait: Void = Task.sleep(for: Self.minimumCreatingDuration)
        session.setMembership(familyID: response.familyId, memberID: response.memberId, familyName: response.familyName)
        session.setCurrency(response.currency ?? FamilyCurrency.defaultCode)
        session.setDisabledTabs([]) // a brand-new group starts with every tab on
        _ = ALIShowOnce.consume(ALIShowOnce.financesCurrency) // new to the app: no Finances news
        PremiumManager.shared.syncFamilyPremiumStatus()
        upsertLocalMember(id: response.memberId, name: myName, isCurrentDevice: true, isCreator: true, modelContext: modelContext)
        // A newly created group has nothing to sync yet, but we start
        // anyway so it's left listening in real time.
        await dataSync.startAll(familyID: response.familyId, currentMemberID: response.memberId, modelContext: modelContext)
        await startSettingsSync(familyID: response.familyId)
        // Every family starts out with a default shopping list.
        let defaultShoppingList = ShoppingList(name: String(localized: "Shopping list"), position: 0)
        modelContext.insert(defaultShoppingList)
        dataSync.pushShoppingList(defaultShoppingList, familyID: response.familyId)
        // ...and its 10 default spending categories, editable/extendable later.
        for preset in ExpenseCategory.defaults {
            let category = ExpenseCategory(name: preset.name, emoji: preset.emoji, isDefault: true)
            modelContext.insert(category)
            dataSync.pushCategory(category, familyID: response.familyId)
        }
        try? modelContext.save()
        try? await minimumWait
        needsInitialSetup = true
        session.opensOnHomeNext = true
        isCreatingFamily = false
    }

    /// Saves the choices made in `FamilySetupView` (features + bottom-bar
    /// favorites) in one call and leaves the setup flow.
    func completeInitialSetup(disabledTabs: Set<String>, favoriteTabs: [String], currency: String) async throws {
        Track.event("family_initial_setup_done", [
            "hidden": disabledTabs.sorted().joined(separator: ","),
            "hidden_count": disabledTabs.count,
            "favorites": favoriteTabs.joined(separator: ","),
            "currency": currency,
        ])
        try await updateFamilySettings(disabledTabs: disabledTabs, startTab: session.startTab, favoriteTabs: favoriteTabs, currency: currency)
        // The currency was chosen here: no need to ask again in Finances.
        session.dismissCurrencyNotice()
        showsOnboardingInvite = true
        needsInitialSetup = false
    }

    /// Leaves `FamilySetupView` keeping the defaults (every feature on,
    /// first 3 as favorites).
    func skipInitialSetup() {
        Track.event("family_initial_setup_skipped")
        showsOnboardingInvite = true
        needsInitialSetup = false
    }

    /// Called when the onboarding invite sheet is dismissed: moves on to
    /// the one-time paywall.
    func finishOnboardingInvite() {
        offerPremiumAfterSetup()
    }

    /// Queues the one-time paywall shown when landing on Home right after
    /// creating a group, unless the group already has Premium.
    private func offerPremiumAfterSetup() {
        guard !session.isFamilyPremium, !PremiumManager.shared.subscriptions.isSubscribed else { return }
        Track.setPaywallTrigger("onboarding")
        showsOnboardingPaywall = true
    }

    private struct JoinFamilyResponse: Decodable {
        let familyId: UUID
        let familyName: String
        let memberId: UUID
    }

    /// Kicks off joining by QR token and returns immediately: `isJoiningFamily`
    /// flips to `true` synchronously, right here, before any network call —
    /// so `ContentView` can switch to the "loading your family group" screen
    /// straight away, the same way `startCreatingFamily` does for creating.
    /// On failure, `isJoiningFamily` is cleared and the error is published
    /// via `joinFamilyError`.
    func startJoiningFamily(token: String, myName: String, modelContext: ModelContext, dataSync: AppDataSyncCoordinator) {
        isJoiningFamily = true
        joinFamilyError = nil
        Task {
            Track.event("family_join_start", ["method": "qr_or_link"])
            do {
                try await joinFamily(token: token, myName: myName, modelContext: modelContext, dataSync: dataSync)
                Track.event("family_joined", ["method": "qr_or_link"])
                Track.refreshUserProperties(role: "member")
            } catch {
                Track.event("family_join_error", ["method": "qr_or_link", "error": String(describing: error)])
                isJoiningFamily = false
                joinFamilyError = error.localizedDescription
            }
        }
    }

    /// Same as above, but resolving the invite by its short code (6 characters,
    /// caduca a los 15 min) instead of the QR token.
    func startJoiningFamily(code: String, myName: String, modelContext: ModelContext, dataSync: AppDataSyncCoordinator) {
        isJoiningFamily = true
        joinFamilyError = nil
        Task {
            Track.event("family_join_start", ["method": "code"])
            do {
                try await joinFamily(code: code, myName: myName, modelContext: modelContext, dataSync: dataSync)
                Track.event("family_joined", ["method": "code"])
                Track.refreshUserProperties(role: "member")
            } catch {
                Track.event("family_join_error", ["method": "code", "error": String(describing: error)])
                isJoiningFamily = false
                joinFamilyError = error.localizedDescription
            }
        }
    }

    private func joinFamily(token: String, myName: String, modelContext: ModelContext, dataSync: AppDataSyncCoordinator) async throws {
        struct Body: Encodable { let token: String; let name: String; let deviceId: String }
        let response: JoinFamilyResponse = try await invokeEdgeFunction(
            "join-family",
            options: FunctionInvokeOptions(body: Body(token: token, name: myName, deviceId: session.deviceID))
        )
        try await finishJoining(response: response, myName: myName, modelContext: modelContext, dataSync: dataSync)
    }

    private func joinFamily(code: String, myName: String, modelContext: ModelContext, dataSync: AppDataSyncCoordinator) async throws {
        struct Body: Encodable { let code: String; let name: String; let deviceId: String }
        let response: JoinFamilyResponse = try await invokeEdgeFunction(
            "join-family",
            options: FunctionInvokeOptions(body: Body(code: code, name: myName, deviceId: session.deviceID))
        )
        try await finishJoining(response: response, myName: myName, modelContext: modelContext, dataSync: dataSync)
    }

    private func finishJoining(response: JoinFamilyResponse, myName: String, modelContext: ModelContext, dataSync: AppDataSyncCoordinator) async throws {
        // isJoiningFamily is already true (set by startJoiningFamily before
        // this call began). Keep the screen up for a minimum duration while
        // the rest of the setup below happens behind it.
        async let minimumWait: Void = Task.sleep(for: Self.minimumJoiningDuration)
        session.setMembership(familyID: response.familyId, memberID: response.memberId, familyName: response.familyName)
        PremiumManager.shared.syncFamilyPremiumStatus()
        upsertLocalMember(id: response.memberId, name: myName, isCurrentDevice: true, isCreator: false, modelContext: modelContext)
        _ = ALIShowOnce.consume(ALIShowOnce.financesCurrency) // new to the app: no Finances news
        await refreshMembers(modelContext: modelContext)
        // Joining an existing group inherits its configuration, same as
        // menu/calendar/etc: fetch which tabs the admin already hid.
        await refreshFamilySettings()
        await startSettingsSync(familyID: response.familyId)
        // Fetches everything the group already has (menu, calendar, shopping
        // list, tasks, reminders) instead of waiting for the tab view to
        // trigger the startup on its own: joining should leave the app
        // with the data loaded right away.
        await dataSync.startAll(familyID: response.familyId, currentMemberID: response.memberId, modelContext: modelContext)
        try? await minimumWait
        session.opensOnHomeNext = true
        isJoiningFamily = false
    }

    // MARK: - Restore (signing in on a new/reinstalled device)

    private struct RestoreMembershipResponse: Decodable {
        let found: Bool
        let familyId: UUID?
        let familyName: String?
        let memberId: UUID?
        let memberName: String?
        let isCreator: Bool?
        let isAdmin: Bool?
        let restrictedPermissions: [String]?
    }

    /// After signing in to a linked (non-anonymous) account, looks up
    /// whether it's already tied to a family group and, if so, restores
    /// this device into it — same effect as joining, but recovering the
    /// existing group instead of creating/joining a new one. Returns
    /// `true` if a group was found and restored.
    ///
    /// With `showingProgress`, once a group is found (never before, so an
    /// account without a group goes straight to create/join with no
    /// flash) `isRestoringFamily` is raised so `ContentView` shows the
    /// "loading your family group" screen while everything is fetched —
    /// kept up for at least `minimumRestoringDuration` — and Home then
    /// appears fully populated in one go.
    func restoreMembership(modelContext: ModelContext, dataSync: AppDataSyncCoordinator, showingProgress: Bool = false) async throws -> Bool {
        struct Body: Encodable { let deviceId: String }
        let response: RestoreMembershipResponse = try await supabase.functions.invoke(
            "restore-membership",
            options: FunctionInvokeOptions(body: Body(deviceId: session.deviceID))
        )
        guard response.found,
              let familyId = response.familyId,
              let familyName = response.familyName,
              let memberId = response.memberId,
              let memberName = response.memberName else {
            Track.event("family_restore_result", ["found": false])
            return false
        }
        Track.event("family_restore_result", ["found": true])
        // Raised before `setMembership`, which flips `hasJoinedFamily` —
        // otherwise `ContentView` would show Home for a frame, empty.
        if showingProgress { isRestoringFamily = true }
        let loadingStartedAt = ContinuousClock.now
        session.setMembership(familyID: familyId, memberID: memberId, familyName: familyName)
        PremiumManager.shared.syncFamilyPremiumStatus()
        upsertLocalMember(
            id: memberId, name: memberName, isCurrentDevice: true,
            isCreator: response.isCreator ?? false, isAdmin: response.isAdmin ?? false,
            restrictedPermissions: response.restrictedPermissions ?? [], modelContext: modelContext
        )
        await refreshMembers(modelContext: modelContext)
        await refreshFamilySettings()
        await startSettingsSync(familyID: familyId)
        await dataSync.startAll(familyID: familyId, currentMemberID: memberId, modelContext: modelContext)
        if showingProgress {
            let elapsed = ContinuousClock.now - loadingStartedAt
            if elapsed < Self.minimumRestoringDuration {
                try? await Task.sleep(for: Self.minimumRestoringDuration - elapsed)
            }
            session.opensOnHomeNext = true
            isRestoringFamily = false
        }
        return true
    }

    // MARK: - Invite (QR)

    struct InviteResponse: Decodable {
        let token: String
        // 6-character code (letters/digits, no ambiguous characters) as an
        // alternative to scanning the QR: typed in manually, same 15-min expiry.
        let shortCode: String
        // Decoded as a String (not Date): the default decoder used by
        // `functions.invoke` doesn't understand the fractional-second format
        // that Postgres returns for a timestamptz. Converted to Date separately.
        let expiresAt: String

        var expiresAtDate: Date {
            AliaroDateFormatting.fractional.date(from: expiresAt)
                ?? AliaroDateFormatting.plain.date(from: expiresAt)
                ?? .now
        }
    }

    /// Looks up the name of the group an invite token points to without
    /// consuming it, so it can be shown in the dialog before confirming the
    /// join (QR or link).
    func inviteInfo(token: String) async throws -> String {
        struct Body: Encodable { let token: String }
        struct Response: Decodable { let familyName: String }
        let response: Response = try await invokeEdgeFunction(
            "invite-info",
            options: FunctionInvokeOptions(body: Body(token: token))
        )
        return response.familyName
    }

    /// Same as above, resolving by the 6-character short code instead of the QR token.
    /// The server rate-limits code attempts per account and per IP (against
    /// brute-forcing a short code); the device id is no longer used for that.
    func inviteInfo(code: String) async throws -> String {
        struct Body: Encodable { let code: String; let deviceId: String }
        struct Response: Decodable { let familyName: String }
        let response: Response = try await invokeEdgeFunction(
            "invite-info",
            options: FunctionInvokeOptions(body: Body(code: code, deviceId: session.deviceID))
        )
        return response.familyName
    }

    func createInvite() async throws -> InviteResponse {
        guard let familyID = session.familyID, let memberID = session.memberID else {
            throw NSError(domain: "Aliaro", code: 0, userInfo: [NSLocalizedDescriptionKey: "You don't belong to a family group yet"])
        }
        struct Body: Encodable { let familyId: UUID; let memberId: UUID }
        Track.event("invite_created")
        return try await invokeEdgeFunction(
            "create-invite",
            options: FunctionInvokeOptions(body: Body(familyId: familyID, memberId: memberID))
        )
    }

    // MARK: - Members

    private struct RemoteMember: Decodable {
        let id: UUID
        let name: String
        let emoji: String
        let is_creator: Bool
        let is_admin: Bool
        let restricted_permissions: [String]
        // String, not Date: PostgREST's default decoder doesn't support
        // Postgres's fractional-second format. Converted separately.
        let joined_at: String

        var joinedAtDate: Date {
            AliaroDateFormatting.fractional.date(from: joined_at)
                ?? AliaroDateFormatting.plain.date(from: joined_at)
                ?? .now
        }
    }

    /// Manual refresh (pull-to-refresh) of the member list. The live listing
    /// is kept up to date in real time by `AppDataSyncCoordinator`; this is
    /// just a fallback to force a manual reload.
    func refreshMembers(modelContext: ModelContext) async {
        guard let familyID = session.familyID else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let remoteMembers: [RemoteMember] = try await supabase
                .from("family_members")
                .select("id,name,emoji,is_creator,is_admin,restricted_permissions,joined_at")
                .eq("family_id", value: familyID)
                .order("joined_at")
                .execute()
                .value
            for remote in remoteMembers {
                upsertLocalMember(
                    id: remote.id,
                    name: remote.name,
                    emoji: remote.emoji,
                    joinedAt: remote.joinedAtDate,
                    isCurrentDevice: remote.id == session.memberID,
                    isCreator: remote.is_creator,
                    isAdmin: remote.is_admin,
                    restrictedPermissions: remote.restricted_permissions,
                    modelContext: modelContext
                )
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func upsertLocalMember(
        id: UUID,
        name: String,
        emoji: String = ALIIcon.user,
        joinedAt: Date = .now,
        isCurrentDevice: Bool,
        isCreator: Bool,
        isAdmin: Bool = false,
        restrictedPermissions: [String] = [],
        modelContext: ModelContext
    ) {
        let descriptor = FetchDescriptor<FamilyMember>(predicate: #Predicate { $0.id == id })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.name = name
            existing.emoji = emoji
            existing.isCurrentDevice = isCurrentDevice
            existing.isCreator = isCreator
            existing.isAdmin = isAdmin
            existing.restrictedPermissions = restrictedPermissions
        } else {
            let member = FamilyMember(
                id: id, name: name, emoji: emoji, createdAt: joinedAt, isCurrentDevice: isCurrentDevice,
                isCreator: isCreator, isAdmin: isAdmin, restrictedPermissions: restrictedPermissions
            )
            modelContext.insert(member)
        }
    }

    // MARK: - RLS self-heal (link this device's auth_user_id)

    /// Called once per launch, each time the account is signed in (see ContentView),
    /// whenever this device already belongs to a family group. Supabase
    /// RLS now scopes every table read/write to `family_members.auth_user_id
    /// = auth.uid()`, but that column is only stamped at create/join time
    /// (`create-family`/`join-family`) — a member row created before the
    /// login-opcional feature existed has it `null`, or a device that lost
    /// its Keychain session could drift out of sync with it. This calls
    /// the `link-member-auth` edge function (service role, so it isn't
    /// itself blocked by RLS) to (re)stamp the row for THIS device's
    /// current session id. Idempotent and cheap; best-effort — a failure
    /// here just means sync stays broken until the next successful call,
    /// same as any other transient network issue, so it's never surfaced
    /// as a user-facing error.
    func linkAuthIfNeeded() async {
        guard let familyID = session.familyID, let memberID = session.memberID else { return }
        struct Body: Encodable { let familyId: UUID; let memberId: UUID; let deviceId: String }
        struct LinkResponse: Decodable { let ok: Bool; let updated: Bool }
        do {
            let _: LinkResponse = try await invokeEdgeFunction(
                "link-member-auth",
                options: FunctionInvokeOptions(body: Body(familyId: familyID, memberId: memberID, deviceId: session.deviceID))
            )
        } catch {
            print("⚠️ linkAuthIfNeeded failed (will retry next launch): \(error)")
        }
    }

    // MARK: - Remove a member (creator only)

    /// The group's creator removes another member. The removed device
    /// finds out in real time (`AppDataSyncCoordinator.wasRemovedFromFamily`)
    /// and clears its own session — here we only need to delete the record.
    func removeMember(memberID: UUID) async throws {
        guard let familyID = session.familyID, let requesterID = session.memberID else {
            throw NSError(domain: "Aliaro", code: 0, userInfo: [NSLocalizedDescriptionKey: "You don't belong to a family group yet"])
        }
        struct Body: Encodable { let familyId: UUID; let requesterMemberId: UUID; let targetMemberId: UUID }
        struct OKResponse: Decodable { let ok: Bool }
        let _: OKResponse = try await invokeEdgeFunction(
            "remove-family-member",
            options: FunctionInvokeOptions(body: Body(familyId: familyID, requesterMemberId: requesterID, targetMemberId: memberID))
        )
        Track.event("member_removed")
    }

    // MARK: - Rename myself

    /// Changes the name this person shows with in the family group. Goes
    /// through the `update_my_member_name` RPC (security definer, only
    /// touches the row whose `auth_user_id = auth.uid()`); other devices
    /// get it in real time (`family_members` UPDATE).
    func updateMyName(_ name: String, modelContext: ModelContext) async throws {
        guard let memberID = session.memberID else {
            throw NSError(domain: "Aliaro", code: 0, userInfo: [NSLocalizedDescriptionKey: "You don't belong to a family group yet"])
        }
        struct Params: Encodable { let p_member_id: UUID; let p_name: String }
        try await supabase
            .rpc("update_my_member_name", params: Params(p_member_id: memberID, p_name: name))
            .execute()
        let descriptor = FetchDescriptor<FamilyMember>(predicate: #Predicate { $0.id == memberID })
        if let me = try? modelContext.fetch(descriptor).first { me.name = name }
        try? await AuthSession.shared.updateDisplayName(name)
        Track.event("member_name_changed")
    }

    /// This member's World map color ("RRGGBB"; nil = back to the default).
    /// Goes through the `update_my_map_color` RPC (security definer, only
    /// touches the caller's own row); other devices get it in real time.
    func updateMyMapColor(_ hex: String?, modelContext: ModelContext) async throws {
        guard let memberID = session.memberID else {
            throw NSError(domain: "Aliaro", code: 0, userInfo: [NSLocalizedDescriptionKey: "You don't belong to a family group yet"])
        }
        let descriptor = FetchDescriptor<FamilyMember>(predicate: #Predicate { $0.id == memberID })
        let me = try? modelContext.fetch(descriptor).first
        let before = me?.mapColor
        me?.mapColor = hex
        struct Params: Encodable {
            let p_member_id: UUID
            let p_color: String?
            enum CodingKeys: CodingKey { case p_member_id, p_color }
            // Explicit null (not a missing key) so "back to default" still matches the RPC's signature.
            func encode(to encoder: Encoder) throws {
                var c = encoder.container(keyedBy: CodingKeys.self)
                try c.encode(p_member_id, forKey: .p_member_id)
                try c.encode(p_color, forKey: .p_color)
            }
        }
        do {
            try await supabase
                .rpc("update_my_map_color", params: Params(p_member_id: memberID, p_color: hex))
                .execute()
            Track.event("world_map_color_changed")
        } catch {
            me?.mapColor = before
            throw error
        }
    }

    /// Creator/admin only: renames the family group. Goes through the
    /// `rename_family` RPC (security definer, checks the caller is the
    /// creator or an admin); other devices get it in real time
    /// (`families` UPDATE, via `startSettingsSync`).
    func renameFamily(_ name: String) async throws {
        guard let familyID = session.familyID else {
            throw NSError(domain: "Aliaro", code: 0, userInfo: [NSLocalizedDescriptionKey: "You don't belong to a family group yet"])
        }
        struct Params: Encodable { let p_family_id: UUID; let p_name: String }
        let newName: String = try await supabase
            .rpc("rename_family", params: Params(p_family_id: familyID, p_name: name))
            .execute()
            .value
        session.setFamilyName(newName)
        Track.event("family_renamed")
    }

    // MARK: - Permissions (creator, or an admin, only — never the creator's own)

    /// Changes what a member is allowed to do: the creator can change
    /// anyone's permissions (including making/unmaking admins); an admin
    /// can change anyone's except the creator's. The target device finds
    /// out in real time (`family_members` UPDATE), same as any other
    /// synced field.
    func updateMemberPermissions(targetMemberID: UUID, restrictedPermissions: Set<String>, isAdmin: Bool) async throws {
        guard let familyID = session.familyID, let requesterID = session.memberID else {
            throw NSError(domain: "Aliaro", code: 0, userInfo: [NSLocalizedDescriptionKey: "You don't belong to a family group yet"])
        }
        struct Body: Encodable {
            let familyId: UUID
            let requesterMemberId: UUID
            let targetMemberId: UUID
            let restrictedPermissions: [String]
            let isAdmin: Bool
        }
        struct PermissionsResponse: Decodable { let ok: Bool; let restrictedPermissions: [String]; let isAdmin: Bool }
        let _: PermissionsResponse = try await invokeEdgeFunction(
            "update-member-permissions",
            options: FunctionInvokeOptions(body: Body(
                familyId: familyID, requesterMemberId: requesterID, targetMemberId: targetMemberID,
                restrictedPermissions: Array(restrictedPermissions), isAdmin: isAdmin
            ))
        )
        Track.event("member_permissions_saved", [
            "restricted_count": restrictedPermissions.count,
            "restricted": restrictedPermissions.sorted().joined(separator: ","),
            "is_admin": isAdmin
        ])
    }

    // MARK: - We've been removed (detected in real time)

    /// Clears the session and local data when `AppDataSyncCoordinator`
    /// detects that our own member has disappeared from `family_members`
    /// (the creator has removed us from the group).
    func handleRemovedFromFamily(modelContext: ModelContext, dataSync: AppDataSyncCoordinator) async {
        await dataSync.stopAll()
        await stopSettingsSync()
        clearAllLocalData(modelContext: modelContext)
        session.clearMembership()
        dataSync.wasRemovedFromFamily = false
        Track.event("family_removed_by_admin")
        Track.refreshUserProperties()
    }

    // MARK: - Leave the group

    /// Removes this device from the family group: notifies the backend
    /// (which notifies the rest), clears the local session and all cached
    /// data (members and synced content) to leave the app like a fresh install.
    func leaveFamily(modelContext: ModelContext, dataSync: AppDataSyncCoordinator) async throws {
        guard let familyID = session.familyID, let memberID = session.memberID else { return }
        struct Body: Encodable { let familyId: UUID; let memberId: UUID }
        struct OKResponse: Decodable { let ok: Bool }
        let _: OKResponse = try await invokeEdgeFunction(
            "leave-family",
            options: FunctionInvokeOptions(body: Body(familyId: familyID, memberId: memberID))
        )
        Track.event("family_left")
        await dataSync.stopAll()
        await stopSettingsSync()
        clearAllLocalData(modelContext: modelContext)
        session.clearMembership()
    }

    // MARK: - Log out

    /// Logs out of the account on this device: stops sync and clears the
    /// local session and cached data, WITHOUT leaving the family group —
    /// logging back in (here or on any device) restores it.
    func signOut(modelContext: ModelContext, dataSync: AppDataSyncCoordinator) async {
        Track.event("auth_logout")
        await clearLocalFamily(modelContext: modelContext, dataSync: dataSync)
        await AuthSession.shared.signOut()
        Track.refreshUserProperties()
    }

    // MARK: - Delete account

    /// Deletes the account for good (see `AuthSession.deleteAccount`) and
    /// wipes everything cached on this device, like a fresh install.
    func deleteAccount(password: String, modelContext: ModelContext, dataSync: AppDataSyncCoordinator) async throws {
        try await AuthSession.shared.deleteAccount(password: password)
        Track.event("account_deleted")
        await clearLocalFamily(modelContext: modelContext, dataSync: dataSync)
        Track.refreshUserProperties()
    }

    /// Drops the family group cached on this device (session + synced data)
    /// without touching the account or the backend. Used at launch when a
    /// group is cached but nobody is signed in: otherwise the next login
    /// would briefly land on that stale group's Home (and link it to the
    /// new account) before bouncing to create/join.
    func clearLocalFamily(modelContext: ModelContext, dataSync: AppDataSyncCoordinator) async {
        await dataSync.stopAll()
        await stopSettingsSync()
        clearAllLocalData(modelContext: modelContext)
        session.clearMembership()
    }

    private func clearAllLocalData(modelContext: ModelContext) {
        // One by one instead of `delete(model:)`: the batch delete fails
        // silently (hidden by `try?`) and left previous families' data behind.
        func wipe<M: PersistentModel>(_ type: M.Type) {
            guard let items = try? modelContext.fetch(FetchDescriptor<M>()) else { return }
            for item in items { modelContext.delete(item) }
        }
        wipe(FamilyMember.self); wipe(Dish.self); wipe(Recipe.self); wipe(MealPlanEntry.self)
        wipe(GroceryItem.self); wipe(ShoppingList.self); wipe(ShoppingListEntry.self)
        wipe(HouseTask.self); wipe(HouseTaskLog.self); wipe(FamilyEvent.self); wipe(EventCategory.self); wipe(Reminder.self)
        wipe(BoardNote.self); wipe(Expense.self); wipe(ExpenseSettlement.self); wipe(RecurringExpense.self); wipe(ExpenseCategory.self); wipe(ExpenseArchive.self)
        wipe(ActivityLogEntry.self); wipe(WifiNetwork.self); wipe(FamilyPlace.self); wipe(PlaceCustomCategory.self); wipe(VisitedCountry.self); wipe(Gift.self); wipe(GiftReservation.self)
        do { try modelContext.save() } catch { print("clearAllLocalData save failed: \(error)") }
    }

    // MARK: - Family settings (which tabs show up in the bottom bar, and which one opens first)

    private struct RemoteFamilySettings: Decodable {
        /// Optional so a partial realtime payload still decodes.
        let name: String?
        let disabled_tabs: [String]
        let start_tab: String?
        let is_premium: Bool
        /// Optional so a row without the column (older backend) still decodes.
        let favorite_tabs: [String]?
        /// Member paying the group's Premium; optional so a partial payload still decodes.
        let premium_member_id: UUID?
        /// Currency of the finances; optional so a partial payload still decodes.
        let currency: String?
        /// Whether Finances shows the balance (`nil` = the admin hasn't chosen yet).
        let show_balance: Bool?
    }

    /// Fetches which tabs the admin has turned off (and which one is the
    /// group's start tab) for this family and updates the session. Used
    /// on launch and right after joining a group.
    func refreshFamilySettings() async {
        guard let familyID = session.familyID else { return }
        do {
            let row: RemoteFamilySettings = try await supabase
                .from("families")
                .select("name,disabled_tabs,start_tab,is_premium,favorite_tabs,premium_member_id,currency,show_balance")
                .eq("id", value: familyID)
                .single()
                .execute()
                .value
            if let name = row.name { session.setFamilyName(name) }
            session.setDisabledTabs(Set(row.disabled_tabs))
            session.setStartTab(row.start_tab)
            session.setFavoriteTabs(row.favorite_tabs ?? [])
            if let currency = row.currency { session.setCurrency(currency) }
            session.setFamilyPremium(row.is_premium)
            session.setPremiumMemberID(row.is_premium ? row.premium_member_id : nil)
            session.setShowBalance(row.show_balance)
        } catch {
            lastError = error.localizedDescription
        }
        await FamilyXPStore.shared.refresh(familyID: familyID, memberID: session.memberID)
    }

    /// Admin-only: turns tabs on/off in the bottom bar for the whole
    /// family group. `tabs` is the full set of `AppTab.settingsKey`
    /// values that should be hidden.
    func updateDisabledTabs(_ tabs: Set<String>) async throws {
        Track.event("family_tabs_changed", ["hidden": tabs.sorted().joined(separator: ","), "hidden_count": tabs.count])
        try await updateFamilySettings(disabledTabs: tabs, startTab: session.startTab, favoriteTabs: session.favoriteTabs)
    }

    /// Admin-only: picks which tab the app opens on for every device in
    /// the group. `nil` means no preference (falls back to the first
    /// visible tab).
    func updateStartTab(_ tab: String?) async throws {
        Track.event("family_start_tab_changed", ["tab": tab ?? "default"])
        try await updateFamilySettings(disabledTabs: session.disabledTabs, startTab: tab, favoriteTabs: session.favoriteTabs)
    }

    /// Admin-only: picks the (up to `AppTab.maxFavorites`) features shown
    /// in everyone's bottom bar next to Home, in order.
    func updateFavoriteTabs(_ tabs: [String]) async throws {
        Track.event("family_favorite_tabs_changed", ["favorites": tabs.joined(separator: ","), "count": tabs.count])
        try await updateFamilySettings(disabledTabs: session.disabledTabs, startTab: session.startTab, favoriteTabs: tabs)
    }

    /// Creator or any admin: shows or hides the "Balance between you" in
    /// Finances for the whole group (also answers the one-time question in
    /// Finances). Sends only `showBalance` (no tabs), the function's
    /// balance-only mode, which admins — not just the creator — may use.
    func updateShowBalance(_ show: Bool) async throws {
        Track.event("family_show_balance_changed", ["show": show])
        guard let familyID = session.familyID, let memberID = session.memberID else {
            throw NSError(domain: "Aliaro", code: 0, userInfo: [NSLocalizedDescriptionKey: "You don't belong to a family group yet"])
        }
        struct Body: Encodable { let familyId: UUID; let requesterMemberId: UUID; let showBalance: Bool }
        struct Response: Decodable { let ok: Bool; let showBalance: Bool? }
        let response: Response = try await invokeEdgeFunction(
            "update-family-settings",
            options: FunctionInvokeOptions(body: Body(familyId: familyID, requesterMemberId: memberID, showBalance: show))
        )
        session.setShowBalance(response.showBalance)
    }

    /// Creator or any admin: changes the currency of the group's finances
    /// (amounts aren't converted). Sends only `currency` (no tabs), the
    /// function's finances-only mode, which admins may use too.
    func updateCurrency(_ code: String) async throws {
        Track.event("family_currency_changed", ["currency": code, "previous": session.currency])
        guard let familyID = session.familyID, let memberID = session.memberID else {
            throw NSError(domain: "Aliaro", code: 0, userInfo: [NSLocalizedDescriptionKey: "You don't belong to a family group yet"])
        }
        struct Body: Encodable { let familyId: UUID; let requesterMemberId: UUID; let currency: String }
        struct Response: Decodable { let ok: Bool; let currency: String? }
        let response: Response = try await invokeEdgeFunction(
            "update-family-settings",
            options: FunctionInvokeOptions(body: Body(familyId: familyID, requesterMemberId: memberID, currency: code))
        )
        session.setCurrency(response.currency ?? code)
        session.dismissCurrencyNotice()
    }

    private func updateFamilySettings(disabledTabs: Set<String>, startTab: String?, favoriteTabs: [String], currency: String? = nil, showBalance: Bool? = nil) async throws {
        guard let familyID = session.familyID, let memberID = session.memberID else {
            throw NSError(domain: "Aliaro", code: 0, userInfo: [NSLocalizedDescriptionKey: "You don't belong to a family group yet"])
        }
        // `currency` and `showBalance` only go in the JSON when changing them (a nil
        // optional is left out), so the function keeps the current values otherwise.
        struct Body: Encodable { let familyId: UUID; let requesterMemberId: UUID; let disabledTabs: [String]; let startTab: String?; let favoriteTabs: [String]; let currency: String?; let showBalance: Bool? }
        struct SettingsResponse: Decodable { let ok: Bool; let disabledTabs: [String]; let startTab: String?; let favoriteTabs: [String]?; let currency: String?; let showBalance: Bool? }
        let response: SettingsResponse = try await invokeEdgeFunction(
            "update-family-settings",
            options: FunctionInvokeOptions(body: Body(familyId: familyID, requesterMemberId: memberID, disabledTabs: Array(disabledTabs), startTab: startTab, favoriteTabs: favoriteTabs, currency: currency, showBalance: showBalance))
        )
        session.setDisabledTabs(Set(response.disabledTabs))
        session.setStartTab(response.startTab)
        if let favorites = response.favoriteTabs { session.setFavoriteTabs(favorites) }
        if let currency = response.currency { session.setCurrency(currency) }
        session.setShowBalance(response.showBalance)
        Track.refreshUserProperties()
    }

    /// Keeps `FamilySession.disabledTabs`/`startTab` live-updated when the
    /// admin changes them from another device. Mirrors `RemoteSync`'s
    /// channel setup, but `families` has no `family_id` column to filter
    /// on (its own `id` is the family), so it isn't a `FamilySynced` table.
    func startSettingsSync(familyID: UUID) async {
        await stopSettingsSync()
        let newChannel = supabase.channel("sync-family-settings-\(familyID.uuidString)")
        let updates = newChannel.postgresChange(UpdateAction.self, schema: "public", table: "families", filter: "id=eq.\(familyID.uuidString)")
        await newChannel.subscribe()
        settingsChannel = newChannel
        await FamilyXPStore.shared.startSync(familyID: familyID, memberID: session.memberID)

        settingsListenTask = Task { [weak self] in
            for await change in updates {
                guard let data = try? JSONEncoder().encode(change.record),
                      let row = try? JSONDecoder().decode(RemoteFamilySettings.self, from: data) else { continue }
                await MainActor.run {
                    if let name = row.name { self?.session.setFamilyName(name) }
                    self?.session.setDisabledTabs(Set(row.disabled_tabs))
                    self?.session.setStartTab(row.start_tab)
                    self?.session.setFavoriteTabs(row.favorite_tabs ?? [])
                    if let currency = row.currency { self?.session.setCurrency(currency) }
                    self?.session.setFamilyPremium(row.is_premium)
                    self?.session.setPremiumMemberID(row.is_premium ? row.premium_member_id : nil)
                    self?.session.setShowBalance(row.show_balance)
                }
            }
        }
    }

    func stopSettingsSync() async {
        await FamilyXPStore.shared.stopSync()
        settingsListenTask?.cancel()
        settingsListenTask = nil
        if let settingsChannel {
            await supabase.removeChannel(settingsChannel)
        }
        settingsChannel = nil
    }

    // MARK: - Push

    func registerPushToken(_ apnsToken: String) async {
        guard let memberID = session.memberID else { return }
        struct Body: Encodable { let memberId: UUID; let apnsToken: String; let locale: String; let timeZone: String }
        struct OKResponse: Decodable { let ok: Bool }
        // Language the app UI is actually shown in (one of the app's
        // localizations), so push notifications — written server-side —
        // arrive in that same language. Re-sent on every launch, so a change
        // of the iPhone's language is picked up automatically.
        let locale = Bundle.main.preferredLocalizations.first ?? "en"
        // IANA time zone of this iPhone ("Atlantic/Canary", "America/New_York"…),
        // so the server writes times in push texts — and sends all-day events
        // and the daily tasks summary at 09:00 — in the user's own local time.
        // Re-sent on every launch, so travelling is picked up on the next one.
        let timeZone = TimeZone.current.identifier
        do {
            let _: OKResponse = try await invokeEdgeFunction(
                "register-push-token",
                options: FunctionInvokeOptions(body: Body(memberId: memberID, apnsToken: apnsToken, locale: locale, timeZone: timeZone))
            )
        } catch {
            lastError = error.localizedDescription
        }
    }
}
