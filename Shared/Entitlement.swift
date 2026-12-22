import Foundation

struct Entitlement: Codable, Equatable {
    static let legacyTrialDays = 30

    var firstOpen = Date()
    var proStartedAt: Date?
    var trialClaimedAt: Date?
    var purchasedPro = false
    var latestProSignedAt: Date?
    private(set) var trialDays: Int

    init(firstOpen: Date = Date(), proStartedAt: Date? = nil, trialDays: Int = 0) {
        self.firstOpen = firstOpen
        self.proStartedAt = proStartedAt
        self.trialDays = min(Self.legacyTrialDays, max(0, trialDays))
    }

    private enum CodingKeys: String, CodingKey {
        case firstOpen, proStartedAt, trialClaimedAt, purchasedPro, latestProSignedAt, trialDays
    }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        proStartedAt = try? fields.decode(Date.self, forKey: .proStartedAt)
        trialClaimedAt = try? fields.decode(Date.self, forKey: .trialClaimedAt)
        firstOpen = (try? fields.decode(Date.self, forKey: .firstOpen)) ?? proStartedAt ?? trialClaimedAt ?? Date()
        purchasedPro = (try? fields.decode(Bool.self, forKey: .purchasedPro)) ?? false
        latestProSignedAt = try? fields.decode(Date.self, forKey: .latestProSignedAt)
        let savedDays = try fields.decodeIfPresent(Int.self, forKey: .trialDays) ?? Self.legacyTrialDays
        trialDays = min(Self.legacyTrialDays, max(0, savedDays))
    }

    var trialStart: Date {
        let localStart = proStartedAt ?? firstOpen
        return min(localStart, trialClaimedAt ?? localStart)
    }

    private var trialDuration: TimeInterval { Double(trialDays) * 86_400 }
    var trialEnd: Date { trialStart.addingTimeInterval(trialDuration) }

    mutating func beginPaidPeriod(at date: Date) {
        if trialDays > 0 && proStartedAt == nil { proStartedAt = date }
    }

    mutating func recordTrial(originalPurchaseDate date: Date) {
        if trialDays == 0 { trialDays = Self.legacyTrialDays }
        trialClaimedAt = min(trialClaimedAt ?? date, date)
    }

    mutating func recordPro(revoked: Bool, signedAt: Date) {
        if let latestProSignedAt, signedAt < latestProSignedAt { return }
        latestProSignedAt = signedAt
        purchasedPro = !revoked
    }

    func hasPro(at date: Date, free: Bool = Launch.isFree) -> Bool {
        free || purchasedPro || (trialDays > 0 && date >= trialStart && date < trialEnd)
    }

    func trialDaysRemaining(at date: Date) -> Int {
        let remaining = trialEnd.timeIntervalSince(date)
        guard remaining.isFinite else { return 0 }
        return Int(ceil(max(0, min(trialDuration, remaining)) / 86_400))
    }
}

enum PremiumFeature: String, Codable, CaseIterable {
    case sounds, timers, shortcut, shareImage
}
