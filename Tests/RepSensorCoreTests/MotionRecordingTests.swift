import Foundation
import RepSensorCore
import Testing

@Suite("記録と再生")
struct MotionRecordingTests {
    private let samples = (0..<5).map { index in
        MotionSample(
            time: Double(index) * 0.1,
            acceleration: SIMD3(0.1, 0.2, -1.0 / 3),
            angularVelocity: SIMD3(1, -2, Double(index)))
    }

    private func temporaryFile() -> URL {
        URL.temporaryDirectory.appending(path: "\(UUID().uuidString).json")
    }

    @Test("書いて読み直すと同じ記録になる")
    func roundTrip() throws {
        let recording = MotionRecording(
            sensorName: "iPhone", placement: .ankle, samples: samples,
            sets: [
                RecordedSet(startTime: 0, endTime: 0.2, exercise: "レッグカール", actualReps: 10),
                RecordedSet(startTime: 0.3, endTime: 0.4, exercise: "レッグカール"),
            ])
        let url = temporaryFile()
        defer { try? FileManager.default.removeItem(at: url) }
        try recording.write(to: url)
        #expect(try MotionRecording(contentsOf: url) == recording)
    }

    @Test("サンプルは7つの数の配列で書く")
    func sampleFormat() throws {
        let sample = MotionSample(
            time: 1, acceleration: SIMD3(2, 3, 4), angularVelocity: SIMD3(5, 6, 7))
        #expect(String(decoding: try JSONEncoder().encode(sample), as: UTF8.self) == "[1,2,3,4,5,6,7]")
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(MotionSample.self, from: Data("[1,2,3]".utf8))
        }
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(MotionSample.self, from: Data("[1,2,3,4,5,6,7,8]".utf8))
        }
    }

    @Test("知らないバージョンの形式は、中身を読まずにエラーにする")
    func unknownVersion() throws {
        let url = temporaryFile()
        defer { try? FileManager.default.removeItem(at: url) }
        try Data(#"{"formatVersion": 99}"#.utf8).write(to: url)
        #expect(throws: MotionRecordingError.unsupportedFormatVersion(99)) {
            try MotionRecording(contentsOf: url)
        }
    }

    @Test("セットの範囲のサンプルだけを取り出す")
    func samplesInSet() {
        let recording = MotionRecording(sensorName: "iPhone", placement: .wrist, samples: samples)
        let set = RecordedSet(startTime: 0.1, endTime: 0.25, exercise: "アームカール")
        #expect(recording.samples(in: set) == Array(samples[1...2]))
    }

    @Test("記録した順にサンプルを流して終わる")
    func replay() async throws {
        let recording = MotionRecording(sensorName: "iPhone", placement: .wrist, samples: samples)
        var events: [MotionEvent] = []
        for try await event in RecordingSource(recording).events() { events.append(event) }
        #expect(events == samples.map(MotionEvent.sample))
    }
}
