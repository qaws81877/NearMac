import Foundation

public struct TracePoint: Sendable {
    public var t: TimeInterval
    public var rssi: Double?
    public var truthNear: Bool
}

public struct ExperimentScore: Sendable, Equatable {
    public var name: String
    public var falseAway: Int
    public var missedAway: Int
    public var detectDelaySeconds: Double?
    public var falseNear: Int
    public var signalLossDetected: Bool
}

public struct FilterCandidate: Sendable, Equatable {
    public var label: String
    public var config: RSSIFilterConfig
}

public struct CandidateResult: Sendable {
    public var candidate: FilterCandidate
    public var scores: [ExperimentScore]
    public var penalty: Double
}

public enum RSSIExperiment {
    public static let samplePeriod: TimeInterval = 1

    public static func seatedOcclusion() -> [TracePoint] {
        (0..<90).map { i in
            // Body-block spikes: mostly 2 samples, every third burst lasts 3 samples.
            let phase = i % 17
            let burstLen = ((i / 17) % 3 == 0) ? 3 : 2
            let burst = i > 0 && phase >= 1 && phase <= burstLen
            let noise = Double((i % 5) - 2)
            let rssi = burst ? -84.0 : -58.0 + noise
            return TracePoint(t: TimeInterval(i), rssi: rssi, truthNear: true)
        }
    }

    public static func hallwayPass() -> [TracePoint] {
        (0..<50).map { i in
            let inHall = (20..<25).contains(i)
            let rssi = inHall ? -77.0 : -58.0
            return TracePoint(t: TimeInterval(i), rssi: rssi, truthNear: true)
        }
    }

    public static func leaveFiveMeters() -> [TracePoint] {
        (0..<50).map { i in
            if i < 20 {
                return TracePoint(t: TimeInterval(i), rssi: -58, truthNear: true)
            }
            if i < 30 {
                let progress = Double(i - 20) / 10.0
                return TracePoint(t: TimeInterval(i), rssi: -58 - progress * 28, truthNear: false)
            }
            return TracePoint(t: TimeInterval(i), rssi: -86, truthNear: false)
        }
    }

    public static func signalLoss() -> [TracePoint] {
        var points = (0..<20).map { TracePoint(t: TimeInterval($0), rssi: -58, truthNear: true) }
        points.append(contentsOf: (20..<40).map { TracePoint(t: TimeInterval($0), rssi: nil, truthNear: false) })
        return points
    }

    public static func sleepWakeGapFar() -> [TracePoint] {
        var points = (0..<15).map { TracePoint(t: TimeInterval($0), rssi: -58, truthNear: true) }
        points.append(contentsOf: (0..<12).map {
            TracePoint(t: 15 + 7200 + TimeInterval($0), rssi: -86, truthNear: false)
        })
        return points
    }

    public static func candidates() -> [FilterCandidate] {
        var list: [FilterCandidate] = []
        let alphas = [0.20, 0.30, 0.40]
        let windows = [1, 3, 5, 7]
        let hysteresis = [4.0, 6.0, 8.0, 10.0]
        let consecutive = [2, 3, 4, 5]
        for kind in [FilterKind.ewma, .medianThenEWMA] {
            for window in windows {
                if kind == .ewma && window != 1 { continue }
                if kind == .medianThenEWMA && window == 1 { continue }
                for alpha in alphas {
                    for width in hysteresis {
                        for n in consecutive {
                            var config = RSSIFilterConfig(
                                kind: kind,
                                medianWindow: window,
                                ewmaAlpha: alpha,
                                enterNearRSSI: -68,
                                exitNearRSSI: -68 - width,
                                consecutiveSamples: n
                            )
                            config.signalLossTimeout = 15
                            let label = "\(kind.rawValue)/w\(window)/a\(String(format: "%.2f", alpha))/h\(Int(width))/n\(n)"
                            list.append(FilterCandidate(label: label, config: config))
                        }
                    }
                }
            }
        }
        return list
    }

    public static func evaluate(_ candidate: FilterCandidate) -> CandidateResult {
        let traces: [(String, [TracePoint])] = [
            ("seatedOcclusion", seatedOcclusion()),
            ("hallwayPass", hallwayPass()),
            ("leaveFiveMeters", leaveFiveMeters()),
            ("signalLoss", signalLoss()),
            ("sleepWakeGapFar", sleepWakeGapFar()),
        ]
        let scores = traces.map { score(name: $0.0, trace: $0.1, config: candidate.config) }
        let penalty = scores.reduce(0.0) { partial, score in
            var value = partial
            value += Double(score.falseAway) * 8
            value += Double(score.missedAway) * 12
            value += Double(score.falseNear) * 10
            if let delay = score.detectDelaySeconds {
                value += delay
            } else if score.name == "leaveFiveMeters" {
                value += 20
            }
            if score.name == "signalLoss" && !score.signalLossDetected {
                value += 20
            }
            return value
        }
        return CandidateResult(candidate: candidate, scores: scores, penalty: penalty)
    }

    public static func rankAll() -> [CandidateResult] {
        candidates().map(evaluate).sorted { $0.penalty < $1.penalty }
    }

