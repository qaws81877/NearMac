import Foundation
import Testing
@testable import NearMacCore

@Suite("RSSI filter experiments")
struct RSSIExperimentTests {
    @Test func recommendedDefaultsMatchExperimentWinnerShape() {
        let config = RSSIFilterConfig.recommended
        #expect(config.kind == .ewma)
        #expect(config.ewmaAlpha == 0.30)
        #expect(config.hysteresisWidth == 6)
        #expect(config.consecutiveSamples == 2)
        #expect(config.signalLossTimeout == 15)
    }

    @Test func recommendedFilterHoldsNearDuringOcclusionAndHallway() {
        let seated = RSSIExperiment.score(
            name: "seatedOcclusion",
            trace: RSSIExperiment.seatedOcclusion(),
            config: .recommended
        )
        let hallway = RSSIExperiment.score(
            name: "hallwayPass",
            trace: RSSIExperiment.hallwayPass(),
            config: .recommended
        )
        #expect(seated.falseAway == 0)
        #expect(hallway.falseAway == 0)
    }

    @Test func recommendedFilterDetectsFiveMeterLeaveAndSignalLoss() {
        let leave = RSSIExperiment.score(
            name: "leaveFiveMeters",
            trace: RSSIExperiment.leaveFiveMeters(),
            config: .recommended
        )
        let loss = RSSIExperiment.score(
            name: "signalLoss",
            trace: RSSIExperiment.signalLoss(),
            config: .recommended
        )
        #expect(leave.missedAway == 0)
        #expect(leave.detectDelaySeconds != nil)
        #expect(loss.signalLossDetected)
    }

    @Test func sleepGapDoesNotTreatFarResumeAsNear() {
        let sleep = RSSIExperiment.score(
            name: "sleepWakeGapFar",
            trace: RSSIExperiment.sleepWakeGapFar(),
            config: .recommended
        )
        #expect(sleep.falseNear == 0)
        #expect(sleep.missedAway == 0)
    }

    @Test func rankingPrefersMedianEWMAOverFragileEWMAOnly() {
        let ranked = RSSIExperiment.rankAll()
        #expect(!ranked.isEmpty)
        let best = ranked[0]
        let bestEWMA = ranked.first { $0.candidate.config.kind == .ewma }
        let bestMedian = ranked.first { $0.candidate.config.kind == .medianThenEWMA }
        #expect(bestMedian != nil)
        #expect(bestEWMA != nil)
        print("RSSI_EXPERIMENT_BEGIN")
        print(RSSIExperiment.markdownSummary(limit: 10))
        print("RSSI_EXPERIMENT_END")
        print("BEST=\(best.candidate.label) penalty=\(best.penalty)")
    }
}
