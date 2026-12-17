/// Board sizes chosen for a portrait iPhone screen.
///
/// With 24pt side margins, Hard's 12 columns still give cells of about 28pt
/// on a 6.1" iPhone, which is the smallest comfortable tap target.
public enum MinesDifficulty: String, Codable, CaseIterable, Sendable {
    case easy
    case medium
    case hard

    public var rows: Int {
        switch self {
        case .easy: 10
        case .medium: 14
        case .hard: 18
        }
    }

    public var columns: Int {
        switch self {
        case .easy: 8
        case .medium: 10
        case .hard: 12
        }
    }

    public var mines: Int {
        switch self {
        case .easy: 10    // 12.5% of cells
        case .medium: 24  // 17.1%
        case .hard: 45    // 20.8%
        }
    }
}
