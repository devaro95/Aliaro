import Foundation
import SwiftData

/// A gift a family member would like (for Christmas, Three Kings, their
/// birthday…). Everyone has their own list: only the owner adds, edits or
/// deletes their gifts; the rest of the group sees them and can reserve one.
@Model
final class Gift {
    var id: UUID
    /// Family member whose wish list this is (always the one who created it).
    var ownerID: UUID
    var name: String
    var details: String
    var url: String
    /// Optional estimated price, in the group's currency (`FamilyCurrency.current`).
    var estimatedPrice: Double?
    var position: Int
    var createdAt: Date
    var updatedAt: Date
    var createdByName: String?

    static let maxNameLength = 80
    static let maxDetailsLength = 500
    static let maxURLLength = 500
    /// Gifts per person without Premium (`PremiumFeature.unlimitedGifts`).
    static let freeLimitPerPerson = 5

    /// The link as a URL that can be opened (adds https:// when it's missing).
    var link: URL? {
        let raw = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        let withScheme = raw.contains("://") ? raw : "https://\(raw)"
        guard let link = URL(string: withScheme), link.host != nil else { return nil }
        return link
    }

    init(
        id: UUID = UUID(),
        ownerID: UUID,
        name: String,
        details: String = "",
        url: String = "",
        estimatedPrice: Double? = nil,
        position: Int = 0,
        createdAt: Date = .now,
        updatedAt: Date = .now,
        createdByName: String? = nil
    ) {
        self.id = id
        self.ownerID = ownerID
        self.name = name
        self.details = details
        self.url = url
        self.estimatedPrice = estimatedPrice
        self.position = position
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.createdByName = createdByName
    }
}

/// "I'll give it": someone has reserved a gift from another member's list.
/// The gift's owner never receives these rows (RLS in `gift_reservations`),
/// so the surprise isn't spoiled. One per gift.
@Model
final class GiftReservation {
    var id: UUID
    var giftID: UUID
    var reservedByID: UUID
    var reservedByName: String?
    var createdAt: Date

    init(id: UUID = UUID(), giftID: UUID, reservedByID: UUID, reservedByName: String? = nil, createdAt: Date = .now) {
        self.id = id
        self.giftID = giftID
        self.reservedByID = reservedByID
        self.reservedByName = reservedByName
        self.createdAt = createdAt
    }
}
