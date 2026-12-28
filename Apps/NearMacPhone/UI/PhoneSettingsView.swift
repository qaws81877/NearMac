import SwiftUI

struct PhoneSettingsView: View {
    @ObservedObject var model: PhoneAppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("표시") {
                    Toggle("RSSI 표시", isOn: Binding(
                        get: { model.showRSSI },
                        set: { model.setShowRSSI($0) }
                    ))
                }
                Section("연결") {
                    LabeledContent("Bluetooth", value: model.bluetoothPoweredOn ? "켜짐" : "꺼짐")
                    LabeledContent("Mac", value: model.connected ? "연결됨" : "대기 중")
                }
                Section {
                    Button("페어링 해제", role: .destructive) {
                        Task { await model.unpair() }
                    }
                } footer: {
                    Text("해제하면 iPhone Keychain의 페어링 시크릿이 삭제됩니다. Mac에서도 페어링을 해제하세요.")
                }
            }
            .navigationTitle("설정")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료") { dismiss() }
                }
            }
        }
    }
}
