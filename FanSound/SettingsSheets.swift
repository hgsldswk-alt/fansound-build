import StoreKit
import SwiftUI

@MainActor
struct SettingsSheet: View {
    @ObservedObject var model: FanModel
    @Environment(\.requestReview) private var requestReview
    @State private var outgoing: ShareItems? = nil
    @State private var shareRequested = false
    @State private var restoring = false
    @State private var restoreMessage: String? = nil

    var body: some View {
        SheetScaffold(title: L.t("settings.title"), close: { model.sheet = nil }) {
            if !Launch.isFree {
                if !model.state.entitlement.purchasedPro { upgradeCard }
                Text(model.purchaseStatus)
                    .font(.footnote)
                    .foregroundStyle(Design.muted)
                    .accessibilityIdentifier("settings.entitlement")
            }
            row("import.title", id: "settings.import") { model.sheet = .importCode }
            row("settings.recommend", id: "settings.recommend") {
                if Launch.isUITesting {
                    shareRequested = !Launch.downloadURL.absoluteString.isEmpty
                } else {
                    outgoing = ShareItems(values: [Launch.downloadURL])
                }
            }
            row("settings.review", id: "settings.review") { requestReview() }
                .disabled(model.session != nil || model.result == .failed)
            row("privacy.title", id: "settings.privacy") { model.sheet = .privacy }
            if !Launch.isFree {
                Divider().overlay(Design.line)
                row("paywall.restore", id: "settings.restore") {
                    restoring = true
                    Task {
                        await model.purchases.restore()
                        restoreMessage = model.purchases.message
                        restoring = false
                    }
                }
                .disabled(restoring || Launch.isUITesting)
            }
            if let restoreMessage { Text(restoreMessage).font(.footnote).foregroundStyle(Design.muted) }
            if shareRequested {
                Text(L.t("share.prepared")).font(.footnote).accessibilityIdentifier("share.requested")
            }
        }
        .sheet(item: $outgoing) { items in SystemShareView(items: items) { outgoing = nil } }
    }

