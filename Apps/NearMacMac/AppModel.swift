import AppKit
import Combine
import Foundation
import NearMacCore
import SwiftUI

@MainActor
final class AppModel: ObservableObject {
    @Published var snapshot = SessionSnapshot(
        state: .unpaired,
        band: .unknown,
        pairing: nil,
        settings: SessionSettings(),
        lastFilteredRSSI: nil,
        passwordLoadCountHint: 0
    )
    @Published var presence: MenuBarPresence = .unpaired
    @Published var pairingURI: String?
    @Published var pairingSecondsRemaining: Int = 0
    @Published var showCalibration = false
    @Published var calibrationRemaining: Int = 10
    @Published var calibrationMessage = "책상 앞에 앉으세요"
    @Published var bluetoothPoweredOn = false
    @Published var phoneConnected = false
    @Published var permissionStatus: ControlPermissionStatus = .denied
    @Published var lastError: String?
    @Published var passwordDraft = ""
    @Published var hasStoredPassword = false
    @Published var screenLocked = false

    let controller: SessionController
    private let keychain: MacKeychainStore
    private let screen: MacScreenController
    private let ble = MacBLEPeripheral()
    private let inputMonitor = MacInputMonitor()
    private let sleepMonitor = MacSleepWakeMonitor()
    private var tickTask: Task<Void, Never>?
    private var pairingTimer: Timer?
    private var calibrationTimer: Timer?
    private var lastSentChallengeNonce: [UInt8]?
    private var macDeviceID = MacDefaults.macDeviceID
    private var didStart = false

    init() {
        let keychain = MacKeychainStore()
        let screen = MacScreenController()
        self.keychain = keychain
        self.screen = screen
        self.controller = SessionController(
            clock: SystemClock(),
            random: SystemRandomBytes(),
            keychain: keychain,
            screen: screen,
            settings: MacDefaults.loadSettings()
        )
        ble.delegate = self
        inputMonitor.onInput = { [weak self] in
            Task { await self?.handleUserInput() }
        }
        sleepMonitor.onSleep = { [weak self] in
            Task { await self?.handleSleep() }
        }
        sleepMonitor.onWake = { [weak self] in
            Task { await self?.handleWake() }
        }
        sleepMonitor.onScreenLocked = { [weak self] in
            Task { await self?.handleExternalLock() }
        }
        sleepMonitor.onScreenUnlocked = { [weak self] in
            Task { await self?.refresh() }
        }
    }

    func start() async {
        guard !didStart else { return }
        didStart = true
        inputMonitor.start()
        sleepMonitor.start()
        await restoreIfNeeded()
        startTicking()
        await refresh()
    }

    func startPairing() async {
        do {
            if await controller.pairing != nil {
                lastError = "새 페어링 전에 기존 페어링을 해제하세요."
                return
            }
            let payload = try await controller.startPairing(macDeviceID: macDeviceID)
            pairingURI = payload.encodeURI()
            pairingSecondsRemaining = Int(payload.ttl)
            ble.startAdvertising(serviceUUID: payload.serviceUUID)
            startPairingCountdown(expiresAt: payload.expiresAt)
            await refresh()
        } catch {
            lastError = "페어링을 시작하지 못했습니다."
        }
    }

    func cancelPairing() async {
        pairingTimer?.invalidate()
        pairingURI = nil
        await controller.failPairing()
        if await controller.pairing == nil {
            ble.stop()
        }
        await refresh()
    }

    func lockNow() async {
        await controller.handleManualLock()
        await refresh()
    }

    func setPaused(_ paused: Bool) async {
        var settings = await controller.settings
        settings.paused = paused
        await applySettings(settings)
    }

    func applySettings(_ settings: SessionSettings) async {
        do {
            try await controller.updateSettings(settings)
            MacDefaults.saveSettings(settings)
            if !settings.autoUnlockEnabled {
                hasStoredPassword = false
            }
            await controller.setUnlockHardwareReady(MacPermissionChecker.canInjectUnlockInput())
            await refresh()
        } catch {
            lastError = "설정을 저장하지 못했습니다."
        }
    }

    func savePassword() async {
        let password = passwordDraft
        passwordDraft = ""
        guard !password.isEmpty else { return }
        do {
            try await controller.storeUnlockPassword(password)
            hasStoredPassword = true
        } catch {
            lastError = "비밀번호를 Keychain에 저장하지 못했습니다."
        }
    }

    func deletePassword() async {
        do {
            try await keychain.deleteUnlockPassword()
            hasStoredPassword = false
        } catch {
            lastError = "비밀번호를 삭제하지 못했습니다."
        }
    }

    func unpair() async {
        do {
            try await controller.unpair()
            MacDefaults.clearPairing()
            ble.stop()
            pairingURI = nil
            hasStoredPassword = false
            showCalibration = false
            await refresh()
        } catch {
            lastError = "페어링을 해제하지 못했습니다."
        }
    }

