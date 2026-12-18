import Combine
import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var permissionManager: PermissionManager
    @EnvironmentObject var inputMonitoringManager: InputMonitoringManager
    @EnvironmentObject var settingsStore: SettingsStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let onRestart: () -> Void
    let onFinish: () -> Void

    @State private var step: OnboardingProgress.Step = .permissions
    @State private var permissionMarkScale: CGFloat = 1
    @State private var shouldPulsePermissionMark = false

    private let refreshTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            switch step {
            case .permissions:
                permissionStep
            case .quickSetup:
                quickSetupStep
            case .allSet:
                allSetStep
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 38)
        .padding(.bottom, 24)
        .frame(minWidth: 620, minHeight: 460)
        .background { Color(nsColor: .windowBackgroundColor).ignoresSafeArea() }
        .onAppear {
            refreshPermissions()
            syncStepFromSettings()
        }
        .onReceive(refreshTimer) { _ in
            guard step == .permissions, !allPermissionsGranted else { return }
            refreshPermissions()
        }
        .onChange(of: allPermissionsGranted) { granted in
            if granted {
                shouldPulsePermissionMark = step == .permissions && !reduceMotion
            } else {
                resetPermissionMark()
                if step != .permissions {
                    step = .permissions
                }
            }
        }
        .onChange(of: step) { newStep in
            if newStep != .permissions {
                resetPermissionMark()
            }
        }
        .onChange(of: reduceMotion) { isReduced in
            if isReduced {
                resetPermissionMark()
            }
        }
        .task(id: shouldPulsePermissionMark) {
            guard shouldPulsePermissionMark, step == .permissions, !reduceMotion else { return }
            withAnimation(.easeOut(duration: 0.17)) {
                permissionMarkScale = 1.12
            }
            do {
                try await Task.sleep(for: .milliseconds(170))
                try Task.checkCancellation()
            } catch {
                return
            }
            withAnimation(.easeInOut(duration: 0.28)) {
                permissionMarkScale = 1
            }
            shouldPulsePermissionMark = false
        }
    }

    private func resetPermissionMark() {
        shouldPulsePermissionMark = false
        permissionMarkScale = 1
    }

    private var allPermissionsGranted: Bool {
        permissionManager.isGranted && inputMonitoringManager.isGranted
    }

    private var permissionStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(spacing: 6) {
                Image("OnboardingMark")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 72, height: 72)
                    .scaleEffect(permissionMarkScale)
                    .accessibilityHidden(true)

                Text("Welcome to SmartClose")
                    .font(.title)
                    .bold()

                Text("SmartClose needs two permissions")
                    .font(.headline)
                    .padding(.top, 2)

                Text("Grant both permissions below before SmartClose starts monitoring\nclicks on the red close button.")
                    .font(.smartCloseExplanation)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)

            VStack(spacing: 10) {
                PermissionRequirementRow(row: permissionManager.row) {
                    handlePrimaryAction(for: permissionManager.row)
                }
                PermissionRequirementRow(row: inputMonitoringManager.row) {
                    handlePrimaryAction(for: inputMonitoringManager.row)
                }
            }

            Spacer(minLength: 10)

            VStack(spacing: 12) {
                Divider()
                HStack {
                    Spacer()
                    Button("Continue") {
                        enterQuickSetup()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!allPermissionsGranted)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
    }

    private var quickSetupStep: some View {
        VStack(spacing: 12) {
            VStack(spacing: 18) {
                VStack(spacing: 9) {
                    setupStepIcon("slider.horizontal.3")

                    Text("Quick Setup")
                        .font(.title.bold())

                    Text("These defaults are safe to change later in Settings.")
                        .font(.smartCloseExplanation)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.center)

                VStack(spacing: 0) {
                    quickSetupToggle(
                        "Enable SmartClose", symbol: "power",
                        id: "onboarding.enableSmartClose",
                        isOn: settingsStore.binding(for: \.isEnabled)
                    )

                    Divider().padding(.horizontal, 16)

                    quickSetupToggle(
                        "Start SmartClose at login", symbol: "clock.arrow.circlepath",
                        id: "onboarding.startAtLogin",
                        isOn: settingsStore.binding(for: \.launchAtLogin)
                    )
                }
                .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 14))
                .overlay {
                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(.primary.opacity(0.10))
                        .allowsHitTesting(false)
                }
            }
            .frame(maxWidth: 440)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()
            HStack {
                Button("Back") {
                    step = .permissions
                }
                Spacer()
                Button("Continue") {
                    enterAllSet()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .onAppear {
            persistQuickSetupState()
            if !settingsStore.settings.isEnabled {
                settingsStore.update { $0.isEnabled = true }
            }
        }
    }

    private func quickSetupToggle(
        _ title: String.LocalizationValue,
        symbol: String,
        id: String,
        isOn: Binding<Bool>
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 30)
                .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)

            let label = String(localized: title)
            Text(label)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { isOn.wrappedValue.toggle() }
                .accessibilityHidden(true)
            SettingsSwitch(label: label, identifier: id, isOn: isOn)
                .fixedSize()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func setupStepIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 25, weight: .semibold))
            .foregroundStyle(Color.accentColor)
            .frame(width: 54, height: 54)
            .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 15))
            .accessibilityHidden(true)
    }

    private var allSetStep: some View {
        VStack(spacing: 12) {
            VStack(spacing: 9) {
                setupStepIcon("checkmark")

                Text("All set")
                    .font(.title.bold())

                Text("SmartClose is ready. You can manage rules, diagnostics, and permissions anytime from the menu bar.")
                    .font(.smartCloseExplanation)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 440)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()
            HStack {
                Spacer()
                Button("Finish") {
                    completeOnboarding()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .onAppear {
            settingsStore.update {
                $0.onboardingProgress.lastStep = .allSet
                $0.onboardingProgress.requestedRelaunch = false
            }
        }
    }

    private func handlePrimaryAction(for row: PermissionRowModel) {
        switch row.kind {
        case .accessibility:
            switch row.action {
            case .requestSystemPrompt:
                Log.permissions.info("Onboarding: user tapped Grant Access (AX)")
                permissionManager.requestAccess()
            case .openSettings:
                Log.permissions.info("Onboarding: user tapped Open Settings (AX)")
                permissionManager.openSystemSettings()
            case .relaunchApp:
                requestRelaunch()
            case .none:
                break
            }
        case .inputMonitoring:
            switch row.action {
            case .requestSystemPrompt:
                Log.permissions.info("Onboarding: user tapped Grant Access (Input Monitoring)")
                inputMonitoringManager.requestAccess()
            case .openSettings:
                Log.permissions.info("Onboarding: user tapped Open Settings (Input Monitoring)")
                inputMonitoringManager.openSystemSettings()
            case .relaunchApp:
                requestRelaunch()
            case .none:
                break
            }
        }
    }

    private func refreshPermissions() {
        permissionManager.refreshStatus()
        inputMonitoringManager.refreshStatus()
    }

    private func syncStepFromSettings() {
        let resolved = OnboardingProgress.resolvedStep(
            for: settingsStore.settings,
            permissionsGranted: allPermissionsGranted
        )

        switch resolved {
        case .permissions:
            step = .permissions
        case .quickSetup:
            persistQuickSetupState()
            step = .quickSetup
        case .allSet:
            step = .allSet
        }

        if settingsStore.settings.onboardingProgress.requestedRelaunch {
            settingsStore.update { $0.onboardingProgress.requestedRelaunch = false }
        }
    }

    private func persistQuickSetupState() {
        settingsStore.update {
            $0.onboardingProgress.lastStep = .quickSetup
            $0.onboardingProgress.hasSeenQuickSetup = true
            $0.onboardingProgress.requestedRelaunch = false
        }
    }

    private func enterQuickSetup() {
        persistQuickSetupState()
        step = .quickSetup
    }

    private func enterAllSet() {
        settingsStore.update {
            $0.onboardingProgress.lastStep = .allSet
            $0.onboardingProgress.requestedRelaunch = false
        }
        step = .allSet
    }

    private func completeOnboarding() {
        settingsStore.update {
            $0.firstRunCompleted = true
            $0.onboardingProgress.lastStep = .allSet
            $0.onboardingProgress.requestedRelaunch = false
        }
        onFinish()
    }

    private func requestRelaunch() {
        settingsStore.update { $0.onboardingProgress.requestedRelaunch = true }
        onRestart()
    }
}

struct PermissionRequirementRow: View {
    let row: PermissionRowModel
    let onPrimaryAction: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: permissionIcon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(row.status == .granted ? Color.green : Color.accentColor)
                .frame(width: 34, height: 34)
                .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 9))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                Text(row.title)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)

                Text(row.reason)
                    .font(.smartCloseExplanation)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if shouldShowStatusMessage {
                    Text(row.message)
                        .font(.smartCloseExplanation)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            trailingControl
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.primary.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.10))
        )
    }

    private var permissionIcon: String {
        switch row.kind {
        case .accessibility: "hand.raised"
        case .inputMonitoring: "keyboard"
        }
    }

    private var controlID: String {
        switch row.kind {
        case .accessibility: "onboarding.permission.accessibility"
        case .inputMonitoring: "onboarding.permission.inputMonitoring"
        }
    }

    @ViewBuilder private var trailingControl: some View {
        if let title = row.action.title {
            Button(action: onPrimaryAction) {
                controlFace(title, tint: row.action == .requestSystemPrompt
                    ? Color.accentColor : Color.primary.opacity(0.08),
                    foreground: row.action == .requestSystemPrompt ? .white : .primary)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(controlID + ".action")
        } else {
            controlFace(
                row.status.label,
                tint: row.status == .granted ? Color.green.opacity(0.16) : Color.primary.opacity(0.07),
                foreground: row.status == .granted ? Color.green : Color.secondary,
                checkmark: row.status == .granted
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(row.status.label))
            .accessibilityIdentifier(controlID + ".status")
        }
    }

    private func controlFace(
        _ title: String, tint: Color, foreground: Color, checkmark: Bool = false
    ) -> some View {
        HStack(spacing: 6) {
            if checkmark {
                Image(systemName: "checkmark")
                    .accessibilityHidden(true)
            }
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(foreground)
        .padding(.horizontal, 8)
        .frame(width: 172, height: 28)
        .background(tint, in: RoundedRectangle(cornerRadius: 7))
        .contentShape(RoundedRectangle(cornerRadius: 7))
    }

    private var shouldShowStatusMessage: Bool {
        switch row.status {
        case .missing: row.action == .openSettings
        case .requesting, .recoveryNeeded: true
        case .unknown, .granted: false
        }
    }
}
