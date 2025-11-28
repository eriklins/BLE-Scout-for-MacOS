//
//  ConnectWindow.swift
//  BLE-Scout
//
//  Created by Erik Lins on 25.07.25.
//

import SwiftUI
import AppKit
import CoreBluetooth

// Custom view for displaying UUIDs with highlighted digits 4-7
struct HighlightedUUIDView: View {
    let uuid: String
    let displayName: String
    
    var body: some View {
        if displayName != uuid {
            // Show alternative name with UUID in tooltip
            Text(displayName)
                .help("UUID: \(uuid)")
        } else {
            // Only highlight if UUID is 128-bit (36 characters including dashes)
            if uuid.count == 36 {
                // Show UUID with highlighted digits 4-7
                HStack(spacing: 0) {
                    // First 4 characters (digits 0-3)
                    Text(String(uuid.prefix(4)))
                    
                    // Next 4 characters (digits 4-7) - highlighted
                    Text(String(uuid[uuid.index(uuid.startIndex, offsetBy: 4)..<uuid.index(uuid.startIndex, offsetBy: 8)]))
                        .foregroundColor(.cyan)
                        .fontWeight(.bold)
                    
                    // Remaining characters (digits 8+)
                    Text(String(uuid[uuid.index(uuid.startIndex, offsetBy: 8)...]))
                }
                .help("UUID: \(uuid)")
            } else {
                // Show UUID without highlighting for 16-bit or other lengths
                Text(uuid)
                    .help("UUID: \(uuid)")
            }
        }
    }
}

struct GattDescriptorRow: View {
    let descriptor: GattDescriptor
    @ObservedObject var bleManager: BleDeviceManager
    let deviceUUID: String
    let serviceUUID: String
    let parentCharacteristic: GattCharacteristic
    @State private var textValue: String = ""
    @FocusState private var isFocused: Bool
    
    var isVspTerminalActive: Bool {
        bleManager.isVspTerminalActive(for: deviceUUID, serviceUUID: serviceUUID)
    }
    
    var isVspCharacteristic: Bool {
        let characteristicName = bleManager.getCharacteristicName(for: parentCharacteristic.uuid)
        return characteristicName.contains("Rx") || characteristicName.contains("RX") || 
               characteristicName.contains("Tx") || characteristicName.contains("TX")
    }
    
    var shouldDisableControls: Bool {
        isVspTerminalActive && isVspCharacteristic
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                let descriptorName = bleManager.getDescriptorName(for: descriptor.uuid)
                HighlightedUUIDView(uuid: descriptor.uuid, displayName: descriptorName)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                if shouldDisableControls {
                    Text("(VSP Active)")
                        .font(.caption)
                        .foregroundColor(.orange)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.2))
                        .cornerRadius(4)
                }
                Spacer()
                // Most descriptors are both readable and writable
                Button("RD") {
                    bleManager.readDescriptor(uuid: descriptor.uuid)
                }
                .font(.caption)
                .padding(2)
                .buttonStyle(.borderedProminent)
                .tint(.mint)
                .disabled(shouldDisableControls)
                Button("WR") {
                    bleManager.writeDescriptor(uuid: descriptor.uuid, value: textValue)
                }
                .font(.caption)
                .padding(2)
                .buttonStyle(.borderedProminent)
                .tint(.cyan)
                .disabled(descriptor.uuid.uppercased() == "2902" || shouldDisableControls) // Disable for Client Characteristic Configuration
            }
            
            // Always show the TextField for value entry, even if value is nil
            let hexString = descriptor.value?.map { String(format: "%02X", $0) }.joined() ?? ""
            
            HStack(spacing: 8) {
                TextField("", text: $textValue)
                    .textFieldStyle(.roundedBorder)
                    .font(.subheadline)
                    .frame(maxWidth: 150) // Limit width to make it shorter
                    .disabled(descriptor.uuid.uppercased() == "2902" || shouldDisableControls) // Disable for Client Characteristic Configuration
                    .focused($isFocused)
                    .onAppear {
                        if textValue.isEmpty {
                            textValue = hexString
                        }
                    }
                    .onChange(of: descriptor.value) { oldValue, newValue in
                        if let newValue = newValue {
                            let newHexString = newValue.map { String(format: "%02X", $0) }.joined()
                            textValue = newHexString
                        }
                    }
                    .onChange(of: textValue) { oldValue, newValue in
                        if !newValue.isEmpty {
                            // Hex input validation for writable descriptors
                            let filtered = newValue.filter { "0123456789ABCDEFabcdef".contains($0) }
                            if filtered != newValue {
                                textValue = filtered.uppercased()
                            }
                        }
                    }
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.leading, 16)
    }
}

