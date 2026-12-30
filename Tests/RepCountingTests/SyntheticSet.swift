import Foundation
import RepSensorCore

/// 筋トレ1セットに見立てた波形を作る。実際の動きの再現ではないので、精度の根拠にはならない。
struct SyntheticSet {
    enum Motion: CaseIterable {
        /// 腕や脚の傾きが変わる動き（アームカールやレッグカールなど）。
        case tilt
        /// 傾きを変えずに上下する動き（ベンチプレスなど）。
        case lift
    }

    struct Rep {
        /// 上げるのと下げるのにかかる合計の秒数。
        var duration = 2.0
        /// 動きの大きさ。1がふつうの大きさ。
        var size = 1.0
        var holdAtTop = 0.0
        var restAfter = 0.0
    }

    var motion = Motion.tilt
    var reps: [Rep]
    var idleBefore = 1.0
    var idleAfter = 1.0
    var samplesPerSecond = 50.0
    var orientation = simd3Identity
    var noise = 0.02
    var seed: UInt64 = 1

    init(_ motion: Motion = .tilt, count: Int, rep: Rep = Rep()) {
        self.motion = motion
        reps = Array(repeating: rep, count: count)
    }

    func samples() -> [MotionSample] {
        var random = SplitMix64(state: seed)
        func jitter() -> SIMD3<Double> {
            SIMD3(
                .random(in: -noise...noise, using: &random),
                .random(in: -noise...noise, using: &random),
                .random(in: -noise...noise, using: &random))
        }
        let duration = idleBefore + idleAfter
            + reps.reduce(0) { $0 + $1.duration + $1.holdAtTop + $1.restAfter }
        return (0...Int(duration * samplesPerSecond)).map { index in
            let time = Double(index) / samplesPerSecond
            let state = position(at: time)
            var acceleration = SIMD3(0.0, 0, -1)
            var angularVelocity = SIMD3<Double>.zero
            switch motion {
            case .tilt:
                let range = 100.0 * .pi / 180
                let angle = state.value * range
                acceleration = SIMD3(0, sin(angle), -cos(angle))
                angularVelocity = SIMD3(state.speed * range, 0, 0)
            case .lift:
                acceleration.z -= state.acceleration * 0.4 / 9.81
            }
            return MotionSample(
                time: time,
                acceleration: rotate(acceleration) + jitter(),
                angularVelocity: rotate(angularVelocity) + jitter())
        }
    }

    /// 下で0、上で1になる位置と、その速さと加速度。
    private func position(at time: Double) -> (value: Double, speed: Double, acceleration: Double) {
        var elapsed = time - idleBefore
        guard elapsed >= 0 else { return (0, 0, 0) }
        for rep in reps {
            let half = rep.duration / 2
            if elapsed < half { return stroke(elapsed, half, rep.size) }
            elapsed -= half
            if elapsed < rep.holdAtTop { return (rep.size, 0, 0) }
            elapsed -= rep.holdAtTop
            if elapsed < half {
                let up = stroke(elapsed, half, rep.size)
                return (rep.size - up.value, -up.speed, -up.acceleration)
            }
            elapsed -= half
            if elapsed < rep.restAfter { return (0, 0, 0) }
            elapsed -= rep.restAfter
        }
        return (0, 0, 0)
    }

    private func stroke(
        _ elapsed: Double, _ duration: Double, _ size: Double
    ) -> (value: Double, speed: Double, acceleration: Double) {
        let rate = Double.pi / duration
        return (
            size * (1 - cos(rate * elapsed)) / 2,
            size * rate * sin(rate * elapsed) / 2,
            size * rate * rate * cos(rate * elapsed) / 2
        )
    }

    private func rotate(_ vector: SIMD3<Double>) -> SIMD3<Double> {
        orientation.0 * vector.x + orientation.1 * vector.y + orientation.2 * vector.z
    }
}

/// 回転行列の列。
typealias Orientation = (SIMD3<Double>, SIMD3<Double>, SIMD3<Double>)

let simd3Identity: Orientation = (SIMD3(1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, 0, 1))

/// 軸の周りに回した向き。
func orientation(around axis: SIMD3<Double>, angle: Double) -> Orientation {
    let u = axis / (axis * axis).sum().squareRoot()
    let (c, s) = (cos(angle), sin(angle))
    func column(_ e: SIMD3<Double>) -> SIMD3<Double> {
        let cross = SIMD3(u.y * e.z - u.z * e.y, u.z * e.x - u.x * e.z, u.x * e.y - u.y * e.x)
        return e * c + cross * s + u * ((u * e).sum() * (1 - c))
    }
    return (column(SIMD3(1, 0, 0)), column(SIMD3(0, 1, 0)), column(SIMD3(0, 0, 1)))
}

/// 毎回同じ乱数の列を作る。
struct SplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
