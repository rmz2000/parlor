/// A Pinball game left half played: enough to put it back where it was.
public struct PinballGame: Codable, Sendable, Equatable {
    public var score: Int
    /// Which ball is in play, counting from 1.
    public var ball: Int
    public var islandShots: Int
    /// Identifies the game for stats, so it's recorded once.
    public var gameID: String
    /// Where the ball was and how it was moving, in the table's points.
    /// Nil between balls, when the next one hasn't dropped yet.
    public var motion: Motion?
    /// Seconds of ball save left on the first ball of a first game.
    /// Missing in saves from before ball save existed.
    public var ballSave: Double?

    public struct Motion: Codable, Sendable, Equatable {
        public var x, y, dx, dy: Double

        public init(x: Double, y: Double, dx: Double, dy: Double) {
            (self.x, self.y, self.dx, self.dy) = (x, y, dx, dy)
        }
    }

    public init(score: Int, ball: Int, islandShots: Int, gameID: String, motion: Motion?,
                ballSave: Double? = nil) {
        self.ballSave = ballSave
        self.score = score
        self.ball = ball
        self.islandShots = islandShots
        self.gameID = gameID
        self.motion = motion
    }
}
