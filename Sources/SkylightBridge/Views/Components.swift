import AppKit
import SwiftUI

enum AppVersion {
    static var description: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            ?? "Development"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        return build.map { "\(version) (\($0))" } ?? version
    }
}

struct StatusBadge: View {
    enum Tone {
        case neutral
        case positive
        case warning
    }

    let title: String
    var tone: Tone = .neutral

    var body: some View {
        switch tone {
        case .neutral:
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(.quaternary.opacity(0.6), in: Capsule())
        case .positive:
            statusLabel(systemImage: "checkmark.circle.fill", color: .green)
        case .warning:
            statusLabel(systemImage: "exclamationmark.triangle.fill", color: .orange)
        }
    }

    private func statusLabel(systemImage: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: systemImage)
                .foregroundStyle(color)
                .imageScale(.small)
            Text(title)
                .foregroundStyle(.secondary)
        }
        .font(.callout)
        .accessibilityElement(children: .combine)
    }
}

struct SectionHeader: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.primary)
            if let subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .textCase(nil)
        .padding(.bottom, 2)
    }
}

struct TipFooter: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("Tip")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(.quaternary.opacity(0.6), in: Capsule())
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 2)
    }
}

struct GroupedPageLayout: ViewModifier {
    func body(content: Content) -> some View {
        content
            .contentMargins(.horizontal, 24, for: .scrollContent)
    }
}

extension View {
    func groupedPageLayout() -> some View {
        modifier(GroupedPageLayout())
    }
}

struct AccessRow: View {
    let title: String
    let detail: String
    let isAuthorized: Bool
    var deniedPane: String? = nil
    var isDenied: Bool = false
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(isDenied
                    ? "Access was denied. Grant it in System Settings, then return here."
                    : detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            StatusBadge(
                title: isAuthorized ? "Granted" : (isDenied ? "Denied" : "Not granted"),
                tone: isAuthorized ? .positive : .warning
            )
            if isDenied, let deniedPane {
                Button("Open System Settings…") {
                    if let url = URL(
                        string: "x-apple.systempreferences:com.apple.preference.security?\(deniedPane)"
                    ) {
                        NSWorkspace.shared.open(url)
                    }
                }
            } else {
                Button(isAuthorized ? "Refresh" : "Allow Access", action: action)
            }
        }
        .padding(.vertical, 2)
    }
}

struct MappingRow: View {
    let systemImage: String
    let title: String
    let subtitle: String
    var caption: String? = nil
    @Binding var isEnabled: Bool
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .frame(width: 22)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .fontWeight(.medium)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let caption {
                    Text(caption)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer(minLength: 12)

            Toggle("Enabled", isOn: $isEnabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .accessibilityLabel("Enable \(title)")
                .accessibilityValue(isEnabled ? "Enabled" : "Paused")

            Menu {
                Button("Edit…", systemImage: "pencil", action: onEdit)
                Divider()
                Button("Delete Mapping…", systemImage: "trash", role: .destructive, action: onDelete)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Actions for \(title)")
        }
        .padding(.vertical, 4)
        .contextMenu {
            Button("Edit…", action: onEdit)
            Button("Delete Mapping…", role: .destructive, action: onDelete)
        }
    }
}

struct EmptyConfigurationRow: View {
    let text: String

    var body: some View {
        Text(text)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 10)
    }
}

struct EditorFooter: View {
    let confirmTitle: String
    let canConfirm: Bool
    let onCancel: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack {
                Button("Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(confirmTitle, action: onConfirm)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canConfirm)
            }
            .padding(12)
        }
        .background(.bar)
    }
}

@MainActor
func savingBinding(_ source: Binding<Bool>, onSet: @escaping @MainActor () -> Void) -> Binding<Bool> {
    Binding(
        get: { source.wrappedValue },
        set: { value in
            source.wrappedValue = value
            onSet()
        }
    )
}