struct GattCharacteristicRow: View {
    let characteristic: GattCharacteristic
    @ObservedObject var bleManager: BleDeviceManager
    let deviceUUID: String
    let serviceUUID: String
    @State private var showAscii: Bool = false
    @State private var textValue: String = ""
    @State private var originalHexValue: String = ""
    @State private var notificationReceived: Bool = false
    @State private var notificationEnabled: Bool = false
    @State private var indicationEnabled: Bool = false
    @FocusState private var isFocused: Bool
    
    // Computed property to get notification count for this characteristic
    private var notificationCount: Int {
        bleManager.notificationCounters[characteristic.uuid, default: 0]
    }
    
    var isWriteable: Bool {
        characteristic.properties.contains("WR") || characteristic.properties.contains("WRr")
    }
    
    var isVspTerminalActive: Bool {
        bleManager.isVspTerminalActive(for: deviceUUID, serviceUUID: serviceUUID)
    }
    
    var isVspCharacteristic: Bool {
        let characteristicName = bleManager.getCharacteristicName(for: characteristic.uuid)
        return characteristicName.contains("Rx") || characteristicName.contains("RX") || 
               characteristicName.contains("Tx") || characteristicName.contains("TX")
    }
    
    var shouldDisableControls: Bool {
        isVspTerminalActive && isVspCharacteristic
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                let characteristicName = bleManager.getCharacteristicName(for: characteristic.uuid)
                HighlightedUUIDView(uuid: characteristic.uuid, displayName: characteristicName)
                    //.bold()
                if shouldDisableControls {
                    Text("(VSP Active)")
                        .font(.caption)
                        .foregroundColor(.orange)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.2))
                        .cornerRadius(4)
                }
                Spacer()
                ForEach(characteristic.properties, id: \.self) { prop in
                    if prop == "WR" || prop == "WRr" {
                        Button(prop) {
                            bleManager.writeCharacteristic(uuid: characteristic.uuid, value: textValue, ascii: showAscii, writeType: prop)
                        }
                        .font(.caption)
                        .padding(4)
                        .buttonStyle(.borderedProminent)
                        .tint(.cyan)
                        .disabled(!isWriteable || shouldDisableControls)
                    } else if prop == "RD" {
                        Button(prop) {
                            bleManager.readCharacteristic(uuid: characteristic.uuid)
                        }
                        .font(.caption)
                        .padding(4)
                        .buttonStyle(.borderedProminent)
                        .tint(.mint)
                        .disabled(shouldDisableControls)
                    } else if prop == "NOT" {
                        Button(prop) {
                            notificationEnabled.toggle()
                            bleManager.toggleNotification(uuid: characteristic.uuid)
                        }
                        .font(.caption)
                        .padding(4)
                        .buttonStyle(.borderedProminent)
                        .tint(notificationEnabled ? .purple : .indigo)
                        .disabled(shouldDisableControls)
                    } else if prop == "IND" {
                        Button(prop) {
                            indicationEnabled.toggle()
                            bleManager.toggleIndication(uuid: characteristic.uuid)
                        }
                        .font(.caption)
                        .padding(4)
                        .buttonStyle(.borderedProminent)
                        .tint(indicationEnabled ? .purple : .indigo)
                        .disabled(shouldDisableControls)
                    } else {
                        Text(prop)
                            .font(.caption)
                            .padding(4)
                            .background(Color.gray.opacity(0.2))
                            .cornerRadius(4)
                    }
                }
            }
            // Always show the TextField for value entry, even if value is nil
            let hexString = characteristic.value?.map { String(format: "%02X", $0) }.joined() ?? ""
            
            HStack(spacing: 8) {
                ZStack {
                    TextField("", text: $textValue)
                        .textFieldStyle(.roundedBorder)
                        .font(.body)
                        .disabled(!isWriteable || shouldDisableControls)
                        .focused($isFocused)
                        .background(notificationReceived ? Color.orange.opacity(0.4) : Color.clear)
                        .animation(.easeInOut(duration: 0.2), value: notificationReceived)
                    
                    // Invisible overlay for context menu on disabled TextFields
                    if !isWriteable || shouldDisableControls {
                        Color.clear
                            .contentShape(Rectangle())
                            .contextMenu {
                                Button("Copy as Hex") {
                                    let hexString = characteristic.value?.map { String(format: "%02X", $0) }.joined() ?? ""
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(hexString, forType: .string)
                                }
                                .disabled(characteristic.value == nil)
                                
                                Button("Copy as ASCII") {
                                    if let value = characteristic.value {
                                        let asciiString = GattTableView.asciiString(from: value)
                                        NSPasteboard.general.clearContents()
                                        NSPasteboard.general.setString(asciiString, forType: .string)
                                    }
                                }
                                .disabled(characteristic.value == nil)
                            }
                    }
                }
                .onAppear {
                    if textValue.isEmpty {
                        textValue = hexString
                        originalHexValue = hexString
                    }
                    // Initialize notification and indication state from peripheral
                    notificationEnabled = bleManager.isNotificationEnabled(uuid: characteristic.uuid)
                    indicationEnabled = bleManager.isNotificationEnabled(uuid: characteristic.uuid)
                }
                .onChange(of: characteristic.value) { oldValue, newValue in
                    if let newValue = newValue {
                        let newHexString = newValue.map { String(format: "%02X", $0) }.joined()
                        let newAsciiString = GattTableView.asciiString(from: newValue)
                        let newDisplayString = showAscii ? newAsciiString : newHexString
                        textValue = newDisplayString
                        originalHexValue = newHexString
                    }
                }
                .onChange(of: notificationCount) { oldCount, newCount in
                    // Trigger animation for every notification/indication, regardless of value change
                    if newCount > oldCount && (notificationEnabled || indicationEnabled) {
                        notificationReceived = true
                        // Clear the highlight after a delay
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                            notificationReceived = false
                        }
                    }
                }
                .onChange(of: showAscii) { oldValue, newValue in
                    if oldValue != newValue {
                        if !textValue.isEmpty {
                            // Convert current text between hex and ASCII
                            if newValue {
                                // Converting from hex to ASCII
                                let hexData = textValue.replacingOccurrences(of: " ", with: "")
                                var data = Data()
                                var index = hexData.startIndex
                                while index < hexData.endIndex {
                                    let endIndex = hexData.index(index, offsetBy: 2, limitedBy: hexData.endIndex) ?? hexData.endIndex
                                    let hexByte = String(hexData[index..<endIndex])
                                    if let byte = UInt8(hexByte, radix: 16) {
                                        data.append(byte)
                                    }
                                    index = endIndex
                                }
                                textValue = GattTableView.asciiString(from: data)
                            } else {
                                // Converting from ASCII to hex - use the original hex value if available
                                if !originalHexValue.isEmpty {
                                    textValue = originalHexValue
                                } else {
                                    // Fallback: convert ASCII to hex (may lose non-printable chars)
                                    let asciiData = textValue.data(using: .ascii) ?? Data()
                                    textValue = asciiData.map { String(format: "%02X", $0) }.joined()
                                }
                            }
                        } else {
                            // If text field is empty, use the original characteristic value
                            let currentHexString = characteristic.value?.map { String(format: "%02X", $0) }.joined() ?? ""
                            let currentAsciiString = GattTableView.asciiString(from: characteristic.value ?? Data())
                            textValue = newValue ? currentAsciiString : currentHexString
                            originalHexValue = currentHexString
                        }
                    }
                }
                .onChange(of: textValue) { oldValue, newValue in
                    if !showAscii {
                        // Hex mode: only allow valid hex characters
                        let filtered = newValue.filter { "0123456789ABCDEFabcdef".contains($0) }
                        if filtered != newValue {
                            textValue = filtered.uppercased()
                        }
                        // Update original hex value when user edits in hex mode
                        if !newValue.isEmpty {
                            originalHexValue = newValue
                        }
                    }
                }
                Toggle("ASCII", isOn: $showAscii)
                    .toggleStyle(.checkbox)
                    .font(.caption)
            }
            
            // Show descriptors if any exist
            if !characteristic.descriptors.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(characteristic.descriptors) { descriptor in
                        GattDescriptorRow(descriptor: descriptor, bleManager: bleManager, deviceUUID: deviceUUID, serviceUUID: serviceUUID, parentCharacteristic: characteristic)
                    }
                }
            }
        }
        .padding(8)
        .background(Color(.systemFill).opacity(0.5))
        .cornerRadius(8)
    }
}

