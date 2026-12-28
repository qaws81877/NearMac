import Foundation
import NearMacCore
import SwiftUI

@MainActor
final class PhoneAppModel: ObservableObject {
    @Published var isPaired = false
    @Published var bluetoothPoweredOn = false
    @Published var connected = false
    @Published var lastRSSI: Double?
    @Published var band: ProximityBand = .unknown
    @Published var macState: SessionState = .unpaired
    @Published var lastNearAt: Date?
    @Published var lastError: String?
    @Published var showScanner = false
    @Published var showSettings = false
    @Published var showRSSI = PhoneDefaults.showRSSI
    @Published var lockInFlight = false

    private let keychain = PhoneKeychainStore()
    private let ble = PhoneBLECentral()
    private var pairing: PairingMetadata?
    private var secret: SharedSecret?
    private let clock = SystemClock()

    init() {
        ble.delegate = self
    }

    func start() async {
        showRSSI = PhoneDefaults.showRSSI
        guard let metadata = PhoneDefaults.loadPairing(),
              let secret = try? await keychain.loadPairingSecret()
        else {
            isPaired = false
            return
        }
        pairing = metadata
        self.secret = secret
        isPaired = true
        ble.start(
            serviceUUID: metadata.serviceUUID,
            confirm: PairingConfirm(
                phoneDeviceID: PhoneDefaults.phoneDeviceID,
                sessionID: SessionID(metadata.sessionID)
            )
        )
    }

    func handleScannedCode(_ uri: String) async {
        showScanner = false
        do {
            let payload = try PairingPayload.decodeURI(uri, now: clock.now())
            try await keychain.savePairingSecret(payload.secret)
            let metadata = PairingMetadata(
                macDeviceID: payload.macDeviceID.rawValue,
                phoneDeviceID: PhoneDefaults.phoneDeviceID.rawValue,
                sessionID: payload.sessionID.rawValue,
                serviceUUID: payload.serviceUUID,
                pairedAt: clock.now()
            )
            PhoneDefaults.savePairing(metadata)
            pairing = metadata
            secret = payload.secret
            isPaired = true
            lastError = nil
            ble.start(
                serviceUUID: payload.serviceUUID,
                confirm: PairingConfirm(
                    phoneDeviceID: PhoneDefaults.phoneDeviceID,
                    sessionID: payload.sessionID
                )
            )
        } catch NearMacError.payloadExpired {
            lastError = "QR 코드가 만료되었습니다. Mac에서 새 코드를 만드세요."
        } catch {
            lastError = "QR 코드를 읽지 못했습니다."
        }
    }

    func lockMacNow() async {
        guard let pairing, let secret else { return }
        lockInFlight = true
        defer { lockInFlight = false }
        do {
            let request = RemoteLockRequest.sign(
                sessionID: SessionID(pairing.sessionID),
                secret: secret,
                clock: clock
            )
            try ble.sendRemoteLock(request)
        } catch {
            lastError = "Mac에 잠금 요청을 보내지 못했습니다. 연결을 확인하세요."
        }
    }

    func unpair() async {
        ble.stop()
        try? await keychain.deletePairingSecret()
        PhoneDefaults.clearPairing()
        pairing = nil
        secret = nil
        isPaired = false
        connected = false
        lastRSSI = nil
        band = .unknown
        macState = .unpaired
        showSettings = false
    }

    func setShowRSSI(_ value: Bool) {
        showRSSI = value
        PhoneDefaults.showRSSI = value
    }

    var bandLabel: String {
        switch band {
        case .near: "근처에 있음"
        case .far: "자리 비움"
        case .signalLost: "신호 없음"
        case .unknown: "측정 중"
        }
    }

    var connectionLabel: String {
        if !bluetoothPoweredOn { return "Bluetooth 꺼짐" }
        return connected ? "Mac에 연결됨" : "Mac 연결 대기 중"
    }
}

extension PhoneAppModel: PhoneBLECentralDelegate {
    func centralDidUpdateBluetooth(poweredOn: Bool) {
        bluetoothPoweredOn = poweredOn
    }

    func centralConnectionChanged(connected: Bool) {
        self.connected = connected
    }

    func centralDidReadRSSI(_ rssi: Double) {
        lastRSSI = rssi
        if rssi >= -68 {
            lastNearAt = Date()
        }
    }

    func centralDidReceiveChallenge(_ challenge: AuthChallenge) {
        guard let secret else { return }
        let response = ChallengeAuthenticator.sign(challenge: challenge, secret: secret)
        do {
            try ble.answerChallenge(response)
        } catch {
            lastError = "잠금 해제 인증 응답을 보내지 못했습니다."
        }
    }

    func centralDidReceiveStatus(_ status: SessionStatusMessage) {
        macState = status.state
        band = status.band
        if let filtered = status.filteredRSSI {
            lastRSSI = filtered
        }
        if status.band == .near {
            lastNearAt = Date()
        }
        connected = status.connected || connected
    }
}
