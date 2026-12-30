// Mac にはモーションセンサーがないので、iOS と watchOS だけで使えるようにする。
#if os(iOS) || os(watchOS)
import CoreMotion
import Foundation
import RepSensorCore

public enum CoreMotionSourceError: Error {
    /// この端末では加速度と角速度を測れない。
    case unavailable
}

/// iPhone と Apple Watch の内蔵センサー。
///
/// アプリが裏に回ると、iOS と watchOS は計測を止めることがある。
/// 計測を続けるための設定は、使う側のアプリが行う。
public struct CoreMotionSource: MotionSource {
    /// 1秒あたりのサンプル数。端末の上限を超える値は、端末の上限に抑えられる。
    public var samplesPerSecond: Double

    public init(samplesPerSecond: Double = 50) {
        self.samplesPerSecond = samplesPerSecond
    }

    public func events() -> AsyncThrowingStream<MotionEvent, any Error> {
        let interval = 1 / samplesPerSecond
        return AsyncThrowingStream { continuation in
            let session = MotionSession()
            guard session.manager.isDeviceMotionAvailable else {
                continuation.finish(throwing: CoreMotionSourceError.unavailable)
                return
            }
            continuation.onTermination = { _ in session.manager.stopDeviceMotionUpdates() }

            // CMDeviceMotion の時刻は端末を起動してからの秒数で、systemUptime と同じ基準になる。
            let startTime = ProcessInfo.processInfo.systemUptime
            session.manager.deviceMotionUpdateInterval = interval
            session.manager.startDeviceMotionUpdates(to: session.queue) { motion, error in
                if let error {
                    continuation.finish(throwing: error)
                } else if let motion {
                    continuation.yield(.sample(MotionSample(motion, startTime: startTime)))
                }
            }
        }
    }
}

/// 計測を止めるまで CMMotionManager を保持する。
/// 開始は1回だけで、停止はどのスレッドから呼んでもよいので、@unchecked Sendable にしている。
private final class MotionSession: @unchecked Sendable {
    let manager = CMMotionManager()
    let queue: OperationQueue = {
        let queue = OperationQueue()
        // サンプルの順番を保つ。
        queue.maxConcurrentOperationCount = 1
        return queue
    }()
}

extension MotionSample {
    init(_ motion: CMDeviceMotion, startTime: Double) {
        let gravity = motion.gravity
        let user = motion.userAcceleration
        let rotation = motion.rotationRate
        self.init(
            time: motion.timestamp - startTime,
            acceleration: SIMD3(gravity.x + user.x, gravity.y + user.y, gravity.z + user.z),
            angularVelocity: SIMD3(rotation.x, rotation.y, rotation.z))
    }
}
#endif