struct GattTableView: View {
    let gattServices: [GattService]
    @ObservedObject var bleManager: BleDeviceManager
    let deviceUUID: String
    @Binding var showVspTerminal: Bool
    @Binding var selectedVspServiceUUID: String
    
    static func asciiString(from data: Data) -> String {
        var result = ""
        for byte in data {
            if byte >= 32 && byte <= 126 {
                // Printable ASCII character
                result.append(Character(UnicodeScalar(byte)))
            } else {
                // Non-printable character - show as square symbol
                result.append("□")
            }
        }
        return result
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(gattServices) { service in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        let serviceName = bleManager.getServiceName(for: service.uuid)
                        HighlightedUUIDView(uuid: service.uuid, displayName: serviceName)
                            .font(.headline)
                        Spacer()
                        if bleManager.isVspService(for: service.uuid) {
                            Button("VSP Terminal") {
                                showVspTerminal = true
                                selectedVspServiceUUID = service.uuid
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.orange)
                            .disabled(bleManager.isVspTerminalActive(for: deviceUUID, serviceUUID: service.uuid))
                        }
                    }
                    ForEach(service.characteristics) { characteristic in
                        GattCharacteristicRow(characteristic: characteristic, bleManager: bleManager, deviceUUID: deviceUUID, serviceUUID: service.uuid)
                    }
                }
                .padding()
                .background(Color(.systemFill).opacity(0.5))
                .cornerRadius(8)
            }
        }
    }
}

