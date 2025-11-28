//
//  ContentView.swift
//  BLE-Scout
//
//  Created by Erik Lins on 25.07.25.
//

import SwiftUI
import CodeEditor
import AppKit

struct ContentView: View {
    let sidebarItems = ["Scan", "Filter", "Settings", "MQTT Gateway", "Help", "About"]
    @State private var selectedItem: String? = "Scan"
    @State private var showLogField: Bool = false
    @State private var logHeight: CGFloat = 100
    @State private var filterDeviceName: String = ""
    @State private var filterManufacturerData: String = ""
    @State private var filterRSSI: Int = -100
    @State private var filterConnectable: Bool = false
    @State private var filterPaired: Bool = false
    @State private var asciiDevices: Set<String> = []
    @State private var deviceSortOption: DeviceSortOption = .none
    @StateObject private var bleManager = BleDeviceManager()
    
    // MQTT Gateway state
    @State private var mqttEnabled: Bool = false
    @State private var mqttBrokerHost: String = UserDefaults.standard.string(forKey: "MqttBrokerHost") ?? "localhost"
    @State private var mqttBrokerPort: String = UserDefaults.standard.string(forKey: "MqttBrokerPort") ?? "1883"
    @State private var mqttUseTls: Bool = UserDefaults.standard.bool(forKey: "MqttUseTls")
    @State private var mqttUsername: String = UserDefaults.standard.string(forKey: "MqttUsername") ?? ""
    @State private var mqttPassword: String = UserDefaults.standard.string(forKey: "MqttPassword") ?? ""
    @State private var mqttTopic: String = UserDefaults.standard.string(forKey: "MqttTopic") ?? "ble-scout/devices"
    @State private var mqttClientId: String = UserDefaults.standard.string(forKey: "MqttClientId") ?? "ble-scout-client"
    @State private var mqttJavaScriptScript: String = UserDefaults.standard.string(forKey: "MqttJavaScriptScript") ?? ""
    @State private var showJavaScriptHelp: Bool = false
    @State private var showJavaScriptTestResult: Bool = false
    @State private var javascriptTestResult: String = ""

    enum DeviceSortOption: String, CaseIterable, Identifiable {
        case none = "No Sorting"
        case nameAZ = "Device Name (A-Z)"
        case nameZA = "Device Name (Z-A)"
        case rssiNearest = "RSSI (nearest first)"
        case rssiFarthest = "RSSI (farthest first)"
        var id: String { self.rawValue }
    }
    
