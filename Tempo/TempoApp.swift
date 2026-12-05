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
            TodayMenu(controller: appDelegate.controller)
        }
    }
}

/// Temporary UI, until the Figma design is ready.
struct TodayMenu: View {
    let controller: AppController

    var body: some View {
        let summary = controller.todaySummary()

        Text("Today: \(summary.total.shortText)")
        Divider()
        if summary.shown.isEmpty {
            Text("Nothing yet")
        }
        ForEach(summary.shown) { total in
            Text("\(total.appName): \(total.duration.shortText)")
        }
        if summary.moreCount > 0 {
            Text("+\(summary.moreCount) more")
        }
        Divider()
        Button("Quit Tempo") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}
