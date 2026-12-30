/// ある時刻に測った加速度と角速度。軸はセンサー本体の軸のまま渡す。
public struct MotionSample: Sendable, Equatable {
    /// 計測を始めてからの秒数。センサーの時計を使い、必ず増える。
    public var time: Double
    /// 重力を含む加速度。単位は g。静止しているときは下向きで、大きさは1。
    public var acceleration: SIMD3<Double>
    /// 角速度。単位は rad/s。向きは右手系。
    public var angularVelocity: SIMD3<Double>

    public init(time: Double, acceleration: SIMD3<Double>, angularVelocity: SIMD3<Double>) {
        self.time = time
        self.acceleration = acceleration
        self.angularVelocity = angularVelocity
    }
}

/// 通しの記録はサンプルが多いので、項目名を省いた7つの数の配列にする。
/// 順番は、時刻、加速度 x・y・z、角速度 x・y・z。
extension MotionSample: Codable {
    public init(from decoder: any Decoder) throws {
        var values = try decoder.unkeyedContainer()
        time = try values.decode(Double.self)
        acceleration = try Self.decodeVector(from: &values)
        angularVelocity = try Self.decodeVector(from: &values)
        guard values.isAtEnd else {
            throw DecodingError.dataCorruptedError(
                in: values, debugDescription: "1サンプルの値は7つでなければなりません。")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.unkeyedContainer()
        try values.encode(time)
        for vector in [acceleration, angularVelocity] {
            try values.encode(vector.x)
            try values.encode(vector.y)
            try values.encode(vector.z)
        }
    }

    private static func decodeVector(
        from values: inout any UnkeyedDecodingContainer
    ) throws -> SIMD3<Double> {
        let x = try values.decode(Double.self)
        let y = try values.decode(Double.self)
        let z = try values.decode(Double.self)
        return SIMD3(x, y, z)
    }
}