    var body: some View {
        NavigationSplitView {
            List(sidebarItems, id: \.self, selection: $selectedItem) { item in
                Text(item)
            }
            .navigationTitle("Menu")
        } detail: {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    if let selected = selectedItem {
                        if selected == "Help" {
                            ScrollView([.horizontal, .vertical]) {
                                VStack(alignment: .leading, spacing: 16) {
                                    Text("Help")
                                        .font(.title)
                                        .bold()
                                        .padding(.bottom, 8)
                                    
                                    VStack(alignment: .leading, spacing: 12) {
                                        Text("Getting Started")
                                            .font(.title2)
                                            .fontWeight(.semibold)
                                        
                                        VStack(alignment: .leading, spacing: 8) {
                                            Text("1. Start Scanning")
                                                .font(.headline)
                                            Text("Go to the Scan tab and click 'Start Scan' to begin discovering BLE devices in your area.")
                                                .font(.subheadline)
                                                .foregroundColor(.secondary)
                                            
                                            Text("2. Filter Devices")
                                                .font(.headline)
                                            Text("Use the Filter tab to narrow down devices by name, manufacturer data, RSSI, or connectability.")
                                                .font(.subheadline)
                                                .foregroundColor(.secondary)
                                            
                                            Text("3. Connect to Devices")
                                                .font(.headline)
                                            Text("Double-click on a device in the scan results to open a connection window and explore its services and characteristics.")
                                                .font(.subheadline)
                                                .foregroundColor(.secondary)
                                            
                                            Text("4. Explore Device Services")
                                                .font(.headline)
                                            Text("In the connection window, browse services, read/write characteristics, and open VSP terminals for serial communication.")
                                                .font(.subheadline)
                                                .foregroundColor(.secondary)
                                        }
                                        
                                        Divider()
                                        
                                        Text("Device Connection Window")
                                            .font(.title2)
                                            .fontWeight(.semibold)
                                        
                                        VStack(alignment: .leading, spacing: 8) {
                                            Text("The connection window allows you to explore and interact with BLE devices in detail.")
                                                .font(.subheadline)
                                                .foregroundColor(.secondary)
                                            
                                            Text("Services and Characteristics:")
                                                .font(.headline)
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text("• Browse all available services on the device")
                                                Text("• View service UUIDs and human-readable names (if available)")
                                                Text("• Read characteristic values and properties")
                                                Text("• Write to writable characteristics")
                                                Text("• Subscribe to characteristic notifications")
                                            }
                                            .font(.subheadline)
                                            .foregroundColor(.secondary)
                                            .padding(.leading, 16)
                                            
                                            Text("VSP Terminal Access:")
                                                .font(.headline)
                                            Text("For devices that support serial communication, you can open a VSP Terminal directly from the connection window to send commands and receive data.")
                                                .font(.subheadline)
                                                .foregroundColor(.secondary)
                                            
                                            Text("Data Logging:")
                                                .font(.headline)
                                            Text("All read/write operations and VSP terminal data can be logged to files for analysis and debugging.")
                                                .font(.subheadline)
                                                .foregroundColor(.secondary)
                                        }
                                        
                                        Divider()
                                        
                                        Text("VSP Terminal")
                                            .font(.title2)
                                            .fontWeight(.semibold)
                                        
                                        VStack(alignment: .leading, spacing: 8) {
                                            Text("The VSP (Virtual Serial Port) Terminal allows you to communicate with BLE devices that support serial communication.")
                                                .font(.subheadline)
                                                .foregroundColor(.secondary)
                                            
                                            Text("Features:")
                                                .font(.headline)
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text("• Command history with up/down arrow navigation")
                                                Text("• Configurable line endings (None, CR, LF, CR+LF)")
                                                Text("• Logging to file with timestamps")
                                                Text("• Real-time data display")
                                            }
                                            .font(.subheadline)
                                            .foregroundColor(.secondary)
                                            .padding(.leading, 16)
                                        }
                                        
                                        Divider()
                                        
                                        Text("MQTT Gateway")
                                            .font(.title2)
                                            .fontWeight(.semibold)
                                        
                                        VStack(alignment: .leading, spacing: 8) {
                                            Text("The MQTT Gateway publishes BLE device data to an MQTT broker, allowing integration with IoT platforms and home automation systems.")
                                                .font(.subheadline)
                                                .foregroundColor(.secondary)
                                            
                                            Text("JavaScript Transformation:")
                                                .font(.headline)
                                            Text("Use JavaScript to transform device data before publishing. This allows you to filter, modify, or add computed fields to the data.")
                                                .font(.subheadline)
                                                .foregroundColor(.secondary)
                                        }
                                        
                                        Divider()
                                        
                                        Text("Settings")
                                            .font(.title2)
                                            .fontWeight(.semibold)
                                        
                                        VStack(alignment: .leading, spacing: 8) {
                                            Text("• Smart UUID Lookup: Converts UUIDs to human-readable names")
                                            Text("• Log Window Settings: Configure scan log display and line limits")
                                            Text("• VSP Terminal Settings: Default line endings and logging options")
                                        }
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                        .padding(.leading, 16)
                                    }
                                    
                                }
                                .frame(maxWidth: 600)
                                .padding()
                            }
                            Spacer()
                        } else if selected == "About" {
                            AboutViewInline()
                        } else if selected == "Filter" {
                            ScrollView([.horizontal, .vertical]) {
                                VStack(alignment: .leading, spacing: 12) {
                                    Text("Filter BLE Adverts")
                                        .font(.title)
                                        .bold()
                                        .padding(.bottom, 8)
                                    // Table-like filter layout
                                    VStack(alignment: .leading, spacing: 16) {
                                        // Device Name
                                        HStack(alignment: .top) {
                                            Text("Device Name")
                                                .font(.title3)
                                                .frame(width: 180, alignment: .leading)
                                            VStack(alignment: .leading, spacing: 2) {
                                                TextField("Device Name (ASCII)", text: $filterDeviceName)
                                                    .frame(alignment: .leading)
                                                Text("Match anywhere within the advertised device name. Use this to filter for specific devices.")
                                                    .frame(alignment: .leading)
                                                    .font(.subheadline)
                                                    .foregroundColor(.secondary)
                                            }
                                        }
                                        // Manufacturer Data
                                        HStack(alignment: .top) {
                                            Text("Manufacturer Data")
                                                .font(.title3)
                                                .frame(width: 180, alignment: .leading)
                                            VStack(alignment: .leading, spacing: 2) {
                                                TextField("Manufacturer Data (Hex)", text: $filterManufacturerData)
                                                    .frame(alignment: .leading)
                                                Text("Match anywhere within the advertised manufacturer data. Could be used to filter for a MAC address if advertised in the payload.")
                                                    .frame(alignment: .leading)
                                                    .font(.subheadline)
                                                    .foregroundColor(.secondary)
                                            }
                                        }
                                        // RSSI
                                        HStack(alignment: .top) {
                                            Text("Receiver Signal Strength Indicator (RSSI)")
                                                .font(.title3)
                                                .frame(width: 180, alignment: .leading)
                                            VStack(alignment: .leading, spacing: 2) {
                                                TextField("RSSI (-100..0)", value: $filterRSSI, formatter: {
                                                    let formatter = NumberFormatter()
                                                    formatter.allowsFloats = false
                                                    formatter.minimum = NSNumber(value: -100)
                                                    formatter.maximum = NSNumber(value: 0)
                                                    return formatter
                                                }())
                                                .frame(width: 150, alignment: .leading)
                                                .multilineTextAlignment(.leading)
                                                Text("Can be -100 to 0. Larger negative numbers mean that a device is far away. Set to -100 to disable filtering by RSSI.")
                                                    .frame(alignment: .leading)
                                                    .font(.subheadline)
                                                    .foregroundColor(.secondary)
                                            }
                                        }
                                        // Connectable/Paired
                                        HStack(alignment: .top) {
                                            Text("Connectable or Paired State")
                                                .font(.title3)
                                                .frame(width: 180, alignment: .leading)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Toggle("connectable", isOn: $filterConnectable)
                                                Text("Only show connectable devices. If disabled, all devices will be shown regardless of their connectability.")
                                                    .frame(alignment: .leading)
                                                    .font(.subheadline)
                                                    .foregroundColor(.secondary)
                                                Toggle("paired", isOn: $filterPaired)
                                                    .disabled(true)
                                                Text("Only show paired devices. This is currently not implemented, so this option is disabled.")
                                                    .frame(alignment: .leading)
                                                    .font(.subheadline)
                                                    .foregroundColor(.secondary)
                                            }
                                        }
                                    }
                                    .padding(.bottom, 16)
                                    Button("Clear Filters") {
                                        filterDeviceName = ""
                                        filterManufacturerData = ""
                                        filterRSSI = -100
                                        filterConnectable = false
                                        filterPaired = false
                                    }
                                    .buttonStyle(.borderedProminent)
                                }
                                .frame(maxWidth: 600)
                                .padding(24)
                            }
                            Spacer()
                        } else if selected == "Scan" {
                            VStack(alignment: .center) {
                                HStack {
                                    HStack(spacing: 8) {
                                        Text("Devices found: \(bleManager.devices.count)")
                                            .font(.title2)
                                        if hasActiveFilters {
                                            Text("(Filtered: \(sortedAndFilteredDevices.count))")
                                                .font(.title2)
                                                .foregroundColor(.secondary)
                                        }
                                    }
                                    .padding(.top, 12)
                                    Spacer()
                                    Picker("Sort devices by", selection: $deviceSortOption) {
                                        ForEach(DeviceSortOption.allCases) { option in
                                            Text(option.rawValue).tag(option)
                                        }
                                    }
                                    .pickerStyle(MenuPickerStyle())
                                    .frame(minWidth: 0, maxWidth: 220, alignment: .leading)
                                    .padding(.top, 8)
                                }
                                .padding(.horizontal, 12)
                                // Sorted and filtered device list
                                List(sortedAndFilteredDevices, id: \.uuid) { device in
                                    VStack(alignment: .leading) {
                                        HStack {
                                            HStack(spacing: 4) {
                                                Text(device.deviceName)
                                                    .font(.title2)
                                                    .fontWeight(.bold)
                                                    .foregroundColor(.blue)
                                                    .help({
                                                        let connectionState = bleManager.deviceConnectionStates[device.uuid] ?? "Unknown"
                                                        if connectionState == "Connected", let peripheralName = device.peripheralName, peripheralName != device.deviceName {
                                                            return "Connected device name: \(peripheralName)\nAdvertisement name: \(device.deviceName)"
                                                        } else {
                                                            return "Advertisement name: \(device.deviceName)"
                                                        }
                                                    }())
                                                
                                                // Show connection status indicator
                                                let connectionState = bleManager.deviceConnectionStates[device.uuid] ?? "Unknown"
                                                if connectionState == "Connected" {
                                                    Circle()
                                                        .fill(Color.green)
                                                        .frame(width: 8, height: 8)
                                                        .help("Connected")
                                                } else if connectionState == "Connecting..." {
                                                    Circle()
                                                        .fill(Color.yellow)
                                                        .frame(width: 8, height: 8)
                                                        .help("Connecting...")
                                                }
                                            }
                                            Spacer()
                                            if device.isConnectable {
                                                let connectionState = bleManager.deviceConnectionStates[device.uuid] ?? "Unknown"
                                                let buttonText = connectionState == "Connected" ? "Connected" : "Connect"
                                                let buttonColor: Color = connectionState == "Connected" ? .green : .blue
                                                
                                                Button(buttonText) {
                                                    bleManager.openConnectWindow(for: device)
                                                }
                                                .buttonStyle(.borderedProminent)
                                                .tint(buttonColor)
                                                .disabled(bleManager.isDeviceWindowOpen(device.uuid))
                                            }
                                        }
                                        Text("UUID: \(device.uuid)")
                                            //.font(.subheadline)
                                            .foregroundColor(.secondary)
                                        HStack(spacing: 16) {
                                            Text("RSSI: \(device.rssi)")
                                            Text("TxPower: \(device.txPower != nil ? String(device.txPower!) : "n/a")")
                                            Text("Connectable: \(device.isConnectable ? "yes" : "no")")
                                            Text("Paired: n/a")  //\(device.paired ? "yes" : "no")")
                                        }
                                        .padding(.bottom, 4)
                                        if !device.advertisedServices.isEmpty {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text("Advertised Services:")
                                                    //.font(.subheadline)
                                                    .foregroundColor(.secondary)
                                                VStack(alignment: .leading, spacing: 1) {
                                                    ForEach(device.advertisedServices, id: \.self) { service in
                                                        let serviceName = bleManager.getServiceName(for: service)
                                                        let serviceDataHex = bleManager.getServiceDataHex(for: service, in: device)
                                                        let displayText = serviceDataHex.isEmpty ? serviceName : "\(serviceName) (Data: \(serviceDataHex.uppercased()))"
                                                        HStack(alignment: .top, spacing: 4) {
                                                            Text("•")
                                                                .foregroundColor(.secondary)
                                                                .font(.caption)
                                                            Text(displayText)
                                                                //.font(.subheadline)
                                                                .foregroundColor(.primary)
                                                                .help(serviceName != service ? "UUID: \(service)" : "")
                                                        }
                                                    }
                                                }
                                            }
                                            .padding(.bottom, 4)
                                        }
                                        VStack(alignment: .leading, spacing: 2) {
                                            let companyName = bleManager.getCompanyName(for: device.companyIdentifier)
                                            if let name = companyName, !name.isEmpty {
                                                let truncatedName = name.count > 54 ? String(name.prefix(54)) + "..." : name
                                                Text("Manufacturer Data (\(truncatedName)):")
                                                    .foregroundColor(.secondary)
                                                    .help("Company ID: \(device.companyIdentifier)\nFull Name: \(name)")
                                            } else if !device.companyIdentifier.isEmpty {
                                                Text("Manufacturer Data (Company ID:\(device.companyIdentifier)):")
                                                    .foregroundColor(.secondary)
                                            } else {
                                                Text("Manufacturer Data:")
                                                    .foregroundColor(.secondary)
                                            }
                                            HStack(alignment: .firstTextBaseline) {
                                                Text(asciiDevices.contains(device.uuid) ? hexToAscii(device.manufacturerData) : device.manufacturerData.uppercased())
                                                    .foregroundColor(.primary)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(Color(.systemFill).opacity(0.9))
                                                    .cornerRadius(4)
                                                    .contextMenu {
                                                        Button("Copy Device Information as JSON") {
                                                            let deviceInfo: [String: Any] = [
                                                                "timestamp": ISO8601DateFormatter().string(from: Date()),
                                                                "deviceName": device.deviceName,
                                                                "companyIdentifier": device.companyIdentifier,
                                                                "companyName": bleManager.getCompanyName(for: device.companyIdentifier) ?? "",
                                                                "uuid": device.uuid,
                                                                "rssi": device.rssi,
                                                                "txPower": device.txPower ?? "n/a",
                                                                "isConnectable": device.isConnectable,
                                                                "paired": device.paired,
                                                                "advertisedServices": device.advertisedServices.map { service in
                                                                    let serviceName = bleManager.getServiceName(for: service)
                                                                    let serviceDataHex = bleManager.getServiceDataHex(for: service, in: device)
                                                                    return [
                                                                        "uuid": service,
                                                                        "name": serviceName,
                                                                        "serviceData": serviceDataHex.uppercased()
                                                                    ]
                                                                },
                                                                "manufacturerData": device.manufacturerData.uppercased()
                                                            ]
                                                            
                                                            if let jsonData = try? JSONSerialization.data(withJSONObject: deviceInfo, options: [.prettyPrinted]),
                                                               let jsonString = String(data: jsonData, encoding: .utf8) {
                                                                let pasteboard = NSPasteboard.general
                                                                pasteboard.clearContents()
                                                                pasteboard.setString(jsonString, forType: .string)
                                                            }
                                                        }
                                                        Button("Copy Manufacturer Data as \(asciiDevices.contains(device.uuid) ? "ASCII" : "Hex")") {
                                                            let pasteboard = NSPasteboard.general
                                                            pasteboard.clearContents()
                                                            pasteboard.setString(asciiDevices.contains(device.uuid) ? hexToAscii(device.manufacturerData) : device.manufacturerData.uppercased(), forType: .string)
                                                        }
                                                    }
                                                Spacer()
                                                Toggle("ASCII", isOn: Binding(
                                                    get: { asciiDevices.contains(device.uuid) },
                                                    set: { checked in
                                                        if checked {
                                                            asciiDevices.insert(device.uuid)
                                                        } else {
                                                            asciiDevices.remove(device.uuid)
                                                        }
                                                    }
                                                ))
                                                .toggleStyle(.checkbox)
                                                .font(.subheadline)
                                            }
                                        }
                                    }
                                    .padding(12)
                                    .background(Color(.systemFill))
                                    .cornerRadius(8)
                                    .listRowSeparator(.hidden)
                                }
                                .listStyle(.plain)
                            }
                        } else if selected == "Settings" {
                            ScrollView([.horizontal, .vertical]) {
                                VStack(alignment: .leading, spacing: 16) {
                                    Text("Settings")
                                        .font(.title)
                                        .bold()
                                        .padding(.bottom, 8)
                                    
                                    VStack(alignment: .leading, spacing: 12) {
                                        Text("Smart UUID Lookup")
                                            .font(.title2)
                                            .fontWeight(.semibold)
                                        
                                        Toggle("Enable UUID Lookup", isOn: $bleManager.smartUuidLookup)
                                            .font(.title3)
                                        
                                        Text("When enabled, UUIDs are converted to human-readable names for services, characteristics, descriptors, and company identifiers. When disabled, raw UUIDs are displayed.")
                                            .font(.subheadline)
                                            .foregroundColor(.secondary)
                                            .padding(.top, 4)
                                        
                                        Text("This setting affects:")
                                            .font(.subheadline)
                                            .foregroundColor(.secondary)
                                            .padding(.top, 4)
                                        
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text("• Advertised services in the device list")
                                            Text("• Company identifiers in the device list")
                                            Text("• Services, characteristics, and descriptors in Connect windows")
                                        }
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                        .padding(.leading, 16)
                                    }
                                    
                                    VStack(alignment: .leading, spacing: 12) {
                                        Text("Update UUID Database")
                                            .font(.title3)
                                        
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text("Updates service, characteristic, descriptor, and company identifier definitions from Nordic's Bluetooth Numbers Database.")
                                                .font(.subheadline)
                                                .foregroundColor(.secondary)
                                                .padding(.bottom, 4)
                                            
                                            Button(action: {
                                                bleManager.updateUuidDatabases()
                                            }) {
                                                HStack(spacing: 6) {
                                                    if bleManager.isUpdatingDatabases {
                                                        ProgressView()
                                                            .scaleEffect(0.8)
                                                    } else {
                                                        Image(systemName: "arrow.clockwise")
                                                    }
                                                    Text(bleManager.isUpdatingDatabases ? "Updating..." : "Start Update")
                                                }
                                            }
                                            .buttonStyle(.borderedProminent)
                                            .disabled(bleManager.isUpdatingDatabases || !bleManager.isInternetAvailable)
                                            .help(bleManager.isInternetAvailable ? "Download latest UUID definitions from Nordic's Bluetooth Numbers Database" : "Internet connection is required for updates")
                                            
                                            if !bleManager.updateProgress.isEmpty {
                                                Text(bleManager.updateProgress)
                                                    .font(.caption)
                                                    .foregroundColor(.secondary)
                                            }
                                            
                                            if !bleManager.isInternetAvailable {
                                                HStack(spacing: 4) {
                                                    Image(systemName: "wifi.slash")
                                                        .foregroundColor(.orange)
                                                    Text("No internet connection")
                                                        .font(.caption)
                                                        .foregroundColor(.orange)
                                                }
                                            }
                                        }
                                        
                                    }
                                    Divider()
                                        .padding(.vertical, 8)
                                    
                                    VStack(alignment: .leading, spacing: 12) {
                                        Text("Device Scan Log Window Settings")
                                            .font(.title2)
                                            .fontWeight(.semibold)
                                        
                                        Toggle("Show Log Output by Default", isOn: $bleManager.showLogByDefault)
                                            .font(.title3)
                                        
                                        Text("When enabled, the log output panel will be visible by default when scanning for devices. When disabled, the log panel will be hidden by default.")
                                            .font(.subheadline)
                                            .foregroundColor(.secondary)
                                            .padding(.top, 4)
                                    }
                                    
                                    VStack(alignment: .leading, spacing: 12) {
                                        HStack {
                                            Text("Log Output Line Limit")
                                                .font(.title3)
                                            Spacer()
                                            Text("\(bleManager.logLineLimit) lines")
                                                .font(.subheadline)
                                                .foregroundColor(.secondary)
                                        }
                                        
                                        HStack {
                                            Text("100")
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                            Slider(value: Binding(
                                                get: { Double(bleManager.logLineLimit) },
                                                set: { bleManager.logLineLimit = Int($0) }
                                            ), in: 100...1000, step: 50)
                                            Text("1000")
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                        }
                                        
                                        Text("Maximum number of lines to keep in the log output. Older lines are automatically removed to prevent performance issues.")
                                            .font(.subheadline)
                                            .foregroundColor(.secondary)
                                            .padding(.top, 4)
                                    }
                                    Divider()
                                        .padding(.vertical, 8)
                                    
                                    
                                    VStack(alignment: .leading, spacing: 12) {
                                        Text("VSP Terminal")
                                            .font(.title2)
                                            .fontWeight(.semibold)
                                        
                                        Picker("Default TX Line Ending", selection: $bleManager.defaultVspLineEnding) {
                                            Text("None").tag("None")
                                            Text("CR").tag("CR")
                                            Text("LF").tag("LF")
                                            Text("CR+LF").tag("CR+LF")
                                        }
                                        .pickerStyle(MenuPickerStyle())
                                        .frame(width: 250)
                                        
                                        Text("Default line ending to use when opening a VSP Terminal. This can be changed per terminal session.")
                                            .font(.subheadline)
                                            .foregroundColor(.secondary)
                                            .padding(.top, 4)
                                        
                                        Text("Logging Settings")
                                            .font(.title3)
                                        
                                        VStack(alignment: .leading, spacing: 8) {
                                            HStack(alignment: .top) {
                                                Text("Default Log File")
                                                    .frame(width: 120, alignment: .leading)
                                                VStack(alignment: .leading, spacing: 4) {
                                                    TextField("Log file path and name", text: $bleManager.vspLogFile)
                                                        .textFieldStyle(.roundedBorder)
                                                    Text("Path to the log file for VSP terminal data. Default: ble-scout_vsp.log in Documents folder.")
                                                        .font(.caption)
                                                        .foregroundColor(.secondary)
                                                }
                                            }
                                            
                                            Picker("Append RX Line Ending to Log File", selection: $bleManager.vspRxLineEnding) {
                                                Text("None").tag("None")
                                                Text("CR").tag("CR")
                                                Text("LF").tag("LF")
                                                Text("CR+LF").tag("CR+LF")
                                            }
                                            .pickerStyle(MenuPickerStyle())
                                            .frame(width: 350)
                                            
                                            Text("Line ending to append to RX data when logging to file. This affects how received data is formatted in the log file.")
                                                .font(.subheadline)
                                                .foregroundColor(.secondary)
                                                .padding(.top, 4)
                                            
                                            HStack(alignment: .top) {
                                                Text("Log Options")
                                                    .frame(width: 120, alignment: .leading)
                                                VStack(alignment: .leading, spacing: 4) {
                                                    Toggle("Log RX Data (received from BLE device)", isOn: $bleManager.vspLogRx)
                                                        .font(.subheadline)
                                                    Toggle("Log TX Data (sent to BLE device)", isOn: $bleManager.vspLogTx)
                                                        .font(.subheadline)
                                                    Toggle("Include Timestamps", isOn: $bleManager.vspLogWithTimestamps)
                                                        .font(.subheadline)
                                                    Text("Best used with adding Append RX Line Ending to Log File for better readability")
                                                        .font(.caption)
                                                        .foregroundColor(.secondary)
                                                        .padding(.leading, 20)
                                                    Toggle("Overwrite Existing Log File", isOn: $bleManager.vspOverwriteLogFile)
                                                        .font(.subheadline)
                                                }
                                            }
                                        }
                                    }
                                    Spacer()
                                }
                                .frame(maxWidth: 600)
                                .padding()
                                Spacer()
                            }
                        } else if selected == "MQTT Gateway" {
                            ScrollView([.horizontal, .vertical]) {
                                VStack(alignment: .leading, spacing: 16) {
                                    Text("MQTT Gateway")
                                        .font(.title)
                                        .bold()
                                        .padding(.bottom, 8)
                                    
                                    VStack(alignment: .leading, spacing: 12) {
                                        // MQTT Connection Settings
                                        Text("Connection Settings")
                                            .font(.title3)
                                            .fontWeight(.semibold)
                                        
                                        VStack(alignment: .leading, spacing: 8) {
                                            HStack(alignment: .top) {
                                                Text("Broker Host")
                                                    .font(.subheadline)
                                                    .frame(width: 120, alignment: .leading)
                                                TextField("localhost", text: $mqttBrokerHost)
                                                    .textFieldStyle(.roundedBorder)
                                                    .onChange(of: mqttBrokerHost) { _, newValue in
                                                        UserDefaults.standard.set(newValue, forKey: "MqttBrokerHost")
                                                    }
                                            }
                                            
                                            HStack(alignment: .top) {
                                                Text("Broker Port")
                                                    .font(.subheadline)
                                                    .frame(width: 120, alignment: .leading)
                                                HStack(spacing: 8) {
                                                    TextField("1883", text: $mqttBrokerPort)
                                                        .textFieldStyle(.roundedBorder)
                                                        .onChange(of: mqttBrokerPort) { _, newValue in
                                                            UserDefaults.standard.set(newValue, forKey: "MqttBrokerPort")
                                                        }
                                                    Toggle("Use TLS", isOn: $mqttUseTls)
                                                        .onChange(of: mqttUseTls) { _, newValue in
                                                            UserDefaults.standard.set(newValue, forKey: "MqttUseTls")
                                                        }
                                                        .help("Enable TLS encryption for secure MQTT connections. Use this for encrypted connections regardless of port number.")
                                                }
                                            }
                                            
                                            HStack(alignment: .top) {
                                                Text("Username")
                                                    .font(.subheadline)
                                                    .frame(width: 120, alignment: .leading)
                                                TextField("Optional", text: $mqttUsername)
                                                    .textFieldStyle(.roundedBorder)
                                                    .onChange(of: mqttUsername) { _, newValue in
                                                        UserDefaults.standard.set(newValue, forKey: "MqttUsername")
                                                    }
                                            }
                                            
                                            HStack(alignment: .top) {
                                                Text("Password")
                                                    .font(.subheadline)
                                                    .frame(width: 120, alignment: .leading)
                                                SecureField("Optional", text: $mqttPassword)
                                                    .textFieldStyle(.roundedBorder)
                                                    .onChange(of: mqttPassword) { _, newValue in
                                                        UserDefaults.standard.set(newValue, forKey: "MqttPassword")
                                                    }
                                            }
                                            
                                            HStack(alignment: .top) {
                                                Text("Client ID")
                                                    .font(.subheadline)
                                                    .frame(width: 120, alignment: .leading)
                                                TextField("ble-scout-client", text: $mqttClientId)
                                                    .textFieldStyle(.roundedBorder)
                                                    .onChange(of: mqttClientId) { _, newValue in
                                                        UserDefaults.standard.set(newValue, forKey: "MqttClientId")
                                                    }
                                            }
                                            
                                            HStack(alignment: .top) {
                                                Text("Topic")
                                                    .font(.subheadline)
                                                    .frame(width: 120, alignment: .leading)
                                                TextField("ble-scout/devices", text: $mqttTopic)
                                                    .textFieldStyle(.roundedBorder)
                                                    .onChange(of: mqttTopic) { _, newValue in
                                                        UserDefaults.standard.set(newValue, forKey: "MqttTopic")
                                                    }
                                            }
                                            
                                            // Copy/Paste MQTT Settings Buttons
                                            HStack {
                                                Spacer()
                                                Button(action: {
                                                    let mqttSettings: [String: Any] = [
                                                        "brokerHost": mqttBrokerHost,
                                                        "brokerPort": mqttBrokerPort,
                                                        "useTls": mqttUseTls,
                                                        "username": mqttUsername,
                                                        "password": mqttPassword,
                                                        "clientId": mqttClientId,
                                                        "topic": mqttTopic,
                                                        "javascriptScript": mqttJavaScriptScript
                                                    ]
                                                    
                                                    if let jsonData = try? JSONSerialization.data(withJSONObject: mqttSettings, options: [.prettyPrinted]),
                                                       let jsonString = String(data: jsonData, encoding: .utf8) {
                                                        let pasteboard = NSPasteboard.general
                                                        pasteboard.clearContents()
                                                        pasteboard.setString(jsonString, forType: .string)
                                                    }
                                                }) {
                                                    HStack(spacing: 4) {
                                                        Image(systemName: "doc.on.clipboard")
                                                        Text("Copy Settings as JSON")
                                                    }
                                                }
                                                .buttonStyle(.bordered)
                                                .help("Copy all MQTT settings to clipboard as JSON")
                                                
                                                Button(action: {
                                                    let pasteboard = NSPasteboard.general
                                                    guard let jsonString = pasteboard.string(forType: .string) else { return }
                                                    
                                                    guard let jsonData = jsonString.data(using: .utf8),
                                                          let mqttSettings = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else { return }
                                                    
                                                    // Update settings from JSON
                                                    if let brokerHost = mqttSettings["brokerHost"] as? String {
                                                        mqttBrokerHost = brokerHost
                                                        UserDefaults.standard.set(brokerHost, forKey: "MqttBrokerHost")
                                                    }
                                                    
                                                    if let brokerPort = mqttSettings["brokerPort"] as? String {
                                                        mqttBrokerPort = brokerPort
                                                        UserDefaults.standard.set(brokerPort, forKey: "MqttBrokerPort")
                                                    }
                                                    
                                                    if let useTls = mqttSettings["useTls"] as? Bool {
                                                        mqttUseTls = useTls
                                                        UserDefaults.standard.set(useTls, forKey: "MqttUseTls")
                                                    }
                                                    
                                                    if let username = mqttSettings["username"] as? String {
                                                        mqttUsername = username
                                                        UserDefaults.standard.set(username, forKey: "MqttUsername")
                                                    }
                                                    
                                                    if let password = mqttSettings["password"] as? String {
                                                        mqttPassword = password
                                                        UserDefaults.standard.set(password, forKey: "MqttPassword")
                                                    }
                                                    
                                                    if let clientId = mqttSettings["clientId"] as? String {
                                                        mqttClientId = clientId
                                                        UserDefaults.standard.set(clientId, forKey: "MqttClientId")
                                                    }
                                                    
                                                    if let topic = mqttSettings["topic"] as? String {
                                                        mqttTopic = topic
                                                        UserDefaults.standard.set(topic, forKey: "MqttTopic")
                                                    }
                                                    
                                                    if let javascriptScript = mqttSettings["javascriptScript"] as? String {
                                                        mqttJavaScriptScript = javascriptScript
                                                        UserDefaults.standard.set(javascriptScript, forKey: "MqttJavaScriptScript")
                                                        bleManager.mqttJavaScriptScript = javascriptScript
                                                    }
                                                }) {
                                                    HStack(spacing: 4) {
                                                        Image(systemName: "doc.on.clipboard.fill")
                                                        Text("Paste Settings from JSON")
                                                    }
                                                }
                                                .buttonStyle(.bordered)
                                                .help("Load MQTT settings from JSON in clipboard")
                                            }
                                            .padding(.top, 8)
                                            
                                        }
                                        
                                        Divider()
                                            .padding(.vertical, 8)
                                        
                                        // MQTT Gateway Control
                                        VStack(alignment: .leading, spacing: 8) {
                                            Text("Gateway Control")
                                                .font(.title3)
                                                .fontWeight(.semibold)
                                            
                                            // Validation and status
                                            let validation = bleManager.validateMqttSettings(
                                                host: mqttBrokerHost,
                                                port: mqttBrokerPort,
                                                useTls: mqttUseTls,
                                                username: mqttUsername,
                                                password: mqttPassword,
                                                clientId: mqttClientId,
                                                topic: mqttTopic
                                            )
                                            
                                            // Validation error view
                                            if !validation.isValid {
                                                HStack(spacing: 4) {
                                                    Image(systemName: "exclamationmark.triangle.fill")
                                                        .foregroundColor(.orange)
                                                    Text(validation.errorMessage ?? "Invalid settings")
                                                        .font(.caption)
                                                        .foregroundColor(.orange)
                                                }
                                                .padding(.bottom, 4)
                                            }
                                            
                                            // Button and status
                                            HStack(spacing: 8) {
                                                Button(action: {
                                                    if mqttEnabled {
                                                        bleManager.stopMqttGateway()
                                                        mqttEnabled = false
                                                    } else {
                                                        bleManager.startMqttGateway(
                                                            host: mqttBrokerHost,
                                                            port: mqttBrokerPort,
                                                            useTls: mqttUseTls,
                                                            username: mqttUsername,
                                                            password: mqttPassword,
                                                            clientId: mqttClientId,
                                                            topic: mqttTopic
                                                        )
                                                        mqttEnabled = true
                                                    }
                                                }) {
                                                    HStack(spacing: 6) {
                                                        if bleManager.mqttConnected {
                                                            ProgressView()
                                                                .scaleEffect(0.8)
                                                        } else {
                                                            Image(systemName: mqttEnabled ? "stop.circle.fill" : "play.circle.fill")
                                                        }
                                                        Text(mqttEnabled ? "Stop MQTT Gateway" : "Start MQTT Gateway")
                                                    }
                                                }
                                                .buttonStyle(.borderedProminent)
                                                .tint(mqttEnabled ? .red : .green)
                                                .disabled(!validation.isValid || (!mqttEnabled && !bleManager.isInternetAvailable))
                                                
                                                // Connection status
                                                if bleManager.mqttConnected {
                                                    HStack(spacing: 4) {
                                                        Circle()
                                                            .fill(Color.green)
                                                            .frame(width: 8, height: 8)
                                                        Text("Connected")
                                                            .font(.caption)
                                                            .foregroundColor(.green)
                                                    }
                                                } else if bleManager.mqttConnectionStatus == "Connecting..." {
                                                    HStack(spacing: 4) {
                                                        ProgressView()
                                                            .scaleEffect(0.6)
                                                        Text("Connecting...")
                                                            .font(.caption)
                                                            .foregroundColor(.orange)
                                                    }
                                                } else if bleManager.mqttConnectionStatus == "Error" {
                                                    HStack(spacing: 4) {
                                                        Circle()
                                                            .fill(Color.red)
                                                            .frame(width: 8, height: 8)
                                                        Text("Connection Failed")
                                                            .font(.caption)
                                                            .foregroundColor(.red)
                                                    }
                                                } else if bleManager.mqttConnectionStatus == "Disconnected" {
                                                    HStack(spacing: 4) {
                                                        Circle()
                                                            .fill(Color.gray)
                                                            .frame(width: 8, height: 8)
                                                        Text("Disconnected")
                                                            .font(.caption)
                                                            .foregroundColor(.gray)
                                                    }
                                                } else if bleManager.mqttConnectionStatus == "Network Error" {
                                                    HStack(spacing: 4) {
                                                        Circle()
                                                            .fill(Color.orange)
                                                            .frame(width: 8, height: 8)
                                                        Text("Network Error")
                                                            .font(.caption)
                                                            .foregroundColor(.orange)
                                                    }
                                                }
                                            }
                                            
                                            // Network status indicator
                                            HStack(spacing: 4) {
                                                Circle()
                                                    .fill(bleManager.isInternetAvailable ? Color.green : Color.red)
                                                    .frame(width: 6, height: 6)
                                                Text(bleManager.isInternetAvailable ? "Internet Available" : "No Internet Connection")
                                                    .font(.caption)
                                                    .foregroundColor(bleManager.isInternetAvailable ? .green : .red)
                                            }
                                            .padding(.top, 4)
                                            
                                            Text("When enabled, discovered BLE devices will be published to the MQTT broker as JSON messages in real-time when their data changes.")
                                                .font(.subheadline)
                                                .foregroundColor(.secondary)
                                                .padding(.top, 4)
                                        }
                                        
                                        Divider()
                                            .padding(.vertical, 8)
                                        
                                        VStack(alignment: .leading, spacing: 8) {
                                            HStack {
                                                Text("JavaScript Data Converter (optional)")
                                                    .font(.title3)
                                                    .fontWeight(.semibold)
                                                    .frame(maxWidth: .infinity, alignment: .leading)
                                                
                                                Button("JavaScript Help") {
                                                    showJavaScriptHelp = true
                                                }
                                                .buttonStyle(.bordered)
                                                .help("Show JavaScript examples and help")
                                            }
                                            
                                            Text("Enter JavaScript code to transform device data before publishing to MQTT. The script should return a JSON object.")
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                            
                                            if bleManager.mqttEnabled {
                                                CodeEditor(source: .constant(mqttJavaScriptScript), language: .javascript)
                                                    .frame(height: 350)
                                                    .opacity(0.6)
                                                    .overlay(
                                                        RoundedRectangle(cornerRadius: 6)
                                                            .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                                                    )
                                            } else {
                                                CodeEditor(source: $mqttJavaScriptScript, language: .javascript)
                                                    .frame(height: 350)
                                                    .overlay(
                                                        RoundedRectangle(cornerRadius: 6)
                                                            .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                                                    )
                                                    .onChange(of: mqttJavaScriptScript) { _, newValue in
                                                        UserDefaults.standard.set(newValue, forKey: "MqttJavaScriptScript")
                                                        bleManager.mqttJavaScriptScript = newValue
                                                    }
                                            }
                                            
                                            HStack {
                                                Button("Test JavaScript") {
                                                    testJavaScriptScript()
                                                }
                                                .buttonStyle(.bordered)
                                                .disabled(bleManager.mqttEnabled)
                                                .help("Test JavaScript script with device data from clipboard")
                                                Text("Copy device data as JSON to clipboard and click button to test your JavaScript code.")
                                                    .font(.caption)
                                                    .foregroundColor(.secondary)
                                                Spacer()
                                            }
                                            .padding(.top, 8)
                                        }
                                    }
                                    
                                    Spacer()
                                }
                                .frame(maxWidth: 600)
                                .padding()
                                .onChange(of: bleManager.mqttEnabled) { _, newValue in
                                    mqttEnabled = newValue
                                }
                            }
                        }
                        Spacer()
                    } else {
                        Text("Select an item")
                            .padding()
                    }
                }
                // Log Output
                if selectedItem == "Scan" && showLogField {
                    Divider()
                    VStack(spacing: 0) {
                        Rectangle()
                            .fill(Color.gray.opacity(0.5))
                            .frame(height: 12)
                            .cornerRadius(6)
                            .overlay(
                                Image(systemName: "line.horizontal.3")
                                    .foregroundColor(.gray)
                            )
                            .gesture(
                                DragGesture()
                                    .onChanged { value in
                                        let newHeight = logHeight - value.translation.height
                                        logHeight = max(70, min(400, newHeight))
                                    }
                            )
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Log Output")
                                    .font(.headline)
                                Spacer()
                                Button("Copy Log") {
                                    let pasteboard = NSPasteboard.general
                                    pasteboard.clearContents()
                                    pasteboard.setString(bleManager.logOutput, forType: .string)
                                }
                                .help("Copy log output to clipboard")
                                Button("Clear Log") {
                                    bleManager.clearLog()
                                }
                                .help("Clear the log output")
                            }
                            ScrollView([.horizontal, .vertical]) {
                                ScrollViewReader { proxy in
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text(bleManager.logOutput)
                                            .font(.system(.body, design: .monospaced))
                                            .frame(minWidth: 800, alignment: .leading)
                                            .padding(4)
                                            .textSelection(.enabled)
                                            .id("logBottom")
                                            .onChange(of: bleManager.logOutput) { _, _ in
                                                withAnimation(.easeOut(duration: 0.1)) {
                                                    proxy.scrollTo("logBottom", anchor: .bottomLeading)
                                                }
                                            }
                                    }
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                                }
                            }
                            .frame(height: logHeight)
                            .cornerRadius(8)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                    }
                }
            }
            .toolbar {
                if selectedItem == "Scan" {
                    ToolbarItemGroup(placement: .primaryAction) {
                        Button(action: { bleManager.toggleScanning() }) {
                            Text(bleManager.isScanning ? "Stop LE Scan" : "Start LE Scan")
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(bleManager.isScanning ? Color.red : Color.blue)
                                .cornerRadius(6)
                        }
                        .help(bleManager.isScanning ? "Stop LE Scan" : "Start LE Scan")
                        Spacer()
                        Button(action: { bleManager.clearDevices() }) {
                            Text("Clear List")
                        }
                        .help("Clear the list of discovered BLE devices")
                        Spacer()
                        Button(action: { showLogField.toggle() }) {
                            Text(showLogField ? "Hide Log" : "Show Log")
                        }
                        .help(showLogField ? "Hide Log" : "Show Log")
                    }
                }
            }
        }
        .onAppear {
            // Initialize showLogField from the setting
            showLogField = bleManager.showLogByDefault
        }
        .frame(minWidth: 620, idealWidth: 620, minHeight: 550, idealHeight: 550)
        .sheet(isPresented: $showJavaScriptHelp) {
            JavaScriptHelpView()
        }
        .sheet(isPresented: $showJavaScriptTestResult) {
            VStack(spacing: 16) {
                HStack {
                    Text("JavaScript Test Result")
                        .font(.title2)
                        .bold()
                    Spacer()
                    Button("Close") {
                        showJavaScriptTestResult = false
                    }
                    .buttonStyle(.bordered)
                }
                
                ScrollView {
                    Text(javascriptTestResult)
                        .font(.system(.body, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 400)
            }
            .padding()
            .frame(width: 500, height: 300)
            .onKeyPress(.escape) {
                showJavaScriptTestResult = false
                return .handled
            }
        }
    }

    // Function to test JavaScript script with clipboard data
    private func testJavaScriptScript() {
        let pasteboard = NSPasteboard.general
        guard let jsonString = pasteboard.string(forType: .string) else {
            javascriptTestResult = "Error: No JSON data found in clipboard.\n\nPlease copy device data from the device list first."
            showJavaScriptTestResult = true
            return
        }
        
        guard let jsonData = jsonString.data(using: .utf8),
              let deviceData = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else {
            javascriptTestResult = "Error: Invalid JSON data in clipboard.\n\nPlease copy device data from the device list first."
            showJavaScriptTestResult = true
            return
        }
        
        // Test the JavaScript script
        let result = bleManager.testJavaScriptScript(deviceData: deviceData)
        javascriptTestResult = result
        showJavaScriptTestResult = true
    }
    
    // Function to copy device data to clipboard
    private func copyDeviceDataToClipboard(_ device: BleDevice) {
        let deviceInfo: [String: Any] = [
            "timestamp": ISO8601DateFormatter().string(from: Date()),
            "deviceName": device.deviceName,
            "companyIdentifier": device.companyIdentifier,
            "companyName": bleManager.getCompanyName(for: device.companyIdentifier) ?? "",
            "uuid": device.uuid,
            "rssi": device.rssi,
            "txPower": device.txPower ?? "n/a",
            "isConnectable": device.isConnectable,
            "paired": device.paired,
            "advertisedServices": device.advertisedServices.map { service in
                let serviceName = bleManager.getServiceName(for: service)
                let serviceDataHex = bleManager.getServiceDataHex(for: service, in: device)
                return [
                    "uuid": service,
                    "name": serviceName,
                    "serviceData": serviceDataHex.uppercased()
                ]
            },
            "manufacturerData": device.manufacturerData.uppercased()
        ]
        
        if let jsonData = try? JSONSerialization.data(withJSONObject: deviceInfo, options: [.prettyPrinted]),
           let jsonString = String(data: jsonData, encoding: .utf8) {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(jsonString, forType: .string)
        }
    }
    
    // Computed property to check if any filters are active
    private var hasActiveFilters: Bool {
        !filterDeviceName.isEmpty || 
        !filterManufacturerData.isEmpty || 
        filterRSSI > -100 || 
        filterConnectable || 
        filterPaired
    }
    
    // Computed property for sorted and filtered devices
    private var sortedAndFilteredDevices: [BleDevice] {
        let filtered = bleManager.devices.filter { device in
            let matchesRSSI = device.rssi > filterRSSI
            let matchesConnectable = !filterConnectable || device.isConnectable
            let matchesName = filterDeviceName.isEmpty || device.deviceName.lowercased().contains(filterDeviceName.lowercased())
            let matchesManufacturer = filterManufacturerData.isEmpty || device.manufacturerData.lowercased().contains(filterManufacturerData.lowercased())
            return matchesRSSI && matchesConnectable && matchesName && matchesManufacturer
        }
        switch deviceSortOption {
        case .none:
            return filtered
        case .nameAZ:
            return filtered.sorted { $0.deviceName.localizedCaseInsensitiveCompare($1.deviceName) == .orderedAscending }
        case .nameZA:
            return filtered.sorted { $0.deviceName.localizedCaseInsensitiveCompare($1.deviceName) == .orderedDescending }
        case .rssiNearest:
            return filtered.sorted { $0.rssi > $1.rssi }
        case .rssiFarthest:
            return filtered.sorted { $0.rssi < $1.rssi }
        }
    }
}

