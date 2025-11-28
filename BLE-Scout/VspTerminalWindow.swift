//
//  VspTerminalWindow.swift
//  BLE-Scout
//
//  Created by Erik Lins on 02.08.25.
//

import SwiftUI
import SwiftTerm
import Foundation

struct VspTerminalWindow: View {
    let device: BleDevice
    let serviceUUID: String
    @ObservedObject var bleManager: BleDeviceManager
    @Environment(\.dismiss) private var dismiss
    
    // Computed property to get the current device data
    var currentDevice: BleDevice? {
        bleManager.devices.first { $0.uuid == device.uuid }
    }
    @State private var receivedData: String = ""
    @State private var commandInput: String = ""
    @State private var lineEnding: LineEnding = .none
    @State private var commandHistory: [String] = []
    @State private var historyIndex: Int = -1
    @State private var currentInput: String = ""
    @State private var keyMonitor: Any?
    @State private var isLogging: Bool = false
    @State private var logFileHandle: FileHandle?
    @State private var maxWriteLength: Int = 0
    
    // Global state for key handling
    private static var activeTerminal: VspTerminalWindow?
    
    // Computed property to check if current command is too long
    private var isCommandTooLong: Bool {
        let commandWithEnding = commandInput + lineEnding.suffix
        guard let data = commandWithEnding.data(using: .utf8) else { return false }
        return data.count > maxWriteLength
    }
    
    enum LineEnding: String, CaseIterable {
        case none = "None"
        case cr = "CR"
        case lf = "LF"
        case crlf = "CR+LF"
        
        var suffix: String {
            switch self {
            case .none: return ""
            case .cr: return "\r"
            case .lf: return "\n"
            case .crlf: return "\r\n"
            }
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        let serviceName = bleManager.getServiceName(for: serviceUUID)
                        Text("VSP Terminal - \(currentDevice?.peripheralName ?? device.deviceName) (\(serviceName))")
                            .font(.title2)
                            .fontWeight(.bold)
                            .foregroundColor(.blue)
                        
                        // Show both names if they're different
                        if let peripheralName = currentDevice?.peripheralName, peripheralName != device.deviceName {
                            Text("Advertisement name: \(device.deviceName)")
                                .font(.caption)
                            .foregroundColor(.secondary)
                        }
                    }
                    Spacer()
                    Button("Close") {
                        dismiss()
                    }
                    .buttonStyle(.bordered)
                }
                
                Text("Device UUID: \(device.uuid)")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                Divider()
                    .padding(.vertical, 8)

                // Log File Controls
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Button("Select Log File") {
                            selectLogFile()
                        }
                        .buttonStyle(.bordered)
                        
                        Toggle("Log RX", isOn: $bleManager.vspLogRx)
                            .toggleStyle(.checkbox)
                            .font(.caption)
                        
                        Toggle("Log TX", isOn: $bleManager.vspLogTx)
                            .toggleStyle(.checkbox)
                            .font(.caption)
                        
                        Button(isLogging ? "Stop Logging" : "Start Logging") {
                            toggleLogging()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(isLogging ? .red : .green)
                        .disabled(bleManager.vspLogFile.isEmpty)
                        
                        Spacer()
                    }
                    
