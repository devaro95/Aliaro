import SwiftUI
import Combine
import UIKit
import CoreImage.CIFilterBuiltins

/// Sheet that generates an invite (valid for anyone during 24 h) and shows it as a QR code so
/// another person can scan it and join the family group.
///
/// With `isOnboarding` it's the step shown right after creating a group and
/// finishing `FamilySetupView` (see `FamilyService.showsOnboardingInvite`):
/// same QR and code, with a welcome text and a "Continue" button.
struct InviteQRSheet: View {
    var isOnboarding = false

    @EnvironmentObject private var familyService: FamilyService
    @Environment(\.dismiss) private var dismiss

    @State private var qrImage: UIImage?
    @State private var inviteToken: String?
    @State private var shortCode: String?
    @State private var expiresAt: Date?
    @State private var errorMessage: String?
    @State private var isLoading = false
    @State private var now = Date()

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        trackedBody.trackScreen(isOnboarding ? "invite_qr_onboarding" : "invite_qr")
    }

    @ViewBuilder
    private var trackedBody: some View {
        NavigationStack {
            // Scrollable so the texts are never truncated on small screens or
            // with large Dynamic Type; "Continue" stays pinned at the bottom.
            ScrollView {
                VStack(spacing: 24) {
                    Text(isOnboarding ? "Invite your family" : "Invite someone")
                        .font(ALITypography.headlineMedium)
                        .foregroundStyle(ALIColors.ink)

                    Text(isOnboarding
                         ? "Your group is ready. For the others to join, they need Aliaro: send them the invite link, or have them scan this QR code or type the code below in \"Join with a code\"."
                         : "Have the other person scan this code from Aliaro to join your family group.")
                        .font(ALITypography.bodyMedium)
                        .foregroundStyle(ALIColors.mutedInk)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 12)

                    ZStack {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(ALIColors.surface)
                            .frame(width: 240, height: 240)
                            .overlay(
                                RoundedRectangle(cornerRadius: 24, style: .continuous)
                                    .stroke(ALIColors.outline, lineWidth: 1)
                            )

                        if let qrImage {
                            Image(uiImage: qrImage)
                                .interpolation(.none)
                                .resizable()
                                .frame(width: 200, height: 200)
                        } else if isLoading {
                            ProgressView()
                        }
                    }

                    if let expiresAt {
                        Text(timeRemainingLabel(until: expiresAt))
                            .font(ALITypography.labelLarge)
                            .foregroundStyle(ALIColors.mutedInk)
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(ALITypography.bodyMedium)
                            .foregroundStyle(ALIColors.error)
                    }

                    if let shortCode {
                        VStack(spacing: 8) {
                            Text("Or share this code")
                                .font(ALITypography.labelLarge)
                                .foregroundStyle(ALIColors.mutedInk)

                            Button {
                                Track.event("invite_code_copied")
                                UIPasteboard.general.string = shortCode
                            } label: {
                                HStack(spacing: 10) {
                                    Text(shortCode)
                                        .font(.system(.title2, design: .monospaced))
                                        .fontWeight(.semibold)
                                        .kerning(2)
                                    Image(systemName: "doc.on.doc")
                                        .font(.system(size: 16))
                                }
                                .foregroundStyle(ALIColors.ink)
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 54)
                                .background(ALIColors.surfaceVariant)
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            }
                        }
                    }

                    // Same token as the QR (expires with it): opens Aliaro straight
                    // into joining, or the web page with the store link if not installed.
                    if let inviteToken {
                        ShareLink(
                            item: InviteLink.url(token: inviteToken),
                            message: Text("Join my family group in Aliaro")
                        ) {
                            Label("Share invite link", systemImage: "square.and.arrow.up")
                                .font(ALITypography.titleLarge)
                                .foregroundStyle(ALIColors.familyAccent)
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 48)
                        }
                        .simultaneousGesture(TapGesture().onEnded {
                            Track.event("invite_link_shared", ["onboarding": isOnboarding])
                        })
                    }
                }
                .padding(20)
            }
            .safeAreaInset(edge: .bottom) {
                if isOnboarding {
                    // Disabled until the QR has loaded, so the user sees how to invite before leaving.
                    ALIPrimaryButton(text: "Continue", enabled: qrImage != nil, accent: ALIColors.familyAccent) { dismiss() }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .background(ALIColors.background)
                }
            }
            .background(ALIColors.background)
            .navigationBarTitleDisplayMode(.large)
            .presentationDragIndicator(.visible)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    ALISheetIconButton(systemImage: "xmark", label: "Close") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
        .task { await generateInvite() }
        .onReceive(timer) { date in
            now = date
            if let expiresAt, expiresAt <= date {
                Task { await generateInvite() }
            }
        }
    }

    private func generateInvite() async {
        isLoading = true
        errorMessage = nil
        qrImage = nil
        do {
            let invite = try await familyService.createInvite()
            inviteToken = invite.token
            shortCode = invite.shortCode
            expiresAt = invite.expiresAtDate
            qrImage = Self.renderQR(from: InviteLink.url(token: invite.token).absoluteString)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func timeRemainingLabel(until date: Date) -> String {
        // Invites last 24 h: hours + minutes is enough (rounded up so it
        // never reads "0 min" while still valid).
        let minutes = (max(0, Int(date.timeIntervalSince(now))) + 59) / 60
        let duration = minutes >= 60 ? "\(minutes / 60) h \(minutes % 60) min" : "\(minutes) min"
        return String(localized: "Valid for \(duration)")
    }

    private static func renderQR(from string: String) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let outputImage = filter.outputImage else { return nil }
        let transformed = outputImage.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cgImage = context.createCGImage(transformed, from: transformed.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
