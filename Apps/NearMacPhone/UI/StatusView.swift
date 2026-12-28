import SwiftUI

struct StatusView: View {
    @ObservedObject var model: PhoneAppModel

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                VStack(spacing: 8) {
                    Text(model.connectionLabel)
                        .font(.title2.weight(.semibold))
                    Text(model.bandLabel)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                    if model.showRSSI, let rssi = model.lastRSSI {
                        Text(String(format: "RSSI %.1f dBm", rssi))
                            .font(.body.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    if let lastNear = model.lastNearAt {
                        Text("마지막 근접 \(lastNear.formatted(date: .omitted, time: .shortened))")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 24)
                .accessibilityElement(children: .combine)

                Text("앱을 강제 종료하면 백그라운드 연결이 끊겨 자동 잠금이 약해질 수 있습니다.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)

                if let lastError = model.lastError {
                    Text(lastError)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }

                Spacer()

                Button {
                    Task { await model.lockMacNow() }
                } label: {
                    Text(model.lockInFlight ? "잠그는 중…" : "Mac 지금 잠그기")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 56)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!model.connected || model.lockInFlight)
                .padding(.horizontal, 24)
                .padding(.bottom, 28)
                .accessibilityHint("페어링된 Mac에 원격 잠금을 요청합니다. 해제는 Mac 정책을 따릅니다.")
            }
            .navigationTitle("NearMac")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("설정") {
                        model.showSettings = true
                    }
                    .frame(minWidth: 44, minHeight: 44)
                }
            }
        }
    }
}