                    if !bleManager.vspLogFile.isEmpty {
                        Text(bleManager.vspLogFile)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .padding(.top, 8)
                    }
                }
                .padding(.top, 8)
            }
            .padding()
            .onAppear {
                // Initialize line ending from settings
                lineEnding = LineEnding(rawValue: bleManager.defaultVspLineEnding) ?? .none
                
                // Get maximum write length for this device
                maxWriteLength = bleManager.getDeviceMaxWriteLength(uuid: device.uuid)
                
                enableTxNotifications()
                registerVspCallback()
                bleManager.registerVspTerminal(for: device.uuid, serviceUUID: serviceUUID)
                VspTerminalWindow.activeTerminal = self
                startKeyMonitoring()
            }
            .onDisappear {
                unregisterVspCallback()
                bleManager.unregisterVspTerminal(for: device.uuid, serviceUUID: serviceUUID)
                stopKeyMonitoring()
                VspTerminalWindow.activeTerminal = nil
            }
            

            
            // Terminal View
            TerminalViewRepresentable(device: device, serviceUUID: serviceUUID, bleManager: bleManager, receivedData: $receivedData)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            
            // Command History Display
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("Command History")
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("Max Write Length: \(maxWriteLength) bytes")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("\(commandHistory.count) commands")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(Array(commandHistory.enumerated().reversed().prefix(20)), id: \.offset) { index, command in
                            HStack {
                                Text("\(index + 1)")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                    .frame(width: 25, alignment: .trailing)
                                
                                Text(command)
                                    .font(.caption)
                                    .fontWeight(.medium)
                                    .foregroundColor(.primary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                
                                Spacer()
                            }
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.blue.opacity(0.1))
                            .cornerRadius(2)
                            .onTapGesture {
                                commandInput = command
                            }
                        }
                    }
                    .padding(.horizontal, 4)
                }
                .frame(height: min(CGFloat(commandHistory.count) * 20 + 20, 100))
                .background(Color.gray.opacity(0.05))
                .cornerRadius(4)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            
            // Input field at bottom
            HStack {
                Text(">")
                    .foregroundColor(.green)
                    .font(.system(.body, design: .monospaced))
                TextField("Type command and press Enter", text: $commandInput)
                    .textFieldStyle(.plain)
                    .font(.system(.body, design: .monospaced))
                    .foregroundColor(isCommandTooLong ? .red : .primary)
                    .onSubmit {
                        sendCommand()
                    }
                    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                        // Reset history index when app becomes active
                        historyIndex = -1
                        currentInput = commandInput
                    }
                Picker("Line Ending", selection: $lineEnding) {
                    ForEach(LineEnding.allCases, id: \.self) { ending in
                        Text(ending.rawValue).tag(ending)
                    }
                }
                .pickerStyle(MenuPickerStyle())
                .frame(width: 150)
                
                // Command length indicator
                let commandWithEnding = commandInput + lineEnding.suffix
                let commandData = commandWithEnding.data(using: .utf8) ?? Data()
                Text("\(commandData.count)/\(maxWriteLength)")
                    .font(.caption)
                    .foregroundColor(isCommandTooLong ? .red : .secondary)
                    .frame(width: 60, alignment: .trailing)
                

            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.black.opacity(0.1))
        }
        .onReceive(bleManager.$deviceConnectionStates) { connectionStates in
            if let connectionStatus = connectionStates[device.uuid],
               connectionStatus == "Disconnected" || connectionStatus == "Failed" {
                dismiss()
            }
        }
        .onReceive(bleManager.$devices) { _ in
            // This will trigger a UI update when the devices array changes
            // The currentDevice computed property will automatically get the latest data
        }
    }
    
    private func sendCommand() {
        guard !commandInput.isEmpty else { return }
        
        // Convert command to data (add selected line ending)
        var command = commandInput
        command += lineEnding.suffix
        
        guard let data = command.data(using: .utf8) else {
            print("Failed to convert command to data")
            return
        }
        
        // Check if command exceeds maximum write length
        if data.count > maxWriteLength {
            bleManager.addDeviceLogEntry("[VSP-TERMINAL] Command too long: \(data.count) bytes (max: \(maxWriteLength))", for: device.uuid)
            return
        }
        
        // Log TX data if logging is enabled and TX logging is enabled
        if bleManager.vspLogTx {
            logToFile(data, direction: "TX")
        }
        
        // Find the RX characteristic and write the data
        if let rxCharacteristicUUID = bleManager.findVspRxCharacteristic(for: serviceUUID, in: device.uuid) {
            bleManager.writeCharacteristic(uuid: rxCharacteristicUUID, value: data, for: device.uuid)
        } else {
            bleManager.addDeviceLogEntry("[VSP-TERMINAL] RX characteristic not found for service \(serviceUUID)", for: device.uuid)
        }
        
        // Add command to history
        addToHistory(commandInput)
        
        // Clear the input
        commandInput = ""
    }
    
    private func addToHistory(_ command: String) {
        // Don't add empty commands or duplicates
        guard !command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        
        // Remove if it's already the last command (avoid duplicates)
        if commandHistory.last != command {
            commandHistory.append(command)
            
            // Keep only last 20 commands
            if commandHistory.count > 20 {
                commandHistory.removeFirst()
            }
        }
        
        // Reset history index
        historyIndex = -1
    }
    

    
    private func navigateHistory(up: Bool) {
        if commandHistory.isEmpty { return }
        
        if up {
            // Navigate up in history (show more recent commands)
            if historyIndex == -1 {
                // First time pressing up - save current input
                currentInput = commandInput
                historyIndex = 0
            } else if historyIndex < commandHistory.count - 1 {
                historyIndex += 1
            }
        } else {
            // Navigate down in history (show older commands)
            if historyIndex >= 0 {
                historyIndex -= 1
                if historyIndex < 0 {
                    // Reached the beginning - restore original input
                    historyIndex = -1
                    commandInput = currentInput
                    return
                }
            }
        }
        
        // Set command from history (most recent first)
        if historyIndex >= 0 && historyIndex < commandHistory.count {
            commandInput = commandHistory[commandHistory.count - 1 - historyIndex]
        }
    }
    
    private func startKeyMonitoring() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            
            if let keyWindow = NSApp.keyWindow,
               keyWindow.title.contains("VSP Terminal") {
                
                switch event.keyCode {
                case 126: // Up arrow
                    DispatchQueue.main.async {
                        VspTerminalWindow.activeTerminal?.navigateHistory(up: true)
                    }
                    return nil // Consume the event
                case 125: // Down arrow
                    DispatchQueue.main.async {
                        VspTerminalWindow.activeTerminal?.navigateHistory(up: false)
                    }
                    return nil // Consume the event
                default:
                    break
                }
            }
            
            return event
        }
    }
    
    private func stopKeyMonitoring() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
    }
    
    private func selectLogFile() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.text, .plainText]
        panel.title = "Select Log File"
        panel.message = "Choose a file to log VSP terminal data"
        panel.nameFieldStringValue = "vsp_terminal_log.txt"
        panel.canCreateDirectories = true
        
        if panel.runModal() == .OK {
            if let url = panel.url {
                bleManager.vspLogFile = url.path
            }
        }
    }
    
    private func toggleLogging() {
        isLogging.toggle()
        if isLogging {
            // Start logging - open the file
            do {
                let fileURL = URL(fileURLWithPath: bleManager.vspLogFile)
                
                // Create directory if it doesn't exist
                try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                
                // Handle file creation/opening based on overwrite setting
                if bleManager.vspOverwriteLogFile || !FileManager.default.fileExists(atPath: bleManager.vspLogFile) {
                    // Create or overwrite the file and open for writing
                    try "".data(using: .utf8)?.write(to: fileURL) // Create/clear the file
                    logFileHandle = try FileHandle(forWritingTo: fileURL)
                } else {
                    // Append to existing file
                    logFileHandle = try FileHandle(forWritingTo: fileURL)
                    logFileHandle?.seekToEndOfFile()
                }
                
                bleManager.addDeviceLogEntry("[VSP-LOG] Started logging to \(bleManager.vspLogFile)", for: device.uuid)
            } catch {
                bleManager.addDeviceLogEntry("[VSP-LOG-ERROR] Failed to open log file: \(error.localizedDescription)", for: device.uuid)
                isLogging = false
            }
        } else {
            // Stop logging - close the file
            logFileHandle?.closeFile()
            logFileHandle = nil
            bleManager.addDeviceLogEntry("[VSP-LOG] Stopped logging", for: device.uuid)
        }
    }
    
    private func logToFile(_ data: Data, direction: String) {
        guard isLogging && !bleManager.vspLogFile.isEmpty else { return }
        
        // Convert data to string
        guard let dataString = String(data: data, encoding: .utf8) else { return }
        
        // Add line ending if configured
        var logString = dataString
        if bleManager.vspRxLineEnding != "None" {
            switch bleManager.vspRxLineEnding {
            case "CR":
                logString += "\r"
            case "LF":
                logString += "\n"
            case "CR+LF":
                logString += "\r\n"
            default:
                break
            }
        }
        
        // Create log entry with or without timestamps and direction indicators
        let logEntry: String
        if bleManager.vspLogWithTimestamps {
            let timestamp = ISO8601DateFormatter().string(from: Date())
            logEntry = "[\(timestamp)] [\(direction)] \(logString)"
        } else {
            logEntry = logString
        }
        
        // Write to the open file handle
        guard let fileHandle = logFileHandle else { return }
        fileHandle.write(logEntry.data(using: .utf8) ?? Data())
    }
    
    private func enableTxNotifications() {
        // Find the TX characteristic and enable notifications
        if let txCharacteristicUUID = bleManager.findVspTxCharacteristic(for: serviceUUID, in: device.uuid) {
            bleManager.enableNotificationForCharacteristic(uuid: txCharacteristicUUID, for: device.uuid)
            bleManager.addDeviceLogEntry("[VSP-TERMINAL] VSP Terminal started for service \(bleManager.getServiceName(for: serviceUUID))", for: device.uuid)
        } else {
            bleManager.addDeviceLogEntry("[VSP-TERMINAL] TX characteristic not found for service \(serviceUUID)", for: device.uuid)
        }
    }
    
    private func registerVspCallback() {
        bleManager.registerVspTerminalCallback(for: device.uuid) { data in
            DispatchQueue.main.async {
                self.handleReceivedData(data)
            }
        }
    }
    
    private func unregisterVspCallback() {
        bleManager.unregisterVspTerminalCallback(for: device.uuid)
    }
    
    private func handleReceivedData(_ data: Data) {
        // Log RX data if logging is enabled and RX logging is enabled
        if bleManager.vspLogRx {
            logToFile(data, direction: "RX")
        }
        
        // Convert data to string and append to terminal
        if let string = String(data: data, encoding: .utf8) {
            // Add newline and carriage return if not present
            var displayString = string
            if !displayString.hasSuffix("\r\n") {
                if displayString.hasSuffix("\n") {
                    displayString += "\r"
                } else {
                    displayString += "\r\n"
                }
            }
            
            // Update the received data state to display in terminal
            receivedData = displayString
        }
    }
}