    func beginCalibration() async {
        await controller.startCalibration()
        showCalibration = true
        calibrationRemaining = 10
        calibrationMessage = "책상 앞에 앉으세요"
        calibrationTimer?.invalidate()
        calibrationTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.tickCalibration()
            }
        }
    }

    func skipCalibration() async {
        calibrationTimer?.invalidate()
        await controller.cancelCalibration()
        showCalibration = false
    }

    func requestPermissions() {
        MacPermissionChecker.requestControlAccess()
        refreshPermissions()
    }

    func refreshPermissions() {
        permissionStatus = MacPermissionChecker.controlStatus()
        Task {
            await controller.setUnlockHardwareReady(MacPermissionChecker.canInjectUnlockInput())
        }
    }

    var menuBarSymbol: String { "laptopcomputer" }

    var statusDotColor: Color {
        switch presence {
        case .nearby: .green
        case .away: .orange
        case .locked: .red
        case .paused: .yellow
        case .pairing: .blue
        case .unpaired: .secondary
        }
    }

    private func restoreIfNeeded() async {
        guard let metadata = MacDefaults.loadPairing(),
              let secret = try? await keychain.loadPairingSecret()
        else { return }
        do {
            try await controller.restorePairing(metadata.record(secret: secret))
            ble.startAdvertising(serviceUUID: metadata.serviceUUID)
            hasStoredPassword = (try? await keychain.loadUnlockPassword()) != nil
        } catch {
            lastError = "저장된 페어링을 복원하지 못했습니다."
        }
    }

    private func startTicking() {
        tickTask?.cancel()
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.periodicTick()
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    private func periodicTick() async {
        refreshPermissions()
        await controller.noteSignalIfNeeded()
        await controller.tick()
        await publishChallengeIfNeeded()
        await refresh()
    }

    private func handleUserInput() async {
        await controller.noteUserInput()
        await publishChallengeIfNeeded()
        await refresh()
    }

    private func handleSleep() async {
        await controller.handleSleep()
        await refresh()
    }

    private func handleWake() async {
        ble.startAdvertisingIfPaired(snapshot.pairing?.serviceUUID)
        await controller.handleWake()
        await refresh()
    }

    private func handleExternalLock() async {
        await controller.noteExternalLock()
        await refresh()
    }

    private func publishChallengeIfNeeded() async {
        guard let challenge = await controller.currentChallenge() else {
            lastSentChallengeNonce = nil
            return
        }
        if lastSentChallengeNonce == challenge.nonce.bytes { return }
        lastSentChallengeNonce = challenge.nonce.bytes
        ble.notifyChallenge(challenge)
    }

    private func refresh() async {
        let snap = await controller.snapshot()
        snapshot = snap
        screenLocked = await screen.isLocked()
        presence = MenuBarPresence.from(snapshot: snap, screenLocked: screenLocked)
        bluetoothPoweredOn = ble.isPoweredOn
        phoneConnected = ble.isConnected
        ble.notifyStatus(
            SessionStatusMessage(
                state: snap.state,
                band: snap.band,
                filteredRSSI: snap.lastFilteredRSSI,
                connected: ble.isConnected
            )
        )
    }

    private func startPairingCountdown(expiresAt: Date) {
        pairingTimer?.invalidate()
        pairingTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let remaining = Int(expiresAt.timeIntervalSinceNow.rounded(.down))
                self.pairingSecondsRemaining = max(0, remaining)
                if remaining <= 0 {
                    await self.cancelPairing()
                    self.lastError = "QR 코드가 만료되었습니다. 다시 생성하세요."
                }
            }
        }
    }

    private func tickCalibration() async {
        guard let session = await controller.calibrationSnapshot() else { return }
        calibrationRemaining = Int(session.remaining(at: Date()).rounded(.up))
        if session.isComplete(at: Date()) {
            calibrationTimer?.invalidate()
            do {
                let result = try await controller.finishCalibration()
                try await controller.applyCalibration(result)
                MacDefaults.saveSettings(await controller.settings)
                MacDefaults.didCalibrate = true
                calibrationMessage = "보정 완료 · 착석 RSSI \(Int(result.seatedMedianRSSI)) dBm"
                try? await Task.sleep(nanoseconds: 800_000_000)
                showCalibration = false
                await refresh()
            } catch {
                calibrationMessage = "샘플이 부족합니다. iPhone 연결을 확인한 뒤 다시 시도하세요."
            }
        }
    }
}

extension AppModel: MacBLEPeripheralDelegate {
    func peripheralDidUpdateBluetooth(poweredOn: Bool) {
        bluetoothPoweredOn = poweredOn
        if poweredOn, let pairing = snapshot.pairing {
            ble.startAdvertising(serviceUUID: pairing.serviceUUID)
        } else if poweredOn, snapshot.state == .pairing, let payloadURI = pairingURI, !payloadURI.isEmpty {
            // Advertising continues with the in-flight pairing UUID already set by startPairing().
        }
    }

    func peripheralDidReceivePairingConfirm(_ confirm: PairingConfirm) {
        Task {
            do {
                let record = try await controller.completePairing(confirm: confirm)
                MacDefaults.savePairing(PairingMetadata(record: record))
                pairingTimer?.invalidate()
                pairingURI = nil
                await refresh()
                if !MacDefaults.didCalibrate {
                    await beginCalibration()
                }
            } catch {
                lastError = "페어링 확인에 실패했습니다."
            }
        }
    }

    func peripheralDidReceiveRSSI(_ sample: RSSISample) {
        Task {
            await controller.ingestRSSI(sample)
            await publishChallengeIfNeeded()
            await refresh()
        }
    }

    func peripheralDidReceiveAuthResponse(_ response: AuthResponse) {
        Task {
            do {
                try await controller.verifyUnlockResponse(response)
            } catch {
                lastError = "잠금 해제 인증에 실패했습니다."
            }
            await refresh()
        }
    }

    func peripheralDidReceiveRemoteLock(_ request: RemoteLockRequest) {
        Task {
            do {
                try await controller.handleRemoteLock(request)
            } catch {
                lastError = "원격 잠금 요청을 거부했습니다."
            }
            await refresh()
        }
    }

    func peripheralConnectionChanged(connected: Bool) {
        phoneConnected = connected
    }
}

private extension MacBLEPeripheral {
    func startAdvertisingIfPaired(_ uuid: UUID?) {
        if let uuid {
            startAdvertising(serviceUUID: uuid)
        }
    }
}
