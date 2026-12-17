import CoreGraphics

/// Where the screen's cutout is, so Pinball can turn it into a bumper.
///
/// iOS doesn't report the Dynamic Island's frame, so this works it out from
/// the top safe-area inset, which differs by hardware: phones with a
/// Dynamic Island have an inset of about 59 points or more, notched phones
/// about 44–50, and the rest less. The sizes are Apple's published
/// geometry for those designs. They should be checked on each real iPhone
/// model; tune them here.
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

    /// - Parameters:
    ///   - topInset: The window's top safe-area inset.
    ///   - screenWidth: The screen's width in points.
    static func detect(topInset: CGFloat, screenWidth: CGFloat) -> DeviceCutout {
        let centreX = screenWidth / 2
        if topInset >= 58 {
            // Dynamic Island: about 125 × 37 points, 11 points from the top.
            let size = CGSize(width: 125, height: 37)
            return DeviceCutout(kind: .dynamicIsland,
                                frame: CGRect(x: centreX - size.width / 2, y: 11,
                                              width: size.width, height: size.height))
        }
        if topInset >= 44 {
            // Notch: hangs from the top edge, about 162 × 32 points on recent models.
            let size = CGSize(width: 162, height: 32)
            return DeviceCutout(kind: .notch,
                                frame: CGRect(x: centreX - size.width / 2, y: 0,
                                              width: size.width, height: size.height))
        }
        let size = CGSize(width: 100, height: 30)
        return DeviceCutout(kind: .drawn,
                            frame: CGRect(x: centreX - size.width / 2, y: 14,
                                          width: size.width, height: size.height))
    }
}
