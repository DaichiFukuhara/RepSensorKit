# RepSensorKit

体に付けたセンサーのデータを共通の形式にそろえ、筋トレの回数を数えるための Swift パッケージです。

現在は作った波形で数え方を確かめた段階です。実際の筋トレでの精度はまだ確かめていません。

## 使い方

iPhone か Apple Watch の内蔵センサーで1セット分の回数を数える例です。

```swift
import RepCounting
import RepSensorCore
import RepSensorCoreMotion

func countOneSet() async throws -> RepResult {
    var counter = RepCounter()
    for try await event in CoreMotionSource().events() {
        if case .sample(let sample) = event {
            print("途中の回数:", counter.add(sample))
        }
    }
    return counter.finish()
}
```

この関数を `Task` の中で呼び、セットが終わったら `Task` を取り消します。取り消すと計測が止まり、セット全体から数え直した結果が返ります。

数えた回数は間違うことがあります。利用者が回数を確かめて直せるようにしてください。

## 目的

- センサーごとに違うデータを、時刻・加速度・角速度をまとめた1つの形式に変換します。
- センサーを替えても、回数を数える処理は変えずに済むようにします。

## 対応の予定

最初は iPhone と Apple Watch の内蔵センサーに対応し、次に Bluetooth でつなぐセンサーに対応する予定です。

最初に作る範囲は [設計](docs/design.md) に書いています。

## 今後の展望

- セットの開始と終了を入力しなくても、回数が記録されるようにすることを目指します。
- センサーの自作は市販のセンサーで使い方と精度を確かめたあとの選択肢として残しています。

## ライセンス

[MIT License](LICENSE)
