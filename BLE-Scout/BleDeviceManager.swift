//
//  BleDeviceManager.swift
//  BLE-Scout
//
//  Created by Erik Lins on 25.07.25.
//

import SwiftUI
import Combine
import Foundation
import CoreBluetooth
import MQTT
import JavaScriptCore
import Network

struct GattCharacteristic: Identifiable {
    let id = UUID()
    let uuid: String
    let properties: [String]
    var value: Data?
    var descriptors: [GattDescriptor] = []
}

struct GattDescriptor: Identifiable {
    let id = UUID()
    let uuid: String
    var value: Data?
}

struct GattService: Identifiable {
    let id = UUID()
    let uuid: String
    var characteristics: [GattCharacteristic]
}

struct BleDevice: Identifiable {
    let id = UUID()
    var deviceName: String
    var peripheralName: String? // Actual peripheral name when connected
    var isConnectable: Bool
    var txPower: Int? // Optional to represent "not available"
    var rssi: Int
    var uuid: String
    var manufacturerData: String
    var companyIdentifier: String
    var advertisedServices: [String]
    var serviceData: [String: Data] // Service UUID -> Service Data
    var paired: Bool // New property
}

class BleDeviceManager: NSObject, ObservableObject, CBCentralManagerDelegate, @unchecked Sendable {
    @Published var devices: [BleDevice] = []
    @Published var openConnectWindows: Set<String> = []
    @Published var isScanning: Bool = false
    @Published var logOutput: String = ""
    @Published var companyNames: [String: String] = [:]
    @Published var serviceNames: [String: String] = [:]
    @Published var vspServiceNames: [String: String] = [:]
    @Published var characteristicNames: [String: String] = [:]
    @Published var vspCharacteristicNames: [String: String] = [:]
    @Published var descriptorNames: [String: String] = [:]
    @Published var deviceLogs: [String: String] = [:] // Per-device logs
    @Published var deviceConnectionStates: [String: String] = [:] // Per-device connection state
    @Published var gattTables: [String: [GattService]] = [:] // deviceUUID -> services
    @Published var deviceMTUs: [String: Int] = [:] // deviceUUID -> MTU size
    @Published var notificationCounters: [String: Int] = [:] // characteristicUUID -> notification count
    @Published var smartUuidLookup: Bool {
        didSet {
            UserDefaults.standard.set(smartUuidLookup, forKey: "SmartUuidLookup")
        }
    }
    @Published var showLogByDefault: Bool {
        didSet {
            UserDefaults.standard.set(showLogByDefault, forKey: "ShowLogByDefault")
        }
    }
    @Published var logLineLimit: Int {
        didSet {
            UserDefaults.standard.set(logLineLimit, forKey: "LogLineLimit")
        }
    }
    @Published var defaultVspLineEnding: String {
        didSet {
            UserDefaults.standard.set(defaultVspLineEnding, forKey: "DefaultVspLineEnding")
        }
    }
    @Published var vspRxLineEnding: String {
        didSet {
            UserDefaults.standard.set(vspRxLineEnding, forKey: "VspRxLineEnding")
        }
    }
    @Published var vspLogFile: String {
        didSet {
            UserDefaults.standard.set(vspLogFile, forKey: "VspLogFile")
        }
    }
    @Published var vspLogRx: Bool {
        didSet {
            UserDefaults.standard.set(vspLogRx, forKey: "VspLogRx")
        }
    }
    @Published var vspLogTx: Bool {
        didSet {
            UserDefaults.standard.set(vspLogTx, forKey: "VspLogTx")
        }
    }
    @Published var vspLogWithTimestamps: Bool {
        didSet {
            UserDefaults.standard.set(vspLogWithTimestamps, forKey: "VspLogWithTimestamps")
        }
    }
    @Published var vspOverwriteLogFile: Bool {
        didSet {
            UserDefaults.standard.set(vspOverwriteLogFile, forKey: "VspOverwriteLogFile")
        }
    }
    @Published var isUpdatingDatabases: Bool = false
    @Published var updateProgress: String = ""
    @Published var isInternetAvailable: Bool = true
    
    // MQTT Gateway properties
    @Published var mqttEnabled: Bool = false
    @Published var mqttConnected: Bool = false
    @Published var mqttConnectionStatus: String = "Disconnected"
    @Published var mqttJavaScriptScript: String = "" {
        didSet {
            UserDefaults.standard.set(mqttJavaScriptScript, forKey: "MqttJavaScriptScript")
        }
    }
    private var mqttClient: MQTTClient.V5?
    private var mqttPublishTimer: Timer?
    private var lastPublishedDeviceData: [String: String] = [:] // deviceUUID -> JSON hash
    private var mqttTopic: String = ""
    private var mqttIdentity: Identity?
    private var jsContext: JSContext?
    
    private var windowDelegates: [String: ConnectWindowDelegate] = [:]
    
    // VSP Terminal callbacks: deviceUUID -> callback function
    var vspTerminalCallbacks: [String: (Data) -> Void] = [:]
    private var connectWindowControllers: [NSWindowController] = []
    
    // Track active VSP terminals: deviceUUID -> Set of serviceUUIDs
    @Published var activeVspTerminals: [String: Set<String>] = [:]
    
    // Network monitoring
    private var networkMonitor: NWPathMonitor?
    private var networkQueue = DispatchQueue(label: "NetworkMonitor")
    private var centralManager: CBCentralManager!
    private var peripherals: [String: CBPeripheral] = [:] // Store by uuid
    private var connectedPeripherals: [String: CBPeripheral] = [:]
    private var peripheralDelegates: [String: PeripheralDelegate] = [:]
    
    override init() {
        // Initialize smartUuidLookup from UserDefaults with default value of true
        let savedSmartUuidLookup = UserDefaults.standard.object(forKey: "SmartUuidLookup") as? Bool ?? true
        self.smartUuidLookup = savedSmartUuidLookup
        
        // Initialize showLogByDefault from UserDefaults with default value of false
        let savedShowLogByDefault = UserDefaults.standard.object(forKey: "ShowLogByDefault") as? Bool ?? false
        self.showLogByDefault = savedShowLogByDefault
        
        // Initialize logLineLimit from UserDefaults with default value of 100
        let savedLogLineLimit = UserDefaults.standard.object(forKey: "LogLineLimit") as? Int ?? 100
        self.logLineLimit = savedLogLineLimit
        
        // Initialize defaultVspLineEnding from UserDefaults with default value of "None"
        let savedDefaultVspLineEnding = UserDefaults.standard.string(forKey: "DefaultVspLineEnding") ?? "None"
        self.defaultVspLineEnding = savedDefaultVspLineEnding
        
        // Initialize VSP RX line ending from UserDefaults with default value of "None"
        let savedVspRxLineEnding = UserDefaults.standard.string(forKey: "VspRxLineEnding") ?? "None"
        self.vspRxLineEnding = savedVspRxLineEnding
        
        // Initialize VSP logging settings from UserDefaults
        let savedVspLogFile = UserDefaults.standard.string(forKey: "VspLogFile") ?? {
            if let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                return documentsPath.appendingPathComponent("ble-scout_vsp.log").path
            }
            return "ble-scout_vsp.log"
        }()
        self.vspLogFile = savedVspLogFile
        
        let savedVspLogRx = UserDefaults.standard.object(forKey: "VspLogRx") as? Bool ?? true
        self.vspLogRx = savedVspLogRx
        
        let savedVspLogTx = UserDefaults.standard.object(forKey: "VspLogTx") as? Bool ?? false
        self.vspLogTx = savedVspLogTx
        
        let savedVspLogWithTimestamps = UserDefaults.standard.object(forKey: "VspLogWithTimestamps") as? Bool ?? true
        self.vspLogWithTimestamps = savedVspLogWithTimestamps
        
        let savedVspOverwriteLogFile = UserDefaults.standard.object(forKey: "VspOverwriteLogFile") as? Bool ?? false
        self.vspOverwriteLogFile = savedVspOverwriteLogFile
        
        // Initialize mqttJavaScriptScript from UserDefaults
        let savedJavaScriptScript = UserDefaults.standard.string(forKey: "MqttJavaScriptScript") ?? ""
        self.mqttJavaScriptScript = savedJavaScriptScript
        
