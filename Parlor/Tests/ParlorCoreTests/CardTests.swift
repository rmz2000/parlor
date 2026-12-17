import Foundation
import Testing
@testable import ParlorCore

@Suite("Cards")
struct CardTests {

    @Test("A standard deck has 52 different cards with unique ids")
    func standardDeck() {
        let deck = Card.standardDeck()
        #expect(deck.count == 52)
        #expect(Set(deck.map(\.face)).count == 52)
        #expect(Set(deck.map(\.id)) == Set(0..<52))
    }

    @Test("Hearts and diamonds are outlined, spades and clubs solid")
    func suitStyle() {
        #expect(Suit.hearts.isOutlined && Suit.diamonds.isOutlined)
        #expect(!Suit.spades.isOutlined && !Suit.clubs.isOutlined)
        #expect(Suit.allCases.map(\.glyph) == ["♣", "♢", "♡", "♠"])
    }

    @Test("Rank labels and face cards")
    func ranks() {
        #expect(Rank.allCases.map(\.label) == ["2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A"])
        #expect(Rank.allCases.filter(\.isFace) == [.jack, .queen, .king])
        #expect(Rank.ace > Rank.king)
    }

    @Test("Cards parse from short codes", arguments: [
        ("Qh", Rank.queen, Suit.hearts),
        ("10s", .ten, .spades),
        ("Td", .ten, .diamonds),
        ("ac", .ace, .clubs),
        (" 2H ", .two, .hearts),
    ])
    func parse(code: String, rank: Rank, suit: Suit) throws {
        let card = try #require(Card(code))
        #expect(card.rank == rank)
        #expect(card.suit == suit)
    }

    @Test("Bad codes don't parse", arguments: ["", "Q", "1h", "11s", "Qx", "hQ"])
    func badCodes(code: String) {
        #expect(Card(code) == nil)
    }

    @Test("Descriptions and VoiceOver names")
    func names() {
        #expect(Card(.queen, .hearts).description == "Qh")
        #expect(Card(.ten, .spades).description == "10s")
        #expect(Card(.queen, .hearts).accessibilityName == "Queen of hearts")
        #expect(Card(.seven, .clubs).accessibilityName == "7 of clubs")
    }

    @Test("Face compares rank and suit only")
    func face() {
        #expect(Card(.ace, .spades, id: 3).face == Card(.ace, .spades, id: 55).face)
        #expect(Card(.ace, .spades, id: 3) != Card(.ace, .spades, id: 55))
    }
}

@Suite("Shoe")
struct ShoeTests {

    @Test("A six-deck shoe holds each card six times, all with unique ids")
    func sixDecks() {
        var shoe = Shoe(decks: 6, seed: 1)
        #expect(shoe.count == 312)
        let all = shoe.draw(312)
        #expect(Set(all.map(\.id)).count == 312)
        let counts = Dictionary(grouping: all, by: \.face).mapValues(\.count)
        #expect(counts.count == 52)
        #expect(counts.values.allSatisfy { $0 == 6 })
    }

    @Test("Same seed, same order. Different seed, different order")
    func seeded() {
        var a = Shoe(seed: 77)
        var b = Shoe(seed: 77)
        var c = Shoe(seed: 78)
        let first = a.draw(52)
        #expect(first == b.draw(52))
        #expect(first != c.draw(52))
    }

    @Test("The order is actually shuffled")
    func shuffled() {
        var shoe = Shoe(seed: 3)
        #expect(shoe.draw(52) != Card.standardDeck().reversed())
    }

    @Test("Drawing counts down, and the cut card triggers a reshuffle")
    func cutCard() {
        var shoe = Shoe(decks: 2, seed: 5, reshuffleAt: 26)
        #expect(!shoe.needsShuffle)
        _ = shoe.draw(77)
        #expect(shoe.count == 27)
        #expect(!shoe.needsShuffle)
        _ = shoe.draw()
        #expect(shoe.needsShuffle)

        shoe.shuffle()
        #expect(shoe.count == 104)
        #expect(shoe.shuffleCount == 2)
        #expect(!shoe.needsShuffle)
    }

    @Test("Each new shuffle gives a new order")
    func reshuffleOrder() {
        var shoe = Shoe(seed: 9)
        let first = shoe.draw(52)
        shoe.shuffle()
        #expect(shoe.draw(52) != first)
    }

    @Test("An empty shoe refills itself instead of failing")
    func emptyRefills() {
        var shoe = Shoe(seed: 11)
        _ = shoe.draw(52)
        #expect(shoe.count == 0)
        _ = shoe.draw()
        #expect(shoe.count == 51)
        #expect(shoe.shuffleCount == 2)
    }

    @Test("An arranged shoe deals in the given order")
    func arranged() {
        let order = ["As", "Kh", "10d"].compactMap { Card($0) }
        var shoe = Shoe(arranged: order)
        #expect(shoe.draw(3).map(\.description) == ["As", "Kh", "10d"])
    }

    @Test("A saved shoe resumes with the same cards and the same next shuffle")
    func savingResumes() throws {
        var shoe = Shoe(decks: 2, seed: 2026)
        _ = shoe.draw(40)

        let data = try JSONEncoder().encode(shoe)
        var restored = try JSONDecoder().decode(Shoe.self, from: data)

        #expect(restored.draw(64) == shoe.draw(64))
        shoe.shuffle()
        restored.shuffle()
        #expect(restored.draw(104) == shoe.draw(104))
    }

    @Test("The top card is close to uniformly random across seeds")
    func uniformity() {
        // 5,200 shoes: each of the 52 cards should come first about 100 times.
        var counts: [Card.Face: Int] = [:]
        for seed in UInt64(0)..<5_200 {
            var shoe = Shoe(seed: seed)
            counts[shoe.draw().face, default: 0] += 1
        }
        #expect(counts.count == 52)
        // Chi-square with 51 degrees of freedom: 99.9% of fair runs stay under ~93.
        let chiSquare = counts.values.reduce(0.0) { $0 + pow(Double($1) - 100, 2) / 100 }
        #expect(chiSquare < 93)
    }
}
