// Checks the built app carries what App Store Connect needs for a TestFlight upload (docs/ship/testflight.md).
// They cannot judge the icon's look or the review outcome.
import XCTest
@testable import SurfExe

final class ReleaseReadinessTests: XCTestCase {
    private var info: [String: Any] { Bundle.main.infoDictionary ?? [:] }

    func testDeclaresNoNonExemptEncryption() {
        XCTAssertEqual(info["ITSAppUsesNonExemptEncryption"] as? Bool, false)
    }

    func testHasTheAppIcon() {
        let icons = info["CFBundleIcons"] as? [String: Any]
        let primary = icons?["CFBundlePrimaryIcon"] as? [String: Any]
        XCTAssertEqual(primary?["CFBundleIconName"] as? String, "AppIcon")
    }

    func testBundlesThePrivacyManifest() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any]
        XCTAssertEqual(plist?["NSPrivacyTracking"] as? Bool, false)
    }

    /// Portrait first (the app opens on the portrait menus); both landscapes for the side-on ride (owner 2026-12-20,
    /// changed openly from portrait only).
    func testOpensPortraitRidesLandscapeAndIsNamedForTheStore() {
        XCTAssertEqual(info["UISupportedInterfaceOrientations"] as? [String],
                       ["UIInterfaceOrientationPortrait", "UIInterfaceOrientationLandscapeLeft", "UIInterfaceOrientationLandscapeRight"])
        XCTAssertEqual(info["CFBundleDisplayName"] as? String, "SURF.EXE")
        XCTAssertEqual(Bundle.main.bundleIdentifier, "com.pelogical.surfexe")
    }
}
