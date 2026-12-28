import SwiftUI
import NearMacCore

struct SettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        TabView {
            generalTab
                .tabItem { Label("일반", systemImage: "gearshape") }
            pairingTab
                .tabItem { Label("페어링", systemImage: "qrcode") }
            proximityTab
                .tabItem { Label("근접", systemImage: "dot.radiowaves.left.and.right") }
            unlockTab
                .tabItem { Label("잠금 해제", systemImage: "lock.open") }
            permissionsTab
                .tabItem { Label("권한", systemImage: "checkmark.shield") }
        }
        .frame(width: 560, height: 460)
        .padding()
        .sheet(isPresented: $model.showCalibration) {
            CalibrationSheet(model: model)
        }
        .onAppear {
            model.refreshPermissions()
        }
    }

    private var generalTab: some View {
        Form {
            LabeledContent("상태", value: model.presence.koreanLabel)
            LabeledContent("iPhone 연결", value: model.phoneConnected ? "연결됨" : "대기 중")
            Toggle("자동 잠금·해제 일시정지 (직접 다시 켤 때까지)", isOn: pausedBinding)
            if let lastError = model.lastError {
                Text(lastError)
                    .foregroundStyle(.red)
            }
        }
        .formStyle(.grouped)
    }

    private var pairingTab: some View {
        Form {
            if model.snapshot.pairing == nil {
                Text("Mac이 일회용 QR을 표시하고 iPhone이 스캔합니다. TTL은 120초입니다.")
                    .foregroundStyle(.secondary)
                if let uri = model.pairingURI {
                    QRCodeView(payload: uri)
                        .frame(maxWidth: .infinity)
                    Text("남은 시간 \(model.pairingSecondsRemaining)초")
                        .monospacedDigit()
                    Button("취소") {
                        Task { await model.cancelPairing() }
                    }
                } else {
                    Button("페어링 QR 만들기") {
                        Task { await model.startPairing() }
                    }
                    .disabled(model.snapshot.state == .pairing)
                }
            } else {
                LabeledContent("세션", value: model.snapshot.pairing?.sessionID.rawValue.uuidString ?? "")
                Button("보정 다시 하기") {
                    Task { await model.beginCalibration() }
                }
                Button("페어링 해제", role: .destructive) {
                    Task { await model.unpair() }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var proximityTab: some View {
        Form {
            Picker("거리 프리셋", selection: presetBinding) {
                Text("1 m").tag(DistancePreset.oneMeter)
                Text("3 m").tag(DistancePreset.threeMeters)
                Text("5 m").tag(DistancePreset.fiveMeters)
            }
            HStack {
                Text("RSSI 미세 조정")
                Slider(value: fineTuneBinding, in: -12...12, step: 1)
                Text("\(Int(model.snapshot.settings.fineTuneRSSI)) dB")
                    .monospacedDigit()
                    .frame(width: 52, alignment: .trailing)
            }
            if let rssi = model.snapshot.lastFilteredRSSI {
                LabeledContent("현재 필터 RSSI", value: String(format: "%.1f dBm", rssi))
            }
            Button("책상 보정 시작") {
                Task { await model.beginCalibration() }
            }
            .disabled(model.snapshot.pairing == nil)
        }
        .formStyle(.grouped)
    }

    private var unlockTab: some View {
        Form {
            Toggle("자동 잠금 해제", isOn: autoUnlockBinding)
            Picker("해제 모드", selection: unlockModeBinding) {
                Text("근처 + 입력 (기본)").tag(UnlockMode.nearAndInput)
                Text("근처에 오면 즉시 해제").tag(UnlockMode.immediateOnNear)
            }
            .disabled(!model.snapshot.settings.autoUnlockEnabled)
            SecureField("Mac 로그인 비밀번호", text: $model.passwordDraft)
            HStack {
                Button("Keychain에 저장") {
                    Task { await model.savePassword() }
                }
                .disabled(!model.snapshot.settings.autoUnlockEnabled || model.snapshot.pairing == nil)
                Button("비밀번호 삭제", role: .destructive) {
                    Task { await model.deletePassword() }
                }
            }
            Text(model.hasStoredPassword ? "로그인 Keychain에 비밀번호가 있습니다." : "저장된 비밀번호가 없습니다.")
                .foregroundStyle(.secondary)
            Text("비밀번호는 잠금 해제 직전에만 읽으며, 자동 해제를 끄거나 페어링을 해제하면 즉시 삭제됩니다.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
    }

    private var permissionsTab: some View {
        Form {
            permissionRow(
                title: "Bluetooth",
                ok: model.bluetoothPoweredOn,
                detail: model.bluetoothPoweredOn ? "켜짐" : "꺼져 있거나 권한이 없습니다."
            ) {
                MacPermissionChecker.openBluetoothSettings()
            }
            permissionRow(
                title: MacPermissionChecker.controlPermissionName(),
                ok: model.permissionStatus == .granted,
                detail: permissionDetail
            ) {
                model.requestPermissions()
                MacPermissionChecker.openControlSettings()
            }
            Text("권한이 없으면 자동 잠금 해제를 시도하지 않습니다. macOS 27.3에서는 ‘모든 앱 제어’가 필요합니다.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Button("권한 상태 새로고침") {
                model.refreshPermissions()
            }
        }
        .formStyle(.grouped)
    }

    private var permissionDetail: String {
        switch model.permissionStatus {
        case .granted: "허용됨"
        case .limited: "일부 앱만 허용됨. 자동 해제에는 모든 앱 제어가 필요합니다."
        case .denied: "허용되지 않음"
        }
    }

    private func permissionRow(title: String, ok: Bool, detail: String, action: @escaping () -> Void) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(title)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(ok ? .green : .orange)
            Button("시스템 설정 열기", action: action)
        }
    }

    private var pausedBinding: Binding<Bool> {
        Binding(
            get: { model.snapshot.settings.paused },
            set: { value in Task { await model.setPaused(value) } }
        )
    }

    private var autoUnlockBinding: Binding<Bool> {
        Binding(
            get: { model.snapshot.settings.autoUnlockEnabled },
            set: { value in
                var settings = model.snapshot.settings
                settings.autoUnlockEnabled = value
                Task { await model.applySettings(settings) }
            }
        )
    }

    private var unlockModeBinding: Binding<UnlockMode> {
        Binding(
            get: { model.snapshot.settings.unlockMode },
            set: { value in
                var settings = model.snapshot.settings
                settings.unlockMode = value
                Task { await model.applySettings(settings) }
            }
        )
    }

    private var presetBinding: Binding<DistancePreset> {
        Binding(
            get: { model.snapshot.settings.distancePreset },
            set: { value in
                var settings = model.snapshot.settings
                settings.distancePreset = value
                Task { await model.applySettings(settings) }
            }
        )
    }

    private var fineTuneBinding: Binding<Double> {
        Binding(
            get: { model.snapshot.settings.fineTuneRSSI },
            set: { value in
                var settings = model.snapshot.settings
                settings.fineTuneRSSI = value
                Task { await model.applySettings(settings) }
            }
        )
    }
}
