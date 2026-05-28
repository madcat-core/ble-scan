import CoreBluetooth
import Foundation

// MARK: - Config

struct Config {
    let duration: Double
    let outputPath: String?
    let json: Bool

    static func parse() -> Config {
        var duration = 8.0
        var outputPath: String?
        var json = false
        var args = CommandLine.arguments.dropFirst().makeIterator()

        while let arg = args.next() {
            switch arg {
            case "-d", "--duration":
                if let val = args.next(), let d = Double(val) { duration = d }
            case "-o", "--output":
                outputPath = args.next()
            case "-j", "--json":
                json = true
            case "-h", "--help":
                print("""
                ble-scan — discover nearby BLE devices

                Usage: ble-scan [options]

                Options:
                  -d, --duration <seconds>   Scan duration (default: 8)
                  -o, --output <path>        Write results to file
                  -j, --json                 Output as JSON
                  -h, --help                 Show this help
                """)
                exit(0)
            default:
                break
            }
        }
        return Config(duration: duration, outputPath: outputPath, json: json)
    }
}

// MARK: - Device

struct Device {
    let name: String?
    let rssi: Int
    let connectable: Bool
    let services: [CBUUID]
    let txPower: Int?
    let manufacturer: Data?
    let time: Date
}

// MARK: - Scanner

class Scanner: NSObject, CBCentralManagerDelegate {
    var central: CBCentralManager!
    var devices: [UUID: Device] = [:]
    let config: Config

    init(config: Config) {
        self.config = config
        super.init()
        central = CBCentralManager(delegate: self, queue: nil)
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            central.scanForPeripherals(withServices: nil, options: [
                CBCentralManagerScanOptionAllowDuplicatesKey: false
            ])
        } else {
            let states = ["unknown", "resetting", "unsupported", "unauthorized", "poweredOff", "poweredOn"]
            let name = central.state.rawValue < states.count ? states[central.state.rawValue] : "\(central.state.rawValue)"
            fputs("error: Bluetooth \(name)\n", stderr)
            exit(1)
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                         advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String)
        let connectable = (advertisementData[CBAdvertisementDataIsConnectable] as? NSNumber)?.boolValue ?? false
        let services = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []
        let txPower = (advertisementData[CBAdvertisementDataTxPowerLevelKey] as? NSNumber)?.intValue
        let manufacturer = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data

        devices[peripheral.identifier] = Device(
            name: name,
            rssi: RSSI.intValue,
            connectable: connectable,
            services: services,
            txPower: txPower,
            manufacturer: manufacturer,
            time: Date()
        )
    }

    func finish() {
        central.stopScan()
        let result = config.json ? jsonReport() : textReport()
        print(result)
        if let path = config.outputPath {
            try? result.write(toFile: path, atomically: true, encoding: .utf8)
        }
        exit(0)
    }

    private func textReport() -> String {
        let sorted = devices.sorted { $0.value.rssi > $1.value.rssi }
        var lines: [String] = []
        lines.append("Found \(sorted.count) BLE devices:\n")
        lines.append("#     RSSI    Conn  Name                                      UUID")
        lines.append(String(repeating: "-", count: 96))

        for (i, (uuid, dev)) in sorted.enumerated() {
            let name = dev.name ?? "(unnamed)"
            let n = String(i + 1).padding(toLength: 5, withPad: " ", startingAt: 0)
            let r = String(dev.rssi).padding(toLength: 7, withPad: " ", startingAt: 0)
            let c = (dev.connectable ? "YES" : "no ").padding(toLength: 5, withPad: " ", startingAt: 0)
            let nm = String(name.prefix(40)).padding(toLength: 42, withPad: " ", startingAt: 0)
            let u = String(uuid.uuidString.prefix(8)) + "..."
            lines.append("\(n) \(r) \(c) \(nm) \(u)")
        }

        let named = sorted.filter { $0.value.name != nil }.count
        let connectable = sorted.filter { $0.value.connectable }.count
        lines.append("\n\(sorted.count) total, \(named) named, \(connectable) connectable")
        return lines.joined(separator: "\n")
    }

    private func jsonReport() -> String {
        let sorted = devices.sorted { $0.value.rssi > $1.value.rssi }
        let items: [[String: Any]] = sorted.map { (uuid, dev) in
            var d: [String: Any] = [
                "uuid": uuid.uuidString,
                "rssi": dev.rssi,
                "connectable": dev.connectable,
            ]
            if let name = dev.name { d["name"] = name }
            if !dev.services.isEmpty { d["services"] = dev.services.map { $0.uuidString } }
            if let tx = dev.txPower { d["tx_power"] = tx }
            if let mfr = dev.manufacturer { d["manufacturer_data"] = mfr.map { String(format: "%02x", $0) }.joined() }
            return d
        }
        let connectable = items.filter { ($0["connectable"] as? Bool) == true }.count
        let root: [String: Any] = [
            "count": items.count,
            "named": items.filter { $0["name"] != nil }.count,
            "connectable": connectable,
            "devices": items,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys]),
           let str = String(data: data, encoding: .utf8) {
            return str
        }
        return "{\"error\": \"serialization failed\"}"
    }
}

// MARK: - Main

let config = Config.parse()
let scanner = Scanner(config: config)

Timer.scheduledTimer(withTimeInterval: config.duration, repeats: false) { _ in
    scanner.finish()
}
RunLoop.main.run(until: Date().addingTimeInterval(config.duration + 2))
