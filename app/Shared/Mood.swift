import Foundation

/// The eight moods, in the order they sit around the drop: clockwise from the top.
/// The case names are what gets saved, so change `name` and `hex` freely but keep the cases.
enum Mood: String, Codable, CaseIterable, Identifiable {
    case excited, happy, calm, meh, tired, anxious, stressed, sad

    var id: String { rawValue }

    var name: String {
        switch self {
        case .excited:  return "Excited"
        case .happy:    return "Happy"
        case .calm:     return "Relaxed"
        case .meh:      return "So-so"
        case .tired:    return "Exhausted"
        case .anxious:  return "Anxious"
        case .stressed: return "Stressed"
        case .sad:      return "Unhappy"
        }
    }

    /// Colour as 0xRRGGBB.
    var hex: UInt32 {
        switch self {
        case .excited:  return 0xF79B4B // orange
        case .happy:    return 0xF8D75E // yellow
        case .calm:     return 0x86CF9E // green
        case .meh:      return 0xADB1B8 // grey
        case .tired:    return 0x74AEEA // blue
        case .anxious:  return 0xA77BEE // purple
        case .stressed: return 0xF493C4 // pink
        case .sad:      return 0xE75F57 // red
        }
    }

    /// How the mood counts in the graph, from 3 down to -3. So-so is zero.
    var score: Double {
        switch self {
        case .excited:             return 3
        case .happy:               return 2
        case .calm:                return 1
        case .meh:                 return 0
        case .tired:               return -1
        case .anxious, .stressed:  return -2
        case .sad:                 return -3
        }
    }

    /// Direction from the centre, in radians. The top is -90°, going clockwise.
    var angle: Double {
        let index = Mood.allCases.firstIndex(of: self) ?? 0
        return Double(index) * .pi / 4 - .pi / 2
    }
}
