import Foundation
import SwiftUI
import StoreKit
#if canImport(FirebaseCore)
import FirebaseCore
#endif
#if canImport(FirebaseAnalytics)
import FirebaseAnalytics
#endif
#if canImport(FirebaseCrashlytics)
import FirebaseCrashlytics
#endif

/// Thin wrapper over Firebase Analytics + Crashlytics — the only place in
/// the app that talks to Firebase directly, so screens call `Track.event(...)` /
/// `.trackScreen(...)` and never import Firebase themselves.
///
/// Config file: `GoogleService-Info.plist` in `Aliaro/` (production).
/// Only Release builds send anything: in DEBUG Firebase is never
/// configured and events are just printed. Without the plist, every call
/// here is a silent no-op (the app keeps working, just untracked).
///
/// Crashlytics starts on its own with `FirebaseApp.configure` (so, like
/// analytics, only in Release). Crash reports carry the member ID (see
/// `setUser`), declared as "crash data, linked to the user" in App
/// Privacy and `PrivacyInfo.xcprivacy`. dSYMs are uploaded by the
/// "Upload Crashlytics dSYMs" build phase (Release only).
///
/// Privacy: no free text typed by the user is ever sent (titles, notes,
/// amounts…), only types, counts and flags — except grocery item and dish
/// names, which are product data, not personal data.
enum Track {
    private(set) static var isEnabled = false

    // MARK: Setup

    static func configure() {
        #if DEBUG
        // Debug builds never send analytics: Firebase isn't even started,
        // events are only printed to the console (📊) for checking.
        isEnabled = false
        print("ℹ️ Analytics off in DEBUG (events only printed)")
        #elseif canImport(FirebaseCore)
        guard FirebaseApp.app() == nil else { isEnabled = true; return }
        guard let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
              let options = FirebaseOptions(contentsOfFile: path) else {
            print("ℹ️ Analytics disabled: no GoogleService-Info.plist in the bundle")
            return
        }
        FirebaseApp.configure(options: options)
        isEnabled = true
        #endif
    }

    // MARK: Events

    /// Logs a custom event. Names/keys must be snake_case (≤40 chars);
    /// values are sanitized to what Firebase accepts (String ≤100 chars,
    /// numbers; Bool → 0/1; nil dropped).
    static func event(_ name: String, _ params: [String: Any?] = [:]) {
        var clean: [String: Any] = [:]
        for (key, value) in params {
            guard let value else { continue }
            switch value {
            case let b as Bool: clean[key] = b ? 1 : 0
            case let s as String: clean[key] = String(s.prefix(100))
            case let i as Int: clean[key] = i
            case let d as Double: clean[key] = d
            case let d as Decimal: clean[key] = NSDecimalNumber(decimal: d).doubleValue
            case let u as UUID: clean[key] = u.uuidString
            case let date as Date: clean[key] = Int(date.timeIntervalSince1970)
            default: clean[key] = String(describing: value).prefix(100).description
            }
        }
        #if DEBUG
        print("📊 \(name) \(clean)")
        #endif
        #if canImport(FirebaseAnalytics)
        guard isEnabled else { return }
        Analytics.logEvent(name, parameters: clean.isEmpty ? nil : clean)
        #endif
    }

    /// Screen view (Firebase's standard `screen_view`, so it shows in the
    /// "Pages and screens" report).
    static func screen(_ name: String) {
        #if DEBUG
        print("📊 screen_view \(name)")
        #endif
        #if canImport(FirebaseAnalytics)
        guard isEnabled else { return }
        Analytics.logEvent(AnalyticsEventScreenView, parameters: [
            AnalyticsParameterScreenName: name,
            AnalyticsParameterScreenClass: name
        ])
        #endif
    }

    // MARK: Paywall

    /// What the user tapped that led to the paywall (e.g. "invite_member").
    /// Set by `paywall(_:)` right before the sheet opens and read by
    /// `PaywallView` when it appears.
    private(set) static var pendingPaywallTrigger: String = "unknown"

    /// Records that a premium-locked control was tapped and returns `true`,
    /// so call sites stay one-liners: `showPaywall = Track.paywall("x")`.
    @discardableResult
    static func paywall(_ trigger: String) -> Bool {
        pendingPaywallTrigger = trigger
        event("premium_locked_tap", ["trigger": trigger])
        return true
    }

    /// Sets the trigger of a paywall the app opens on its own (e.g.
    /// "onboarding", right after creating a group), without logging
    /// `premium_locked_tap` because nothing locked was tapped.
    static func setPaywallTrigger(_ trigger: String) {
        pendingPaywallTrigger = trigger
    }

    // MARK: User identity / properties

    static func setUser(id: UUID?) {
        #if canImport(FirebaseAnalytics)
        guard isEnabled else { return }
        Analytics.setUserID(id?.uuidString)
        #endif
        #if canImport(FirebaseCrashlytics)
        guard isEnabled else { return }
        Crashlytics.crashlytics().setUserID(id?.uuidString ?? "")
        #endif
    }

    static func setProperty(_ value: String?, for name: String) {
        #if canImport(FirebaseAnalytics)
        guard isEnabled else { return }
        Analytics.setUserProperty(value.map { String($0.prefix(36)) }, forName: name)
        #endif
    }

    /// Refreshes every user property from the current session state —
    /// called at launch and whenever membership / premium state changes.
    @MainActor
    static func refreshUserProperties(memberCount: Int? = nil, role: String? = nil) {
        let session = FamilySession.shared
        let premium = PremiumManager.shared
        setUser(id: session.memberID)
        setProperty(session.hasJoinedFamily ? "yes" : "no", for: "in_family")
        setProperty(session.isFamilyPremium ? "yes" : "no", for: "family_premium")
        setProperty(premium.subscriptions.isSubscribed ? "yes" : "no", for: "is_subscriber")
        setProperty(AuthSession.shared.isSignedIn ? "yes" : "no", for: "signed_in")
        setProperty(session.disabledTabs.isEmpty ? "none" : session.disabledTabs.sorted().joined(separator: ","), for: "hidden_tabs")
        setProperty(session.startTab ?? "default", for: "start_tab")
        setProperty(session.favoriteTabs.isEmpty ? "default" : session.favoriteTabs.joined(separator: ","), for: "favorite_tabs")
        if let memberCount { setProperty(String(memberCount), for: "family_size") }
        if let role { setProperty(role, for: "family_role") }
    }

    /// StoreKit 2 transactions aren't picked up automatically by Firebase:
    /// forward each verified one so revenue shows up in the console.
    static func logTransaction(_ transaction: StoreKit.Transaction) {
        #if canImport(FirebaseAnalytics)
        guard isEnabled else { return }
        Analytics.logTransaction(transaction)
        #endif
    }
}

// MARK: - Screen tracking modifier

private struct TrackScreenModifier: ViewModifier {
    let name: String
    @State private var appearedAt: Date?

    func body(content: Content) -> some View {
        content
            .onAppear {
                appearedAt = .now
                Track.screen(name)
            }
            .onDisappear {
                guard let appearedAt else { return }
                let seconds = Int(Date.now.timeIntervalSince(appearedAt))
                Track.event("screen_exit", ["screen": name, "seconds": seconds])
                self.appearedAt = nil
            }
    }
}

extension View {
    /// Logs `screen_view` when the view appears and `screen_exit` (with
    /// time spent, in seconds) when it goes away.
    func trackScreen(_ name: String) -> some View {
        modifier(TrackScreenModifier(name: name))
    }
}
