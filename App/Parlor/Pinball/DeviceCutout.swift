import CoreGraphics
import Foundation

/// Where the screen's cutout is, so Pinball can turn it into a bumper.
///
/// iOS doesn't report the Dynamic Island's frame. The kind of cutout comes
/// from the top safe-area inset, which differs by hardware: phones with a
/// Dynamic Island have an inset of about 59 points or more, notched phones
/// about 44–50, and the rest less.
///
/// The island itself isn't the same size on every model. Models that have
/// been measured are listed in `measuredIslands`; others get the size of
/// the original island. To add one, measure the black pill in a
/// `simctl io screenshot --mask black` capture.
struct DeviceCutout: Equatable {
    enum Kind: Equatable {
        /// The real Dynamic Island: the bumper sits exactly over it.
        case dynamicIsland
        /// A notch, which works the same way.
        case notch
        /// No cutout: a pill is drawn in its place.
        case drawn
    }

    let kind: Kind
    /// In screen points, origin top left.
    let frame: CGRect
    /// How rounded the corners of the screen are, in points. iOS doesn't
    /// report this either, but it goes with the generation of cutout.
    let cornerRadius: CGFloat

    /// Island size and distance from the top, in points, by model identifier.
    private static let measuredIslands: [String: (size: CGSize, top: CGFloat)] = [
        "iPhone19,2": (CGSize(width: 94.7, height: 36.7), 14),  // iPhone 18 Pro
    ]

    /// Like "iPhone19,2". In the simulator, the model being simulated.
    static var modelIdentifier: String {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] {
            return simulated
        }
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    /// - Parameters:
    ///   - topInset: The window's top safe-area inset.
    ///   - screenWidth: The screen's width in points.
    ///   - model: The device's model identifier.
    static func detect(topInset: CGFloat, screenWidth: CGFloat,
                       model: String = modelIdentifier) -> DeviceCutout {
        let centreX = screenWidth / 2
        if topInset >= 58 {
            let island = measuredIslands[model] ?? (CGSize(width: 125, height: 37), 11)
            return DeviceCutout(kind: .dynamicIsland,
                                frame: CGRect(x: centreX - island.size.width / 2, y: island.top,
                                              width: island.size.width, height: island.size.height),
                                cornerRadius: topInset >= 62 ? 62 : 55)
        }
        if topInset >= 44 {
            // Notch: hangs from the top edge, about 162 × 32 points on recent models.
            let size = CGSize(width: 162, height: 32)
            return DeviceCutout(kind: .notch,
                                frame: CGRect(x: centreX - size.width / 2, y: 0,
                                              width: size.width, height: size.height),
                                cornerRadius: 47)
        }
        let size = CGSize(width: 100, height: 30)
        return DeviceCutout(kind: .drawn,
                            frame: CGRect(x: centreX - size.width / 2, y: 14,
                                          width: size.width, height: size.height),
                            cornerRadius: 8)
    }
}
