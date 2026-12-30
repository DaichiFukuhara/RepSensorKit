import Foundation

/// センサーを付けた場所。
public enum SensorPlacement: String, Sendable, Codable, CaseIterable {
    case wrist
    case forearm
    case ankle
}

/// 記録の中の1セットの範囲と、利用者が確かめた回数。
public struct RecordedSet: Sendable, Equatable, Codable {
    /// 計測を始めてからの秒数。
    public var startTime: Double
    public var endTime: Double
    public var exercise: String
    /// 利用者が確かめた実際の回数。まだ確かめていなければ nil。
    public var actualReps: Int?

    public init(startTime: Double, endTime: Double, exercise: String, actualReps: Int? = nil) {
        self.startTime = startTime
        self.endTime = endTime
        self.exercise = exercise
        self.actualReps = actualReps
    }
}

/// 1回の計測の記録。セットの合間のサンプルも含められる。
public struct MotionRecording: Sendable, Equatable, Codable {
    public static let currentFormatVersion = 1

    public private(set) var formatVersion: Int
    public var sensorName: String
    public var placement: SensorPlacement
    public var samples: [MotionSample]
    public var sets: [RecordedSet]

    public init(
        sensorName: String,
        placement: SensorPlacement,
        samples: [MotionSample],
        sets: [RecordedSet] = []
    ) {
        formatVersion = Self.currentFormatVersion
        self.sensorName = sensorName
        self.placement = placement
        self.samples = samples
        self.sets = sets
    }

    /// 1セットの範囲に入るサンプル。始まりと終わりの時刻ちょうどのものも含む。
    public func samples(in set: RecordedSet) -> [MotionSample] {
        samples.filter { $0.time >= set.startTime && $0.time <= set.endTime }
    }
}

public enum MotionRecordingError: Error, Equatable {
    /// このパッケージが知らないバージョンの形式で書かれている。
    case unsupportedFormatVersion(Int)
}

extension MotionRecording {
    private struct Header: Decodable {
        var formatVersion: Int
    }

    public init(contentsOf url: URL) throws {
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        // 形式が変わると本体を読めないことがあるので、バージョンだけを先に確かめる。
        let version = try decoder.decode(Header.self, from: data).formatVersion
        guard version == Self.currentFormatVersion else {
            throw MotionRecordingError.unsupportedFormatVersion(version)
        }
        self = try decoder.decode(Self.self, from: data)
    }

    public func write(to url: URL) throws {
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
}

/// 記録したサンプルを、センサーから届いたときと同じ順で流す。待ち時間は入れない。
public struct RecordingSource: MotionSource {
    private let samples: [MotionSample]

    public init(_ recording: MotionRecording) {
        samples = recording.samples
    }

    public func events() -> AsyncThrowingStream<MotionEvent, any Error> {
        AsyncThrowingStream { continuation in
            for sample in samples {
                continuation.yield(.sample(sample))
            }
            continuation.finish()
        }
    }
}
