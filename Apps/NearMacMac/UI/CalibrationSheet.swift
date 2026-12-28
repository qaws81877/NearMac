import SwiftUI

struct CalibrationSheet: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "laptopcomputer")
                .font(.system(size: 36))
            Text("책상 앞에 앉으세요")
                .font(.title2.weight(.semibold))
            Text("10초 동안 iPhone RSSI를 측정해 자리 기준을 잡습니다.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Text("\(model.calibrationRemaining)초")
                .font(.system(size: 42, weight: .medium, design: .rounded))
                .monospacedDigit()
            Text(model.calibrationMessage)
                .font(.callout)
                .foregroundStyle(.secondary)
            Button("나중에") {
                Task { await model.skipCalibration() }
            }
        }
        .padding(28)
        .frame(width: 360)
    }
}