        super.init()
        addLogEntry("[INFO] App initialized")
        addLogEntry("[INFO] Running on real hardware - initializing CoreBluetooth")
        centralManager = CBCentralManager(delegate: self, queue: nil)
        logOutput = "[INFO] BLE Scanner initialized\n"
        self.companyNames = BleDeviceManager.loadCompanyIdentifiers()
        self.serviceNames = BleDeviceManager.loadServiceNames()
        self.vspServiceNames = BleDeviceManager.loadVspServiceNames()
        self.characteristicNames = BleDeviceManager.loadCharacteristicNames()
        self.vspCharacteristicNames = BleDeviceManager.loadVspCharacteristicNames()
        self.descriptorNames = BleDeviceManager.loadDescriptorNames()
        
        // Start monitoring internet connectivity
        checkInternetConnectivity()
        startInternetMonitoring()
    }
    
    static func loadCompanyIdentifiers() -> [String: String] {
        struct CompanyIdentifier: Codable {
            let code: Int
            let name: String
        }
        
        // Try to load from Documents directory first, then fallback to bundle
        let data: Data?
        if let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            let fileURL = documentsPath.appendingPathComponent("company_ids.json")
            data = try? Data(contentsOf: fileURL)
        } else {
            data = nil
        }
        
        let bundleData: Data?
        if data == nil {
            guard let url = Bundle.main.url(forResource: "company_ids", withExtension: "json") else {
                print("Could not load company_ids.json file")
                return [:]
            }
            bundleData = try? Data(contentsOf: url)
        } else {
            bundleData = nil
        }
        
        guard let finalData = data ?? bundleData else {
            print("Could not load company_ids.json file")
            return [:]
        }
        do {
            let list = try JSONDecoder().decode([CompanyIdentifier].self, from: finalData)
            var dict: [String: String] = [:]
            for entry in list {
                let key = String(format: "%04X", entry.code)
                dict[key] = entry.name
            }
            return dict
        } catch {
            print("JSON parsing error: \(error)")
            return [:]
        }
    }
    
    static func loadServiceNames() -> [String: String] {
        struct ServiceIdentifier: Codable {
            let uuid: String
            let name: String
        }
        
        // Try to load from Documents directory first, then fallback to bundle
        let data: Data?
        if let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            let fileURL = documentsPath.appendingPathComponent("service_uuids.json")
            data = try? Data(contentsOf: fileURL)
        } else {
            data = nil
        }
        
        let bundleData: Data?
        if data == nil {
            guard let url = Bundle.main.url(forResource: "service_uuids", withExtension: "json") else {
                print("Could not load service_uuids.json file")
                return [:]
            }
            bundleData = try? Data(contentsOf: url)
        } else {
            bundleData = nil
        }
        
        guard let finalData = data ?? bundleData else {
            print("Could not load service_uuids.json file")
            return [:]
        }
        do {
            let list = try JSONDecoder().decode([ServiceIdentifier].self, from: finalData)
            var dict: [String: String] = [:]
            for entry in list {
                dict[entry.uuid.uppercased()] = entry.name
            }
            return dict
        } catch {
            print("JSON parsing error: \(error)")
            return [:]
        }
    }
    
    static func loadVspServiceNames() -> [String: String] {
        struct VspServiceIdentifier: Codable {
            let uuid: String
            let name: String
        }
        guard let url = Bundle.main.url(forResource: "vsp_svc_uuids", withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            print("Could not load vsp_svc_uuids.json file")
            return [:]
        }
        do {
            let list = try JSONDecoder().decode([VspServiceIdentifier].self, from: data)
            var dict: [String: String] = [:]
            for entry in list {
                dict[entry.uuid.uppercased()] = entry.name
            }
            return dict
        } catch {
            print("JSON parsing error: \(error)")
            return [:]
        }
    }
    
    static func loadVspCharacteristicNames() -> [String: String] {
        struct VspCharacteristicIdentifier: Codable {
            let uuid: String
            let name: String
        }
        guard let url = Bundle.main.url(forResource: "vsp_svc_uuids", withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            print("Could not load vsp_svc_uuids.json file for characteristics")
            return [:]
        }
        do {
            let list = try JSONDecoder().decode([VspCharacteristicIdentifier].self, from: data)
            var dict: [String: String] = [:]
            for entry in list {
                dict[entry.uuid.uppercased()] = entry.name
            }
            return dict
        } catch {
            print("JSON parsing error: \(error)")
            return [:]
        }
    }
    
    static func loadCharacteristicNames() -> [String: String] {
        struct CharacteristicIdentifier: Codable {
            let uuid: String
            let name: String
        }
        
        // Try to load from Documents directory first, then fallback to bundle
        let data: Data?
        if let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            let fileURL = documentsPath.appendingPathComponent("characteristic_uuids.json")
            data = try? Data(contentsOf: fileURL)
        } else {
            data = nil
        }
        
        let bundleData: Data?
        if data == nil {
            guard let url = Bundle.main.url(forResource: "characteristic_uuids", withExtension: "json") else {
                print("Could not load characteristic_uuids.json file")
                return [:]
            }
            bundleData = try? Data(contentsOf: url)
        } else {
            bundleData = nil
        }
        
        guard let finalData = data ?? bundleData else {
            print("Could not load characteristic_uuids.json file")
            return [:]
        }
        
        do {
            let list = try JSONDecoder().decode([CharacteristicIdentifier].self, from: finalData)
            var dict: [String: String] = [:]
            for entry in list {
                dict[entry.uuid.uppercased()] = entry.name
            }
            return dict
        } catch {
            print("JSON parsing error: \(error)")
            return [:]
        }
    }
    
    static func loadDescriptorNames() -> [String: String] {
        struct DescriptorIdentifier: Codable {
            let uuid: String
            let name: String
        }
        
        // Try to load from Documents directory first, then fallback to bundle
        let data: Data?
        if let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            let fileURL = documentsPath.appendingPathComponent("descriptor_uuids.json")
            data = try? Data(contentsOf: fileURL)
        } else {
            data = nil
        }
        
        let bundleData: Data?
        if data == nil {
            guard let url = Bundle.main.url(forResource: "descriptor_uuids", withExtension: "json") else {
                print("Could not load descriptor_uuids.json file")
                return [:]
            }
            bundleData = try? Data(contentsOf: url)
        } else {
            bundleData = nil
        }
        
        guard let finalData = data ?? bundleData else {
            print("Could not load descriptor_uuids.json file")
            return [:]
        }
        
        do {
            let list = try JSONDecoder().decode([DescriptorIdentifier].self, from: finalData)
            var dict: [String: String] = [:]
            for entry in list {
                dict[entry.uuid.uppercased()] = entry.name
            }
            return dict
        } catch {
            print("JSON parsing error: \(error)")
            return [:]
        }
    }
    
    func toggleScanning() {
        isScanning.toggle()
        if isScanning {
            startScan()
        } else {
            stopScan()
        }
    }

    func startScan() {
        guard centralManager.state == .poweredOn else {
            addLogEntry("[ERROR] Cannot start scan: Bluetooth is not ready. Current state: \(centralManager.state.rawValue)")
            return
        }
        
        addLogEntry("[INFO] Starting BLE scan...")
        centralManager.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        isScanning = true
    }

    func stopScan() {
        addLogEntry("[INFO] Stopped BLE scan.")
        centralManager.stopScan()
        isScanning = false
    }

    func clearDevices() {
        addLogEntry("[INFO] Clearing device list.")
        devices.removeAll()
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            addLogEntry("[INFO] Bluetooth is powered on and ready.")
        case .poweredOff:
            addLogEntry("[ERROR] Bluetooth is powered off. Please turn on Bluetooth in System Preferences.")
            isScanning = false
        case .resetting:
            addLogEntry("[WARNING] Bluetooth is resetting. Please wait...")
            isScanning = false
        case .unauthorized:
            addLogEntry("[ERROR] Bluetooth access is unauthorized. Please check app permissions in System Preferences > Security & Privacy > Privacy > Bluetooth.")
            isScanning = false
        case .unsupported:
            addLogEntry("[ERROR] Bluetooth is not supported on this device.")
            isScanning = false
        case .unknown:
            addLogEntry("[WARNING] Bluetooth state is unknown.")
            isScanning = false
        @unknown default:
            addLogEntry("[WARNING] Unknown Bluetooth state.")
            isScanning = false
        }
    }

    func extractCompanyIdentifier(from data: Data) -> String {
        guard data.count >= 2 else { return "" }
        let value = UInt16(data[0]) | (UInt16(data[1]) << 8)
        return String(format: "%04X", value)
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String : Any], rssi RSSI: NSNumber) {
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name ?? "Unknown"
        let uuid = peripheral.identifier.uuidString
        let rssiValue = RSSI.intValue
        let manufacturerDataRaw = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data
        let manufacturerData = manufacturerDataRaw?.map { String(format: "%02x", $0) }.joined() ?? ""
        let companyIdentifier = manufacturerDataRaw.map { extractCompanyIdentifier(from: $0) } ?? ""
        let isConnectable = (advertisementData[CBAdvertisementDataIsConnectable] as? Bool) ?? false
        let txPower = (advertisementData[CBAdvertisementDataTxPowerLevelKey] as? NSNumber)?.intValue
        let advertisedServices: [String] = {
            if let serviceUUIDs = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] {
                return serviceUUIDs.map { $0.uuidString }
            }
            return []
        }()
        
        let serviceData: [String: Data] = {
            if let serviceDataDict = advertisementData[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data] {
                var result: [String: Data] = [:]
                for (uuid, data) in serviceDataDict {
                    result[uuid.uuidString] = data
                }
                return result
            }
            return [:]
        }()

        if let index = devices.firstIndex(where: { $0.uuid == uuid }) {
            // Update existing device if any data has changed
            var device = devices[index]
            let oldPaired = device.paired // Preserve paired status
            var updated = false
            if device.deviceName != name { device.deviceName = name; updated = true }
            if device.rssi != rssiValue { device.rssi = rssiValue; updated = true }
                            if device.txPower != txPower { device.txPower = txPower; updated = true }
            if device.isConnectable != isConnectable { device.isConnectable = isConnectable; updated = true }
            if device.manufacturerData != manufacturerData { device.manufacturerData = manufacturerData; updated = true }
            if device.companyIdentifier != companyIdentifier { device.companyIdentifier = companyIdentifier; updated = true }
            if device.advertisedServices != advertisedServices { device.advertisedServices = advertisedServices; updated = true }
            if device.serviceData != serviceData { device.serviceData = serviceData; updated = true }
            device.paired = oldPaired
            if updated {
                devices[index] = device
                let servicesInfo = advertisedServices.isEmpty ? "none" : advertisedServices.joined(separator: ", ")
                addLogEntry("[INFO] Updated device: \(name) (UUID: \(uuid), RSSI: \(rssiValue), TxPower: \(txPower != nil ? String(txPower!) : "n/a"), Company ID: \(companyIdentifier.isEmpty ? "n/a" : companyIdentifier), Services: \(servicesInfo), Manufacturer Data: \(manufacturerData.isEmpty ? "n/a" : manufacturerData))")
                
                // Publish updated device to MQTT if gateway is enabled
                if mqttEnabled && mqttConnected {
                    publishSingleDeviceToMqtt(device: device)
                }
            }
        } else {
            // Add new device
            let device = BleDevice(
                deviceName: name,
                peripheralName: nil, // Will be set when connected
                isConnectable: isConnectable,
                txPower: txPower,
                rssi: rssiValue,
                uuid: uuid,
                manufacturerData: manufacturerData,
                companyIdentifier: companyIdentifier,
                advertisedServices: advertisedServices,
                serviceData: serviceData,
                paired: false
            )
            devices.append(device)
            let servicesInfo = advertisedServices.isEmpty ? "none" : advertisedServices.joined(separator: ", ")
            addLogEntry("[INFO] Found device: \(name) (UUID: \(uuid), RSSI: \(rssiValue), TxPower: \(txPower != nil ? String(txPower!) : "n/a"), Company ID: \(companyIdentifier.isEmpty ? "n/a" : companyIdentifier), Services: \(servicesInfo), Manufacturer Data: \(manufacturerData.isEmpty ? "n/a" : manufacturerData))")
            
            // Publish new device to MQTT if gateway is enabled
            if mqttEnabled && mqttConnected {
                publishSingleDeviceToMqtt(device: device)
            }
        }
        peripherals[uuid] = peripheral // Store for later connection
    }

    func openConnectWindow(for device: BleDevice) {
        openConnectWindows.insert(device.uuid)
        addLogEntry("[INFO] Opening connect window for \(device.deviceName)")
        
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 500, height: 800),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Connect \(device.deviceName)"
        window.minSize = NSSize(width: 500, height: 800)
        
        let delegate = ConnectWindowDelegate(deviceUUID: device.uuid, bleManager: self, onWindowClose: { [weak self] uuid in
            self?.openConnectWindows.remove(uuid)
            self?.addLogEntry("[INFO] Connect window closed for device: \(device.deviceName)")
        })
        windowDelegates[device.uuid] = delegate
        window.delegate = delegate
        
        let hostingController = NSHostingController(rootView: ConnectWindow(device: device, bleManager: self, onClose: { 
            window.close()
        }))
        window.contentView = hostingController.view
        let windowController = NSWindowController(window: window)
        connectWindowControllers.append(windowController)
        windowController.showWindow(nil)
        window.center()
    }
    
    func addLogEntry(_ entry: String) {
        logOutput += entry + "\n"
        
        // Truncate log to the configured line limit
        let lines = logOutput.components(separatedBy: "\n")
        if lines.count > logLineLimit {
            let recentLines = Array(lines.suffix(logLineLimit))
            logOutput = recentLines.joined(separator: "\n")
        }
    }
    
    func clearLog() {
        logOutput = ""
    }
    
    func isDeviceWindowOpen(_ deviceUUID: String) -> Bool {
        return openConnectWindows.contains(deviceUUID)
    }
    
    func getDevices() -> [BleDevice] {
        return devices
    }
    
    func addDevice(_ device: BleDevice) {
        devices.append(device)
        addLogEntry("[INFO] Found device: \(device.deviceName) (UUID: \(device.uuid), RSSI: \(device.rssi))")
    }
    
    func removeDevice(_ deviceUUID: String) {
        devices.removeAll { $0.uuid == deviceUUID }
        addLogEntry("[INFO] Removed device with UUID: \(deviceUUID)")
    }
    
    func updateDeviceRSSI(_ deviceUUID: String, newRSSI: Int) {
        if let index = devices.firstIndex(where: { $0.uuid == deviceUUID }) {
            devices[index].rssi = newRSSI
            addLogEntry("[INFO] Updated RSSI for \(devices[index].deviceName): \(newRSSI)")
        }
    }

    func addDeviceLogEntry(_ entry: String, for uuid: String) {
        deviceLogs[uuid, default: ""] += entry + "\n"
    }
    func getDeviceLog(uuid: String) -> String {
        deviceLogs[uuid, default: ""]
    }
    
    func getConnectedPeripherals() -> [String: CBPeripheral] {
        return connectedPeripherals
    }
    
    func getDeviceMTU(uuid: String) -> Int {
        if let peripheral = connectedPeripherals[uuid] {
            // Get the maximum write value length as a proxy for MTU
//            let mtuWithResponse = peripheral.maximumWriteValueLength(for: .withResponse)
            let mtuWithoutResponse = peripheral.maximumWriteValueLength(for: .withoutResponse)
//            return max(mtuWithResponse, mtuWithoutResponse)
            return mtuWithoutResponse + 7
        }
        return 0
    }
    
    func getDeviceMaxWriteLength(uuid: String) -> Int {
        if let peripheral = connectedPeripherals[uuid] {
            // Get the maximum write value length for VSP commands
//            let maxWithResponse = peripheral.maximumWriteValueLength(for: .withResponse)
            let maxWithoutResponse = peripheral.maximumWriteValueLength(for: .withoutResponse)
//            return max(maxWithResponse, maxWithoutResponse)
            return maxWithoutResponse
        }
        return 0
    }

    // MARK: - Connection Logic
    func connectToDevice(uuid: String) {
        deviceConnectionStates[uuid] = "Connecting..."
        guard let peripheral = peripherals[uuid] else {
            addDeviceLogEntry("[ERROR] Peripheral with UUID \(uuid) not found for connection.", for: uuid)
            deviceConnectionStates[uuid] = "Failed"
            return
        }
        peripheral.delegate = getOrCreatePeripheralDelegate(for: uuid)
        centralManager.connect(peripheral, options: nil)
        addDeviceLogEntry("[INFO] Connecting to device with UUID: \(uuid)", for: uuid)
    }
    
    func disconnectFromDevice(uuid: String) {
        deviceConnectionStates[uuid] = "Disconnecting..."
        guard let peripheral = connectedPeripherals[uuid] else {
            addDeviceLogEntry("[ERROR] Peripheral with UUID \(uuid) not found for disconnection.", for: uuid)
            deviceConnectionStates[uuid] = "Failed"
            return
        }
        centralManager.cancelPeripheralConnection(peripheral)
        addDeviceLogEntry("[INFO] Disconnecting from device with UUID: \(uuid)", for: uuid)
    }
    
    // CBCentralManagerDelegate connection events
    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        let uuid = peripheral.identifier.uuidString
        connectedPeripherals[uuid] = peripheral
        deviceConnectionStates[uuid] = "Connected"
        
        // Update the device's peripheralName with the actual peripheral name
        if let index = devices.firstIndex(where: { $0.uuid == uuid }) {
            devices[index].peripheralName = peripheral.name
        }
        
        addDeviceLogEntry("[SUCCESS] Connected to device with UUID: \(uuid)", for: uuid)
        peripheral.delegate = getOrCreatePeripheralDelegate(for: uuid)
        peripheral.discoverServices(nil)
    }
    
    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        let uuid = peripheral.identifier.uuidString
        deviceConnectionStates[uuid] = "Failed"
        addDeviceLogEntry("[ERROR] Failed to connect to device with UUID: \(uuid). Error: \(error?.localizedDescription ?? "Unknown")", for: uuid)
    }
    
    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        let uuid = peripheral.identifier.uuidString
        connectedPeripherals.removeValue(forKey: uuid)
        deviceConnectionStates[uuid] = "Disconnected"
        
        // Clear the peripheralName since we're no longer connected
        if let index = devices.firstIndex(where: { $0.uuid == uuid }) {
            devices[index].peripheralName = nil
        }
        
        addDeviceLogEntry("[INFO] Disconnected from device with UUID: \(uuid)", for: uuid)
    }

    private func getOrCreatePeripheralDelegate(for uuid: String) -> PeripheralDelegate {
        if let delegate = peripheralDelegates[uuid] { return delegate }
        let delegate = PeripheralDelegate(deviceUUID: uuid, bleManager: self)
        peripheralDelegates[uuid] = delegate
        return delegate
    }
    
    func readDescriptor(uuid: String) {
        // Find the connected peripheral and descriptor
        let connectedPeripherals = getConnectedPeripherals()
        for (deviceUUID, peripheral) in connectedPeripherals {
            if let services = peripheral.services {
                for service in services {
                    if let characteristics = service.characteristics {
                        for characteristic in characteristics {
                            if let descriptors = characteristic.descriptors {
                                for descriptor in descriptors {
                                    if descriptor.uuid.uuidString == uuid {
                                        // Perform the read operation
                                        peripheral.readValue(for: descriptor)
                                        
                                        // Log the read operation
                                        addDeviceLogEntry("[READ] Reading from descriptor \(uuid)", for: deviceUUID)
                                        return
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        
        // If we get here, the descriptor wasn't found
        addDeviceLogEntry("[ERROR] Descriptor \(uuid) not found for reading", for: uuid)
    }
    
    func writeDescriptor(uuid: String, value: String) {
        // Special handling for Client Characteristic Configuration descriptor
        if uuid.uppercased() == "2902" {
            addDeviceLogEntry("[ERROR] Client Characteristic Configuration descriptor (2902) cannot be written directly. Use the NOT button on the characteristic instead.", for: uuid)
            return
        }
        
        // Convert hex string to Data
        var writeData = Data()
        var index = value.startIndex
        while index < value.endIndex {
            let endIndex = value.index(index, offsetBy: 2, limitedBy: value.endIndex) ?? value.endIndex
            let hexByte = String(value[index..<endIndex])
            if let byte = UInt8(hexByte, radix: 16) {
                writeData.append(byte)
            }
            index = endIndex
        }
        
        // Find the connected peripheral and descriptor
        let connectedPeripherals = getConnectedPeripherals()
        for (_, peripheral) in connectedPeripherals {
            if let services = peripheral.services {
                for service in services {
                    if let characteristics = service.characteristics {
                        for characteristic in characteristics {
                            if let descriptors = characteristic.descriptors {
                                for descriptor in descriptors {
                                    if descriptor.uuid.uuidString == uuid {
                                        // Perform the write operation
                                        peripheral.writeValue(writeData, for: descriptor)
                                        
                                        // Log the write operation
                                        addDeviceLogEntry("[WRITE] Writing to descriptor \(uuid): HEX: \(value) (\(writeData.count) bytes)", for: uuid)
                                        return
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        
        // If we get here, the descriptor wasn't found
        addDeviceLogEntry("[ERROR] Descriptor \(uuid) not found for writing", for: uuid)
    }
    
    func writeCharacteristic(uuid: String, value: Data, for deviceUUID: String) {
        // Find the connected peripheral and characteristic
        guard let peripheral = connectedPeripherals[deviceUUID] else {
            addDeviceLogEntry("[ERROR] Device not connected for writing characteristic", for: deviceUUID)
            return
        }
        
        if let services = peripheral.services {
            for service in services {
                if let characteristics = service.characteristics {
                    for characteristic in characteristics {
                        if characteristic.uuid.uuidString.uppercased() == uuid.uppercased() {
                            // Perform the write operation
                            peripheral.writeValue(value, for: characteristic, type: .withResponse)
                            
                            // Log the write operation
                            let hexString = value.map { String(format: "%02X", $0) }.joined()
                            addDeviceLogEntry("[WRITE-REQUEST] Writing value to characteristic \(characteristic.uuid.uuidString): HEX=\(hexString) (\(value.count) bytes)", for: deviceUUID)
                            return
                        }
                    }
                }
            }
        }
        
        addDeviceLogEntry("[ERROR] Characteristic \(uuid) not found for writing", for: deviceUUID)
    }
    
    func enableNotificationForCharacteristic(uuid: String, for deviceUUID: String) {
        // Find the connected peripheral and characteristic
        guard let peripheral = connectedPeripherals[deviceUUID] else {
            addDeviceLogEntry("[ERROR] Device not connected for enabling notifications", for: deviceUUID)
            return
        }
        
        if let services = peripheral.services {
            for service in services {
                if let characteristics = service.characteristics {
                    for characteristic in characteristics {
                        if characteristic.uuid.uuidString.uppercased() == uuid.uppercased() {
                            // Enable notifications
                            peripheral.setNotifyValue(true, for: characteristic)
                            addDeviceLogEntry("[NOTIFY-REQUEST] Enabled notifications for characteristic \(characteristic.uuid.uuidString)", for: deviceUUID)
                            return
                        }
                    }
                }
            }
        }
        
        addDeviceLogEntry("[ERROR] Characteristic \(uuid) not found for enabling notifications", for: deviceUUID)
    }
    
    func registerVspTerminalCallback(for deviceUUID: String, callback: @escaping (Data) -> Void) {
        vspTerminalCallbacks[deviceUUID] = callback
    }
    
    func unregisterVspTerminalCallback(for deviceUUID: String) {
        vspTerminalCallbacks.removeValue(forKey: deviceUUID)
    }
    
    // MARK: - VSP Terminal Management
    
    func registerVspTerminal(for deviceUUID: String, serviceUUID: String) {
        if activeVspTerminals[deviceUUID] == nil {
            activeVspTerminals[deviceUUID] = Set<String>()
        }
        activeVspTerminals[deviceUUID]?.insert(serviceUUID)
        addDeviceLogEntry("[VSP-TERMINAL] VSP terminal registered for device \(deviceUUID), service \(serviceUUID)", for: deviceUUID)
    }
    
    func unregisterVspTerminal(for deviceUUID: String, serviceUUID: String) {
        activeVspTerminals[deviceUUID]?.remove(serviceUUID)
        if activeVspTerminals[deviceUUID]?.isEmpty == true {
            activeVspTerminals.removeValue(forKey: deviceUUID)
        }
        addDeviceLogEntry("[VSP-TERMINAL] VSP terminal unregistered for device \(deviceUUID), service \(serviceUUID)", for: deviceUUID)
    }
    
    func isVspTerminalActive(for deviceUUID: String, serviceUUID: String) -> Bool {
        return activeVspTerminals[deviceUUID]?.contains(serviceUUID) == true
    }
    
    // MARK: - Smart UUID Lookup Helper Methods
    
    func getServiceName(for uuid: String) -> String {
        if smartUuidLookup {
            return serviceNames[uuid.uppercased()] ?? 
                   vspServiceNames[uuid.uppercased()] ?? 
                   uuid
        } else {
            return uuid
        }
    }
    
    func getCharacteristicName(for uuid: String) -> String {
        if smartUuidLookup {
            return characteristicNames[uuid.uppercased()] ?? 
                   vspCharacteristicNames[uuid.uppercased()] ?? 
                   uuid
        } else {
            return uuid
        }
    }
    
    func getDescriptorName(for uuid: String) -> String {
        if smartUuidLookup {
            return descriptorNames[uuid.uppercased()] ?? uuid
        } else {
            return uuid
        }
    }
    
    func getCompanyName(for uuid: String) -> String? {
        if smartUuidLookup {
            return companyNames[uuid.uppercased()]
        } else {
            return nil
        }
    }
    
    func isVspService(for uuid: String) -> Bool {
        return vspServiceNames[uuid.uppercased()] != nil
    }
    
    func findVspRxCharacteristic(for serviceUUID: String, in deviceUUID: String) -> String? {
        guard let services = gattTables[deviceUUID] else { return nil }
        
        // Find the service
        guard let service = services.first(where: { $0.uuid.uppercased() == serviceUUID.uppercased() }) else { return nil }
        
        // Look for RX characteristic in the same service
        for characteristic in service.characteristics {
            let characteristicName = getCharacteristicName(for: characteristic.uuid)
            if characteristicName.contains("Rx") || characteristicName.contains("RX") {
                return characteristic.uuid
            }
        }
        
        return nil
    }
    
    func findVspTxCharacteristic(for serviceUUID: String, in deviceUUID: String) -> String? {
        guard let services = gattTables[deviceUUID] else { return nil }
        
        // Find the service
        guard let service = services.first(where: { $0.uuid.uppercased() == serviceUUID.uppercased() }) else { return nil }
        
        // Look for TX characteristic in the same service
        for characteristic in service.characteristics {
            let characteristicName = getCharacteristicName(for: characteristic.uuid)
            if characteristicName.contains("Tx") || characteristicName.contains("TX") {
                return characteristic.uuid
            }
        }
        
        return nil
    }
    
    func getServiceDataHex(for serviceUUID: String, in device: BleDevice) -> String {
        guard let serviceData = device.serviceData[serviceUUID] else { return "" }
        return serviceData.map { String(format: "%02X", $0) }.joined()
    }
    
    // MARK: - UUID Database Update Functions
    
    func updateUuidDatabases() {
        let baseURL = "https://raw.githubusercontent.com/NordicSemiconductor/bluetooth-numbers-database/refs/heads/master/v1/"
        let filesToUpdate = [
            "service_uuids.json",
            "characteristic_uuids.json", 
            "descriptor_uuids.json",
            "company_ids.json"
        ]
        
        isUpdatingDatabases = true
        updateProgress = "Starting update..."
        addLogEntry("[INFO] Starting UUID database update...")
        
        var completedFiles = 0
        let totalFiles = filesToUpdate.count
        
        for fileName in filesToUpdate {
            guard let url = URL(string: baseURL + fileName) else {
                addLogEntry("[ERROR] Invalid URL for \(fileName)")
                completedFiles += 1
                updateProgress = "Downloading... (\(completedFiles)/\(totalFiles) files)"
                continue
            }
            
            URLSession.shared.dataTask(with: url) { [weak self] data, response, error in
                DispatchQueue.main.async {
                    completedFiles += 1
                    
                    if let error = error {
                        self?.addLogEntry("[ERROR] Failed to download \(fileName): \(error.localizedDescription)")
                        self?.updateProgress = "Failed to download \(fileName)"
                        return
                    }
                    
                    guard let data = data else {
                        self?.addLogEntry("[ERROR] No data received for \(fileName)")
                        self?.updateProgress = "No data received for \(fileName)"
                        return
                    }
                    
                    // Save to Documents directory
                    if let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                        let fileURL = documentsPath.appendingPathComponent(fileName)
                        
                        do {
                            try data.write(to: fileURL)
                            self?.addLogEntry("[SUCCESS] Updated \(fileName)")
                            
                            // Reload the specific database
                            self?.reloadSpecificDatabase(fileName: fileName)
                            
                            self?.updateProgress = "Downloading... (\(completedFiles)/\(totalFiles) files)"
                        } catch {
                            self?.addLogEntry("[ERROR] Failed to save \(fileName): \(error.localizedDescription)")
                            self?.updateProgress = "Failed to save \(fileName)"
                        }
                    }
                    
                    // Check if all files are completed
                    if completedFiles >= totalFiles {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                            self?.isUpdatingDatabases = false
                            self?.updateProgress = "Successfully updated \(totalFiles) files"
                            
                            // Clear the success message after 3 seconds
                            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                                self?.updateProgress = ""
                            }
                            
                            self?.addLogEntry("[INFO] UUID database update completed")
                        }
                    }
                }
            }.resume()
        }
    }
    
    private func reloadSpecificDatabase(fileName: String) {
        switch fileName {
        case "service_uuids.json":
            self.serviceNames = BleDeviceManager.loadServiceNames()
        case "characteristic_uuids.json":
            self.characteristicNames = BleDeviceManager.loadCharacteristicNames()
        case "descriptor_uuids.json":
            self.descriptorNames = BleDeviceManager.loadDescriptorNames()
        case "company_ids.json":
            self.companyNames = BleDeviceManager.loadCompanyIdentifiers()
        default:
            break
        }
    }
    
    private func loadFromDocumentsOrBundle(fileName: String) -> Data? {
        // First try to load from Documents directory
        if let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            let fileURL = documentsPath.appendingPathComponent(fileName)
            if let data = try? Data(contentsOf: fileURL) {
                return data
            }
        }
        
        // Fallback to bundle
        guard let url = Bundle.main.url(forResource: fileName.replacingOccurrences(of: ".json", with: ""), withExtension: "json") else {
            return nil
        }
        return try? Data(contentsOf: url)
    }
    
    // MARK: - Internet Connectivity
    
    private func checkInternetConnectivity() {
        guard let url = URL(string: "https://www.apple.com") else { return }
        
        let task = URLSession.shared.dataTask(with: url) { [weak self] data, response, error in
            DispatchQueue.main.async {
                self?.isInternetAvailable = error == nil && (response as? HTTPURLResponse)?.statusCode == 200
            }
        }
        task.resume()
    }
    
    private func startInternetMonitoring() {
        // Use Network framework for more robust monitoring
        startNetworkMonitoring()
    }
    
    // MARK: - MQTT Gateway Methods
    
    // MARK: - JavaScript Scripting
    
    func testJavaScriptScript(deviceData: [String: Any]) -> String {
        guard !mqttJavaScriptScript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "Error: No JavaScript script provided.\n\nPlease enter a JavaScript script first."
        }
        
        // Create JavaScript context if needed
        if jsContext == nil {
            jsContext = JSContext()
        }
        
        do {
            // Convert device data to JSON string for JavaScript
            let inputJsonData = try JSONSerialization.data(withJSONObject: deviceData, options: [])
            let inputJsonString = String(data: inputJsonData, encoding: .utf8) ?? "{}"
            
            // Create the JavaScript function
            let jsFunction = """
                function processDeviceData(deviceData) {
                    \(mqttJavaScriptScript)
                }
                
                // Call the function with the device data and return the result
                var result = processDeviceData(JSON.parse('\(inputJsonString)'));
                if (result === undefined) {
                    // If no return statement, return null to skip publishing
                    result = null;
                } else if (result !== null) {
                    // Convert object to JSON string
                    result = JSON.stringify(result);
                }
                result;
            """
            
            // Execute the JavaScript
            let result = jsContext?.evaluateScript(jsFunction)
            
            // Check for JavaScript errors
            if let exception = jsContext?.exception {
                return "JavaScript Error: \(exception)"
            }
            
            // Check if the result is valid
            if let resultString = result?.toString() {
                if resultString == "null" {
                    return "Result: null (device would be filtered out)\n\nThis means the device would NOT be published to MQTT."
                } else if resultString == "undefined" {
                    return "Result: undefined (device would be filtered out)\n\nThis means the device would NOT be published to MQTT."
                } else {
                    // Try to parse as JSON for pretty printing
                    if let resultData = resultString.data(using: .utf8),
                       let resultDict = try? JSONSerialization.jsonObject(with: resultData) as? [String: Any],
                       let prettyJsonData = try? JSONSerialization.data(withJSONObject: resultDict, options: [.prettyPrinted]),
                       let prettyJsonString = String(data: prettyJsonData, encoding: .utf8) {
                        return "Result: \(prettyJsonString)\n\nThis device WOULD be published to MQTT."
                    } else {
                        return "Result: \(resultString)\n\nThis device WOULD be published to MQTT."
                    }
                }
            } else {
                return "Error: JavaScript did not return a valid result."
            }
            
        } catch {
            return "Error: Failed to execute JavaScript script: \(error.localizedDescription)"
        }
    }
    
    private func executeJavaScriptScript(deviceData: [String: Any]) -> [String: Any]? {
        guard !mqttJavaScriptScript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            // No script provided, return original data
            return deviceData
        }
        
        // Create JavaScript context if needed
        if jsContext == nil {
            jsContext = JSContext()
        }
        
        do {
            // Convert device data to JSON string for JavaScript
            let inputJsonData = try JSONSerialization.data(withJSONObject: deviceData, options: [])
            let inputJsonString = String(data: inputJsonData, encoding: .utf8) ?? "{}"
            
            // Create the JavaScript function
            let jsFunction = """
                function processDeviceData(deviceData) {
                    \(mqttJavaScriptScript)
                }
                
                // Call the function with the device data and return the result
                var result = processDeviceData(JSON.parse('\(inputJsonString)'));
                if (result === undefined) {
                    // If no return statement, return null to skip publishing
                    result = null;
                } else if (result !== null) {
                    // Convert object to JSON string
                    result = JSON.stringify(result);
                }
                result;
            """
            
            // Execute the JavaScript
            let result = jsContext?.evaluateScript(jsFunction)
            
            // Check for JavaScript errors
            if let exception = jsContext?.exception {
                addLogEntry("[JS-ERROR] JavaScript exception: \(exception)")
            }
            
            // Check if the result is valid JSON
            if let resultString = result?.toString() {
                // Check if result is null or undefined (should not publish)
                if resultString == "null" || resultString == "undefined" {
                    return nil
                }
                
                if let resultData = resultString.data(using: .utf8),
                   let resultDict = try? JSONSerialization.jsonObject(with: resultData) as? [String: Any] {
                    return resultDict
                } else {
                    addLogEntry("[JS-ERROR] JavaScript script did not return valid JSON: \(resultString)")
                    return deviceData // Fallback to original data
                }
            } else {
                addLogEntry("[JS-ERROR] JavaScript script did not return valid JSON")
                return deviceData // Fallback to original data
            }
            
        } catch {
            addLogEntry("[JS-ERROR] Failed to execute JavaScript script: \(error.localizedDescription)")
            return deviceData // Fallback to original data
        }
    }
    
    func startMqttGateway(host: String, port: String, useTls: Bool, username: String, password: String, clientId: String, topic: String) {
        guard let portInt = Int(port) else {
            addLogEntry("[MQTT-ERROR] Invalid port number: \(port)")
            return
        }
        
        guard isInternetAvailable else {
            addLogEntry("[MQTT-ERROR] Cannot start MQTT gateway: No internet connection")
            return
        }
        
        // Stop any existing connection (but don't log if we're starting fresh)
        if mqttEnabled {
            stopMqttGatewaySilently()
        }
        
        // Create MQTT client with appropriate connection type
        let endpoint: Endpoint
        if useTls {
            var options = TLSOptions()
            options.trust = .trustAll
            options.credential = try? .create(from: username, passwd: password)
            options.serverName = host
            options.minVersion = .v1_2
            options.falseStartEnable = true

            endpoint = Endpoint.tls(host: host, port: UInt16(portInt), tls: options)

        } else {

            endpoint = Endpoint.tcp(host: host, port: UInt16(portInt))
        }
        
        mqttClient = MQTTClient.V5(endpoint)
        mqttTopic = topic
        
        // Set up client configuration
        mqttClient?.config.keepAlive = 60
        mqttClient?.config.pingTimeout = 5
        mqttClient?.config.pingEnabled = true
        mqttClient?.delegateQueue = .main
        mqttClient?.delegate = self
        
        // TLS is configured in the endpoint for secure connections
        
        // Create identity with credentials
        mqttIdentity = Identity(clientId, username: username, password: password)
        
        mqttConnectionStatus = "Connecting..."
        mqttEnabled = true
        
        // Connect to broker
        mqttClient?.open(mqttIdentity!)
        
        addLogEntry("[MQTT-INFO] Attempting to connect to broker at \(host):\(port) (\(useTls ? "TLS" : "TCP"))")
    }
    
    func stopMqttGateway() {
        mqttPublishTimer?.invalidate()
        mqttPublishTimer = nil
        
        mqttClient?.close()
        mqttClient = nil
        
        mqttConnected = false
        mqttConnectionStatus = "Disconnected"
        mqttEnabled = false
        
        // Clear stored device data so next start will publish all devices
        lastPublishedDeviceData.removeAll()
        
        addLogEntry("[MQTT-INFO] MQTT gateway stopped")
    }
    
    private func stopMqttGatewaySilently() {
        mqttPublishTimer?.invalidate()
        mqttPublishTimer = nil
        
        mqttClient = nil
        
        mqttConnected = false
        mqttConnectionStatus = "Disconnected"
        mqttEnabled = false
        
        // Clear stored device data so next start will publish all devices
        lastPublishedDeviceData.removeAll()
    }
    
    private func startMqttPublishing(topic: String) {
        // Publish all current devices immediately
        publishAllDevicesToMqtt(topic: topic)
        
        // Note: Timer removed - now publishing happens in real-time when devices are updated
    }
    
    private func publishAllDevicesToMqtt(topic: String) {
        guard mqttConnected else {
            addLogEntry("[MQTT-ERROR] Cannot publish: MQTT not connected")
            return
        }
        
        guard isInternetAvailable else {
            addLogEntry("[MQTT-WARNING] Cannot publish: No internet connection")
            return
        }
        
        var publishedCount = 0
        
        // Publish each device as a separate message (only if data changed)
        for device in devices {
            var deviceDict: [String: Any] = [
                "deviceName": device.deviceName,
                "uuid": device.uuid,
                "rssi": device.rssi,
                "isConnectable": device.isConnectable,
                "txPower": device.txPower ?? "n/a",
                "manufacturerData": device.manufacturerData,
                "companyIdentifier": device.companyIdentifier,
                "advertisedServices": device.advertisedServices,
                "paired": device.paired,
                "timestamp": ISO8601DateFormatter().string(from: Date())
            ]
            
            // Add service data if available
            if !device.serviceData.isEmpty {
                var serviceDataDict: [String: String] = [:]
                for (serviceUUID, data) in device.serviceData {
                    serviceDataDict[serviceUUID] = data.map { String(format: "%02X", $0) }.joined()
                }
                deviceDict["serviceData"] = serviceDataDict
            }
            
            // Add company name if available
            if let companyName = companyNames[device.companyIdentifier] {
                deviceDict["companyName"] = companyName
            }
            
            // Execute JavaScript script if provided
            let processedDeviceData = executeJavaScriptScript(deviceData: deviceDict)
            
            // If JavaScript returned nil, don't publish this device
            guard let processedDeviceData = processedDeviceData else {
                return
            }
            
            do {
                // Create a hash of the current processed device data (excluding timestamp)
                var deviceDictForHash = processedDeviceData
                deviceDictForHash.removeValue(forKey: "timestamp")
                let hashData = try JSONSerialization.data(withJSONObject: deviceDictForHash, options: [])
                let currentHash = hashData.base64EncodedString()
                
                // Check if this device's data has changed
                let lastHash = lastPublishedDeviceData[device.uuid]
                if lastHash != currentHash {
                    // Data has changed, publish it
                    let jsonData = try JSONSerialization.data(withJSONObject: processedDeviceData, options: [.prettyPrinted])
                    let jsonString = String(data: jsonData, encoding: .utf8) ?? ""
                    
                    // Publish to MQTT broker
                    mqttClient?.publish(to: topic, payload: jsonString, qos: .atLeastOnce)
                    
                    // Log the published JSON
                    addLogEntry("[MQTT-INFO] Published device '\(device.deviceName)' to MQTT with message:")
                    let indentedJson = jsonString.components(separatedBy: "\n").map { "    \($0)" }.joined(separator: "\n")
                    addLogEntry(indentedJson)
                    
                    // Update the stored hash
                    lastPublishedDeviceData[device.uuid] = currentHash
                    publishedCount += 1
                }
            } catch {
                addLogEntry("[MQTT-ERROR] Failed to serialize device '\(device.deviceName)' to JSON: \(error.localizedDescription)")
            }
        }
        
        if publishedCount > 0 {
            addLogEntry("[MQTT-INFO] Published \(publishedCount) changed device messages to topic '\(topic)'")
        } else {
            addLogEntry("[MQTT-INFO] No device changes detected - nothing published")
        }
    }
    
    private func publishSingleDeviceToMqtt(device: BleDevice) {
        guard mqttConnected else {
            addLogEntry("[MQTT-ERROR] Cannot publish: MQTT not connected")
            return
        }
        
        guard isInternetAvailable else {
            addLogEntry("[MQTT-WARNING] Cannot publish: No internet connection")
            return
        }
        
        var deviceDict: [String: Any] = [
            "deviceName": device.deviceName,
            "uuid": device.uuid,
            "rssi": device.rssi,
            "isConnectable": device.isConnectable,
            "txPower": device.txPower ?? "n/a",
            "manufacturerData": device.manufacturerData,
            "companyIdentifier": device.companyIdentifier,
            "advertisedServices": device.advertisedServices,
            "paired": device.paired,
            "timestamp": ISO8601DateFormatter().string(from: Date())
        ]
        
        // Add service data if available
        if !device.serviceData.isEmpty {
            var serviceDataDict: [String: String] = [:]
            for (serviceUUID, data) in device.serviceData {
                serviceDataDict[serviceUUID] = data.map { String(format: "%02X", $0) }.joined()
            }
            deviceDict["serviceData"] = serviceDataDict
        }
        
        // Add company name if available
        if let companyName = companyNames[device.companyIdentifier] {
            deviceDict["companyName"] = companyName
        }
        
        // Execute JavaScript script if provided
        let processedDeviceData = executeJavaScriptScript(deviceData: deviceDict)
        
        // If JavaScript returned nil, don't publish this device
        guard let processedDeviceData = processedDeviceData else {
            return
        }
        
        do {
            let jsonData = try JSONSerialization.data(withJSONObject: processedDeviceData, options: [.prettyPrinted])
            let jsonString = String(data: jsonData, encoding: .utf8) ?? ""
            
            // Publish to MQTT broker
            mqttClient?.publish(to: mqttTopic, payload: jsonString, qos: .atLeastOnce)
            addLogEntry("[MQTT-INFO] Published device '\(device.deviceName)' to MQTT (real-time update):")
            let indentedJson = jsonString.components(separatedBy: "\n").map { "    \($0)" }.joined(separator: "\n")
            addLogEntry(indentedJson)
        } catch {
            addLogEntry("[MQTT-ERROR] Failed to serialize device '\(device.deviceName)' to JSON: \(error.localizedDescription)")
        }
    }
    
    func validateMqttSettings(host: String, port: String, useTls: Bool, username: String, password: String, clientId: String, topic: String) -> (isValid: Bool, errorMessage: String?) {
        // Validate host
        if host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return (false, "Broker host cannot be empty")
        }
        
        // Validate port
        guard let portInt = Int(port), portInt > 0, portInt <= 65535 else {
            return (false, "Port must be a number between 1 and 65535")
        }
        
        // Validate client ID
        if clientId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return (false, "Client ID cannot be empty")
        }
        
        // Validate topic
        if topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return (false, "Topic cannot be empty")
        }
        
        return (true, nil)
    }
}

class ConnectWindowDelegate: NSObject, NSWindowDelegate {
    let deviceUUID: String
    let onWindowClose: (String) -> Void
    let bleManager: BleDeviceManager
    private var hasClosed = false
    
    init(deviceUUID: String, bleManager: BleDeviceManager, onWindowClose: @escaping (String) -> Void) {
        self.deviceUUID = deviceUUID
        self.bleManager = bleManager
        self.onWindowClose = onWindowClose
        super.init()
    }
    
    func windowWillClose(_ notification: Notification) {
        guard !hasClosed else { return }
        hasClosed = true
        
        // Disconnect from the device when window is closed
        bleManager.disconnectFromDevice(uuid: deviceUUID)
        
        onWindowClose(deviceUUID)
    }
} 

class PeripheralDelegate: NSObject, CBPeripheralDelegate {
    let deviceUUID: String
    weak var bleManager: BleDeviceManager?
    private var discoveredServices: [GattService] = []
    private var charMap: [CBUUID: GattCharacteristic] = [:]
    
    init(deviceUUID: String, bleManager: BleDeviceManager) {
        self.deviceUUID = deviceUUID
        self.bleManager = bleManager
    }
    
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = peripheral.services else { return }
        discoveredServices = services.map { GattService(uuid: $0.uuid.uuidString, characteristics: []) }
        for service in services {
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }
    
    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let characteristics = service.characteristics else { return }
        let charList: [GattCharacteristic] = characteristics.map { cbChar in
            let props = Self.describeProperties(cbChar.properties)
            let gattChar = GattCharacteristic(uuid: cbChar.uuid.uuidString, properties: props, value: nil)
            charMap[cbChar.uuid] = gattChar
            return gattChar
        }
        if let idx = discoveredServices.firstIndex(where: { $0.uuid == service.uuid.uuidString }) {
            discoveredServices[idx].characteristics = charList
        }
        // Read values for readable characteristics
        for cbChar in characteristics where cbChar.properties.contains(.read) {
            peripheral.readValue(for: cbChar)
        }
        // Discover descriptors for each characteristic
        for cbChar in characteristics {
            peripheral.discoverDescriptors(for: cbChar)
        }
        bleManager?.gattTables[deviceUUID] = discoveredServices
    }
    
    func peripheral(_ peripheral: CBPeripheral, didDiscoverDescriptorsFor characteristic: CBCharacteristic, error: Error?) {
        guard let descriptors = characteristic.descriptors else { return }
        let descriptorList: [GattDescriptor] = descriptors.map { cbDesc in
            return GattDescriptor(uuid: cbDesc.uuid.uuidString, value: nil)
        }
        
        // Update the characteristic with its descriptors
        if let idxS = discoveredServices.firstIndex(where: { $0.characteristics.contains(where: { $0.uuid == characteristic.uuid.uuidString }) }),
           let idxC = discoveredServices[idxS].characteristics.firstIndex(where: { $0.uuid == characteristic.uuid.uuidString }) {
            discoveredServices[idxS].characteristics[idxC].descriptors = descriptorList
            bleManager?.gattTables[deviceUUID] = discoveredServices
        }
        
        // Read descriptor values
        for descriptor in descriptors {
            peripheral.readValue(for: descriptor)
        }
    }
    
    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor descriptor: CBDescriptor, error: Error?) {
        // Log any errors
        if let error = error {
            bleManager?.addDeviceLogEntry("[ERROR] Failed to read descriptor \(descriptor.uuid.uuidString): \(error.localizedDescription)", for: deviceUUID)
            return
        }
        
        // Update descriptor value in the GATT table
        if let characteristic = descriptor.characteristic,
           let idxS = discoveredServices.firstIndex(where: { $0.characteristics.contains(where: { $0.uuid == characteristic.uuid.uuidString }) }),
           let idxC = discoveredServices[idxS].characteristics.firstIndex(where: { $0.uuid == characteristic.uuid.uuidString }),
           let idxD = discoveredServices[idxS].characteristics[idxC].descriptors.firstIndex(where: { $0.uuid == descriptor.uuid.uuidString }) {
            discoveredServices[idxS].characteristics[idxC].descriptors[idxD].value = descriptor.value as? Data
            bleManager?.gattTables[deviceUUID] = discoveredServices
            
            // Log successful descriptor read
            if let value = descriptor.value as? Data {
                let hexString = value.map { String(format: "%02X", $0) }.joined()
                bleManager?.addDeviceLogEntry("[READ-RESPONSE] Read value from descriptor \(descriptor.uuid.uuidString): HEX=\(hexString) (\(value.count) bytes)", for: deviceUUID)
            } else {
                bleManager?.addDeviceLogEntry("[READ-RESPONSE] Read empty value from descriptor \(descriptor.uuid.uuidString)", for: deviceUUID)
            }
        }
    }
    
    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        if let idxS = discoveredServices.firstIndex(where: { $0.characteristics.contains(where: { $0.uuid == characteristic.uuid.uuidString }) }),
           let idxC = discoveredServices[idxS].characteristics.firstIndex(where: { $0.uuid == characteristic.uuid.uuidString }) {
            discoveredServices[idxS].characteristics[idxC].value = characteristic.value
            bleManager?.gattTables[deviceUUID] = discoveredServices
            
            // Log the value update
            if let value = characteristic.value {
                let hexString = value.map { String(format: "%02X", $0) }.joined()
                let asciiString = String(data: value, encoding: .ascii) ?? "non-printable"
                let logMessage: String
                
                if characteristic.isNotifying {
                    // Check if this characteristic supports indications
                    if characteristic.properties.contains(.indicate) {
                        logMessage = "[INDICATION] Received indication from characteristic \(characteristic.uuid.uuidString): HEX=\(hexString), ASCII='\(asciiString)' (\(value.count) bytes)"
                    } else {
                        logMessage = "[NOTIFICATION] Received notification from characteristic \(characteristic.uuid.uuidString): HEX=\(hexString), ASCII='\(asciiString)' (\(value.count) bytes)"
                    }
                } else {
                    logMessage = "[READ-RESPONSE] Read value from characteristic \(characteristic.uuid.uuidString): HEX=\(hexString), ASCII='\(asciiString)' (\(value.count) bytes)"
                }
                
                bleManager?.addDeviceLogEntry(logMessage, for: deviceUUID)
                
                // If this is a notification and we have a VSP terminal callback, send the data
                if characteristic.isNotifying, let bleManager = bleManager {
                    bleManager.vspTerminalCallbacks[deviceUUID]?(value)
                    
                    // Increment notification counter for UI animation
                    let characteristicKey = characteristic.uuid.uuidString
                    bleManager.notificationCounters[characteristicKey, default: 0] += 1
                }
            } else {
                let logMessage: String
                if characteristic.isNotifying {
                    // Check if this characteristic supports indications
                    if characteristic.properties.contains(.indicate) {
                        logMessage = "[INDICATION] Received empty indication from characteristic \(characteristic.uuid.uuidString)"
                    } else {
                        logMessage = "[NOTIFICATION] Received empty notification from characteristic \(characteristic.uuid.uuidString)"
                    }
                } else {
                    logMessage = "[READ-RESPONSE] Read empty value from characteristic \(characteristic.uuid.uuidString)"
                }
                bleManager?.addDeviceLogEntry(logMessage, for: deviceUUID)
                
                // If this is a notification/indication (even with empty value), increment counter
                if characteristic.isNotifying, let bleManager = bleManager {
                    let characteristicKey = characteristic.uuid.uuidString
                    bleManager.notificationCounters[characteristicKey, default: 0] += 1
                }
            }
        }
    }
    
    static func describeProperties(_ props: CBCharacteristicProperties) -> [String] {
        var arr: [String] = []
        if props.contains(.read) { arr.append("RD") }
        if props.contains(.write) { arr.append("WR") }
        if props.contains(.writeWithoutResponse) { arr.append("WRr") }
        if props.contains(.notify) { arr.append("NOT") }
        if props.contains(.indicate) { arr.append("IND") }
        return arr
    }
}

// MARK: - MQTTDelegate
extension BleDeviceManager: MQTTDelegate {
    func mqtt(_ mqtt: MQTTClient, didUpdate status: Status, prev: Status) {
        DispatchQueue.main.async {
            // Convert status to string for logging
            let statusString = String(describing: status)
            let prevString = String(describing: prev)
            
            // Check if connected based on string representation
            if statusString.contains("opened") {
                self.mqttConnected = true
                self.mqttConnectionStatus = "Connected"
                self.addLogEntry("[MQTT-INFO] Successfully connected to MQTT broker")
                // Start publishing all current devices
                self.startMqttPublishing(topic: self.mqttTopic)
            } else if statusString.contains("closed") {
                self.mqttConnected = false
                self.mqttEnabled = false
                // Set status to "Disconnected" for normal disconnections
                // This will be overridden by "Error" if there was an actual error
                self.mqttConnectionStatus = "Disconnected"
                self.addLogEntry("[MQTT-INFO] Disconnected from MQTT broker")
            } else if statusString.contains("opening") {
                self.mqttConnectionStatus = "Connecting..."
                self.addLogEntry("[MQTT-INFO] Connecting to MQTT broker...")
            } else {
                self.mqttConnectionStatus = "Unknown"
                self.addLogEntry("[MQTT-INFO] MQTT status changed: \(prevString) -> \(statusString)")
            }
        }
    }
    
    func mqtt(_ mqtt: MQTTClient, didReceive error: any Error) {
        DispatchQueue.main.async {
            self.mqttConnected = false
            self.mqttEnabled = false
            self.mqttConnectionStatus = "Error"
            self.addLogEntry("[MQTT-ERROR] MQTT error: \(error.localizedDescription)")
        }
    }
    
    func mqtt(_ mqtt: MQTTClient, didReceive message: Message) {
        // We don't need to handle incoming messages for this use case
        // but we need to implement this method for the protocol
    }
}

// MARK: - Network Monitoring
extension BleDeviceManager {
    func startNetworkMonitoring() {
        networkMonitor = NWPathMonitor()
        networkMonitor?.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                self?.handleNetworkPathUpdate(path)
            }
        }
        networkMonitor?.start(queue: networkQueue)
    }
    
    func stopNetworkMonitoring() {
        networkMonitor?.cancel()
        networkMonitor = nil
    }
    
    private func handleNetworkPathUpdate(_ path: NWPath) {
        let wasAvailable = isInternetAvailable
        isInternetAvailable = path.status == .satisfied
        
        // Log network status changes
        if wasAvailable != isInternetAvailable {
            if isInternetAvailable {
                addLogEntry("[NETWORK-INFO] Internet connection restored")
            } else {
                addLogEntry("[NETWORK-WARNING] Internet connection lost")
            }
        }
        
        // Handle MQTT connection when network is lost
        if !isInternetAvailable && mqttEnabled && mqttConnected {
            addLogEntry("[MQTT-WARNING] Network connection lost, MQTT connection may be affected")
            // Force disconnect MQTT when network is lost
            DispatchQueue.main.async {
                self.mqttConnected = false
                self.mqttEnabled = false
                self.mqttConnectionStatus = "Network Error"
                self.addLogEntry("[MQTT-ERROR] MQTT disconnected due to network loss")
            }
        }
    }
}
