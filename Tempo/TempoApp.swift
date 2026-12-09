//
//  TempoApp.swift
//  Tempo
//
//  Created by Denisa Birau on 02.12.2026.
//

import SwiftUI

@main
struct TempoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Tempo", systemImage: "hourglass") {
            TodayPanel(controller: appDelegate.controller)
        }
        // A panel with our own layout instead of a classic menu.
        .menuBarExtraStyle(.window)
    }
}
