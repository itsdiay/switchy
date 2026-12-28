import XCTest

final class AppIconPlistTests: XCTestCase {
    func testInfoPlistUsesIcnsIconWithoutAssetCatalogName() throws {
        let resources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources")
        let plistURL = resources.appendingPathComponent("Info.plist")
        let data = try Data(contentsOf: plistURL)
        let plist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )

        XCTAssertEqual(plist["CFBundleIconFile"] as? String, "AppIcon")

        let hasAssetsCar = FileManager.default.fileExists(
            atPath: resources.appendingPathComponent("Assets.car").path
        )
        if plist["CFBundleIconName"] != nil {
            XCTAssertTrue(
                hasAssetsCar,
                "CFBundleIconName requires a compiled Assets.car asset catalog"
            )
        }
    }
}
