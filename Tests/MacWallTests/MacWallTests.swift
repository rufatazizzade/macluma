import Testing
@testable import MacWallCore

@Test func defaultSettingsSmokeTest() {
    let settings = PowerOptimizationSettings()
    #expect(settings.pauseOnLowPowerMode == true)
    #expect(settings.pauseWhenOccluded == true)
    #expect(settings.muteAudio == true)
}
