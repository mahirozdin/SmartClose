import AppKit
import SwiftUI

struct EditableStringList: View {
    let placeholder: LocalizedStringKey
    @Binding var items: [String]
    @State private var newItem = ""

    private var trimmed: String { newItem.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canAdd: Bool { InstalledApp.isValidRulePattern(trimmed) && !items.contains(trimmed) }
    private var distinctItems: [String] {
        var seen = Set<String>()
        return items.filter { seen.insert($0).inserted }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SettingsCard {
                if items.isEmpty {
                    Text("None").foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 13)
                } else {
                    let entries = distinctItems
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(entries, id: \.self) { entry in
                            if entry != entries.first { Divider() }
                            AppRuleRow(identifier: entry) { items.removeAll { $0 == entry } }
                        }
                    }
                }
            }
            SettingsCard {
                HStack(spacing: 8) {
                    TextField(placeholder, text: $newItem)
                        .accessibilityLabel(Text("Bundle ID or pattern"))
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(add)
                    Button("Add", action: add)
                        .buttonStyle(RulesAddButtonStyle())
                        .disabled(!canAdd)
                }
                .padding(.vertical, 8)
                .controlSize(.large)
            }
        }
    }

    private func add() {
        guard canAdd else { return }
        items.append(trimmed)
        newItem = ""
    }
}

struct AppRuleRow: View {
    let identifier: String
    var policy: Binding<AppPolicy>? = nil
    let remove: () -> Void
    @State private var showPolicyMenu = false
    @State private var showDetails = false
    @State private var app: RuleAppPresentation?

    var body: some View {
        HStack(spacing: 9) {
            Group {
                if let app {
                    Image(nsImage: app.icon).resizable().aspectRatio(contentMode: .fit)
                } else {
                    Image(systemName: identifier.contains("*") ? "asterisk" : "app")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 22, height: 22)
            .accessibilityHidden(true)
            Text(app?.name ?? identifier)
                .font(.body.weight(.medium))
                .lineLimit(1)
                .truncationMode(.middle)
                .help(app?.name ?? identifier)
            Spacer(minLength: 6)

            if let policy {
                actionIcon("slider.horizontal.3", label: Text("Policy"),
                           help: Text(policy.wrappedValue.displayName)) {
                    showPolicyMenu.toggle()
                }
                .accessibilityValue(Text(policy.wrappedValue.displayName))
                .popover(isPresented: $showPolicyMenu, arrowEdge: .bottom) {
                    policyMenu(policy)
                }
            }

            actionIcon("info.circle", label: Text("Bundle ID or pattern")) { showDetails.toggle() }
                .popover(isPresented: $showDetails, arrowEdge: .trailing) {
                    VStack(alignment: .leading, spacing: 9) {
                        Text(app?.name ?? identifier).font(.headline)
                        Text(identifier.contains("*") ? "Bundle ID or pattern" : "Bundle ID")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(identifier)
                            .font(.system(.body, design: .monospaced))
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Copy ID") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(identifier, forType: .string)
                        }
                    }
                    .padding(13)
                    .frame(minWidth: 225, idealWidth: 270, maxWidth: 340, alignment: .leading)
                }

            actionIcon("trash", label: Text("Remove"), action: remove)
        }
        .frame(minHeight: 39)
        .task(id: identifier) {
            let presentation = await RuleAppPresentation.resolve(identifier)
            if !Task.isCancelled { app = presentation }
        }
    }

    private func policyMenu(_ selection: Binding<AppPolicy>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(AppPolicy.allCases) { policy in
                if policy != AppPolicy.allCases.first {
                    Divider()
                        .padding(.horizontal, 8)
                        .accessibilityHidden(true)
                }

                let selected = selection.wrappedValue == policy
                Button {
                    selection.wrappedValue = policy
                    showPolicyMenu = false
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                            .opacity(selected ? 1 : 0)
                            .frame(width: 14)
                            .accessibilityHidden(true)
                        Text(policy.displayName)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8)
                    .frame(minHeight: 27)
                    .background(selected ? Color.accentColor.opacity(0.16) : .clear,
                                in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(8)
        .frame(idealWidth: 300, maxWidth: 330)
    }

    private func actionIcon(_ icon: String, label: Text, help: Text? = nil,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)
                .background(Color.secondary.opacity(0.15), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(help ?? label)
    }
}

private struct RuleAppPresentation {
    let name: String
    let icon: NSImage

    @MainActor static func resolve(_ identifier: String) async -> Self? {
        guard InstalledApp.isValidBundleID(identifier) else { return nil }
        let registered = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier)
        // Spotlight may need to wait for a mounted volume. Do not block scrolling.
        let worker = Task.detached(priority: .utility) {
            guard !Task.isCancelled else { return nil as InstalledApp? }
            return InstalledApp.resolveRuleApp(bundleID: identifier, registeredURL: registered)
        }
        let match = await withTaskCancellationHandler {
            await worker.value
        } onCancel: {
            worker.cancel()
        }
        guard !Task.isCancelled, let match else { return nil }
        return Self(name: match.name, icon: NSWorkspace.shared.icon(forFile: match.url.path))
    }
}

struct RulesAddButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let fill = Color(nsColor: isEnabled ? .systemBlue : .unemphasizedSelectedContentBackgroundColor)
        configuration.label
            .font(.body.weight(.medium))
            .foregroundStyle(isEnabled ? Color.white : Color.primary)
            .padding(.horizontal, 13)
            .frame(minWidth: 88, minHeight: 28)
            .background(fill.opacity(isEnabled && configuration.isPressed ? 0.78 : 1), in: Capsule())
            .contentShape(Capsule())
    }
}
