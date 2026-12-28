import CoreBluetooth
import Foundation
import NearMacCore

@MainActor
protocol MacBLEPeripheralDelegate: AnyObject {
    func peripheralDidUpdateBluetooth(poweredOn: Bool)
    func peripheralDidReceivePairingConfirm(_ confirm: PairingConfirm)
    func peripheralDidReceiveRSSI(_ sample: RSSISample)
    func peripheralDidReceiveAuthResponse(_ response: AuthResponse)
    func peripheralDidReceiveRemoteLock(_ request: RemoteLockRequest)
    func peripheralConnectionChanged(connected: Bool)
}

@MainActor
final class MacBLEPeripheral: NSObject, CBPeripheralManagerDelegate {
    static let restoreIdentifier = "app.nearmac.mac.peripheral"

    weak var delegate: MacBLEPeripheralDelegate?

    private var manager: CBPeripheralManager!
    private var serviceUUID: CBUUID?
    private var rssiCharacteristic: CBMutableCharacteristic?
    private var challengeCharacteristic: CBMutableCharacteristic?
    private var responseCharacteristic: CBMutableCharacteristic?
    private var lockCharacteristic: CBMutableCharacteristic?
    private var pairCharacteristic: CBMutableCharacteristic?
    private var statusCharacteristic: CBMutableCharacteristic?
    private var pendingChallenge: Data?
    private var pendingStatus: Data?
    private var subscribedCentral: CBCentral?
    private var shouldAdvertise = false

    override init() {
        super.init()
        manager = CBPeripheralManager(
            delegate: self,
            queue: .main,
            options: [CBPeripheralManagerOptionRestoreIdentifierKey: Self.restoreIdentifier]
        )
    }

    var isPoweredOn: Bool { manager.state == .poweredOn }
    var isConnected: Bool { subscribedCentral != nil }

    func startAdvertising(serviceUUID: UUID) {
        self.serviceUUID = CBUUID(nsuuid: serviceUUID)
        shouldAdvertise = true
        rebuildServiceIfPossible()
    }

    func stop() {
        shouldAdvertise = false
        manager.stopAdvertising()
        manager.removeAllServices()
        subscribedCentral = nil
        pendingChallenge = nil
    }

    func notifyChallenge(_ challenge: AuthChallenge) {
        let data = Data(GATTCodec.encodeChallenge(challenge))
        pendingChallenge = data
        challengeCharacteristic?.value = data
        guard let characteristic = challengeCharacteristic else { return }
        let sent = manager.updateValue(data, for: characteristic, onSubscribedCentrals: nil)
        if sent { pendingChallenge = nil }
    }

