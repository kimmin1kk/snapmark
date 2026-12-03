// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Snapmark",
    platforms: [.macOS(.v14)],
    targets: [
        // 화면 없이 테스트할 수 있는 부분: 좌표, 주석 그리기, 최종 이미지 합성
        .target(name: "SnapmarkCore"),
        // 메뉴 막대 앱: 단축키, 화면 캡처, 오버레이, 도구막대
        .executableTarget(
            name: "Snapmark",
            dependencies: ["SnapmarkCore"],
            linkerSettings: [
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("Carbon"),
            ]
        ),
        .testTarget(name: "SnapmarkCoreTests", dependencies: ["SnapmarkCore"]),
    ],
    swiftLanguageModes: [.v5]
)
