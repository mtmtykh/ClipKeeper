import AppKit
import SwiftUI

/// 動きの決まり（apple-design の原則に合わせる）。
/// - ふだんの動きは、はね返りのない（臨界減衰の）ばね。
/// - 「動きを減らす」がオンなら、位置や大きさを動かさず、薄く切り替えるだけにする。
enum Motion {
    static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// 重ねて出す入力欄などの出入り（反応 0.25 秒、はね返りなし）
    static var overlay: Animation {
        reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.25, dampingFraction: 1)
    }

    /// 重ねて出すものの出入りの形。動きを減らすときは薄くなるだけ。
    static var overlayTransition: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.97))
    }

    /// AppKit の窓の動き用。臨界減衰のばねに近い曲線（速く動き出し、ゆっくり止まる）。
    static let springTiming = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1.0)
}