struct ConnectWindow: View {
    let device: BleDevice
    @ObservedObject var bleManager: BleDeviceManager
    var onClose: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var logOutput: String = ""
    @State private var showVspTerminal: Bool = false
    @State private var selectedVspServiceUUID: String = ""
    
    var connectionStatus: String {
        bleManager.deviceConnectionStates[device.uuid] ?? "Unknown"
    }
    
    var gattServices: [GattService] {
        bleManager.gattTables[device.uuid] ?? []
    }
    
    // Computed property to get the current device data
    var currentDevice: BleDevice? {
        bleManager.devices.first { $0.uuid == device.uuid }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Fixed Header Section
            VStack(spacing: 16) {
                // Header
                VStack(alignment: .leading, spacing: 8) {
                    HStack{
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(currentDevice?.peripheralName ?? device.deviceName)")
                                .font(.title)
                                .fontWeight(.bold)
                                .foregroundColor(.blue)
                            
                            // Show both names if they're different
                            if let peripheralName = currentDevice?.peripheralName, peripheralName != device.deviceName {
                                Text("Advertised Local Name: \(device.deviceName)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        Spacer()
                        Button("Close") {
                            closeWindow()
                        }
                        .buttonStyle(.bordered)
                    }
                    Text("UUID: \(device.uuid)")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                
                Divider()
                
                // Connection Status
                VStack(alignment: .leading, spacing: 8) {
                    Text("Status")
                        .font(.title3)
                        .fontWeight(.bold)
                    
                    HStack {
                        Circle()
                            .fill(connectionStatus == "Connected" ? Color.green : (connectionStatus == "Connecting..." ? Color.yellow : (connectionStatus == "Disconnecting..." ? Color.orange : Color.red)))
                            .frame(width: 12, height: 12)
                        Text(connectionStatus)
                            .font(.body)
                        Spacer()
                        if connectionStatus == "Connected" {
                            let mtu = bleManager.getDeviceMTU(uuid: device.uuid)
                            Text("MTU Size: \(mtu)")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Button(action: {
                            if connectionStatus == "Connected" {
                                disconnectFromDevice()
                            } else if connectionStatus == "Disconnected" || connectionStatus == "Failed" {
                                reconnectToDevice()
                            }
                        }) {
                            Text(connectionStatus == "Connected" ? "Disconnect" : "Connect")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(connectionStatus == "Connected" ? .red : .blue)
                        .disabled(connectionStatus == "Connecting..." || connectionStatus == "Disconnecting...")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                
                Divider()
            }
            .padding()
            
            // Scrollable Content Area
            ScrollView {
                VStack(spacing: 16) {
                    // GATT Table
                    if connectionStatus == "Connected" && !gattServices.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("GATT Table")
                                .font(.title3)
                                .fontWeight(.bold)
                                .padding(.bottom, 2)
                            GattTableView(gattServices: gattServices, bleManager: bleManager, deviceUUID: device.uuid, showVspTerminal: $showVspTerminal, selectedVspServiceUUID: $selectedVspServiceUUID)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal)
                    }
                    
                    Divider()
                    
                    // Log Output
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Connection Log")
                            .font(.title3)
                            .fontWeight(.bold)
                        ScrollView([.horizontal, .vertical]) {
                            ScrollViewReader { proxy in
                                Text(logOutput)
                                    .font(.system(.body, design: .monospaced))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(4)
                                    .textSelection(.enabled)
                                    .id("logBottom")
                                    .onChange(of: logOutput) { _, _ in
                                        withAnimation(.easeOut(duration: 0.1)) {
                                            proxy.scrollTo("logBottom", anchor: .bottomLeading)
                                        }
                                    }
                            }
                        }
                        .frame(height: 200)
                        .cornerRadius(8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)
                }
            }
        }
        .frame(minWidth: 500, minHeight: 500, idealHeight: 800)
        .onAppear {
            logOutput = "[INFO] Connect window opened for device: \(currentDevice?.peripheralName ?? device.deviceName)\n" + bleManager.getDeviceLog(uuid: device.uuid)
            bleManager.connectToDevice(uuid: device.uuid)
        }
        .onReceive(bleManager.$deviceLogs) { logs in
            logOutput = "[INFO] Connect window opened for device: \(currentDevice?.peripheralName ?? device.deviceName)\n" + (logs[device.uuid] ?? "")
        }
        .onReceive(bleManager.$devices) { _ in
            // This will trigger a UI update when the devices array changes
            // The currentDevice computed property will automatically get the latest data
        }
        .onChange(of: showVspTerminal) { _, newValue in
            if newValue {
                openVspTerminalWindow()
                showVspTerminal = false
            }
        }
    }
    
    private func disconnectFromDevice() {
        bleManager.disconnectFromDevice(uuid: device.uuid)
    }
    
    private func reconnectToDevice() {
        bleManager.connectToDevice(uuid: device.uuid)
    }
    
    private func closeWindow() {
        bleManager.disconnectFromDevice(uuid: device.uuid)
        onClose?()
    }
    
    private func openVspTerminalWindow() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        let serviceName = bleManager.getServiceName(for: selectedVspServiceUUID)
        window.title = "VSP Terminal - \(currentDevice?.peripheralName ?? device.deviceName) (\(serviceName))"
        window.minSize = NSSize(width: 600, height: 400)
        window.setFrameAutosaveName("VspTerminalWindow")
        
        let hostingController = NSHostingController(rootView: VspTerminalWindow(device: device, serviceUUID: selectedVspServiceUUID, bleManager: bleManager))
        window.contentView = hostingController.view
        
        let windowController = NSWindowController(window: window)
        windowController.showWindow(nil)
        window.center()
    }
}

struct WindowResizer: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            if let window = view.window {
                window.styleMask.insert(.resizable)
                window.minSize = NSSize(width: 500, height: 400)
            }
        }
        return view
    }
    