    public static func score(name: String, trace: [TracePoint], config: RSSIFilterConfig) -> ExperimentScore {
        var filter = RSSIFilter(config: config)
        let origin = Date(timeIntervalSince1970: 1_700_000_000)
        var falseAway = 0
        var missedAway = 0
        var falseNear = 0
        var detectDelay: Double?
        var sawAwayTruth = false
        var detectedAway = false
        var lastSampleTime: Date?
        var signalLossDetected = false

        for point in trace {
            let now = origin.addingTimeInterval(point.t)
            if let rssi = point.rssi {
                let filtered = filter.ingest(RSSISample(rssi: rssi, timestamp: now))
                lastSampleTime = now
                if point.truthNear {
                    if filtered.band == .far || filtered.band == .signalLost {
                        falseAway += 1
                    }
                } else {
                    sawAwayTruth = true
                    if filtered.band == .near {
                        falseNear += 1
                    }
                    if filtered.band == .far || filtered.band == .signalLost {
                        detectedAway = true
                        if detectDelay == nil {
                            detectDelay = point.t - (trace.first(where: { !$0.truthNear })?.t ?? point.t)
                        }
                    }
                }
            } else if let last = lastSampleTime, now.timeIntervalSince(last) >= config.signalLossTimeout {
                filter.markSignalLost()
                signalLossDetected = true
                if point.truthNear == false {
                    detectedAway = true
                }
            }
        }

        if name == "signalLoss" {
            if let last = lastSampleTime {
                let end = origin.addingTimeInterval(trace.last?.t ?? 0)
                if end.timeIntervalSince(last) >= config.signalLossTimeout {
                    signalLossDetected = true
                }
            }
        }

        if sawAwayTruth && !detectedAway && name != "signalLoss" {
            missedAway = 1
        }

        return ExperimentScore(
            name: name,
            falseAway: falseAway,
            missedAway: missedAway,
            detectDelaySeconds: detectDelay,
            falseNear: falseNear,
            signalLossDetected: signalLossDetected
        )
    }

    public static func markdownSummary(limit: Int = 8) -> String {
        let ranked = rankAll()
        var lines = [
            "| rank | candidate | penalty | seated falseAway | hallway falseAway | leave delay s | leave missed | sleep falseNear | signalLoss |",
            "| ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |",
        ]
        for (index, result) in ranked.prefix(limit).enumerated() {
            func score(_ name: String) -> ExperimentScore {
                result.scores.first(where: { $0.name == name })!
            }
            let seated = score("seatedOcclusion")
            let hall = score("hallwayPass")
            let leave = score("leaveFiveMeters")
            let sleep = score("sleepWakeGapFar")
            let loss = score("signalLoss")
            let delay = leave.detectDelaySeconds.map { String(format: "%.0f", $0) } ?? "—"
            lines.append(
                "| \(index + 1) | `\(result.candidate.label)` | \(String(format: "%.1f", result.penalty)) | \(seated.falseAway) | \(hall.falseAway) | \(delay) | \(leave.missedAway) | \(sleep.falseNear) | \(loss.signalLossDetected) |"
            )
        }
        if let ewmaBest = ranked.first(where: { $0.candidate.config.kind == .ewma }) {
            lines.append("")
            lines.append("Best EWMA-only: `\(ewmaBest.candidate.label)` penalty \(String(format: "%.1f", ewmaBest.penalty))")
        }
        if let medianBest = ranked.first(where: { $0.candidate.config.kind == .medianThenEWMA }) {
            lines.append("Best Median+EWMA: `\(medianBest.candidate.label)` penalty \(String(format: "%.1f", medianBest.penalty))")
        }
        let ewmaFails = ranked.filter { $0.candidate.config.kind == .ewma && ($0.scores.first { $0.name == "seatedOcclusion" }?.falseAway ?? 0) > 0 }.count
        let medianFails = ranked.filter { $0.candidate.config.kind == .medianThenEWMA && ($0.scores.first { $0.name == "seatedOcclusion" }?.falseAway ?? 0) > 0 }.count
        let ewmaCount = ranked.filter { $0.candidate.config.kind == .ewma }.count
        let medianCount = ranked.filter { $0.candidate.config.kind == .medianThenEWMA }.count
        lines.append("EWMA-only configs with seated falseAway>0: \(ewmaFails)/\(ewmaCount)")
        lines.append("Median+EWMA configs with seated falseAway>0: \(medianFails)/\(medianCount)")
        let recommended = evaluate(FilterCandidate(label: "recommended", config: .recommended))
        lines.append("Recommended default penalty: \(String(format: "%.1f", recommended.penalty))")
        for score in recommended.scores {
            let delay = score.detectDelaySeconds.map { String(format: "%.0f", $0) } ?? "—"
            lines.append(
                "recommended/\(score.name): falseAway=\(score.falseAway) missedAway=\(score.missedAway) delay=\(delay) falseNear=\(score.falseNear) signalLoss=\(score.signalLossDetected)"
            )
        }
        return lines.joined(separator: "\n")
    }
}
