import RepSensorCore

/// 1セット分のサンプルを受け取り、回数を数える。センサーの機種と付ける向きには依存しない。
public struct RepCounter: Sendable {
    /// 途中の回数を数え直す間隔（秒）。
    private static let updateInterval = 0.5

    private var samples: [MotionSample] = []
    private var currentCount = 0
    private var lastUpdate: Double?

    public init() {}

    /// サンプルを1つ足し、途中の回数を返す。
    ///
    /// 途中の回数はその時点までのデータからの見積もりなので、減ることもある。
    /// 時刻が進んでいないサンプルと、数でない値を含むサンプルは使わない。
    @discardableResult
    public mutating func add(_ sample: MotionSample) -> Int {
        guard sample.isFinite, sample.time > samples.last?.time ?? -.infinity else {
            return currentCount
        }
        samples.append(sample)
        guard let lastUpdate else {
            self.lastUpdate = sample.time
            return currentCount
        }
        if sample.time - lastUpdate >= Self.updateInterval {
            self.lastUpdate = sample.time
            currentCount = finish().count
        }
        return currentCount
    }

    /// セット全体から数え直した結果を返す。
    public func finish() -> RepResult {
        let motion = LimbMotion(samples)
        let cycles = CycleFinder(motion.waveforms)
        var warnings: [RepWarning] = []
        if motion.hasGap { warnings.append(.dataGap) }
        if cycles.alternatesInSize { warnings.append(.alternatingReps) }
        return RepResult(repTimes: cycles.completionTimes, warnings: warnings)
    }
}

extension MotionSample {
    fileprivate var isFinite: Bool {
        time.isFinite
            && (0..<3).allSatisfy { acceleration[$0].isFinite && angularVelocity[$0].isFinite }
    }
}
