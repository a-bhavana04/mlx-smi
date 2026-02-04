//
//  mlx_smiApp.swift
//  mlx-smi
//
//  Created by Bhavana Anand on 2/4/26.
//

import SwiftUI
import AppKit

@main
struct mlx_smiApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store: TelemetryStore

    init() {
        let s = TelemetryStore()
        _store = StateObject(wrappedValue: s)
        s.setUIVisible(false)
        s.start()
    }

    var body: some Scene {
        MenuBarExtra("MLX-SMI", systemImage: "memorychip") {
            ContentView()
                .environmentObject(store)
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Menu bar utility: keep it out of the Dock by default.
        NSApp.setActivationPolicy(.accessory)
    }
}
