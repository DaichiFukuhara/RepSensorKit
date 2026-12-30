/// 波形の大きな上がりと下がりを探し、1往復を1回と数える。
///
/// センサーの付け方と種目によって、始まりと終わりの波形は変わる。
/// 傾きが表れる波形は下限から始まって下限に戻り、速さや加速度が表れる波形は
/// 上限と下限の中間から始まって中間に戻る。中間との行き来は半分として足し合わせる。
struct CycleFinder {
    /// 上がりか下がりとみなす最小の幅。前後の数秒の振れ幅に対する割合。
    /// 動きの途中で止まると半分ほど戻る波形があるので、0.5より大きくする。
    private static let swingRatio = 0.6
    /// 端の振れ幅がこの割合より小さければ、中間から始まったか、中間で終わったとみなす。
    private static let fullEndRatio = 0.75
    /// 端に残った動きを半分として数える最小の幅。前後の数秒の振れ幅に対する割合。
    private static let halfSwingRatio = 0.3
    /// 前後の数秒の振れ幅がこれより小さい所では、代わりにこの値を使う。セット全体の振れ幅に対する割合。
    /// 止まっているあいだの小さな揺れを数えないため。
    private static let minimumLocalRatio = 0.35
    /// 振れ幅を調べる範囲。前後それぞれの秒数。
    private static let localRadius = 3.0
    /// セット全体の振れ幅がこの値（g）より小さければ、動いていないとみなす。
    private static let minimumSwing = 0.08
    /// 大小が交互に続くとみなす最小の差。セット全体の振れ幅に対する割合。
    private static let alternatingRatio = 0.15

    /// 1往復ごとに、終えた時刻。
    let completionTimes: [Double]
    let alternatesInSize: Bool

    init(_ waveforms: [Waveform]) {
        guard let swing = Self.typicalSwing(of: waveforms), swing >= Self.minimumSwing else {
            completionTimes = []
            alternatesInSize = false
            return
        }
        // 疲れて動きが遅くなると加速度の振れ幅は大きく減るので、基準は前後の数秒から決める。
        let localSwings = waveforms.map {
            Self.localSwings(of: $0, minimum: swing * Self.minimumLocalRatio)
        }
        let turns = zip(waveforms, localSwings).map { waveform, localSwings in
            Self.turningPoints(
                of: waveform.values, minimumSwings: localSwings.map { $0 * Self.swingRatio })
        }
        completionTimes = waveforms.indices.flatMap {
            Self.completionTimes(
                of: waveforms[$0], turningPoints: turns[$0], localSwings: localSwings[$0])
        }
        alternatesInSize = zip(waveforms, turns).contains { waveform, turns in
            let heights = turns.dropFirst().dropLast().map { waveform.values[$0] }
            return (0...1).contains { offset in
                Self.alternates(Self.everyOther(heights, from: offset), typicalSwing: swing)
            }
        }
    }

    /// セット全体の振れ幅を求める。大きめの振れ幅を代表に選び、途中の小さな戻りに引きずられないようにする。
    private static func typicalSwing(of waveforms: [Waveform]) -> Double? {
        let values = waveforms.flatMap(\.values)
        guard let low = values.min(), let high = values.max(), high > low else { return nil }
        var minimum = (high - low) * 0.15
        var typical: Double?
        for _ in 0..<8 {
            let swings = waveforms.flatMap { waveform in
                let turns = turningPoints(
                    of: waveform.values,
                    minimumSwings: Array(repeating: minimum, count: waveform.values.count))
                return zip(turns, turns.dropFirst()).map {
                    abs(waveform.values[$1] - waveform.values[$0])
                }
            }.sorted()
            guard !swings.isEmpty else { break }
            let next = swings[Int((Double(swings.count) * 0.8).rounded(.up)) - 1]
            if next == typical { break }
            typical = next
            minimum = next * swingRatio
        }
        return typical
    }