// Helper function to convert hex string to ASCII, using □ for non-printable characters
func hexToAscii(_ hex: String) -> String {
    var ascii = ""
    var i = hex.startIndex
    while i < hex.endIndex {
        let next = hex.index(i, offsetBy: 2, limitedBy: hex.endIndex) ?? hex.endIndex
        let byteStr = String(hex[i..<next])
        if let byte = UInt8(byteStr, radix: 16) {
            if byte >= 32 && byte <= 126 {
                ascii.append(Character(UnicodeScalar(byte)))
            } else {
                ascii.append("\u{25A1}") // □
            }
        }
        i = next
    }
    return ascii
}

struct JavaScriptHelpView: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("JavaScript Scripting Help")
                    .font(.title2)
                    .bold()
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .buttonStyle(.bordered)
            }
            
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Your JavaScript code will receive a device object with the following properties:")
                        .font(.headline)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        Text("• deviceName: String - The device's advertised name")
                        Text("• uuid: String - The device's UUID")
                        Text("• rssi: Number - Signal strength (-100 to 0)")
                        Text("• isConnectable: Boolean - Whether the device is connectable")
                        Text("• txPower: Number or String - Transmit power level (or 'n/a' if not available)")
                        Text("• manufacturerData: String - Raw manufacturer data")
                        Text("• companyIdentifier: String - Company identifier code")
                        Text("• advertisedServices: Array - List of service UUIDs")
                        Text("• serviceData: Object - Service UUID to data mapping")
                        Text("• companyName: String - Human-readable company name")
                        Text("• paired: Boolean - Whether the device is paired")
                        Text("• timestamp: String - ISO 8601 timestamp")
                    }
                    .font(.system(.body, design: .monospaced))
                    .padding(.leading, 8)
                    
                    Divider()
                    
                    Text("Examples:")
                        .font(.headline)
                    
                    VStack(alignment: .leading, spacing: 12) {
                        Text("1. Filter and transform data:")
                            .font(.subheadline)
                            .bold()
                        
                        Text("""
                        // Only publish devices with RSSI > -50
                        if (deviceData.rssi > -50) {
                            return {
                                name: deviceData.deviceName,
                                signal: deviceData.rssi,
                                company: deviceData.companyName || 'Unknown',
                                timestamp: deviceData.timestamp
                            };
                        }
                        return null; // Don't publish weak signals
                        """)
                        .font(.system(.caption, design: .monospaced))
                        .padding(8)
                        .background(Color.gray.opacity(0.1))
                        .cornerRadius(6)
                        .textSelection(.enabled)
                        
                        Text("2. Add computed fields:")
                            .font(.subheadline)
                            .bold()
                        
                        Text("""
                        // Add signal quality indicator
                        var signalQuality = 'Poor';
                        if (deviceData.rssi > -30) signalQuality = 'Excellent';
                        else if (deviceData.rssi > -50) signalQuality = 'Good';
                        else if (deviceData.rssi > -70) signalQuality = 'Fair';
                        
                        return {
                            ...deviceData,
                            signalQuality: signalQuality,
                            distance: Math.abs(deviceData.rssi) + 'm away'
                        };
                        """)
                        .font(.system(.caption, design: .monospaced))
                        .padding(8)
                        .background(Color.gray.opacity(0.1))
                        .cornerRadius(6)
                        .textSelection(.enabled)
                        
                        Text("3. Parse manufacturer data:")
                            .font(.subheadline)
                            .bold()
                        
                        Text("""
                        // Extract MAC address from manufacturer data
                        var macAddress = null;
                        if (deviceData.manufacturerData && deviceData.manufacturerData.length >= 12) {
                            macAddress = deviceData.manufacturerData.substring(0, 12);
                        }
                        
                        return {
                            ...deviceData,
                            macAddress: macAddress,
                            hasMac: macAddress !== null
                        };
                        """)
                        .font(.system(.caption, design: .monospaced))
                        .padding(8)
                        .background(Color.gray.opacity(0.1))
                        .cornerRadius(6)
                        .textSelection(.enabled)
                    }
                    
                    Divider()
                    
                    Text("Important Notes:")
                        .font(.headline)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("• Your script must return a JSON object or null")

                        Text("• If your script returns null, the device won't be published")
                        Text("• If your script throws an error, the original data will be used")
                        Text("• The script runs for each device update")
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
                .padding()
            }
        }
        .frame(width: 600, height: 500)
        .padding()
    }
}

