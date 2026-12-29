import SwiftUI
import MacWallCore

struct BatteryOptimizationView: View {
    @Bindable var controller: MacWallController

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
