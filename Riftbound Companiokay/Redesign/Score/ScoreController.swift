//
//  ScoreController.swift
//  Riftbound Companiokay
//
//  The redesign's scoreboard (Android `ScoreController`): the rules state, the who-goes-first roll, the
//  board's toasts, the game setup in the classic keys (`activeDeckId`, `activeOpponent`,
//  `activeStartedFirst`), finished games into `games.json`. The board is saved on every change.
//

import Foundation
internal import Combine

struct BoardToast: Equatable {
    let text: String
    let id = UUID()
}

@MainActor
final class ScoreController: ObservableObject {
    @Published private(set) var state: ScoreState
    @Published private(set) var firstRoll: FirstRoll?
    @Published private(set) var toast: BoardToast?
    /// Four players' Reset in the seam; two players reset, win or lose in your half.
    @Published var gameMenu = false

    @Published private(set) var deckId: String
    @Published private(set) var opponent: String
    /// "first", "second" or "" (unknown); the roll sets it too.
    @Published private(set) var turnOrder: String
    /// The game setup sheet a half's name opened.
    @Published var setup: SetupSheet?
    /// "Ask who goes first" in your deck's setup (Okay, 2026-12-08): after every game with your deck; on until switched off.
    @Published private(set) var askWhoStarts: Bool

    private weak var games: GameRecordStore?
    private weak var decks: DecklistStore?
    private weak var cards: CardStore?
    /// The result recorded last: undoing it takes its game back out of `games.json`. Not saved, so after a
    /// relaunch a result on the board stays (its record would be unknown).
    private var lastGame: GameRecord?
    private var tumbles: [Task<Void, Never>] = []
    private let defaults = UserDefaults.standard

    private static let stateKey = "redesign.scoreboard"

    init() {
        deckId = defaults.string(forKey: "activeDeckId") ?? ""
        opponent = defaults.string(forKey: "activeOpponent") ?? ""
        turnOrder = defaults.string(forKey: "activeStartedFirst") ?? ""
        askWhoStarts = defaults.object(forKey: "askWhoStarts") as? Bool ?? true
        state = Self.restore(defaults)
    }

    /// The stores live at the app root; the board needs them for names and the match log.
    func attach(games: GameRecordStore, decks: DecklistStore, cards: CardStore) {
        self.games = games
        self.decks = decks
        self.cards = cards
        // The halves were drawn before: now they can name your deck's legend.
        objectWillChange.send()
    }

    // MARK: Names

    func legend(_ slot: Int) -> String {
        guard state.isDuel else { return "Player \(slot + 1)" }
        if slot == Seat.you {
            return deckLegend.map(Self.displayName) ?? "You"
        }
        let name = opponent.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Opponent" : Self.displayName(name)
    }

    /// First name for sentences: "Darius starts", "You start".
    func shortName(_ slot: Int) -> String {
        legend(slot).components(separatedBy: " · ").first ?? legend(slot)
    }

    /// The splash of your deck's legend or the opponent's (Legend art); nil while that legend is unknown.
    func legendArtURL(_ slot: Int) -> URL? {
        guard state.isDuel else { return nil }
        let legend = slot == Seat.you ? deckLegend : opponent
        return legend.flatMap(LegendArt.url)
    }

    /// Your deck's legend under the card feed's current name: a deck keeps the name it was saved with, and the
    /// feed has renamed cards since (Nasus's legend was "Curator of the Sands": no champion, no picture).
    private var deckLegend: String? {
        guard let entry = activeDeck?.legend else { return nil }
        return cards?.allCards.first { $0.id == entry.cardId }?.name ?? entry.cardName
    }

    private var activeDeck: Decklist? {
        decks?.lists.first { $0.id.uuidString.caseInsensitiveCompare(deckId) == .orderedSame }
    }

