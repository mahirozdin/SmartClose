import SwiftUI

struct AppRulesEditorView: View {
    @Binding var rules: [String: AppPolicy]

    @State private var newPattern = ""
    @State private var newPolicy: AppPolicy = .default
    @State private var showsPolicyChoices = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SettingsCard {
                if rules.isEmpty {
                    Text("No per-app rules")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 13)
                } else {
                    let keys = rules.keys.sorted()
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(keys, id: \.self) { key in
                            if key != keys.first { Divider() }
                            AppRuleRow(identifier: key, policy: binding(for: key)) {
                                _ = rules.removeValue(forKey: key)
                            }
                        }
                    }
                }
            }

            SettingsCard {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Bundle ID or pattern", text: $newPattern)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.large)
                        .onSubmit(add)

                    Divider()
                    policyDisclosure

                    if showsPolicyChoices || !trimmedPattern.isEmpty {
                        Divider()

                        HStack {
                            Spacer()
                            Button("Add", action: add)
                                .buttonStyle(RulesAddButtonStyle())
                                .controlSize(.large)
                                .disabled(!canAdd)
                        }
                    }
                }
                .padding(.vertical, 8)
            }

            Text("“Quit when last document closes” is for apps that keep an empty window open after their last document closes, such as Adobe Illustrator and InDesign. After you close a window, SmartClose asks the app how many documents are open and quits it only when none remain. macOS asks once for permission to control the app (Automation).")
                .font(.smartCloseExplanation)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var policyDisclosure: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                setPolicyChoicesVisible(!showsPolicyChoices)
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("Policy").font(.body.weight(.medium))
                    Spacer(minLength: 8)
                    if !showsPolicyChoices {
                        Text(newPolicy.displayName)
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Image(systemName: showsPolicyChoices ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 26)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Policy"))
            .accessibilityValue(Text(newPolicy.displayName))

            if showsPolicyChoices {
                ForEach(AppPolicy.allCases) { policy in
                    let selected = policy == newPolicy
                    Button {
                        newPolicy = policy
                        setPolicyChoicesVisible(false)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                                .opacity(selected ? 1 : 0)
                                .accessibilityHidden(true)
                                .frame(width: 14)
                            Text(policy.displayName)
                                .font(.body.weight(selected ? .semibold : .regular))
                                .fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .frame(minHeight: 27)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(selected ? Color.accentColor.opacity(0.19) : .clear,
                                    in: RoundedRectangle(cornerRadius: 7))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    private func setPolicyChoicesVisible(_ visible: Bool) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) {
            showsPolicyChoices = visible
        }
    }

    private var trimmedPattern: String { newPattern.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var canAdd: Bool {
        InstalledApp.isValidRulePattern(trimmedPattern) && rules[trimmedPattern] == nil
    }

    private func add() {
        let key = trimmedPattern
        guard canAdd else { return }
        rules[key] = newPolicy
        requestAutomationIfNeeded(pattern: key, policy: newPolicy)
        newPattern = ""
        newPolicy = .default
        setPolicyChoicesVisible(false)
    }

    private func requestAutomationIfNeeded(pattern: String, policy: AppPolicy) {
        guard policy == .quitWhenLastDocumentCloses else { return }
        AutomationPermission.requestForRunningApps(matching: pattern)
    }

    private func binding(for key: String) -> Binding<AppPolicy> {
        Binding(
            get: { rules[key] ?? .default },
            set: {
                guard let current = rules[key], current != $0 else { return }
                rules[key] = $0
                requestAutomationIfNeeded(pattern: key, policy: $0)
            }
        )
    }
}
