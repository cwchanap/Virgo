import SwiftUI

/// A drum's picture, on a light tile in Dark because its lines are dark.
/// Decorative: the drum's name always stands next to it.
struct ToyboxDrumPicture: View {
    @Environment(\.colorScheme) private var colorScheme

    let drum: DrumType
    /// Side of the square that holds the picture and its tile.
    var size: CGFloat = 40

    var body: some View {
        Image(drum.pictureName)
            .resizable()
            .frame(width: size * 0.8, height: size * 0.8)
            .frame(width: size, height: size)
            .background {
                if colorScheme == .dark {
                    RoundedRectangle(cornerRadius: size * 0.23, style: .circular)
                        .fill(ToyboxTheme.dark.ink)
                        .padding(size / 60)
                }
            }
            .accessibilityHidden(true)
    }
}

extension DrumType {
    var pictureName: String {
        switch self {
        case .kick: return "ToyboxDrumKick"
        case .snare: return "ToyboxDrumSnare"
        case .hiHat: return "ToyboxDrumHiHat"
        case .hiHatPedal: return "ToyboxDrumHiHatPedal"
        case .crash: return "ToyboxDrumCrash"
        case .ride: return "ToyboxDrumRide"
        case .tom1: return "ToyboxDrumHighTom"
        case .tom2: return "ToyboxDrumMidTom"
        case .tom3: return "ToyboxDrumLowTom"
        case .cowbell: return "ToyboxDrumCowbell"
        }
    }
}
