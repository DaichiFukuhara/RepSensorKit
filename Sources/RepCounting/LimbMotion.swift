import RepSensorCore

/// 一定の間隔にそろえた1本の波形。
struct Waveform {
    var startTime: Double
    var interval: Double
    var values: [Double]

    func time(at index: Int) -> Double { startTime + Double(index) * interval }
}

/// 6つの軸の値を、動きが最も大きく表れる向きの波形にまとめたもの。
/// データが欠けた所で波形を分ける。
struct LimbMotion {
    private static let interval = 1.0 / 50
    /// この秒数以上あいたら、間を補わずに波形を分ける。
    private static let gapDuration = 0.5
    /// 角速度を加速度と同じくらいの大きさにそろえる倍率（g / (rad/s)）。
    private static let angularVelocityScale = 0.3
    /// 前後それぞれ、この個数のサンプルと平均して細かい揺れを取り除く。
    private static let smoothingRadius = 5

    /// 先頭の3つが加速度、次の3つが角速度。残りの2つは使わず、常に0にする。
    private typealias Axes = SIMD8<Double>

    let waveforms: [Waveform]
    let hasGap: Bool

    init(_ samples: [MotionSample]) {
        let pieces = Self.split(samples)
        hasGap = pieces.count > 1
        let resampled = pieces.map { piece in
            (start: piece[0].time, values: Self.smooth(Self.smooth(Self.resample(piece))))
        }
        let all = resampled.flatMap(\.values)
        guard !all.isEmpty else {
            waveforms = []
            return
        }
        let mean = all.reduce(Axes.zero, +) / Double(all.count)
        let direction = Self.principalDirection(of: all, mean: mean)
        waveforms = resampled.map { piece in
            Waveform(
                startTime: piece.start, interval: Self.interval,
                values: piece.values.map { (($0 - mean) * direction).sum() })
        }
    }

    private static func split(_ samples: [MotionSample]) -> [[MotionSample]] {
        var pieces: [[MotionSample]] = []
        var start = samples.startIndex
        for index in samples.indices.dropFirst()
        where samples[index].time - samples[index - 1].time >= gapDuration {
            pieces.append(Array(samples[start..<index]))
            start = index
        }
        if start < samples.endIndex { pieces.append(Array(samples[start...])) }
        return pieces
    }

    /// 前後のサンプルを直線でつなぎ、一定の間隔で値を取り直す。
    private static func resample(_ samples: [MotionSample]) -> [Axes] {
        guard let first = samples.first, let last = samples.last else { return [] }
        let count = Int((last.time - first.time) / interval) + 1
        var next = samples.startIndex
        return (0..<count).map { step in
            let time = first.time + Double(step) * interval
            while next < samples.endIndex - 1, samples[next].time < time { next += 1 }
            guard next > samples.startIndex else { return axes(first) }
            let before = samples[next - 1]
            let after = samples[next]
            let ratio = min(1, (time - before.time) / (after.time - before.time))
            return axes(before) + (axes(after) - axes(before)) * ratio
        }
    }

    private static func axes(_ sample: MotionSample) -> Axes {
        let a = sample.acceleration
        let w = sample.angularVelocity * angularVelocityScale
        return Axes(a.x, a.y, a.z, w.x, w.y, w.z, 0, 0)
    }

    private static func smooth(_ values: [Axes]) -> [Axes] {
        var sums = [Axes.zero]
        sums.reserveCapacity(values.count + 1)
        for value in values { sums.append(sums[sums.count - 1] + value) }
        return values.indices.map { index in
            let lower = max(0, index - smoothingRadius)
            let upper = min(values.count, index + smoothingRadius + 1)
            return (sums[upper] - sums[lower]) / Double(upper - lower)
        }
    }

    /// 値のばらつきが最も大きい向き（第1主成分）を、べき乗法で求める。
    private static func principalDirection(of values: [Axes], mean: Axes) -> Axes {
        var covariance = [Axes](repeating: .zero, count: 6)
        for value in values {
            let offset = value - mean
            for row in 0..<6 { covariance[row] += offset * offset[row] }
        }
        // 最もばらつきの大きい軸から始める。
        let widest = (0..<6).max { covariance[$0][$0] < covariance[$1][$1] } ?? 0
        var direction = covariance[widest]
        for _ in 0..<100 {
            let length = (direction * direction).sum().squareRoot()
            guard length > 0 else { return .zero }
            direction /= length
            var next = Axes.zero
            for row in 0..<6 { next[row] = (covariance[row] * direction).sum() }
            direction = next
        }
        let length = (direction * direction).sum().squareRoot()
        return length > 0 ? direction / length : .zero
    }
}
