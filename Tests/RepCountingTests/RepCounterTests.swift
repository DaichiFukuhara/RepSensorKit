import Foundation
import RepCounting
import RepSensorCore
import Testing

private func count(_ samples: [MotionSample]) -> RepResult {
    var counter = RepCounter()
    for sample in samples { counter.add(sample) }
    return counter.finish()
}

@Suite("回数を数える")
struct RepCounterTests {
    @Test("1回、10回、30回を正しく数える", arguments: SyntheticSet.Motion.allCases, [1, 10, 30])
    func basicCounts(motion: SyntheticSet.Motion, expected: Int) {
        let result = count(SyntheticSet(motion, count: expected).samples())
        #expect(result.count == expected)
        #expect(result.warnings.isEmpty)
    }

    @Test("1回に6秒かかる動きを数える")
    func slowReps() {
        #expect(count(SyntheticSet(count: 8, rep: .init(duration: 6)).samples()).count == 8)
    }

    @Test("途中で3秒止まっても前後を合わせて数える", arguments: SyntheticSet.Motion.allCases)
    func pauseInTheMiddle(motion: SyntheticSet.Motion) {
        var set = SyntheticSet(motion, count: 10)
        set.reps[4].restAfter = 3
        #expect(count(set.samples()).count == 10)
    }

    @Test("上と下で毎回止まっても1回を1回と数える", arguments: SyntheticSet.Motion.allCases)
    func holdsEveryRep(motion: SyntheticSet.Motion) {
        let rep = SyntheticSet.Rep(holdAtTop: 0.7, restAfter: 0.7)
        #expect(count(SyntheticSet(motion, count: 10, rep: rep).samples()).count == 10)
    }

    @Test("だんだん遅く小さくなっても数える", arguments: SyntheticSet.Motion.allCases)
    func fatigue(motion: SyntheticSet.Motion) {
        var set = SyntheticSet(motion, count: 10)
        for index in set.reps.indices {
            set.reps[index].duration = 1.8 + 0.06 * Double(index)
            set.reps[index].size = 1 - 0.015 * Double(index)
        }
        #expect(count(set.samples()).count == 10)
    }

    @Test("前後に10秒ずつ動かない時間があっても数える", arguments: SyntheticSet.Motion.allCases)
    func idleAroundTheSet(motion: SyntheticSet.Motion) {
        var set = SyntheticSet(motion, count: 5)
        set.idleBefore = 10
        set.idleAfter = 10
        #expect(count(set.samples()).count == 5)
    }

    @Test("センサーの向きを変えても同じ回数になる",
        arguments: SyntheticSet.Motion.allCases, UInt64(1)...20)
    func anyOrientation(motion: SyntheticSet.Motion, seed: UInt64) {
        var random = SplitMix64(state: seed)
        var set = SyntheticSet(motion, count: 10)
        let axis = SIMD3(
            Double.random(in: -1...1, using: &random),
            Double.random(in: -1...1, using: &random),
            Double.random(in: 0.1...1, using: &random))
        set.orientation = orientation(
            around: axis, angle: .random(in: 0...(2 * .pi), using: &random))
        #expect(count(set.samples()).count == 10)
    }

    @Test("サンプルの間隔が違っても同じ回数になる",
        arguments: SyntheticSet.Motion.allCases, [25.0, 52, 100])
    func anySampleRate(motion: SyntheticSet.Motion, rate: Double) {
        var set = SyntheticSet(motion, count: 10)
        set.samplesPerSecond = rate
        #expect(count(set.samples()).count == 10)
    }

    @Test("静止しているときは0回になる")
    func still() {
        var set = SyntheticSet(count: 0)
        set.idleAfter = 30
        #expect(count(set.samples()) == RepResult(repTimes: [], warnings: []))
    }

    @Test("サンプルがないときと1つだけのときは0回になる")
    func almostNoSamples() {
        #expect(count([]).count == 0)
        #expect(count(Array(SyntheticSet(count: 1).samples().prefix(1))).count == 0)
    }

    @Test("データが欠けると警告が入り、欠けていない所は数える")
    func dataGap() {
        // 5回目と6回目の合間に止まっているあいだの1秒を抜く。
        var set = SyntheticSet(count: 10)
        set.reps[4].restAfter = 2
        let samples = set.samples().filter { !(11.5...12.5).contains($0.time) }
        let result = count(samples)
        #expect(result.count == 10)
        #expect(result.warnings == [.dataGap])
    }

    @Test("大きい動きと小さい動きが交互に続くと警告が入る")
    func alternatingReps() {
        var set = SyntheticSet(count: 10)
        for index in set.reps.indices where !index.isMultiple(of: 2) {
            set.reps[index].size = 0.7
        }
        #expect(count(set.samples()).warnings == [.alternatingReps])
    }

    @Test("時刻が戻ったサンプルと数でない値は使わない")
    func invalidSamples() {
        let samples = SyntheticSet(count: 5).samples()
        var counter = RepCounter()
        for sample in samples {
            counter.add(sample)
            var broken = sample
            broken.acceleration = SIMD3(50, 50, 50)
            counter.add(broken)
            broken.time += 0.001
            broken.acceleration.x = .nan
            counter.add(broken)
        }
        #expect(counter.finish() == count(samples))
    }

    @Test("途中の回数が進み、最後の回数と時刻がそろう")
    func runningCount() {
        let samples = SyntheticSet(count: 10).samples()
        var counter = RepCounter()
        let counts = samples.map { counter.add($0) }
        #expect((4...6).contains(counts[counts.count / 2]))
        #expect(counts.last == 10)
        let times = counter.finish().repTimes
        #expect(times == times.sorted())
        #expect(times.allSatisfy { (1...22).contains($0) })
    }

    @Test("記録したファイルを読み直しても同じ結果になる")
    func recordingRoundTrip() async throws {
        let recording = MotionRecording(
            sensorName: "test", placement: .forearm, samples: SyntheticSet(count: 10).samples())
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try recording.write(to: url)

        var counter = RepCounter()
        for try await event in RecordingSource(try MotionRecording(contentsOf: url)).events() {
            if case .sample(let sample) = event { counter.add(sample) }
        }
        #expect(counter.finish() == count(recording.samples))
        #expect(counter.finish().count == 10)
    }
}