    /// それぞれの位置の、前後の数秒の振れ幅。計算を減らすため、0.5秒ごとの区切りの単位で調べる。
    private static func localSwings(of waveform: Waveform, minimum: Double) -> [Double] {
        let blockSize = max(1, Int(0.5 / waveform.interval))
        let radius = Int(localRadius / 0.5)
        let values = waveform.values
        let blocks = stride(from: 0, to: values.count, by: blockSize).map { start in
            let block = values[start..<min(start + blockSize, values.count)]
            return (low: block.min() ?? 0, high: block.max() ?? 0)
        }
        let swings = blocks.indices.map { index in
            let near = blocks[max(0, index - radius)...min(blocks.count - 1, index + radius)]
            let low = near.map(\.low).min() ?? 0
            let high = near.map(\.high).max() ?? 0
            return max(high - low, minimum)
        }
        return values.indices.map { swings[$0 / blockSize] }
    }

    /// 上がりと下がりが入れ替わる位置を順に返す。最小の幅に満たない揺れは無視する。
    /// 最小の幅は折り返しの候補と今の位置で比べ、大きいほうを使う。
    private static func turningPoints(of values: [Double], minimumSwings: [Double]) -> [Int] {
        enum Direction { case unknown, up, down }
        var turns: [Int] = []
        var direction = Direction.unknown
        var low = 0
        var high = 0
        for (index, value) in values.enumerated() {
            if value > values[high] { high = index }
            if value < values[low] { low = index }
            if direction != .up,
                value - values[low] >= max(minimumSwings[index], minimumSwings[low])
            {
                turns.append(low)
                direction = .up
                high = index
            } else if direction != .down,
                values[high] - value >= max(minimumSwings[index], minimumSwings[high])
            {
                turns.append(high)
                direction = .down
                low = index
            }
        }
        switch direction {
        case .unknown: break
        case .up: turns.append(high)
        case .down: turns.append(low)
        }
        return turns
    }

    private static func completionTimes(
        of waveform: Waveform, turningPoints turns: [Int], localSwings: [Double]
    ) -> [Double] {
        guard let first = turns.first, let last = turns.last, turns.count >= 2 else { return [] }
        let values = waveform.values
        var times: [Double] = []
        var halfTrips = 0.0
        func advance(by amount: Double, at index: Int) {
            halfTrips += amount
            // 終わりぎわの動きが記録に残らないことがあるので、0.5の不足までは1往復とみなす。
            if halfTrips >= Double(times.count + 1) * 2 - 0.5 {
                times.append(waveform.time(at: index))
            }
        }

        let before = values[...first].map { abs($0 - values[first]) }.max() ?? 0
        if before >= localSwings[first] * halfSwingRatio { advance(by: 0.5, at: first) }

        for index in turns.indices.dropFirst() {
            var amount = 1.0
            if index == 1, isHalf(end: 0, neighbor: 1, sameSide: 2, turns, values) {
                amount = 0.5
            }
            if index == turns.count - 1,
                isHalf(end: index, neighbor: index - 1, sameSide: index - 2, turns, values)
            {
                amount = 0.5
            }
            advance(by: amount, at: turns[index])
        }

        let after = values[last...].enumerated().max {
            abs($0.element - values[last]) < abs($1.element - values[last])
        }
        if let after, abs(after.element - values[last]) >= localSwings[last] * halfSwingRatio {
            advance(by: 0.5, at: last + after.offset)
        }
        return times
    }

    /// 端の折り返しが、同じ側の隣の折り返しまで届いていなければ true。
    /// 同じ側の隣も端にあるときは比べられないので、届いているとみなす。
    private static func isHalf(
        end: Int, neighbor: Int, sameSide: Int, _ turns: [Int], _ values: [Double]
    ) -> Bool {
        guard sameSide > 0, sameSide < turns.count - 1 else { return false }
        let reach = abs(values[turns[end]] - values[turns[neighbor]])
        let full = abs(values[turns[sameSide]] - values[turns[neighbor]])
        return reach < full * fullEndRatio
    }

    private static func everyOther(_ values: [Double], from offset: Int) -> [Double] {
        stride(from: offset, to: values.count, by: 2).map { values[$0] }
    }

    /// 奇数番目と偶数番目の大きさが、重ならずに分かれていれば true。
    private static func alternates(_ heights: [Double], typicalSwing: Double) -> Bool {
        guard heights.count >= 6 else { return false }
        let odd = everyOther(heights, from: 0)
        let even = everyOther(heights, from: 1)
        guard let oddLow = odd.min(), let oddHigh = odd.max(),
            let evenLow = even.min(), let evenHigh = even.max()
        else { return false }
        return max(oddLow - evenHigh, evenLow - oddHigh) >= typicalSwing * alternatingRatio
    }
}
