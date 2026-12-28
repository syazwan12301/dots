import SwiftUI

extension Field.Place {
    var title: LocalizedStringKey {
        switch self {
        case .span: "The Broken Span"
        case .lake: "The Black Lake"
        case .nave: "The Drowned Nave"
        case .crown: "The Crown"
        case .causeway: "The Causeway"
        case .pyre: "The Pyre"
        case .hill: "The Last Hill"
        }
    }

    /// For the middle of a sentence.
    var titleInSentence: LocalizedStringKey {
        switch self {
        case .span: "the Broken Span"
        case .lake: "the Black Lake"
        case .nave: "the Drowned Nave"
        case .crown: "the Crown"
        case .causeway: "the Causeway"
        case .pyre: "the Pyre"
        case .hill: "the Last Hill"
        }
    }

    /// One line of its story.
    var line: LocalizedStringKey {
        switch self {
        case .span: "A bridge that ends in the air."
        case .lake: "The ice is black, and it groans."
        case .nave: "The columns stand. The roof is under water."
        case .crown: "Nothing is higher but the storm."
        case .causeway: "Five wide, and the sea on both sides."
        case .pyre: "The stone is still warm."
        case .hill: "The last light falls here."
        }
    }
}

extension Encounter {
    var title: LocalizedStringKey {
        switch self {
        case .clash: "Clash"
        case .outnumbered: "Outnumbered"
        case .storm: "Storm"
        case .lord: "A lord"
        case .giant: "The giant"
        }
    }
}

extension Road {
    /// What is different about this battle.
    var terms: LocalizedStringKey {
        switch encounter {
        case .clash, .lord: "First to \(target)"
        case .outnumbered: "Two monsters are there already"
        case .storm: "Two seconds a move"
        case .giant: "Close one ring around him before the field is full."
        }
    }

    var promise: LocalizedStringKey {
        let count = giftCount
        return switch gift {
        case .skill: "\(count) gifts to choose from, mostly skills"
        case .oath: "\(count) gifts to choose from, mostly oaths"
        }
    }
}
