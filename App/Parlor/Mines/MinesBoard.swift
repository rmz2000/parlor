import ParlorCore
import SwiftUI

/// The grid: hairline gaps between cells, covered cells a faint fill,
/// opened cells pure black. Tap opens, press and hold flags.
struct MinesBoard: View {
    let game: MinesGame
    let delays: [Int: Double]
    let onOpen: (Position) -> Void
    let onFlag: (Position) -> Void

    @Environment(\.displayScale) private var scale

    var body: some View {
        GeometryReader { proxy in
            let gap = 1 / scale
            let columns = CGFloat(game.grid.columns), rows = CGFloat(game.grid.rows)
            let side = floor(min((proxy.size.width - gap * (columns + 1)) / columns,
                                 (proxy.size.height - gap * (rows + 1)) / rows) * scale) / scale
            let boardWidth = side * columns + gap * (columns + 1)
            let boardHeight = side * rows + gap * (rows + 1)

            VStack(spacing: gap) {
                ForEach(0..<game.grid.rows, id: \.self) { row in
                    HStack(spacing: gap) {
                        ForEach(0..<game.grid.columns, id: \.self) { column in
                            cell(Position(row: row, column: column), side: side)
                        }
                    }
                }
            }
            .padding(gap)
            .background(Ink.line)
            .frame(width: boardWidth, height: boardHeight)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(CGFloat(game.grid.columns) / CGFloat(game.grid.rows), contentMode: .fit)
    }

    private func cell(_ position: Position, side: CGFloat) -> some View {
        let index = game.grid.index(of: position)
        let cell = game.cells[index]
        var exploded = false
        if case .lost(let at) = game.status, at == position { exploded = true }
        let showHiddenMine: Bool = {
            if case .lost = game.status { return cell.isMine && cell.state == .covered }
            return false
        }()

        return MineCell(
            cell: cell,
            side: side,
            delay: delays[index] ?? 0,
            isExploded: exploded,
            showsHiddenMine: showHiddenMine,
            isStartHint: game.status == .ready && game.startHint == position
        )
        // One gesture, so holding can never also count as a tap: a hold
        // flags the moment it registers; anything shorter opens.
        .gesture(
            LongPressGesture(minimumDuration: 0.3)
                .exclusively(before: TapGesture())
                .onEnded { value in
                    switch value {
                    case .first: onFlag(position)
                    case .second: onOpen(position)
                    }
                }
        )
        .accessibilityElement()
        .accessibilityLabel(game.status == .ready && game.startHint == position && cell.state == .covered
            ? "Covered, start here" : accessibilityText(for: cell, exploded: exploded))
        .accessibilityAddTraits(.isButton)
    }

    private func accessibilityText(for cell: MinesGame.Cell, exploded: Bool) -> String {
        switch cell.state {
        case .flagged: return "Flag"
        case .covered: return "Covered"
        case .opened:
            if cell.isMine { return exploded ? "Mine, lost" : "Mine" }
            return cell.adjacentMines == 0 ? "Empty" : "\(cell.adjacentMines)"
        }
    }
}

/// One square. Numbers use weight and opacity instead of colour: 1–2 dim,
/// 3 and up full white, 5 and up medium weight.
struct MineCell: View {
    let cell: MinesGame.Cell
    let side: CGFloat
    let delay: Double
    let isExploded: Bool
    let showsHiddenMine: Bool
    let isStartHint: Bool

    var body: some View {
        ZStack {
            Rectangle()
                .fill(cell.state == .opened ? Ink.ground : Color(white: 0.11))
            mark
        }
        .frame(width: side, height: side)
        .contentShape(Rectangle())
        .animation(Motion.interface.delay(delay), value: cell.state)
    }

    @ViewBuilder private var mark: some View {
        switch cell.state {
        case .opened where cell.isMine:
            Circle()
                .fill(isExploded ? Ink.signal : Ink.primary)
                .frame(width: side * 0.3, height: side * 0.3)
        case .opened where cell.adjacentMines > 0:
            Text("\(cell.adjacentMines)")
                .font(Typeface.cellNumber(side * 0.44, medium: cell.adjacentMines >= 5))
                .foregroundStyle(cell.adjacentMines <= 2 ? Ink.secondary : Ink.primary)
                .transition(.opacity)
        case .flagged:
            Rectangle()
                .fill(Ink.primary)
                .frame(width: side * 0.24, height: side * 0.24)
                .transition(.scale(scale: 0.4).combined(with: .opacity))
        case .covered where showsHiddenMine:
            Circle()
                .fill(Ink.tertiary)
                .frame(width: side * 0.26, height: side * 0.26)
        case .covered where isStartHint:
            Circle()
                .stroke(Ink.secondary, lineWidth: 1)
                .frame(width: side * 0.32, height: side * 0.32)
        default:
            EmptyView()
        }
    }
}
