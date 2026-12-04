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

final class AppDelegate: NSObject, NSApplicationDelegate {
    let controller = AppController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        switch controller.role {
        case .tracking:
            controller.start()
        case .developerTool:
            break // unit tests or Xcode Previews: don't track real apps
        case .duplicate:
            print("[Tempo] Another copy of Tempo is already running. Quit it first; this copy will quit now.")
            NSApplication.shared.terminate(nil)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard controller.role == .tracking else { return }
        controller.stop()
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
