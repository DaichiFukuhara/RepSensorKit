public struct RepResult: Sendable, Equatable {
    public var count: Int { repTimes.count }
    /// 1回ごとに、数え終えた時刻。計測を始めてからの秒数。
    public var repTimes: [Double]
    /// 回数を疑ったほうがよい理由。なければ空。
    public var warnings: [RepWarning]

    public init(repTimes: [Double], warnings: [RepWarning]) {
        self.repTimes = repTimes
        self.warnings = warnings
    }
}

public enum RepWarning: Sendable, Equatable {
    /// データが途中で欠けていた。欠けたあいだの動きは数えていない。
    case dataGap
    /// 大きい動きと小さい動きが交互に続いた。1回を2回に数えた疑いがある。
    case alternatingReps
}
