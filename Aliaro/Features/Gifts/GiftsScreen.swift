import SwiftUI
import SwiftData

/// Gifts feature: everyone's wish list (Christmas, Three Kings, birthdays…).
/// A row of people on top picks whose list is shown. Your own list can be
/// edited; on someone else's you can open the link and reserve a gift
/// ("I'll give it"). The owner never sees reservations (RLS), so the
/// surprise holds. Free groups get `Gift.freeLimitPerPerson` gifts per
/// person (`PremiumFeature.unlimitedGifts`). See docs/claude/aliaro-regalos.md.
struct GiftsScreen: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var dataSync: AppDataSyncCoordinator
    @EnvironmentObject private var familySession: FamilySession
    @EnvironmentObject private var premium: PremiumManager

    @Query(sort: [SortDescriptor(\Gift.position), SortDescriptor(\Gift.createdAt)])
    private var gifts: [Gift]
    @Query(sort: \FamilyMember.createdAt) private var members: [FamilyMember]
    @Query private var reservations: [GiftReservation]

    /// Whose list is shown; nil = mine.
    @State private var selectedMemberID: UUID?
    @State private var showAdd = false
    @State private var giftToEdit: Gift?
    @State private var showPaywall = false
    @State private var reservationTakenAlert = false

    private var myID: UUID? { familySession.memberID }
    private var shownMemberID: UUID? { selectedMemberID ?? myID }
    private var isMyList: Bool { shownMemberID != nil && shownMemberID == myID }
    private var shownMember: FamilyMember? { members.first { $0.id == shownMemberID } }

    /// Me first, then everyone else in the order they joined.
    private var orderedMembers: [FamilyMember] {
        members.filter { $0.id == myID } + members.filter { $0.id != myID }
    }

    private var myGifts: [Gift] { gifts.filter { $0.ownerID == myID } }
    private var shownGifts: [Gift] { gifts.filter { $0.ownerID == shownMemberID } }
    private var isNewGiftLocked: Bool {
        myGifts.count >= Gift.freeLimitPerPerson && premium.isLocked(.unlimitedGifts)
    }

    var body: some View {
        trackedBody.trackScreen("gifts")
    }

    @ViewBuilder
    private var trackedBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            ALITopBar(title: "Gifts", accent: ALIColors.giftsAccent) {
                if myID != nil {
                    ALIFloatingButton(accent: ALIColors.giftsAccent) { addTapped(source: "top_bar") }
                        .scaleEffect(0.72)
                        .frame(width: 44, height: 44)
                        .aliPremiumLockOverlay(isNewGiftLocked)
                }
            }
            .padding(.horizontal, 20)

            if orderedMembers.count > 1 { memberPicker }

            ScrollView {
                VStack(spacing: 10) {
                    if isMyList {
                        Text("Your family sees this list. You won't see who's giving you what.")
                            .font(ALITypography.labelLarge)
                            .foregroundStyle(ALIColors.mutedInk)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ForEach(shownGifts) { gift in
                        GiftCard(
                            gift: gift,
                            isMine: isMyList,
                            reservation: reservations.first { $0.giftID == gift.id },
                            myID: myID,
                            onEdit: { giftToEdit = gift },
                            onReserve: { reserve(gift) },
                            onUnreserve: { unreserve($0) }
                        )
                    }
                    if shownGifts.isEmpty { emptyState }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 100) // clears the floating bottom bar
            }
        }
        .background(ALIColors.background)
        .sheet(isPresented: $showAdd) {
            GiftEditorSheet(giftToEdit: nil)
        }
        .sheet(item: $giftToEdit) { gift in
            GiftEditorSheet(giftToEdit: gift)
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView()
        }
        .alert("Someone got there first", isPresented: $reservationTakenAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Another member has already reserved this gift.")
        }
    }

    // MARK: People

    private var memberPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(orderedMembers) { member in
                    memberChip(member)
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func memberChip(_ member: FamilyMember) -> some View {
        let isSelected = member.id == shownMemberID
        let count = gifts.filter { $0.ownerID == member.id }.count
        return Button {
            guard !isSelected else { return }
            selectedMemberID = member.id
            Track.event("gift_list_open", ["own": member.id == myID, "gifts": count])
        } label: {
            HStack(spacing: 6) {
                ALIIconView(icon: member.emoji, size: 16, fallback: ALIIcon.user)
                Group {
                    if member.id == myID {
                        Text("Me")
                    } else {
                        Text(verbatim: member.name)
                    }
                }
                .lineLimit(1)
                if count > 0 {
                    Text(verbatim: "\(count)")
                        .font(ALITypography.labelLarge)
                        .foregroundStyle(ALIColors.mutedInk)
                }
            }
            .font(ALITypography.bodyMedium)
            .foregroundStyle(ALIColors.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 40)
            .background(isSelected ? ALIColors.giftsAccent.opacity(0.35) : ALIColors.surfaceVariant)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(isSelected ? ALIColors.giftsAccent : .clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }

    // MARK: Empty

    @ViewBuilder
    private var emptyState: some View {
        if isMyList {
            Button { addTapped(source: "empty") } label: {
                HStack(spacing: 12) {
                    GiftIcon()
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Add a gift you'd like")
                            .font(ALITypography.titleLarge)
                            .foregroundStyle(ALIColors.ink)
                        Text("Your family will know what to give you for Christmas, Three Kings or your birthday.")
                            .font(ALITypography.labelLarge)
                            .foregroundStyle(ALIColors.mutedInk)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(ALIColors.mutedInk)
                }
                .padding(14)
                .background(ALIColors.surface)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(ALIColors.outline, style: StrokeStyle(lineWidth: 1, dash: [5]))
                )
            }
            .buttonStyle(.plain)
        } else {
            VStack(spacing: 10) {
                ALIIconView(icon: ALIIcon.gift, size: 42, color: ALIColors.mutedInk)
                    .padding(.bottom, 4)
                Text("No gifts yet")
                    .font(ALITypography.titleLarge)
                    .foregroundStyle(ALIColors.ink)
                Text("\(shownMember?.name ?? "") hasn't added any gifts to their list yet.")
                    .font(ALITypography.bodyMedium)
                    .foregroundStyle(ALIColors.mutedInk)
                    .multilineTextAlignment(.center)
            }
            .padding(.vertical, 48)
            .padding(.horizontal, 32)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: Actions

    private func addTapped(source: String) {
        if isNewGiftLocked {
            showPaywall = Track.paywall("new_gift")
            return
        }
        Track.event("gift_add_tap", ["source": source, "gifts": myGifts.count])
        selectedMemberID = nil // adding always goes to my own list
        showAdd = true
    }

    private func reserve(_ gift: Gift) {
        guard let familyID = familySession.familyID, let myID, gift.ownerID != myID,
              !reservations.contains(where: { $0.giftID == gift.id }) else { return }
        let reservation = GiftReservation(
            giftID: gift.id, reservedByID: myID, reservedByName: modelContext.familyMemberName(id: myID)
        )
        modelContext.insert(reservation)
        try? modelContext.save()
        let reservationID = reservation.id
        dataSync.pushGiftReservation(reservation, familyID: familyID) {
            // Someone else reserved it first: undo ours (theirs arrives via real time).
            let descriptor = FetchDescriptor<GiftReservation>(predicate: #Predicate { $0.id == reservationID })
            if let mine = try? modelContext.fetch(descriptor).first {
                modelContext.delete(mine)
                try? modelContext.save()
            }
            reservationTakenAlert = true
        }
        Track.event("gift_reserved", ["has_price": gift.estimatedPrice != nil])
    }

    private func unreserve(_ reservation: GiftReservation) {
        guard reservation.reservedByID == myID else { return }
        let id = reservation.id
        modelContext.delete(reservation)
        try? modelContext.save()
        dataSync.deleteGiftReservation(id: id)
        Track.event("gift_unreserved")
    }
}

/// Round gift badge.
private struct GiftIcon: View {
    var body: some View {
        Image(systemName: "gift.fill")
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(ALIColors.onAccent)
            .frame(width: 42, height: 42)
            .background(ALIColors.giftsAccent)
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}

/// One gift: name, price, description, link and, on someone else's list,
/// who's giving it (or the button to reserve it).
private struct GiftCard: View {
    @Environment(\.openURL) private var openURL

    let gift: Gift
    let isMine: Bool
    /// Never present on my own gifts (the server doesn't send them to me).
    let reservation: GiftReservation?
    let myID: UUID?
    let onEdit: () -> Void
    let onReserve: () -> Void
    let onUnreserve: (GiftReservation) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                GiftIcon()
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: gift.name)
                        .font(ALITypography.titleLarge)
                        .foregroundStyle(ALIColors.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if let price = gift.estimatedPrice {
                        Text("About \(price.formattedAmount())")
                            .font(ALITypography.labelLarge)
                            .foregroundStyle(ALIColors.mutedInk)
                    }
                }
                Spacer(minLength: 0)
                if isMine {
                    Button(action: onEdit) {
                        Image(systemName: "pencil")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(ALIColors.mutedInk)
                            .frame(width: 32, height: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Edit"))
                }
            }

            if !gift.details.isEmpty {
                Text(verbatim: gift.details)
                    .font(ALITypography.bodyMedium)
                    .foregroundStyle(ALIColors.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let link = gift.link {
                Button {
                    Track.event("gift_link_open", ["own": isMine])
                    openURL(link)
                } label: {
                    Label {
                        Text(verbatim: link.host ?? link.absoluteString)
                            .lineLimit(1)
                    } icon: {
                        Image(systemName: "link")
                    }
                    .font(ALITypography.labelLarge.weight(.semibold))
                    .foregroundStyle(ALIColors.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(ALIColors.surfaceVariant)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            if !isMine { reservationRow }
        }
        .padding(14)
        .background(ALIColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(ALIColors.outline, lineWidth: 1)
        )
        .opacity(reservation != nil && reservation?.reservedByID != myID ? 0.7 : 1)
    }

    @ViewBuilder
    private var reservationRow: some View {
        if let reservation {
            if reservation.reservedByID == myID {
                HStack(spacing: 8) {
                    Label("You're giving it", systemImage: "checkmark.circle.fill")
                        .font(ALITypography.labelLarge.weight(.semibold))
                        .foregroundStyle(ALIColors.ink)
                    Spacer(minLength: 4)
                    Button("Undo") { onUnreserve(reservation) }
                        .font(ALITypography.labelLarge)
                        .foregroundStyle(ALIColors.mutedInk)
                }
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(ALIColors.giftsAccent.opacity(0.35))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                Label("\(reservation.reservedByName ?? String(localized: "Someone")) is giving it", systemImage: "lock.fill")
                    .font(ALITypography.labelLarge)
                    .foregroundStyle(ALIColors.mutedInk)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            Button(action: onReserve) {
                Label("I'll give it", systemImage: "gift")
                    .font(ALITypography.labelLarge.weight(.semibold))
                    .foregroundStyle(ALIColors.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(ALIColors.giftsAccent.opacity(0.35))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }
}

/// Add or edit one of my gifts: name, description, link and estimated price (optional).
struct GiftEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var dataSync: AppDataSyncCoordinator
    @EnvironmentObject private var familySession: FamilySession
    @Query private var gifts: [Gift]

    let giftToEdit: Gift?

    @State private var name = ""
    @State private var details = ""
    @State private var url = ""
    @State private var priceText = ""
    @State private var showDelete = false

    private var currency: String { FamilyCurrency.current }
    private var parsedPrice: Double? {
        let clean = priceText.trimmed.replacingOccurrences(of: ",", with: ".")
        guard !clean.isEmpty, let value = Double(clean), value >= 0, value < 100_000_000 else { return nil }
        return value
    }
    private var priceIsValid: Bool { priceText.trimmed.isEmpty || parsedPrice != nil }
    private var canSave: Bool { !name.trimmed.isEmpty && priceIsValid }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    ALITextField(placeholder: "What would you like?", text: $name)
                        .onChange(of: name) { _, new in if new.count > Gift.maxNameLength { name = String(new.prefix(Gift.maxNameLength)) } }

                    TextField("Description (size, colour, model…)", text: $details, axis: .vertical)
                        .lineLimit(3...6)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .frame(minHeight: 52)
                        .foregroundStyle(ALIColors.ink)
                        .background(ALIColors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(ALIColors.outline, lineWidth: 1)
                        )
                        .onChange(of: details) { _, new in if new.count > Gift.maxDetailsLength { details = String(new.prefix(Gift.maxDetailsLength)) } }

                    ALITextField(placeholder: "Link (optional)", text: $url)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: url) { _, new in if new.count > Gift.maxURLLength { url = String(new.prefix(Gift.maxURLLength)) } }

                    HStack(spacing: 10) {
                        ALITextField(placeholder: "Estimated price (optional)", text: $priceText)
                            .keyboardType(.decimalPad)
                        Text(verbatim: FamilyCurrency.symbol(currency))
                            .font(ALITypography.titleLarge)
                            .foregroundStyle(ALIColors.mutedInk)
                    }
                    if !priceIsValid {
                        Text("Write the price as a number.")
                            .font(ALITypography.labelLarge)
                            .foregroundStyle(ALIColors.error)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    ALIPrimaryButton(text: "Save", enabled: canSave, accent: ALIColors.giftsAccent) { save() }

                    if giftToEdit != nil {
                        ALITextButton(text: "Delete gift", color: ALIColors.error) { showDelete = true }
                    }
                }
                .padding(20)
            }
            .background(ALIColors.background)
            .navigationTitle(giftToEdit == nil ? "Add gift" : "Edit gift")
            .navigationBarTitleDisplayMode(.large)
            .presentationDragIndicator(.visible)
            .onAppear {
                guard let gift = giftToEdit else { return }
                name = gift.name
                details = gift.details
                url = gift.url
                if let price = gift.estimatedPrice {
                    let digits = FamilyCurrency.fractionDigits(currency)
                    priceText = price.formatted(.number.precision(.fractionLength(0...digits)).grouping(.never))
                }
            }
            .aliDeleteConfirmDialog(isPresented: $showDelete, itemName: giftToEdit?.name ?? "") {
                delete()
            }
        }
        .presentationDetents([.large])
        .trackScreen("gift_editor")
    }

    private func save() {
        guard canSave, let familyID = familySession.familyID, let myID = familySession.memberID else { return }
        let gift: Gift
        if let existing = giftToEdit {
            existing.name = name.trimmed
            existing.details = details.trimmed
            existing.url = url.trimmed
            existing.estimatedPrice = parsedPrice
            existing.updatedAt = .now
            gift = existing
        } else {
            let mine = gifts.filter { $0.ownerID == myID }
            gift = Gift(
                ownerID: myID, name: name.trimmed, details: details.trimmed, url: url.trimmed,
                estimatedPrice: parsedPrice, position: (mine.map(\.position).max() ?? -1) + 1,
                createdByName: modelContext.familyMemberName(id: myID)
            )
            modelContext.insert(gift)
        }
        try? modelContext.save()
        dataSync.pushGift(gift, familyID: familyID)
        Track.event(giftToEdit == nil ? "gift_new" : "gift_edited", [
            "has_description": !gift.details.isEmpty, "has_link": !gift.url.isEmpty, "has_price": gift.estimatedPrice != nil,
        ])
        dismiss()
    }

    private func delete() {
        guard let gift = giftToEdit else { return }
        let id = gift.id
        modelContext.delete(gift)
        try? modelContext.save()
        dataSync.deleteGift(id: id)
        Track.event("gift_deleted")
        dismiss()
    }
}
