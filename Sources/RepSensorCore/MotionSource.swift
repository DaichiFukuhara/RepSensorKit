/// センサーから届く知らせ。
public enum MotionEvent: Sendable, Equatable {
    case sample(MotionSample)
    /// 接続が切れた。つなぎ直している途中で、計測はまだ終わっていない。
    case disconnected
    case reconnected
}

/// センサーの差し替え口。機種ごとの違いは、これに準拠する型の中で吸収する。
public protocol MotionSource: Sendable {
    /// 受け取りを始めると計測が始まり、受け取りをやめると計測も止まる。
    /// 続けられない失敗が起きたときは、エラーを投げて終わる。
    func events() -> AsyncThrowingStream<MotionEvent, any Error>
}
