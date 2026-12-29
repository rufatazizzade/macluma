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
        MLPage {
            MLPageHeader(
                title: "Battery",
                subtitle: "Automatically pause motion to save power and memory"
            )

            summaryCard

            MLSectionCard(title: "Playback Rules") {
                MLToggleRow(
                    title: "Pause on battery",
                    detail: "Keep wallpapers still whenever your Mac is unplugged",
                    isOn: $controller.settings.pauseOnBattery
                )

                MLToggleRow(
                    title: "Pause in Low Power Mode",
                    detail: "Follow macOS Low Power Mode automatically",
                    isOn: $controller.settings.pauseOnLowPowerMode
                )

                MLToggleRow(
                    title: "Pause when apps cover desktop",
                    detail: "Stop playback while windows hide your wallpaper",
                    isOn: $controller.settings.pauseWhenOccluded
                )

                if controller.settings.pauseWhenOccluded {
                    MLRow(
                        title: "Coverage threshold",
                        detail: "Pause once windows cover at least \(Int((controller.settings.occlusionThreshold * 100).rounded()))% of a display"
                    ) {
                        HStack(spacing: 8) {
                            Slider(value: $controller.settings.occlusionThreshold, in: 0.50...1.0, step: 0.05)
                                .controlSize(.small)
                                .frame(width: 120)
                            Text("\(Int((controller.settings.occlusionThreshold * 100).rounded()))%")
                                .font(.system(size: 12).monospacedDigit())
                                .foregroundStyle(ML.inkSecondary)
                                .frame(width: 34, alignment: .trailing)
                        }
                    }
                }

                MLRow(
                    title: "Save memory while paused",
                    detail: unloadDelayDescription(controller.settings.unloadPlayerAfterPauseSeconds)
                ) {
                    Picker("", selection: $controller.settings.unloadPlayerAfterPauseSeconds) {
                        Text("Off").tag(0)
                        Text("30s").tag(30)
                        Text("1 min").tag(60)
                        Text("2 min").tag(120)
                        Text("5 min").tag(300)
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 96)
                }
            }

            MLSectionCard(title: "Battery & Sleep") {
                MLRow(
                    title: "Pause below battery level",
                    detail: controller.settings.pauseBelowBatteryPercent == 0
                        ? "Off"
                        : "Pause automatically at \(controller.settings.pauseBelowBatteryPercent)% or lower"
                ) {
                    Picker("", selection: $controller.settings.pauseBelowBatteryPercent) {
                        Text("Off").tag(0)
                        Text("10%").tag(10)
                        Text("20%").tag(20)
                        Text("30%").tag(30)
                        Text("40%").tag(40)
                        Text("50%").tag(50)
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 96)
                }

                MLToggleRow(
                    title: "Pause when Mac runs warm",
                    detail: "Slow down during elevated thermal conditions",
                    isOn: $controller.settings.pauseOnThermalThrottling
                )

                MLToggleRow(
                    title: "Pause when screen is locked",
                    isOn: $controller.settings.pauseOnScreenLock
                )

                MLToggleRow(
                    title: "Pause when display sleeps",
                    isOn: $controller.settings.pauseOnDisplaySleep
                )
            }

            perAppRulesSection
        }
    }

    private var summaryCard: some View {
        HStack(spacing: 0) {
            summaryColumn(
                label: "Power",
                value: powerSummaryText,
                detail: controller.powerSnapshot.isLowPowerMode ? "Low Power Mode on" : controller.powerSnapshot.thermalLabel,
                dotColor: controller.powerSnapshot.isOnBattery ? ML.paused : ML.active
            )

            Rectangle().fill(ML.hairline).frame(width: 1, height: 38)

            summaryColumn(
                label: "Built-in Display",
                value: builtInDisplaySummary.value,
                detail: builtInDisplaySummary.detail,
                dotColor: builtInDisplaySummary.color
            )

            Rectangle().fill(ML.hairline).frame(width: 1, height: 38)

            summaryColumn(
                label: "External Display",
                value: externalDisplaySummary.value,
                detail: externalDisplaySummary.detail,
                dotColor: externalDisplaySummary.color
            )
        }
        .mlCard(padding: 18)
    }

    private func summaryColumn(label: String, value: String, detail: String, dotColor: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(ML.inkSecondary)
            HStack(spacing: 6) {
                Circle().fill(dotColor).frame(width: 7, height: 7)
                Text(value)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(ML.ink)
                    .lineLimit(1)
            }
            Text(detail)
                .font(.system(size: 11))
                .foregroundStyle(ML.inkMuted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
    }

    private var powerSummaryText: String {
        if let pct = controller.powerSnapshot.batteryPercent {
            return controller.powerSnapshot.isOnBattery ? "Battery · \(pct)%" : "Plugged in · \(pct)%"
        }
        return controller.powerSnapshot.isOnBattery ? "Battery" : "Plugged in"
    }

    private var builtInDisplaySummary: (value: String, detail: String, color: Color) {
        guard let display = controller.displays.first(where: { $0.isMain }) ?? controller.displays.first else {
            return ("None", "No display detected", ML.inkMuted)
        }
        return displaySummary(for: display)
    }

    private var externalDisplaySummary: (value: String, detail: String, color: Color) {
        let externals = controller.displays.filter { !$0.isMain }
        guard let external = externals.first else {
            return ("Not connected", "Optional secondary screen", ML.inkMuted)
        }
        return displaySummary(for: external)
    }

    private func displaySummary(for display: DisplayInfo) -> (value: String, detail: String, color: Color) {
        let state = controller.playbackStateByDisplay[display.id] ?? .paused(.noWallpaper)
        let coverage = Int(((controller.occlusionByDisplay[display.id] ?? 0.0) * 100).rounded())
        let isUnloaded = controller.memoryUnloadedByDisplay[display.id] ?? false
        let detail = isUnloaded ? "Memory freed · \(coverage)% covered" : "\(coverage)% covered"
        return (state.isPlaying ? "Playing" : "Paused", detail, state.isPlaying ? ML.active : ML.paused)
    }

    private var perAppRulesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Pause while using specific apps")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(ML.inkSecondary)
                    .padding(.leading, 4)

                Spacer()

                Menu {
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

                    Section("Popular Apps") {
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
                } label: {
                    Text("+ Add App")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(ML.ink)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(ML.elevated, in: Capsule())
                        .overlay(Capsule().strokeBorder(ML.hairline, lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }

            VStack(alignment: .leading, spacing: 0) {
                if controller.settings.appPauseRules.isEmpty {
                    Text("No apps added yet. Choose + Add App to pause wallpapers automatically while working or presenting.")
                        .font(.system(size: 12))
                        .foregroundStyle(ML.inkSecondary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ForEach(Array(controller.settings.appPauseRules.enumerated()), id: \.element.bundleIdentifier) { index, rule in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rule.appName)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(ML.ink)
                                Text(rule.bundleIdentifier)
                                    .font(.system(size: 11))
                                    .foregroundStyle(ML.inkMuted)
                            }

                            Spacer()

                            Menu {
                                ForEach(AppPauseTrigger.allCases) { trigger in
                                    Button {
                                        controller.updateAppPauseRuleTrigger(
                                            bundleIdentifier: rule.bundleIdentifier,
                                            trigger: trigger
                                        )
                                    } label: {
                                        if rule.trigger == trigger {
                                            Label(trigger.displayName, systemImage: "checkmark")
                                        } else {
                                            Text(trigger.displayName)
                                        }
                                    }
                                }
                            } label: {
                                Text(rule.trigger.displayName)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(ML.inkSecondary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(ML.elevated, in: Capsule())
                                    .overlay(Capsule().strokeBorder(ML.hairline, lineWidth: 1))
                            }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .fixedSize()

                            Button {
                                controller.removeAppPauseRule(bundleIdentifier: rule.bundleIdentifier)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(ML.inkMuted)
                                    .frame(width: 22, height: 22)
                                    .background(ML.elevated, in: Circle())
                            }
                            .buttonStyle(.plain)
                            .help("Remove rule")
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)

                        if index < controller.settings.appPauseRules.count - 1 {
                            Rectangle().fill(ML.hairline).frame(height: 1).padding(.leading, 16)
                        }
                    }
                }
            }
            .background(ML.surface, in: RoundedRectangle(cornerRadius: ML.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: ML.cardRadius, style: .continuous)
                    .strokeBorder(ML.hairline, lineWidth: 1)
            )
        }
    }

    private func unloadDelayDescription(_ seconds: Int) -> String {
        switch seconds {
        case ...0:
            return "Keep video loaded while paused"
        case 1..<60:
            return "Free memory with a still frame after \(seconds)s paused"
        default:
            let minutes = seconds / 60
            let label = minutes == 1 ? "1 minute" : "\(minutes) minutes"
            return "Free memory with a still frame after \(label) paused"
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
}