    private var upgradeCard: some View {
        Button(action: model.openPaywall) {
            HStack(spacing: 12) {
                PremiumIcon(symbol: "fan.fill", tint: Design.accent)
                VStack(alignment: .leading, spacing: 4) {
                    Text(L.t("paywall.title")).font(.headline)
                    Text(L.t("paywall.lifetime")).font(.footnote).foregroundStyle(Design.muted)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).accessibilityHidden(true)
            }
            .padding(14)
            .background(Design.upgradeGradient, in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("settings.paywall")
    }

    private func row(_ key: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(L.t(key))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Design.muted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(Design.raised, in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

@MainActor
struct MoreTimersSheet: View {
    @ObservedObject var model: FanModel

    var body: some View {
        SheetScaffold(title: L.t("timer.moreTitle"), close: { model.sheet = nil }) {
            ForEach(FanTimer.advanced, id: \.self) { timer in
                let selected = model.shownPreset.timer == timer
                let locked = !model.hasPro && !selected
                Button {
                    model.selectTimer(timer)
                } label: {
                    HStack {
                        Text(timer.name)
                        if locked { Image(systemName: "lock").font(.caption).accessibilityHidden(true) }
                    }
                }
                .buttonStyle(FanButtonStyle(highlighted: selected, compact: true))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityHint(Text(locked ? L.t("paywall.title") : ""))
                .accessibilityIdentifier("timer.\(timer.rawValue)")
            }
        }
    }
}

@MainActor
struct ImportSheet: View {
    @ObservedObject var model: FanModel
    @State private var entry = ""
    @State private var error: String? = nil

    var body: some View {
        SheetScaffold(title: L.t("import.title"), close: { model.sheet = .settings }) {
            Text(L.t("import.help")).font(.subheadline).foregroundStyle(Design.muted)
            PasteButton(payloadType: String.self) { values in
                if let first = values.first { apply(first) }
            }
            .accessibilityIdentifier("import.paste")
            TextField(L.t("import.placeholder"), text: $entry, axis: .vertical)
                .lineLimit(1...3)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.callout.monospaced())
                .padding(12)
                .frame(minHeight: 44)
                .background(Design.ink, in: RoundedRectangle(cornerRadius: 10))
                .accessibilityIdentifier("import.field")
                .onChange(of: entry) { _, _ in error = nil }
            Button(L.t("import.apply")) { apply(entry) }
                .buttonStyle(FanButtonStyle())
                .disabled(entry.isEmpty)
                .accessibilityIdentifier("import.apply")
            if let error {
                Text(error).font(.footnote).foregroundStyle(Design.accent).accessibilityIdentifier("import.error")
            }
        }
        .onAppear {
            if Launch.isUITesting { entry = ProcessInfo.processInfo.environment["FAN_TEST_PRESET_CODE"] ?? "" }
        }
    }

    private func apply(_ text: String) {
        if !model.importCode(text) { error = L.t("import.invalid") }
    }
}

@MainActor
struct PaywallSheet: View {
    @ObservedObject var model: FanModel
    @ObservedObject var purchases: Purchases
    var firstLaunch = false
    @Environment(\.dynamicTypeSize) private var typeSize

    private let mint = Color(red: 0.56, green: 0.88, blue: 0.78)
    private let gold = Color(red: 1, green: 0.78, blue: 0.49)
    private let sky = Color(red: 0.53, green: 0.83, blue: 0.99)

    var body: some View {
        SheetScaffold(title: L.t("paywall.title"), titleID: "paywall.title",
                      prominentCloseTitle: firstLaunch ? launchCloseTitle : nil,
                      close: firstLaunch ? model.closeLaunchPaywall : model.closePaywall) {
            hero
            VStack(spacing: 12) {
                feature("fan.fill", tint: Design.accent, title: L.t("premium.sounds"), detail: L.t("premium.sounds.detail"))
                feature("timer", tint: mint, title: L.t("premium.timers"), detail: L.t("premium.timers.detail"))
                feature("bolt.fill", tint: gold, title: L.t("premium.shortcut"), detail: L.t("premium.shortcut.detail"))
                feature("photo.on.rectangle", tint: sky, title: L.t("premium.export"), detail: L.t("premium.export.detail"))
            }
            comparison.padding(.top, 8)
            if typeSize.isAccessibilitySize { footer }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !typeSize.isAccessibilitySize { footer }
        }
        .task {
            if !model.state.entitlement.purchasedPro { await purchases.load() }
        }
    }

    private var launchCloseTitle: String {
        model.state.entitlement.purchasedPro ? L.t("common.done") : L.t("paywall.continueFree")
    }

    private var hero: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
                                                 : AnyLayout(HStackLayout(spacing: 16))
        return layout {
            ZStack {
                Circle().strokeBorder(Design.accent.opacity(0.25), lineWidth: 1)
                Circle().fill(Design.accent.opacity(0.12)).padding(7)
                Image(systemName: "fan.fill")
                    .font(.system(size: 43, weight: .medium))
                    .foregroundStyle(Design.accent)
            }
            .frame(width: 78, height: 78)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(L.t("paywall.hero")).font(.title2.bold())
                Text(model.purchaseStatus)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Design.accent)
                    .accessibilityIdentifier("paywall.entitlement")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Design.upgradeGradient, in: RoundedRectangle(cornerRadius: 20))
    }

    private func feature(_ symbol: String, tint: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            PremiumIcon(symbol: symbol, tint: tint)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.footnote).foregroundStyle(Design.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(Design.raised, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }

    private var comparison: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                                                 : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        return layout {
            plan(title: L.t("paywall.free"), color: Design.text, entries: [
                L.t("sound.low"), L.t("premium.basicTimers"), L.t("premium.backgroundPlayback")
            ])
            plan(title: L.t("paywall.premium"), color: Design.accent, entries: [
                L.t("premium.allSounds"), L.t("premium.allTimers"), L.t("premium.shortcutsAndCards")
            ])
        }
        .padding(6)
        .background(Design.ink, in: RoundedRectangle(cornerRadius: 18))
    }

    private func plan(title: String, color: Color, entries: [String]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.subheadline.bold()).foregroundStyle(color).accessibilityAddTraits(.isHeader)
            ForEach(entries, id: \.self) { entry in
                Text(entry).font(.footnote).foregroundStyle(Design.muted)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }

    private var footer: some View {
        VStack(spacing: 4) {
            if let message = purchases.message {
                Text(message).font(.footnote).foregroundStyle(Design.muted)
            }
            if purchases.busy { ProgressView().accessibilityIdentifier("paywall.loading") }
            if !model.state.entitlement.purchasedPro {
                Button {
                    Task { await purchases.purchasePro() }
                } label: {
                    Label(buyTitle, systemImage: "lock.open.fill")
                }
                .buttonStyle(FanButtonStyle())
                .disabled(purchases.busy || (purchases.proProduct == nil && !Launch.isUITesting))
                .accessibilityIdentifier("paywall.buy")
                if purchases.proProduct == nil && !Launch.isUITesting && !purchases.busy {
                    Button(L.t("purchase.reload")) { Task { await purchases.load() } }
                        .buttonStyle(QuietButtonStyle(fullWidth: true))
                        .accessibilityIdentifier("paywall.reload")
                }
            }
            Text(L.t("paywall.terms")).font(.footnote).foregroundStyle(Design.muted)
            Button(L.t("paywall.restore")) { Task { await purchases.restore() } }
                .buttonStyle(QuietButtonStyle(fullWidth: true))
                .disabled(purchases.busy)
                .accessibilityIdentifier("paywall.restore")
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 22)
        .padding(.top, 10)
        .frame(maxWidth: 540)
        .frame(maxWidth: .infinity)
        .background(Design.panel)
        .overlay(alignment: .top) { Divider().overlay(Design.line) }
    }

    private var buyTitle: String {
        if let product = purchases.proProduct { return L.f("paywall.buyPrice", product.displayPrice) }
        if Launch.isUITesting { return L.f("paywall.buyPrice", L.t("paywall.testPrice")) }
        return L.t("paywall.buy")
    }
}

struct PrivacySheet: View {
    let close: () -> Void

    var body: some View {
        SheetScaffold(title: L.t("privacy.title"), close: close) {
            Text(L.t("privacy.local")).foregroundStyle(Design.muted)
            Text(L.t("privacy.apple")).foregroundStyle(Design.muted)
            Text(L.t("privacy.sharing")).foregroundStyle(Design.muted)
        }
    }
}
