//
//  BLE_ScoutApp.swift
//  BLE-Scout
//
//  Created by Erik Lins on 25.07.25.
//

import SwiftUI

@main
struct BLE_ScoutApp: App {
    init() {
        // Suppress Metal warnings
        UserDefaults.standard.set(false, forKey: "MTL_ENABLE_DEBUG_INFO")
    }
    
    var body: some Scene {
        Window("BLE-Scout", id: "main") {
            ContentView()
        }
    }
}
