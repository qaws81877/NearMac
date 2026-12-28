import CoreBluetooth
import Foundation
import NearMacCore

@MainActor
protocol PhoneBLECentralDelegate: AnyObject {
    func centralDidUpdateBluetooth(poweredOn: Bool)
    func centralConnectionChanged(connected: Bool)
    func centralDidReadRSSI(_ rssi: Double)
    func centralDidReceiveChallenge(_ challenge: AuthChallenge)
    func centralDidReceiveStatus(_ status: SessionStatusMessage)
}

@MainActor
final class PhoneBLECentral: NSObject, @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    static let restoreIdentifier = "app.nearmac.phone.central"

    weak var delegate: PhoneBLECentralDelegate?

    private var manager: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var serviceUUID: CBUUID?
    private var rssiCharacteristic: CBCharacteristic?
    private var challengeCharacteristic: CBCharacteristic?
    private var responseCharacteristic: CBCharacteristic?
    private var lockCharacteristic: CBCharacteristic?
    private var pairCharacteristic: CBCharacteristic?
    private var statusCharacteristic: CBCharacteristic?
    private var rssiTimer: Timer?
    private var pendingConfirm: PairingConfirm?
    private var shouldStayConnected = false

    override init() {
        super.init()
        manager = CBCentralManager(
            delegate: self,
            queue: .main,
            options: [
                CBCentralManagerOptionRestoreIdentifierKey: Self.restoreIdentifier,
                CBCentralManagerOptionShowPowerAlertKey: true,
            ]
        )
    }

    var isPoweredOn: Bool { manager.state == .poweredOn }
    var isConnected: Bool { peripheral?.state == .connected }

    func start(serviceUUID: UUID, confirm: PairingConfirm?) {
        self.serviceUUID = CBUUID(nsuuid: serviceUUID)
        pendingConfirm = confirm
        shouldStayConnected = true
        beginScanOrConnect()
    }

    func stop() {
        shouldStayConnected = false
        rssiTimer?.invalidate()
        rssiTimer = nil
        manager.stopScan()
        if let peripheral {
            manager.cancelPeripheralConnection(peripheral)
        }
        peripheral = nil
    }

    func sendRemoteLock(_ request: RemoteLockRequest) throws {
        guard let peripheral, let lockCharacteristic else { throw NearMacError.notPaired }
        peripheral.writeValue(Data(try request.encode()), for: lockCharacteristic, type: .withResponse)
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let poweredOn = central.state == .poweredOn
        delegate?.centralDidUpdateBluetooth(poweredOn: poweredOn)
        if poweredOn {
            beginScanOrConnect()
        }
    }

    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        if let peripherals = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral],
           let restored = peripherals.first
        {
            peripheral = restored
            restored.delegate = self
            shouldStayConnected = true
            if restored.state != .connected {
                manager.connect(restored, options: nil)
            } else {
                restored.discoverServices(serviceUUID.map { [$0] })
            }
        }
        if let scanServices = dict[CBCentralManagerRestoredStateScanServicesKey] as? [CBUUID],
           let first = scanServices.first
        {
            serviceUUID = first
            shouldStayConnected = true
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        manager.stopScan()
        self.peripheral = peripheral
        peripheral.delegate = self
        manager.connect(peripheral, options: nil)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.delegate = self
        peripheral.discoverServices(serviceUUID.map { [$0] })
        delegate?.centralConnectionChanged(connected: true)
        startRSSILoop()
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        PhoneLog.ble.error("Connect failed")
        delegate?.centralConnectionChanged(connected: false)
        reconnectIfNeeded()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        rssiTimer?.invalidate()
        delegate?.centralConnectionChanged(connected: false)
        reconnectIfNeeded()
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let service = peripheral.services?.first else { return }
        peripheral.discoverCharacteristics(
            GATTProtocol.allCharacteristicUUIDs.map { CBUUID(nsuuid: $0) },
            for: service
        )
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for characteristic in service.characteristics ?? [] {
            switch characteristic.uuid {
            case CBUUID(nsuuid: GATTProtocol.rssiSampleCharacteristic):
                rssiCharacteristic = characteristic
            case CBUUID(nsuuid: GATTProtocol.authChallengeCharacteristic):
                challengeCharacteristic = characteristic
                peripheral.setNotifyValue(true, for: characteristic)
                peripheral.readValue(for: characteristic)
            case CBUUID(nsuuid: GATTProtocol.authResponseCharacteristic):
                responseCharacteristic = characteristic
            case CBUUID(nsuuid: GATTProtocol.remoteLockCharacteristic):
                lockCharacteristic = characteristic
            case CBUUID(nsuuid: GATTProtocol.pairingConfirmCharacteristic):
                pairCharacteristic = characteristic
            case CBUUID(nsuuid: GATTProtocol.sessionStatusCharacteristic):
                statusCharacteristic = characteristic
                peripheral.setNotifyValue(true, for: characteristic)
                peripheral.readValue(for: characteristic)
            default:
                break
            }
        }
        sendPairingConfirmIfNeeded()
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let data = characteristic.value else { return }
        let bytes = Array(data)
        do {
            if characteristic.uuid == challengeCharacteristic?.uuid {
                delegate?.centralDidReceiveChallenge(try GATTCodec.decodeChallenge(bytes))
            } else if characteristic.uuid == statusCharacteristic?.uuid {
                delegate?.centralDidReceiveStatus(try SessionStatusMessage.decode(bytes))
            }
        } catch {
            PhoneLog.ble.error("Failed to decode GATT notify")
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didReadRSSI RSSI: NSNumber, error: Error?) {
        guard error == nil else { return }
        let value = RSSI.doubleValue
        delegate?.centralDidReadRSSI(value)
        guard let rssiCharacteristic else { return }
        let sample = RSSISample(rssi: value, timestamp: Date())
        peripheral.writeValue(Data(GATTCodec.encodeRSSI(sample)), for: rssiCharacteristic, type: .withoutResponse)
    }

    func answerChallenge(_ response: AuthResponse) throws {
        guard let peripheral, let responseCharacteristic else { throw NearMacError.notPaired }
        peripheral.writeValue(Data(try GATTCodec.encodeResponse(response)), for: responseCharacteristic, type: .withResponse)
    }

    private func beginScanOrConnect() {
        guard shouldStayConnected, manager.state == .poweredOn, let serviceUUID else { return }
        if let peripheral {
            if peripheral.state == .connected {
                peripheral.discoverServices([serviceUUID])
            } else {
                manager.connect(peripheral, options: nil)
            }
            return
        }
        manager.scanForPeripherals(
            withServices: [serviceUUID],
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
        )
    }

    private func reconnectIfNeeded() {
        guard shouldStayConnected else { return }
        if let peripheral {
            manager.connect(peripheral, options: nil)
        } else {
            beginScanOrConnect()
        }
    }

    private func startRSSILoop() {
        rssiTimer?.invalidate()
        rssiTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.peripheral?.readRSSI()
            }
        }
        peripheral?.readRSSI()
    }

    private func sendPairingConfirmIfNeeded() {
        guard let pendingConfirm, let peripheral, let pairCharacteristic else { return }
        peripheral.writeValue(Data(pendingConfirm.encode()), for: pairCharacteristic, type: .withResponse)
        self.pendingConfirm = nil
    }
}