struct TerminalViewRepresentable: NSViewRepresentable {
    let device: BleDevice
    let serviceUUID: String
    let bleManager: BleDeviceManager
    @Binding var receivedData: String
    
    func makeNSView(context: Context) -> TerminalView {
        let terminalView = TerminalView()
        // Temporarily disable delegate to get basic terminal working
        // We'll add input handling through a different approach
        return terminalView
    }
    
    func updateNSView(_ nsView: TerminalView, context: Context) {
        // Send received data to terminal if available
        if !receivedData.isEmpty {
            let byteArray = Array(receivedData.utf8)
            nsView.feed(byteArray: byteArray[...])
            // Clear the received data after sending
            DispatchQueue.main.async {
                receivedData = ""
            }
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject {
        let parent: TerminalViewRepresentable
        
        init(_ parent: TerminalViewRepresentable) {
            self.parent = parent
        }
        
        func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
            // Handle terminal size changes
        }
        
        func setTerminalTitle(source: TerminalView, title: String) {
            // Handle terminal title changes
        }
        
        func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
            // Handle directory changes
        }
        
        func terminalViewDidReceiveData(source: TerminalView, data: Data) {
            // Handle data received from terminal (to be sent to BLE)
            if let string = String(data: data, encoding: .utf8) {
                // Add newline if not present
                var command = string
                if !command.hasSuffix("\n") {
                    command += "\n"
                }
                
                guard let commandData = command.data(using: .utf8) else { return }
                
                // Find the RX characteristic and write the data
                if let rxCharacteristicUUID = parent.bleManager.findVspRxCharacteristic(for: parent.serviceUUID, in: parent.device.uuid) {
                    parent.bleManager.writeCharacteristic(uuid: rxCharacteristicUUID, value: commandData, for: parent.device.uuid)
                } else {
                    parent.bleManager.addDeviceLogEntry("[VSP-TERMINAL] RX characteristic not found for service \(parent.serviceUUID)", for: parent.device.uuid)
                }
            }
        }
        
        func terminalViewDidRequestSend(source: TerminalView, data: Data, completion: @escaping () -> Void) {
            // Handle data sent from terminal (to be sent to BLE)
            if let string = String(data: data, encoding: .utf8) {
                // Add newline if not present
                var command = string
                if !command.hasSuffix("\n") {
                    command += "\n"
                }
                
                guard let commandData = command.data(using: .utf8) else { 
                    completion()
                    return 
                }
                
                // Find the RX characteristic and write the data
                if let rxCharacteristicUUID = parent.bleManager.findVspRxCharacteristic(for: parent.serviceUUID, in: parent.device.uuid) {
                    parent.bleManager.writeCharacteristic(uuid: rxCharacteristicUUID, value: commandData, for: parent.device.uuid)
                } else {
                    parent.bleManager.addDeviceLogEntry("[VSP-TERMINAL] RX characteristic not found for service \(parent.serviceUUID)", for: parent.device.uuid)
                }
            }
            
            completion()
        }
        
        func terminalViewDidRequestSend(source: TerminalView, data: Data) {
            // Handle data sent from terminal (to be sent to BLE) - alternative signature
            if let string = String(data: data, encoding: .utf8) {
                // Add newline if not present
                var command = string
                if !command.hasSuffix("\n") {
                    command += "\n"
                }
                
                guard let commandData = command.data(using: .utf8) else { return }
                
                // Find the RX characteristic and write the data
                if let rxCharacteristicUUID = parent.bleManager.findVspRxCharacteristic(for: parent.serviceUUID, in: parent.device.uuid) {
                    parent.bleManager.writeCharacteristic(uuid: rxCharacteristicUUID, value: commandData, for: parent.device.uuid)
                } else {
                    parent.bleManager.addDeviceLogEntry("[VSP-TERMINAL] RX characteristic not found for service \(parent.serviceUUID)", for: parent.device.uuid)
                }
            }
        }
    }
}


