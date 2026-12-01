#if canImport(UIKit)
import Foundation
import SwiftUI
import UIKit
import SnapshotTesting
import Testing

/// 記録した参照画像の端末。画像は機種・OS 版で変わるため、ほかの端末ではテストを実行しない
enum ReferenceDevice {
    static let name = "iPhone 17"
    static let osVersion = (major: 27, minor: 0)
    static var isCurrent: Bool {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] == name
            && version.majorVersion == osVersion.major && version.minorVersion == osVersion.minor
    }
}

/// DDD-P4 P4-S18 の3条件(ライト、ダーク、最大の文字サイズ)
enum ScreenCondition: String, CaseIterable, Sendable, CustomTestStringConvertible {
    case light, dark, largestText
    var testDescription: String { rawValue }

    private var style: UIUserInterfaceStyle { self == .dark ? .dark : .light }
    private var category: UIContentSizeCategory { self == .largestText ? .accessibilityExtraExtraExtraLarge : .large }

    /// iPhone 17 の画面(402×874pt、@3x)と安全領域
    private var config: ViewImageConfig {
        let traits = UITraitCollection { traits in
            traits.userInterfaceIdiom = .phone
            traits.displayScale = 3
            traits.userInterfaceStyle = style
            traits.preferredContentSizeCategory = category
        }
        return ViewImageConfig(safeArea: UIEdgeInsets(top: 62, left: 0, bottom: 34, right: 0),
                               size: CGSize(width: 402, height: 874), traits: traits)
    }

    /// 文字の描画の差(アンチエイリアス)だけを許容する。
    /// View の `.task` の副作用(読み込みの再実行、scenePhase の反映)が終わった後の状態を撮る
    var strategy: Snapshotting<UIViewController, UIImage> {
        .wait(for: 0.5, on: .image(on: config, perceptualPrecision: 0.98))
    }

    /// 画面を NavigationStack に置き、配色と文字サイズを SwiftUI の環境値にも反映する。
    /// 撮影用のウィンドウはシーンを持たず scenePhase が active にならない(模試が中断扱いになる)ため、active を与える
    @MainActor func host(_ view: some View) -> UIViewController {
        let root = NavigationStack { view }
            .environment(\.scenePhase, .active)
            .environment(\.colorScheme, self == .dark ? .dark : .light)
            .environment(\.dynamicTypeSize, self == .largestText ? .accessibility5 : .large)
        let controller = UIHostingController(rootView: root)
        controller.overrideUserInterfaceStyle = style
        return controller
    }
}
#endif
