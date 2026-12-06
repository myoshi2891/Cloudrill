#if canImport(UIKit)
import Foundation
import SwiftUI
import UIKit
import DesignSystem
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

    /// 文字の描画の差(アンチエイリアス)だけを許容する
    private var strategy: Snapshotting<UIViewController, UIImage> {
        .image(on: config, perceptualPrecision: 0.98)
    }

    /// 画面を先にウィンドウへ表示し、表示時の処理(`.task` の読み込み、scenePhase の反映)が落ち着いて
    /// `isReady` が満たされてから撮る。`.wait` は表示前に待つだけで `.task` を走らせないため使わない。
    /// 撮影後はウィンドウから外す。名前と保存先は呼び出し元のテストのものを使う
    @MainActor func assertScreen(
        _ view: some View,
        until isReady: @MainActor () -> Bool = { true },
        fileID: StaticString = #fileID, filePath: StaticString = #filePath,
        testName: String = #function, line: UInt = #line, column: UInt = #column
    ) async throws {
        let controller = host(view)
        let container = UIViewController()
        let window = UIWindow(frame: CGRect(origin: .zero, size: config.size ?? .zero))
        window.rootViewController = container
        container.addChild(controller)
        controller.view.frame = container.view.bounds
        container.view.addSubview(controller.view)
        controller.didMove(toParent: container)
        window.isHidden = false
        container.beginAppearanceTransition(true, animated: false)
        container.endAppearanceTransition()
        defer {
            // 撮影で別のウィンドウへ移っている場合も、親子関係とウィンドウを確実に外す
            controller.willMove(toParent: nil)
            controller.view.removeFromSuperview()
            controller.removeFromParent()
            window.isHidden = true
            window.rootViewController = nil
        }

        guard try await settle(until: isReady) else { return }
        assertSnapshot(of: controller, as: strategy, named: rawValue, fileID: fileID, file: filePath,
                       testName: testName, line: line, column: column)
    }

    /// 最低 0.5 秒は表示を続け、その後 `isReady` を最大 2 秒待つ。満たされなければ失敗として記録して `false` を返す
    @MainActor private func settle(until isReady: @MainActor () -> Bool) async throws -> Bool {
        try await Task.sleep(for: .milliseconds(500))
        let deadline = ContinuousClock.now + .seconds(2)
        while !isReady() {
            guard ContinuousClock.now < deadline else {
                Issue.record("画面が撮影できる状態になりませんでした(\(rawValue))")
                return false
            }
            try await Task.sleep(for: .milliseconds(50))
        }
        return true
    }

    /// 画面を NavigationStack に置き、配色と文字サイズを SwiftUI の環境値にも反映する。
    /// 撮影用のウィンドウはシーンを持たず scenePhase が active にならない(模試が中断扱いになる)ため、active を与える
    @MainActor private func host(_ view: some View) -> UIViewController {
        let root = NavigationStack { view }
            .studyTint()
            .environment(\.scenePhase, .active)
            .environment(\.colorScheme, self == .dark ? .dark : .light)
            .environment(\.dynamicTypeSize, self == .largestText ? .accessibility5 : .large)
        let controller = UIHostingController(rootView: root)
        controller.overrideUserInterfaceStyle = style
        return controller
    }
}
#endif
