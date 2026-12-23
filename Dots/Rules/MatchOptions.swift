/// What the players agreed on before the match.
nonisolated struct MatchOptions: Equatable, Sendable {
    enum Opponent: String, Identifiable, Sendable {
        case friend, computer

        var id: Self { self }
    }

    var opponent = Opponent.friend
    var level = ComputerPlayer.Level.hard
    var target = 5
    var first = Player.black
    var skills: [Skill] = []
    /// Red's own skills, or nil to share black's.
    var redSkills: [Skill]?
    /// How long a player has to move, or nil to play without a clock.
    var turnLimit: Duration?
    /// The Trial being played. Red is then its Keeper.
    var trial: Trial?

    static let frenzyLimit = Duration.seconds(2)
}

nonisolated extension MatchOptions {
    /// How the computer plays. A Keeper favors its own skill.
    var style: ComputerPlayer.Style {
        guard let trial else { return .balanced }
        var style = trial.style
        style.favorite = trial.skill
        return style
    }

    /// A match against the Trial's Keeper.
    init(trial: Trial, skills: [Skill]) {
        self.init(
            opponent: .computer, level: trial.level, target: trial.target, first: trial.first,
            skills: skills, redSkills: trial.keeperSkills, turnLimit: trial.turnLimit, trial: trial)
    }
}
