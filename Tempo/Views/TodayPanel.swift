import SwiftUI

/// The panel that opens from the menu bar icon: the day's total, then one row
/// per category that opens into its apps. A plain look, until the Figma design.
struct TodayPanel: View {
    let controller: AppController

    var body: some View {
        let summary = controller.todaySummary()

        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Today")
                Spacer()
                Text(summary.total.shortText)
                    .monospacedDigit()
            }
            .font(.headline)
            .padding(.horizontal, 8)

            if controller.tracker.isIdle {
                Text("Paused (idle)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.top, 2)
            }

            Divider().padding(.vertical, 8)

            if summary.categories.isEmpty {
                Text("Nothing yet")
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
            }
            ForEach(summary.categories) { category in
                CategorySection(
                    category: category,
                    isExpanded: controller.expandedCategories.contains(category.category)
                ) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        controller.toggle(category.category)
                    }
                }
            }

            Divider().padding(.vertical, 8)

            let week = controller.weekReport()
            // Temporary, until the weekly report has its own design.
            Text("This week: \(week.total.shortText) (\(week.change.signedShortText) vs last week)")
                .font(.callout)
                .foregroundStyle(.secondary)
                // Wraps onto a second line instead of being cut off.
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 8)
                .padding(.bottom, 4)

            LaunchAtLoginRows(launchAtLogin: controller.launchAtLogin)

            PanelRow {
                NSApplication.shared.terminate(nil)
            } label: {
                Text("Quit Tempo")
                Spacer()
                Text("⌘Q").foregroundStyle(.secondary)
            }
            .keyboardShortcut("q")
        }
        .padding(12)
        .frame(width: 280)
        .onAppear {
            // The totals refresh every 15 seconds; opening the panel shouldn't wait for that.
            controller.refresh()
            // The setting may have been changed in System Settings meanwhile.
            controller.launchAtLogin.refresh()
        }
    }
}

/// "Launch at Login" with a checkmark, and what to do if macOS needs approval.
private struct LaunchAtLoginRows: View {
    let launchAtLogin: LaunchAtLogin

    var body: some View {
        PanelRow(action: launchAtLogin.toggle) {
            Text("Launch at Login")
            Spacer()
            Image(systemName: "checkmark")
                .font(.callout.weight(.semibold))
                .opacity(launchAtLogin.isChecked ? 1 : 0)
        }

        if let note = launchAtLogin.note {
            Text(note)
                .font(.caption)
                .foregroundStyle(launchAtLogin.needsApproval || launchAtLogin.errorMessage != nil
                                 ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 8)
                .padding(.bottom, 4)
        }

        if launchAtLogin.needsApproval {
            PanelRow(action: launchAtLogin.openLoginItemsSettings) {
                Text("Open Login Items Settings…")
                Spacer()
            }
        }
    }
}

/// A category row and, when open, the list of its apps below it.
private struct CategorySection: View {
    let category: CategoryTotal
    let isExpanded: Bool
    let toggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PanelRow(action: toggle) {
                Circle()
                    .fill(category.category.color)
                    .frame(width: 8, height: 8)
                Text(category.category.name)
                Spacer()
                Text(category.duration.shortText)
                    .monospacedDigit()
                Chevron()
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
            }

            if isExpanded {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(category.apps) { app in
                        HStack(spacing: 8) {
                            Text(app.appName)
                                .lineLimit(1)
                            Spacer()
                            Text(app.duration.shortText)
                                .monospacedDigit()
                            // Invisible, so the times line up with the category's.
                            Chevron().hidden()
                        }
                    }
                    if category.apps.isEmpty {
                        Text("Only apps used for under a minute")
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                // Lined up with the category name, after the coloured dot.
                .padding(.leading, 8 + 8 + 8)
                .padding(.trailing, 8)
                .padding(.top, 2)
                .padding(.bottom, 6)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
}

/// A clickable row that lights up under the pointer, like a menu item.
private struct PanelRow<Label: View>: View {
    let action: () -> Void
    @ViewBuilder let label: Label
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                label
            }
            .padding(.vertical, 5)
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
            .background(
                isHovered ? Color.primary.opacity(0.08) : .clear,
                in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct Chevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.tertiary)
    }
}

private extension AppCategory {
    var color: Color {
        switch self {
        case .university: .blue
        case .design: .pink
        case .coding: .green
        case .socials: .purple
        case .personal: .orange
        case .uncategorized: .gray
        }
    }
}
