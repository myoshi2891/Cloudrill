// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Presentation",
    defaultLocalization: "ja",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "DesignSystem", targets: ["DesignSystem"]),
        .library(name: "AppCore", targets: ["AppCore"]),
        .library(name: "HomeFeature", targets: ["HomeFeature"]),
        .library(name: "ExamFeature", targets: ["ExamFeature"]),
        .library(name: "PracticeFeature", targets: ["PracticeFeature"]),
        .library(name: "FlashcardFeature", targets: ["FlashcardFeature"]),
        .library(name: "LearnFeature", targets: ["LearnFeature"]),
        .library(name: "AnalyticsFeature", targets: ["AnalyticsFeature"]),
        .library(name: "SettingsFeature", targets: ["SettingsFeature"]),
    ],
    dependencies: [.package(path: "../DomainModels"), .package(path: "../Domain"),
                   // Markdown のパースだけに使う。描画は DesignSystem.MarkdownView(DDD 8 章)
                   .package(url: "https://github.com/swiftlang/swift-markdown.git", .upToNextMinor(from: "0.9.0")),
                   // 主要画面のスナップショットテスト(P4-S18)だけに使う。アプリ本体には含めない
                   .package(url: "https://github.com/pointfreeco/swift-snapshot-testing.git", .upToNextMinor(from: "1.19.7"))],
    targets: [
        .target(name: "DesignSystem", dependencies: ["DomainModels", .product(name: "Markdown", package: "swift-markdown")],
                resources: [.process("Resources")]),
        .testTarget(name: "DesignSystemTests", dependencies: ["DesignSystem", "DomainModels"]),
        .target(name: "AppCore", dependencies: [
            "DomainModels", .product(name: "DomainInterfaces", package: "Domain"),
            .product(name: "StudyModels", package: "Domain"), .product(name: "ExamEngine", package: "Domain"),
        ]),
        .target(name: "HomeFeature", dependencies: [
            "AppCore", "DomainModels", "DesignSystem", .product(name: "DomainInterfaces", package: "Domain"),
            .product(name: "StudyModels", package: "Domain"),
        ], resources: [.process("Resources")]),
        .target(name: "ExamFeature", dependencies: ["AppCore", "DomainModels", "DesignSystem", "SettingsFeature",
            .product(name: "DomainInterfaces", package: "Domain"),
            .product(name: "StudyModels", package: "Domain"), .product(name: "ExamEngine", package: "Domain"),
        ], resources: [.process("Resources")]),
        .target(name: "PracticeFeature", dependencies: ["AppCore", "ExamFeature", "DesignSystem", "DomainModels",
            .product(name: "DomainInterfaces", package: "Domain"), .product(name: "StudyModels", package: "Domain"),
            .product(name: "QuestionSelector", package: "Domain"), .product(name: "ExamEngine", package: "Domain")
        ], resources: [.process("Resources")]),
        .target(name: "FlashcardFeature", dependencies: ["AppCore", "DesignSystem", "DomainModels",
            .product(name: "DomainInterfaces", package: "Domain"), .product(name: "StudyModels", package: "Domain"),
            .product(name: "FSRS", package: "Domain")
        ], resources: [.process("Resources")]),
        .target(name: "LearnFeature", dependencies: ["AppCore", "DesignSystem", "DomainModels",
            .product(name: "DomainInterfaces", package: "Domain")
        ], resources: [.process("Resources")]),
        // グラフは OS 同梱の Swift Charts を使う
        .target(name: "AnalyticsFeature", dependencies: ["AppCore", "DesignSystem", "DomainModels",
            .product(name: "DomainInterfaces", package: "Domain"), .product(name: "StudyModels", package: "Domain")
        ], resources: [.process("Resources")]),
        // 設定(SCR-002)と誤り報告のシート(SCR-090)
        .target(name: "SettingsFeature", dependencies: ["AppCore", "DesignSystem", "DomainModels",
            .product(name: "DomainInterfaces", package: "Domain"), .product(name: "StudyModels", package: "Domain")
        ], resources: [.process("Resources")]),
        .testTarget(name: "AppCoreTests", dependencies: ["AppCore", "HomeFeature", "ExamFeature", "PracticeFeature", "FlashcardFeature",
            "LearnFeature", "AnalyticsFeature", "SettingsFeature",
            .product(name: "DomainTestSupport", package: "Domain")]),
        // iOS Simulator(iPhone 17 / iOS 27.0)でだけ実行する。macOS の swift test では空のターゲットになる
        .testTarget(name: "SnapshotTests", dependencies: ["AppCore", "DesignSystem", "HomeFeature", "ExamFeature",
            "FlashcardFeature", "LearnFeature", "DomainModels",
            .product(name: "DomainInterfaces", package: "Domain"), .product(name: "StudyModels", package: "Domain"),
            .product(name: "ExamEngine", package: "Domain"), .product(name: "FSRS", package: "Domain"),
            .product(name: "QuestionSelector", package: "Domain"), .product(name: "DomainTestSupport", package: "Domain"),
            .product(name: "SnapshotTesting", package: "swift-snapshot-testing")],
            exclude: ["__Snapshots__"]),
    ],
    swiftLanguageModes: [.v6]
)