struct AboutViewInline: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                HStack(spacing: 16) {
                    if let appIcon = NSImage(named: "AppIcon") {
                        Image(nsImage: appIcon)
                            .resizable()
                            .frame(width: 64, height: 64)
                            .cornerRadius(12)
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("BLE-Scout")
                            .font(.title)
                            .bold()
                        Text("Version 1.0\n\n(C) 2025, Erik Lins")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("A Bluetooth Low Energy device scanner and explorer.")
                            .font(.body)
                            .multilineTextAlignment(.leading)
                    }
                }
                
                Divider()
                
                Text("Used Packages")
                    .font(.headline)
                    .fontWeight(.semibold)
                
                VStack(alignment: .leading, spacing: 12) {
                    PackageItem(
                        name: "CodeEditor",
                        description: "Code editor for SwiftUI",
                        githubUrl: "https://github.com/migueldeicaza/CodeEditor",
                        license: "MIT License"
                    )
                    
                    PackageItem(
                        name: "Highlightr",
                        description: "Syntax highlighting for Swift",
                        githubUrl: "https://github.com/raspu/Highlightr",
                        license: "MIT License"
                    )
                    
                    PackageItem(
                        name: "swift-mqtt",
                        description: "MQTT client library for Swift",
                        githubUrl: "https://github.com/emqx/swift-mqtt",
                        license: "Apache 2.0 License"
                    )
                    
                    PackageItem(
                        name: "swift-promise",
                        description: "Promise library for Swift",
                        githubUrl: "https://github.com/sutext/swift-promise",
                        license: "Apache 2.0 License"
                    )

                    PackageItem(
                        name: "SwiftTerm",
                        description: "Terminal emulator for SwiftUI",
                        githubUrl: "https://github.com/migueldeicaza/SwiftTerm",
                        license: "MIT License"
                    )
                    
                }
                
                Spacer()
            }
            .padding()
            .frame(maxWidth: 500)
        }
    }
}

struct PackageItem: View {
    let name: String
    let description: String
    let githubUrl: String
    let license: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(name)
                    .font(.headline)
                    .fontWeight(.semibold)
                Spacer()
                Text(license)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.gray.opacity(0.2))
                    .cornerRadius(4)
            }
            
            Text(description)
                .font(.subheadline)
                .foregroundColor(.secondary)
            
            Link("View on GitHub", destination: URL(string: githubUrl)!)
                .font(.caption)
                .foregroundColor(.blue)
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    ContentView()
}