    func notifyStatus(_ status: SessionStatusMessage) {
        let data = Data(status.encode())
        pendingStatus = data
        statusCharacteristic?.value = data
        guard let characteristic = statusCharacteristic else { return }
        let sent = manager.updateValue(data, for: characteristic, onSubscribedCentrals: nil)
        if sent { pendingStatus = nil }
    }

    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        let poweredOn = peripheral.state == .poweredOn
        MacPermissionChecker.bluetoothReady = poweredOn
        delegate?.peripheralDidUpdateBluetooth(poweredOn: poweredOn)
        if poweredOn {
            rebuildServiceIfPossible()
        } else {
            manager.stopAdvertising()
        }
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, willRestoreState dict: [String: Any]) {
        if let services = dict[CBPeripheralManagerRestoredStateServicesKey] as? [CBMutableService],
           let restored = services.first
        {
            serviceUUID = restored.uuid
            shouldAdvertise = true
            bindCharacteristics(from: restored)
        }
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        if let error {
            MacLog.ble.error("Failed to add GATT service: \(error.localizedDescription, privacy: .public)")
            return
        }
        startAdvertisingIfReady()
    }

    func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: Error?) {
        if let error {
            MacLog.ble.error("Advertising failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didSubscribeTo characteristic: CBCharacteristic) {
        subscribedCentral = central
        delegate?.peripheralConnectionChanged(connected: true)
        if characteristic.uuid == challengeCharacteristic?.uuid, let pendingChallenge, let challengeCharacteristic {
            _ = manager.updateValue(pendingChallenge, for: challengeCharacteristic, onSubscribedCentrals: [central])
        }
        if characteristic.uuid == statusCharacteristic?.uuid, let pendingStatus, let statusCharacteristic {
            _ = manager.updateValue(pendingStatus, for: statusCharacteristic, onSubscribedCentrals: [central])
        }
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didUnsubscribeFrom characteristic: CBCharacteristic) {
        if subscribedCentral?.identifier == central.identifier {
            subscribedCentral = nil
            delegate?.peripheralConnectionChanged(connected: false)
        }
    }

    func peripheralManagerIsReady(toUpdateSubscribers peripheral: CBPeripheralManager) {
        if let pendingChallenge, let challengeCharacteristic {
            if manager.updateValue(pendingChallenge, for: challengeCharacteristic, onSubscribedCentrals: nil) {
                self.pendingChallenge = nil
            }
        }
        if let pendingStatus, let statusCharacteristic {
            if manager.updateValue(pendingStatus, for: statusCharacteristic, onSubscribedCentrals: nil) {
                self.pendingStatus = nil
            }
        }
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        for request in requests {
            handleWrite(request)
        }
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveRead request: CBATTRequest) {
        if request.characteristic.uuid == challengeCharacteristic?.uuid {
            request.value = pendingChallenge ?? challengeCharacteristic?.value
            manager.respond(to: request, withResult: .success)
            return
        }
        if request.characteristic.uuid == statusCharacteristic?.uuid {
            request.value = pendingStatus ?? statusCharacteristic?.value
            manager.respond(to: request, withResult: .success)
            return
        }
        manager.respond(to: request, withResult: .requestNotSupported)
    }

    private func rebuildServiceIfPossible() {
        guard manager.state == .poweredOn, let serviceUUID, shouldAdvertise else { return }
        manager.stopAdvertising()
        manager.removeAllServices()

        let rssi = CBMutableCharacteristic(
            type: CBUUID(nsuuid: GATTProtocol.rssiSampleCharacteristic),
            properties: [.write, .writeWithoutResponse],
            value: nil,
            permissions: [.writeable]
        )
        let challenge = CBMutableCharacteristic(
            type: CBUUID(nsuuid: GATTProtocol.authChallengeCharacteristic),
            properties: [.notify, .read],
            value: nil,
            permissions: [.readable]
        )
        let response = CBMutableCharacteristic(
            type: CBUUID(nsuuid: GATTProtocol.authResponseCharacteristic),
            properties: [.write, .writeWithoutResponse],
            value: nil,
            permissions: [.writeable]
        )
        let lock = CBMutableCharacteristic(
            type: CBUUID(nsuuid: GATTProtocol.remoteLockCharacteristic),
            properties: [.write],
            value: nil,
            permissions: [.writeable]
        )
        let pair = CBMutableCharacteristic(
            type: CBUUID(nsuuid: GATTProtocol.pairingConfirmCharacteristic),
            properties: [.write],
            value: nil,
            permissions: [.writeable]
        )
        let status = CBMutableCharacteristic(
            type: CBUUID(nsuuid: GATTProtocol.sessionStatusCharacteristic),
            properties: [.notify, .read],
            value: nil,
            permissions: [.readable]
        )

        rssiCharacteristic = rssi
        challengeCharacteristic = challenge
        responseCharacteristic = response
        lockCharacteristic = lock
        pairCharacteristic = pair
        statusCharacteristic = status

        let service = CBMutableService(type: serviceUUID, primary: true)
        service.characteristics = [rssi, challenge, response, lock, pair, status]
        manager.add(service)
    }

    private func bindCharacteristics(from service: CBMutableService) {
        for characteristic in service.characteristics ?? [] {
            guard let mutable = characteristic as? CBMutableCharacteristic else { continue }
            switch mutable.uuid {
            case CBUUID(nsuuid: GATTProtocol.rssiSampleCharacteristic): rssiCharacteristic = mutable
            case CBUUID(nsuuid: GATTProtocol.authChallengeCharacteristic): challengeCharacteristic = mutable
            case CBUUID(nsuuid: GATTProtocol.authResponseCharacteristic): responseCharacteristic = mutable
            case CBUUID(nsuuid: GATTProtocol.remoteLockCharacteristic): lockCharacteristic = mutable
            case CBUUID(nsuuid: GATTProtocol.pairingConfirmCharacteristic): pairCharacteristic = mutable
            case CBUUID(nsuuid: GATTProtocol.sessionStatusCharacteristic): statusCharacteristic = mutable
            default: break
            }
        }
    }

    private func startAdvertisingIfReady() {
        guard shouldAdvertise, let serviceUUID, manager.state == .poweredOn else { return }
        manager.startAdvertising([
            CBAdvertisementDataServiceUUIDsKey: [serviceUUID],
            CBAdvertisementDataLocalNameKey: "NearMac",
        ])
    }

    private func handleWrite(_ request: CBATTRequest) {
        guard let value = request.value else {
            manager.respond(to: request, withResult: .invalidAttributeValueLength)
            return
        }
        let bytes = Array(value)
        do {
            switch request.characteristic.uuid {
            case CBUUID(nsuuid: GATTProtocol.rssiSampleCharacteristic):
                delegate?.peripheralDidReceiveRSSI(try GATTCodec.decodeRSSI(bytes))
            case CBUUID(nsuuid: GATTProtocol.authResponseCharacteristic):
                delegate?.peripheralDidReceiveAuthResponse(try GATTCodec.decodeResponse(bytes))
            case CBUUID(nsuuid: GATTProtocol.remoteLockCharacteristic):
                delegate?.peripheralDidReceiveRemoteLock(try RemoteLockRequest.decode(bytes))
            case CBUUID(nsuuid: GATTProtocol.pairingConfirmCharacteristic):
                delegate?.peripheralDidReceivePairingConfirm(try PairingConfirm.decode(bytes))
            default:
                manager.respond(to: request, withResult: .requestNotSupported)
                return
            }
            manager.respond(to: request, withResult: .success)
        } catch {
            MacLog.ble.error("Rejected GATT write")
            manager.respond(to: request, withResult: .unlikelyError)
        }
    }
}
