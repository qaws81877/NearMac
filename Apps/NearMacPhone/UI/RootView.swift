import SwiftUI

struct RootView: View {
    @ObservedObject var model: PhoneAppModel

    var body: some View {
        Group {
            if model.isPaired {
                StatusView(model: model)
            } else {
                OnboardingView(model: model)
            }
        }
        .sheet(isPresented: $model.showScanner) {
            QRScannerView(
                onCode: { code in
                    Task { await model.handleScannedCode(code) }
                },
                onCancel: {
                    model.showScanner = false
                }
            )
            .ignoresSafeArea()
        }
        .sheet(isPresented: $model.showSettings) {
            PhoneSettingsView(model: model)
        }
    }
}