    func updateNSView(_ nsView: NSView, context: Context) {}
}

extension BleDeviceManager {
    func writeCharacteristic(uuid: String, value: String, ascii: Bool, writeType: String) {
        // Convert text value to Data
        var writeData: Data
        if ascii {
            writeData = value.data(using: .ascii) ?? Data()
        } else {
            // Convert hex string to Data
            writeData = Data()
            var index = value.startIndex
            while index < value.endIndex {
                let endIndex = value.index(index, offsetBy: 2, limitedBy: value.endIndex) ?? value.endIndex
                let hexByte = String(value[index..<endIndex])
                if let byte = UInt8(hexByte, radix: 16) {
                    writeData.append(byte)
                }
                index = endIndex
            }
        }
        
        // Find the connected peripheral and characteristic
        let connectedPeripherals = getConnectedPeripherals()
        for (deviceUUID, peripheral) in connectedPeripherals {
            if let services = peripheral.services {
                for service in services {
                    if let characteristics = service.characteristics {
                        for characteristic in characteristics {
                            if characteristic.uuid.uuidString == uuid {
                                // Perform the write operation
                                let cbWriteType: CBCharacteristicWriteType = (writeType == "WR") ? .withResponse : .withoutResponse
                                peripheral.writeValue(writeData, for: characteristic, type: cbWriteType)
                                
                                // Log the write operation
                                let dataInfo = ascii ? "ASCII: '\(value)'" : "HEX: \(value)"
                                addDeviceLogEntry("[WRITE] Writing to characteristic \(uuid): \(dataInfo) using \(writeType) (\(writeData.count) bytes)", for: deviceUUID)
                                return
                            }
                        }
                    }
                }
            }
        }
        
        // If we get here, the characteristic wasn't found
        addDeviceLogEntry("[ERROR] Characteristic \(uuid) not found for writing", for: uuid)
    }
    
