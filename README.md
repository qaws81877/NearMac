# NearMac

macOS BLE proximity auto lock/unlock app with iPhone companion (Swift).

- Spec: [`docs/SPEC.md`](docs/SPEC.md)
- Architecture: [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)
- Core: [`Packages/NearMacCore`](Packages/NearMacCore)
- macOS menu bar app: [`Apps/NearMacMac`](Apps/NearMacMac)
- iOS companion: [`Apps/NearMacPhone`](Apps/NearMacPhone)

## Core tests (Linux or macOS)

```bash
cd Packages/NearMacCore
swift test
```

## Open in Xcode

The repo includes `NearMac.xcodeproj`. You can also regenerate it:

```bash
# Preferred on a Mac with XcodeGen
xcodegen generate

# Or use the checked-in generator
python3 Scripts/generate_xcodeproj.py
```

Then open `NearMac.xcodeproj`.

### macOS app

1. Select the `NearMacMac` scheme and run on My Mac.
2. Allow Bluetooth when prompted.
3. Open Settings → 페어링 and create a QR code (TTL 120 seconds).
4. After pairing, sit at the desk for the 10-second calibration sheet.
5. For auto-unlock, store the Mac login password in Keychain and grant Accessibility / Device Control and Data Access. On macOS 27.3 this is **System & App Protection Override** with control of all apps.
6. The app is menu-bar only (`LSUIElement`). Sandbox is off because screen lock and password injection need it.

Unsigned local build:

```bash
xcodebuild -project NearMac.xcodeproj -scheme NearMacMac -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
```

### iOS app / TestFlight

1. Select the `NearMacPhone` scheme.
2. Set your Team in Signing & Capabilities.
3. Confirm `Info.plist` has `NSBluetoothAlwaysUsageDescription`, `NSCameraUsageDescription`, and `UIBackgroundModes = bluetooth-central`.
4. Run on an iPhone, scan the Mac QR code, and keep the app installed so background Bluetooth can restore the session.
5. Archive with your Apple Developer team and upload to TestFlight.

```bash
xcodebuild -project NearMac.xcodeproj -scheme NearMacPhone -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

## Product defaults

- Menu bar: `laptopcomputer` + status dot, copy “근처에 있음 / 자리 비움 / 잠김”
- Pause: until you turn it back on
- iPhone: one large **Mac 지금 잠그기** button; unlock stays on the Mac policy
- Distance presets: 1 m / 3 m / 5 m, default 3 m
- Unlock mode default: nearby + keyboard/trackpad input
