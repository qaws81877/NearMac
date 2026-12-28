import SwiftUI

struct OnboardingView: View {
    @ObservedObject var model: PhoneAppModel

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer()
                Image(systemName: "laptopcomputer")
                    .font(.system(size: 56))
                    .accessibilityHidden(true)
                Text("NearMac")
                    .font(.largeTitle.weight(.semibold))
                Text("Mac 메뉴바 앱에서 QR 코드를 만든 뒤 스캔하면 1:1로 페어링됩니다. 멀어지면 Mac이 잠기고, 돌아오면 Mac 정책에 따라 해제됩니다.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 28)
                if let lastError = model.lastError {
                    Text(lastError)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                Spacer()
                Button {
                    model.showScanner = true
                } label: {
                    Text("Mac QR 코드 스캔")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 52)
                }
                .buttonStyle(.borderedProminent)
                .padding(.horizontal, 24)
                .padding(.bottom, 28)
                .accessibilityHint("카메라로 Mac의 페어링 QR 코드를 스캔합니다.")
            }
            .navigationTitle("시작")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
