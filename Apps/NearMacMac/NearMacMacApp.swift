import AppKit
import SwiftUI

@main
struct NearMacMacApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            MenuBarMenu(model: model)
        } label: {
            MenuBarIcon(model: model)
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView(model: model)
        }
    }
}

struct MenuBarIcon: View {
    @ObservedObject var model: AppModel

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: model.menuBarSymbol)
            Circle()
                .fill(model.statusDotColor)
                .frame(width: 6, height: 6)
        }
        .accessibilityLabel("NearMac \(model.presence.koreanLabel)")
        .task {
            await model.start()
        }
    }
}

struct MenuBarMenu: View {
    @ObservedObject var model: AppModel
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Text(model.presence.koreanLabel)
        Divider()
        Button(model.snapshot.settings.paused ? "다시 시작" : "일시정지") {
            Task { await model.setPaused(!model.snapshot.settings.paused) }
        }
        .disabled(model.snapshot.state == .unpaired || model.snapshot.state == .pairing)
        Button("지금 잠금") {
            Task { await model.lockNow() }
        }
        .disabled(model.snapshot.pairing == nil)
        Divider()
        Button("설정…") {
            openSettings()
            NSApp.activate(ignoringOtherApps: true)
        }
        Button("NearMac 종료") {
            NSApp.terminate(nil)
        }
    }
}
