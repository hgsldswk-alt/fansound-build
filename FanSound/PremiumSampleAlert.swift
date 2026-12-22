import SwiftUI
import UIKit

@MainActor
struct PremiumSampleAlert: UIViewRepresentable {
    @ObservedObject var model: FanModel

    func makeUIView(context: Context) -> Anchor {
        let view = Anchor()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: Anchor, context: Context) {
        view.update(model: model)
    }

    final class Anchor: UIView {
        private struct Presentation {
            let id: UUID
            let alert: UIAlertController
            var confirmed: Bool?
        }

        private weak var model: FanModel?
        private var presentation: Presentation?
        private var updateTask: Task<Void, Never>?

        private var activeRequestID: UUID? {
            window == nil ? nil : model?.premiumSampleID
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            scheduleUpdate()
        }

        func update(model: FanModel) {
            self.model = model
            scheduleUpdate()
        }

        private func scheduleUpdate() {
            guard updateTask == nil,
                  presentation?.id != activeRequestID || presentation?.confirmed != nil else { return }
            updateTask = Task { [weak self] in
                while self?.updatePresentation() == true {
                    try? await Task.sleep(for: .milliseconds(25))
                }
                self?.updateTask = nil
            }
        }

        private func updatePresentation() -> Bool {
            let requestID = activeRequestID
            if let current = presentation {
                let alert = current.alert
                if current.id == requestID {
                    guard let confirmed = current.confirmed else { return false }
                    if alert.presentingViewController != nil || alert.viewIfLoaded?.window != nil { return true }
                    presentation = nil
                    if confirmed { model?.confirmPremiumSample() } else { model?.cancelPremiumSample() }
                    return false
                }
                if alert.isBeingPresented || alert.isBeingDismissed { return true }
                if alert.presentingViewController != nil {
                    alert.dismiss(animated: true)
                    return true
                }
                presentation = nil
            }

            guard let requestID, var presenter = window?.rootViewController else { return false }
            while let presented = presenter.presentedViewController { presenter = presented }
            guard presenter.viewIfLoaded?.window != nil, presenter.transitionCoordinator == nil,
                  !presenter.isBeingPresented, !presenter.isBeingDismissed,
                  !(presenter is UIAlertController) else { return true }

            let alert = UIAlertController(title: L.t("premium.sample.title"), message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: L.t("premium.sample.continue"), style: .default) { [weak self] _ in
                self?.answer(true, for: requestID)
            })
            alert.addAction(UIAlertAction(title: L.t("premium.sample.cancel"), style: .cancel) { [weak self] _ in
                self?.answer(false, for: requestID)
            })
            presentation = Presentation(id: requestID, alert: alert)
            presenter.present(alert, animated: true)
            return false
        }

        private func answer(_ confirmed: Bool, for id: UUID) {
            guard presentation?.id == id else { return }
            presentation?.confirmed = confirmed
            scheduleUpdate()
        }
    }
}
