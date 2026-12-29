import SwiftUI
import AppKit
import MacLumaCore

struct BatteryOptimizationView: View {
    @Bindable var controller: MacLumaController

    private static let presetApps: [AppPauseRule] = [
        AppPauseRule(bundleIdentifier: "us.zoom.xos", appName: "Zoom", trigger: .running),
        AppPauseRule(bundleIdentifier: "com.apple.dt.Xcode", appName: "Xcode", trigger: .frontmost),
        AppPauseRule(bundleIdentifier: "com.apple.FinalCut", appName: "Final Cut Pro", trigger: .running),
        AppPauseRule(bundleIdentifier: "com.valvesoftware.steam", appName: "Steam", trigger: .running)
    ]

    var body: some View {
        Form {
            Section("Live System Power Telemetry") {
                HStack(spacing: 12) {
                    metricCard(
                        title: "Power Source",
                        value: controller.powerSnapshot.isOnBattery ? "Battery" : "AC Adapter",
                        icon: controller.powerSnapshot.isOnBattery ? "battery.75percent" : "bolt.fill",
                        tint: controller.powerSnapshot.isOnBattery ? .orange : .green
                    )
                    metricCard(
                        title: "Battery Level",
                        value: controller.powerSnapshot.batteryPercent.map { "\($0)%" } ?? "N/A",
                        icon: "battery.100percent",
                        tint: .blue
                    )
                    metricCard(
                        title: "Low Power Mode",
                        value: controller.powerSnapshot.isLowPowerMode ? "Enabled" : "Off",
                        icon: "leaf.fill",
                        tint: controller.powerSnapshot.isLowPowerMode ? .yellow : .secondary
                    )
                    metricCard(
                        title: "Thermal State",
                        value: controller.powerSnapshot.thermalLabel,
                        icon: "thermometer.medium",
                        tint: controller.powerSnapshot.thermalState == .nominal ? .green : .orange
                    )
                }
                .padding(.vertical, 4)
            }

            Section("Battery & Thermal Rules") {
                Toggle("Pause whenever running on battery", isOn: $controller.settings.pauseOnBattery)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Pause below battery percentage")
                        Text(controller.settings.pauseBelowBatteryPercent == 0
                             ? "Disabled"
                             : "Auto-pause when battery drops to \(controller.settings.pauseBelowBatteryPercent)% or lower")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker("", selection: $controller.settings.pauseBelowBatteryPercent) {
                        Text("Off").tag(0)
                        Text("10%").tag(10)
                        Text("20%").tag(20)
                        Text("30%").tag(30)
                        Text("40%").tag(40)
                        Text("50%").tag(50)
                    }
                    .labelsHidden()
                    .frame(width: 90)
                }

                Toggle("Pause when macOS Low Power Mode is active", isOn: $controller.settings.pauseOnLowPowerMode)
                Toggle("Pause during serious or critical thermal throttling", isOn: $controller.settings.pauseOnThermalThrottling)
            }

            Section("Desktop Visibility & Sleep") {
                Toggle("Pause display when desktop is covered by windows", isOn: $controller.settings.pauseWhenOccluded)

                if controller.settings.pauseWhenOccluded {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Coverage threshold")
                            Text("Pause a display once windows cover at least \(Int((controller.settings.occlusionThreshold * 100).rounded()))% of it")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Slider(value: $controller.settings.occlusionThreshold, in: 0.50...1.0, step: 0.05)
                            .frame(width: 160)
                        Text("\(Int((controller.settings.occlusionThreshold * 100).rounded()))%")
                            .monospacedDigit()
                            .frame(width: 40, alignment: .trailing)
                    }
                }

                Toggle("Pause when screen is locked", isOn: $controller.settings.pauseOnScreenLock)
                Toggle("Pause when display sleeps", isOn: $controller.settings.pauseOnDisplaySleep)
            }

