// swift-tools-version: 6.2
import PackageDescription

let library = "swift-sheet-music"

let package = Package(
    name: "PianoScore",
    platforms: [.iOS("17.5"), .macOS(.v15)],
    products: [.library(name: "PianoScore", targets: ["PianoScore"])],
    dependencies: [
        // Pinned exactly: the library changes often and this package reads deep into its model.
        .package(url: "https://github.com/jiyimeta/swift-sheet-music.git", exact: "4.55.0")
    ],
    targets: [
        .target(
            name: "PianoScore",
            dependencies: [
                "SheetMusicCore", "SheetMusicMSCX", "SheetMusicMIDI",
                "SheetMusicLayout", "SheetMusicLayoutApple", "SheetMusicUI", "SheetMusicZip"
            ].map { .product(name: $0, package: library) }
        ),
        .testTarget(
            name: "PianoScoreTests",
            dependencies: ["PianoScore", .product(name: "SheetMusicZip", package: library)],
            resources: [.copy("Scores")]
        )
    ]
)