    /// "Darius - Hand of Noxus" or "Darius, Hand of Noxus" reads "Darius · Hand of Noxus".
    static func displayName(_ card: String) -> String {
        var name = card.replacingOccurrences(of: #"\s*\(.*?\)\s*$"#, with: "", options: .regularExpression)
        name = name.replacingOccurrences(of: " - ", with: " · ")
        if let comma = name.range(of: ", ") { name.replaceSubrange(comma, with: " · ") }
        return name.trimmingCharacters(in: .whitespaces)
    }

    // MARK: Scoring

    func score(_ slot: Int, _ kind: PointKind) { apply(state.score(slot, kind, at: Date()), .tick) }
    func fix(_ slot: Int) { apply(state.fix(slot, at: Date()), .tick) }
    func xp(_ slot: Int, _ delta: Int) { apply(state.xp(slot, delta), .tick) }
    func nextGame() { apply(state.nextGame(at: Date()), .tick) }

    /// The last point or XP, or a result recorded since the app started (Okay, 2026-11-11: Won is easy to hit by
    /// mistake).
    var canUndo: Bool { state.gameOver ? lastGame != nil : state.canUndo }

    func undo() {
        guard canUndo else { return }
        if state.gameOver, let lastGame {
            games?.delete(lastGame)
            self.lastGame = nil
        }
        apply(state.undo(), .undo)
    }

    /// Whose half asks who starts, or -1 (the question goes stale after a while). Only with a deck of yours and
    /// `askWhoStarts` on: the answer only feeds that deck's record (Okay, 2026-12-08). The seam's dice still pick a starter.
    var startChooser: Int { hasDeck && askWhoStarts ? state.startChooser(at: Date()) : -1 }

    /// A deck of yours is picked and still on the table.
    var hasDeck: Bool { activeDeck != nil }

    func setAskWhoStarts(_ on: Bool) {
        askWhoStarts = on
        defaults.set(on, forKey: "askWhoStarts")
    }

    /// The last game's loser goes first or second.
    func pickStart(first: Bool) {
        let chooser = state.chooser
        guard chooser >= 0 else { return }
        let starter = first ? chooser : 1 - chooser
        pickTurnOrder(starter == Seat.you ? "first" : "second")
        apply(state.withStarter(starter, at: Date()), .success)
        show(startsText(starter))
    }

    func openGameMenu() {
        if !state.gameOver { gameMenu = true }
    }

    func restart() {
        gameMenu = false
        apply(state.restart(), .warning)
    }

    /// Won or lost by hand, like the classic buttons: the game is recorded and Next game shows.
    func end(winner slot: Int) {
        gameMenu = false
        apply(state.end(winner: slot), nil)
    }

    /// From Settings: an open roll has one die per seat, so it closes.
    func setPlayers(_ count: Int) {
        closeRoll()
        apply(state.withPlayerCount(count), nil)
    }

    // MARK: Game setup

    /// Your half's name opens your deck, the opponent's their legend; four players have no setup.
    func openSetup(_ slot: Int) {
        guard state.isDuel else { return }
        setup = slot == Seat.you ? .deck : .opponent
    }

    func pickDeck(_ id: String) {
        deckId = id
        defaults.set(id, forKey: "activeDeckId")
    }

    func pickOpponent(_ name: String) {
        opponent = name
        defaults.set(name, forKey: "activeOpponent")
    }

    func pickTurnOrder(_ value: String) {
        turnOrder = value
        defaults.set(value, forKey: "activeStartedFirst")
    }

    // MARK: Who goes first

    func openRoll() {
        stopTumbles()
        firstRoll = FirstRoll.start(players: state.players.count)
    }

    func closeRoll() {
        stopTumbles()
        firstRoll = nil
    }

    func rollKind(_ kind: FirstRoll.DieKind) {
        guard let current = firstRoll, !current.busy else { return }
        stopTumbles()
        firstRoll = FirstRoll.start(players: current.dice.count, kind: kind)
    }

    func rollAll() {
        guard let current = firstRoll else { return }
        for slot in current.dice.indices { roll(slot) }
    }

    func roll(_ slot: Int) {
        guard let current = firstRoll, current.canRoll(slot) else { return }
        firstRoll = current.rolling(slot)
        let sides = current.kind.rawValue
        let final = Int.random(in: 1...sides)
        tumbles.append(Task { [weak self] in
            let waits = FirstRoll.tumbleWaitsMs
            for (i, wait) in waits.enumerated() {
                try? await Task.sleep(for: .milliseconds(wait))
                guard !Task.isCancelled, let self, let current = self.firstRoll else { return }
                let last = i == waits.count - 1
                var rng = SystemRandomNumberGenerator()
                let face = last ? final : FirstRoll.face(sides: sides, notThis: current.dice[slot].value, using: &rng)
                self.firstRoll = current.shown(slot, value: face, done: last)
                if last { Haptics.success() } else { Haptics.light(0.5) }
            }
            guard let self, self.firstRoll?.tie == true else { return }
            try? await Task.sleep(for: .milliseconds(1600))
            guard !Task.isCancelled else { return }
            self.firstRoll = self.firstRoll?.rerolled()
        })
    }

    /// The winner of the roll picks first or second, and the game starts (no second question).
    func choose(_ choice: FirstRoll.Choice) {
        guard var current = firstRoll else { return }
        current.choice = choice
        firstRoll = current
        startGame()
    }

    func rollAgain() {
        guard let current = firstRoll else { return }
        stopTumbles()
        firstRoll = FirstRoll.start(players: current.dice.count, kind: current.kind)
    }

    func startGame() {
        guard let current = firstRoll else { return }
        let starter = current.starter()
        guard starter >= 0 else { return }
        stopTumbles()
        firstRoll = nil
        if state.isDuel { pickTurnOrder(starter == Seat.you ? "first" : "second") }
        apply(state.withStarter(starter, at: Date()), .success)
        show(startsText(starter))
    }

    private func startsText(_ starter: Int) -> String {
        state.isDuel && starter == Seat.you && legend(Seat.you) == "You" ? "You start · good game" : "\(shortName(starter)) starts · good game"
    }

    private func stopTumbles() {
        tumbles.forEach { $0.cancel() }
        tumbles.removeAll()
    }

    // MARK: Plumbing

    func show(_ text: String) { toast = BoardToast(text: text) }

    func clearToast(_ id: UUID) {
        if toast?.id == id { toast = nil }
    }

    private enum Buzz { case tick, undo, success, warning }

    private func apply(_ next: ScoreState, _ buzz: Buzz?) {
        guard next != state else { return }
        let wonNow = !state.gameOver && next.gameOver
        state = next
        if let data = try? JSONEncoder().encode(next) { defaults.set(data, forKey: Self.stateKey) }
        if wonNow {
            record(winner: next.winner, next)
            Haptics.success()
            return
        }
        switch buzz {
        case .tick: Haptics.light()
        case .undo: Haptics.medium()
        case .success: Haptics.success()
        case .warning: Haptics.warning()
        case nil: break
        }
    }

    /// The finished game into `games.json`, from your side (slot 1), like the classic Won/Lost.
    private func record(winner: Int, _ s: ScoreState) {
        guard s.isDuel, let games else { return }
        let deck = activeDeck
        let startedFirst: Bool? = s.starter >= 0 ? s.starter == Seat.you
            : turnOrder == "first" ? true : turnOrder == "second" ? false : nil
        let game = GameRecord(
            deckId: deck?.id,
            deckName: deck?.name,
            opponent: opponent.trimmingCharacters(in: .whitespaces),
            result: winner == Seat.you ? .won : .lost,
            durationSeconds: s.gameSeconds(at: Date()),
            events: s.events,
            startedFirst: startedFirst
        )
        games.record(game)
        lastGame = game
    }

    private static func restore(_ defaults: UserDefaults) -> ScoreState {
        let saved = defaults.data(forKey: stateKey).flatMap { try? JSONDecoder().decode(ScoreState.self, from: $0) }
        return (saved ?? ScoreState()).withPlayerCount(defaults.integer(forKey: "playerCount"))
    }
}
