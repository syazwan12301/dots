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

    var field = Field.Place.span
    /// Black's oaths and red's.
    var oaths: Set<Oath> = []
    var redOaths: Set<Oath> = []
    /// How long black's skills still cool when the match begins, or nil for the usual half.
    var cooldowns: [Skill: Int]?
    /// Fighters that stand on the field from the start.
    var opening: [Point: Player] = [:]
    var encounter = Encounter.clash
    /// Whether this is a battle of the Night.
    var night = false
    /// The banners that stood when the battle began, and how many can.
    var banners = 0
    var mostBanners = 0
    /// Whether the fallen are black's own, lost in the battle before.
    var ownFallen = false

    static let frenzyLimit = Duration.seconds(2)
}

nonisolated extension MatchOptions {
    /// The scores to choose from: short, standard and long.
    static let targets = [3, 5, 7]

    /// The board before the first move.
    var board: Board {
        let field = Field.named(field)
        return Board(
            target: target, first: first, skills: skills, redSkills: redSkills, field: field,
            oaths: [.black: oaths, .red: redOaths], cooldowns: cooldowns,
            // A Keeper shows early on what sets him apart.
            ready: trial.map { [.red: $0.skill] } ?? [:], opening: opening,
            colossus: encounter == .giant ? field.summit : [])
    }

    /// A Keeper brings his own light to the field.
    var mood: StageMood {
        let place = Field.named(field).mood
        return trial?.mood.over(place) ?? place
    }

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
            skills: skills, redSkills: trial.keeperSkills, turnLimit: trial.turnLimit, trial: trial,
            field: trial.field, redOaths: Set([trial.oath].compactMap(\.self)))
    }
}
