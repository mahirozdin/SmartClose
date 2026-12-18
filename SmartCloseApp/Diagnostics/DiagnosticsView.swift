import SwiftUI

struct DiagnosticsView: View {
    @EnvironmentObject var diagnosticsStore: DiagnosticsStore
    @EnvironmentObject var settingsStore: SettingsStore
    @State private var technicalDetailsExpanded = true
    @State private var diagnosticsPreferencesExpanded = false
    @State private var showsLoggingLevels = false

    var body: some View {
        let snapshot = diagnosticsStore.permissionSnapshot
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                Text("SmartClose Diagnostics")
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)

                permissions(snapshot)
                activity
                technical(snapshot)

                if !diagnosticsStore.events.isEmpty {
                    VStack(alignment: .leading, spacing: 7) {
                        heading("Recent Events")
                        card {
                            LazyVStack(alignment: .leading, spacing: 0) {
                                ForEach(diagnosticsStore.events) { event in
                                    if event.id != diagnosticsStore.events.first?.id { divider }
                                    eventSummary(event)
                                    if let details = event.details, !details.isEmpty {
                                        Text(details)
                                            .font(.smartCloseExplanation)
                                            .foregroundStyle(.secondary)
                                            .textSelection(.enabled)
                                            .padding(.leading, 40)
                                            .padding([.bottom, .trailing], 8)
                                    }
                                }
                            }
                        }
                    }
                }
                diagnosticsPreferences
            }
            .padding([.horizontal, .bottom], 20)
            .padding(.top, 6)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(minWidth: 600, minHeight: 560)
        .background { Color(nsColor: .windowBackgroundColor).ignoresSafeArea() }
    }

    private func permissions(_ snapshot: PermissionDiagnosticsSnapshot) -> some View {
        let accessibility = snapshot.accessibilityRow
        let input = snapshot.inputMonitoringRow
        let monitor = snapshot.eventMonitorState
        let statusLabels = Array(Set([accessibility.status.label, input.status.label, monitor.label])).sorted()
        return VStack(alignment: .leading, spacing: 7) {
            heading("Permission Health")
            card {
                healthRow(accessibility.title, icon: "hand.raised", value: accessibility.status.label,
                          color: permissionColor(accessibility.status), statusLabels: statusLabels)
                divider
                healthRow(input.title, icon: "keyboard", value: input.status.label,
                          color: permissionColor(input.status), statusLabels: statusLabels)
                divider
                if monitor == .running, let until = settingsStore.settings.pauseUntil, until > Date() {
                    TimelineView(.explicit([Date.now, until])) { context in
                        let paused = context.date < until
                        healthRow(String(localized: "Event Monitor"), icon: "waveform.path",
                                  value: paused ? String(localized: "Paused") : monitor.label,
                                  color: paused ? .orange : monitorColor(monitor), statusLabels: statusLabels)
                    }
                } else {
                    healthRow(String(localized: "Event Monitor"), icon: "waveform.path", value: monitor.label,
                              color: monitorColor(monitor), statusLabels: statusLabels)
                }
                if let message = snapshot.eventMonitorMessage {
                    divider
                    Text(message).font(.smartCloseExplanation).foregroundStyle(.secondary).padding(12)
                }
            }
        }
    }

    private var activity: some View {
        VStack(alignment: .leading, spacing: 7) {
            heading("Activity")
            card {
                HStack(spacing: 9) {
                    rowSymbol("macwindow")
                    Text("Frontmost App").font(.body.weight(.medium))
                    Spacer(minLength: 10)
                    Text(diagnosticsStore.frontmostAppSummary())
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                divider
                if let latest = diagnosticsStore.latest() {
                    eventSummary(latest)
                    DisclosureGroup {
                        latestDetails(latest)
                    } label: {
                        Text("Last Intercepted Action").font(.footnote.weight(.medium))
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
                } else {
                    Text("No recent activity yet. SmartClose only logs interception decisions after both permissions are granted and the app is enabled.")
                        .font(.smartCloseExplanation)
                        .foregroundStyle(.secondary)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func disclosureCard<Content: View>(
        _ title: LocalizedStringKey,
        icon: String,
        identifier: String,
        isExpanded: Binding<Bool>,
        @ViewBuilder content: () -> Content
    ) -> some View {
        card {
            Button {
                isExpanded.wrappedValue.toggle()
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: isExpanded.wrappedValue ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 10)
                        .accessibilityHidden(true)
                    rowSymbol(icon)
                    Text(title).font(.body.weight(.medium))
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(identifier)

            if isExpanded.wrappedValue {
                divider
                content()
            }
        }
    }

    private var diagnosticsPreferences: some View {
        disclosureCard(
            "Diagnostics Settings", icon: "gearshape", identifier: "diagnostics.preferences",
            isExpanded: $diagnosticsPreferencesExpanded
        ) {
            let diagnosticLabel = String(localized: "Enable diagnostics")
            let diagnosticBinding = settingsStore.binding(for: \.diagnosticsEnabled)

            HStack(spacing: 9) {
                rowSymbol("stethoscope")
                Text(diagnosticLabel)
                    .font(.body.weight(.medium))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture { diagnosticBinding.wrappedValue.toggle() }
                    .accessibilityHidden(true)
                SettingsSwitch(label: diagnosticLabel, identifier: "diagnostics.enabled", isOn: diagnosticBinding)
                    .fixedSize()
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 42)

            divider
            loggingLevelRow
        }
    }

    private var loggingLevelRow: some View {
        let activeLevel = settingsStore.settings.debugLoggingLevel
        return HStack(spacing: 9) {
            rowSymbol("doc.text")
            Text("Debug logging").font(.body.weight(.medium))
            Spacer(minLength: 10)

            Button {
                showsLoggingLevels.toggle()
            } label: {
                HStack(spacing: 7) {
                    Text(activeLevel.displayName)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 11)
                .frame(minHeight: 26)
                .background(.primary.opacity(0.075), in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Debug logging"))
            .accessibilityValue(Text(activeLevel.displayName))
            .accessibilityIdentifier("diagnostics.loggingLevel")
            .popover(isPresented: $showsLoggingLevels, arrowEdge: .bottom) {
                VStack(spacing: 0) {
                    ForEach(DebugLoggingLevel.allCases) { level in
                        if level != DebugLoggingLevel.allCases.first {
                            Divider().padding(.horizontal, 8)
                        }
                        Button {
                            settingsStore.update { $0.debugLoggingLevel = level }
                            showsLoggingLevels = false
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "checkmark")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Color.accentColor)
                                    .opacity(level == activeLevel ? 1 : 0)
                                    .accessibilityHidden(true)
                                    .frame(width: 14)
                                Text(level.displayName)
                                    .font(.body.weight(level == activeLevel ? .semibold : .regular))
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 8)
                            .frame(minHeight: 28)
                            .background(level == activeLevel ? Color.accentColor.opacity(0.16) : .clear,
                                        in: RoundedRectangle(cornerRadius: 7))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(level == activeLevel ? .isSelected : [])
                        .accessibilityIdentifier("diagnostics.loggingLevel." + level.rawValue)
                    }
                }
                .padding(7)
                .frame(minWidth: 160)
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 42)
    }

    private func latestDetails(_ event: DiagnosticEvent) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("App: \(event.appName) (\(event.bundleID))")
            Text("Window count: \(event.windowCount.map(String.init) ?? "-")")
            Text("Ignored windows: \(event.ignoredCount.map(String.init) ?? "-")")
            Text("Decision: \(event.decision.displayName)")
            Text("Reason: \(event.reason)")
            Text("Action taken: \(event.actionTaken)")
            if let details = event.details, !details.isEmpty { Text(details).font(.smartCloseExplanation) }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .textSelection(.enabled)
        .padding(.top, 6)
        .padding(.leading, 13)
    }

    private func eventSummary(_ event: DiagnosticEvent) -> some View {
        HStack(spacing: 9) {
            rowSymbol(event.decision == .requestQuit ? "arrow.turn.down.right" : "minus.circle")
            VStack(alignment: .leading, spacing: 3) {
                Text(event.appName).font(.body.weight(.medium))
                HStack(spacing: 5) {
                    Text(event.decision.displayName)
                    Text(verbatim: "·").accessibilityHidden(true)
                    Text(event.reason)
                }
                .font(.smartCloseExplanation)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text(event.timestamp, style: .time)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func technical(_ snapshot: PermissionDiagnosticsSnapshot) -> some View {
        disclosureCard(
            "Technical Details", icon: "info.circle", identifier: "diagnostics.technicalDetails",
            isExpanded: $technicalDetailsExpanded
        ) {
            VStack(alignment: .leading, spacing: 8) {
                techRow("Bundle ID", value: snapshot.appIdentity.bundleID)
                techRow("Code-Signing ID", value: snapshot.appIdentity.codeSigningIdentifier)
                techRow("Bundle Path", value: snapshot.appIdentity.bundlePath)
                if snapshot.accessibilityRow.status != .granted
                    || snapshot.inputMonitoringRow.status != .granted
                    || snapshot.eventMonitorState == .failed {
                    Divider()
                    Text("If permissions look stale after a signing or Debug-build change, reset TCC for SmartClose and try again:")
                        .font(.smartCloseExplanation)
                        .foregroundStyle(.secondary)
                    ForEach(snapshot.staleTCCResetCommands, id: \.self) { command in
                        Text(command)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
    }

    private func techRow(_ name: LocalizedStringKey, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(name)
                .foregroundStyle(.secondary)
                .frame(width: 170, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            Text(value)
                .font(.system(.body, design: .monospaced))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private func healthRow(_ name: String, icon: String, value: String, color: Color,
                           statusLabels: [String]) -> some View {
        HStack(spacing: 9) {
            rowSymbol(icon)
            Text(name).font(.body.weight(.medium))
            Spacer(minLength: 10)
            ZStack {
                // All rows reserve the width of the widest current label in this locale.
                ForEach(statusLabels, id: \.self) { title in label(title).hidden().accessibilityHidden(true) }
                label(value)
            }
            .font(.caption.weight(.semibold))
            .fixedSize()
            .frame(minWidth: 84, minHeight: 22)
            .padding(.horizontal, 5)
            .foregroundStyle(color)
            .background(color.opacity(0.12), in: Capsule())
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 34)
    }

    private func label(_ value: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(.foreground).frame(width: 5, height: 5).accessibilityHidden(true)
            Text(value).lineLimit(1)
        }
    }

    private func permissionColor(_ state: PermissionRowStatus) -> Color {
        switch state {
        case .granted: .green
        case .requesting, .recoveryNeeded: .orange
        case .missing: .red
        case .unknown: .secondary
        }
    }

    private func monitorColor(_ state: EventMonitorRuntimeState) -> Color {
        switch state {
        case .running: .green
        case .failed: .red
        case .idle: .orange
        case .disabled: .secondary
        }
    }

    private func rowSymbol(_ name: String) -> some View {
        Image(systemName: name).foregroundStyle(.secondary).frame(width: 19).accessibilityHidden(true)
    }

    private func heading(_ title: LocalizedStringKey) -> some View {
        Text(title).font(.headline).accessibilityAddTraits(.isHeader)
    }

    private var divider: some View {
        Divider().padding(.horizontal, 12).accessibilityHidden(true)
    }

    private func card<Content: View>(@ViewBuilder _ contents: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0, content: contents)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.10)).allowsHitTesting(false)
            }
    }
}