            Section("Memory Optimization") {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Unload video memory after pause")
                        Text(unloadDelayDescription(controller.settings.unloadPlayerAfterPauseSeconds))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker("", selection: $controller.settings.unloadPlayerAfterPauseSeconds) {
                        Text("Off").tag(0)
                        Text("30s").tag(30)
                        Text("1 min").tag(60)
                        Text("2 min").tag(120)
                        Text("5 min").tag(300)
                    }
                    .labelsHidden()
                    .frame(width: 100)
                }
            }

            Section("Per-App Pause Rules") {
                if controller.settings.appPauseRules.isEmpty {
                    Text("No per-app pause rules configured. Add an app to automatically pause wallpapers while it is frontmost or running.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(controller.settings.appPauseRules) { rule in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rule.appName)
                                    .font(.callout.weight(.medium))
                                Text(rule.bundleIdentifier)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Picker(
                                "",
                                selection: Binding(
                                    get: { rule.trigger },
                                    set: { newTrigger in
                                        controller.updateAppPauseRuleTrigger(
                                            bundleIdentifier: rule.bundleIdentifier,
                                            trigger: newTrigger
                                        )
                                    }
                                )
                            ) {
                                ForEach(AppPauseTrigger.allCases) { trigger in
                                    Text(trigger.displayName).tag(trigger)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 110)

                            Button(role: .destructive) {
                                controller.removeAppPauseRule(bundleIdentifier: rule.bundleIdentifier)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .help("Remove rule")
                        }
                        .padding(.vertical, 2)
                    }
                }

                HStack {
                    Menu("Add Running App…") {
                        let runningApps = currentRunningRegularApps()
                        if runningApps.isEmpty {
                            Text("No running apps available")
                        } else {
                            ForEach(runningApps, id: \.bundleIdentifier) { app in
                                let alreadyAdded = controller.settings.appPauseRules.contains {
                                    $0.bundleIdentifier == app.bundleIdentifier
                                }
                                Button {
                                    controller.addAppPauseRule(
                                        AppPauseRule(
                                            bundleIdentifier: app.bundleIdentifier,
                                            appName: app.appName,
                                            trigger: .frontmost
                                        )
                                    )
                                } label: {
                                    if alreadyAdded {
                                        Label(app.appName, systemImage: "checkmark")
                                    } else {
                                        Text(app.appName)
                                    }
                                }
                                .disabled(alreadyAdded)
                            }
                        }

                        Divider()

                        Section("Quick-Add Presets") {
                            ForEach(Self.presetApps) { preset in
                                let alreadyAdded = controller.settings.appPauseRules.contains {
                                    $0.bundleIdentifier == preset.bundleIdentifier
                                }
                                Button {
                                    controller.addAppPauseRule(preset)
                                } label: {
                                    if alreadyAdded {
                                        Label(preset.appName, systemImage: "checkmark")
                                    } else {
                                        Text(preset.appName)
                                    }
                                }
                                .disabled(alreadyAdded)
                            }
                        }
                    }
                    .menuStyle(.borderedButton)
                    .fixedSize()

                    Spacer()
                }
            }

            if !controller.displays.isEmpty {
                Section("Live Display Coverage") {
                    ForEach(controller.displays) { display in
                        let ratio = controller.occlusionByDisplay[display.id] ?? 0.0
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(display.name)
                                    .font(.callout)
                                Spacer()
                                Text("\(Int((ratio * 100).rounded()))% covered")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            ProgressView(value: ratio, total: 1.0)
                                .tint(ratio >= controller.settings.occlusionThreshold ? .orange : .green)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Battery & Power")
    }

    private func unloadDelayDescription(_ seconds: Int) -> String {
        switch seconds {
        case ...0:
            return "Disabled — video player remains loaded while paused"
        case 1..<60:
            return "Replace paused video with a static freeze-frame after \(seconds)s to free RAM & GPU memory"
        default:
            let minutes = seconds / 60
            let label = minutes == 1 ? "1 minute" : "\(minutes) minutes"
            return "Replace paused video with a static freeze-frame after \(label) to free RAM & GPU memory"
        }
    }

    private func currentRunningRegularApps() -> [(bundleIdentifier: String, appName: String)] {
        let ownBundleID = Bundle.main.bundleIdentifier
        var seen = Set<String>()
        var result: [(bundleIdentifier: String, appName: String)] = []

        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            guard let bundleID = app.bundleIdentifier,
                  bundleID != ownBundleID,
                  !seen.contains(bundleID) else {
                continue
            }
            seen.insert(bundleID)
            let name = app.localizedName ?? bundleID
            result.append((bundleIdentifier: bundleID, appName: name))
        }

        return result.sorted { $0.appName.localizedCaseInsensitiveCompare($1.appName) == .orderedAscending }
    }

    private func metricCard(title: String, value: String, icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .foregroundStyle(tint)
                    .font(.caption)
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(.headline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
    }
}