    func readCharacteristic(uuid: String) {
        // Find the connected peripheral and characteristic
        let connectedPeripherals = getConnectedPeripherals()
        for (deviceUUID, peripheral) in connectedPeripherals {
            if let services = peripheral.services {
                for service in services {
                    if let characteristics = service.characteristics {
                        for characteristic in characteristics {
                            if characteristic.uuid.uuidString == uuid {
                                // Perform the read operation
                                peripheral.readValue(for: characteristic)
                                
                                // Log the read operation
                                addDeviceLogEntry("[READ] Reading from characteristic \(uuid)", for: deviceUUID)
                                return
                            }
                        }
                    }
                }
            }
        }
        
        // If we get here, the characteristic wasn't found
        addDeviceLogEntry("[ERROR] Characteristic \(uuid) not found for reading", for: uuid)
    }
    
    func toggleNotification(uuid: String) {
        // Find the connected peripheral and characteristic
        let connectedPeripherals = getConnectedPeripherals()
        for (deviceUUID, peripheral) in connectedPeripherals {
            if let services = peripheral.services {
                for service in services {
                    if let characteristics = service.characteristics {
                        for characteristic in characteristics {
                            if characteristic.uuid.uuidString == uuid {
                                let isEnabled = isNotificationEnabled(uuid: uuid)
                                if isEnabled {
                                    // Disable notifications
                                    peripheral.setNotifyValue(false, for: characteristic)
                                    addDeviceLogEntry("[NOTIFY] Disabled notifications for characteristic \(uuid) (was enabled)", for: deviceUUID)
                                } else {
                                    // Enable notifications
                                    peripheral.setNotifyValue(true, for: characteristic)
                                    addDeviceLogEntry("[NOTIFY] Enabled notifications for characteristic \(uuid) (was disabled)", for: deviceUUID)
                                }
                                return
                            }
                        }
                    }
                }
            }
        }
        
        // If we get here, the characteristic wasn't found
        addDeviceLogEntry("[ERROR] Characteristic \(uuid) not found for notification toggle", for: uuid)
    }
    
    func toggleIndication(uuid: String) {
        // Find the connected peripheral and characteristic
        let connectedPeripherals = getConnectedPeripherals()
        for (deviceUUID, peripheral) in connectedPeripherals {
            if let services = peripheral.services {
                for service in services {
                    if let characteristics = service.characteristics {
                        for characteristic in characteristics {
                            if characteristic.uuid.uuidString == uuid {
                                let isEnabled = isNotificationEnabled(uuid: uuid)
                                if isEnabled {
                                    // Disable indications
                                    peripheral.setNotifyValue(false, for: characteristic)
                                    addDeviceLogEntry("[INDICATE] Disabled indications for characteristic \(uuid) (was enabled)", for: deviceUUID)
                                } else {
                                    // Enable indications
                                    peripheral.setNotifyValue(true, for: characteristic)
                                    addDeviceLogEntry("[INDICATE] Enabled indications for characteristic \(uuid) (was disabled)", for: deviceUUID)
                                }
                                return
                            }
                        }
                    }
                }
            }
        }
        
        // If we get here, the characteristic wasn't found
        addDeviceLogEntry("[ERROR] Characteristic \(uuid) not found for indication toggle", for: uuid)
    }
    
    func isNotificationEnabled(uuid: String) -> Bool {
        // Find the connected peripheral and characteristic
        let connectedPeripherals = getConnectedPeripherals()
        for (_, peripheral) in connectedPeripherals {
            if let services = peripheral.services {
                for service in services {
                    if let characteristics = service.characteristics {
                        for characteristic in characteristics {
                            if characteristic.uuid.uuidString == uuid {
                                return characteristic.isNotifying
                            }
                        }
                    }
                }
            }
        }
        return false
    }
}

