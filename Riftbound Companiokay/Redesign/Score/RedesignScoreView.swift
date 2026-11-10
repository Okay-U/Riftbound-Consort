//
//  RedesignScoreView.swift
//  Riftbound Companiokay
//
//  The redesign's Score tab (Android `ScoreScreen.kt`, mock `ScoreFinal`): two halves face to face on
//  territory fields in the seats' colours (colour model C, `SeatShade`) whose glowing line leans toward
//  the trailing player, or a 2×2 table for four. The fields run under the status bar and the tab bar; the
//  halves stay inside the safe area.
//

import SwiftUI
import UIKit

struct RedesignScoreView: View {
    @EnvironmentObject private var games: GameRecordStore
    @EnvironmentObject private var decks: DecklistStore
    @EnvironmentObject private var cards: CardStore
    @EnvironmentObject private var riftMatch: PlayRiftboundMatchStore
    @EnvironmentObject private var riftBrowser: PlayRiftboundBrowser
    @AppStorage("playerCount") private var playerCount = 2
    @AppStorage("matchModeEnabled") private var matchModeEnabled = true
    /// The seats' colours from Settings: read here so the board redraws after a pick.
    @AppStorage("colorIdx_0") private var color0 = -1
    @AppStorage("colorIdx_1") private var color1 = -1
    @AppStorage("colorIdx_2") private var color2 = -1
    @AppStorage("colorIdx_3") private var color3 = -1
    @Environment(\.riftPage) private var page
    @AppStorage("currentTab") private var currentTab = TabKey.score
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var c = ScoreController()
    @State private var askingEvent = false
    @State private var reporting: ReportTarget?

    /// Match mode's PlayRiftbound for the board; none with match mode off or four players.
    private var match: MatchInfo? {
        matchModeEnabled && c.state.isDuel ? MatchInfo(strip: riftMatch.current) : nil
    }

    var body: some View {
        GeometryReader { geo in
            let area = geo.size.height
            ZStack(alignment: .top) {
                if c.state.isDuel {
                    DuelBoard(
                        c: c, area: area, insets: geo.safeAreaInsets, match: match,
                        checking: riftMatch.isRefreshing, onCheck: check,
                        onOpenEvent: match?.webURL == nil ? nil : { askingEvent = true },
                        onReport: { reporting = ReportTarget(tournamentID: $0.tournamentID, pairing: $0.pairing) }
                    )
                } else {
                    FourBoard(c: c, area: area, insets: geo.safeAreaInsets)
                }
                // Centred on the seam like the mock, so it never covers a player's own controls.
                if let toast = c.toast {
                    HalfToast(text: toast.text)
                        .offset(y: area / 2 - 20)
                        .id(toast.id)
                        .task(id: toast.id) {
                            try? await Task.sleep(for: .seconds(2.2))
                            c.clearToast(toast.id)
                        }
                }
            }
            .frame(width: geo.size.width, height: area, alignment: .top)
        }
        .background(page.ignoresSafeArea())
        .statusBarHidden()
        // Four players' seam Reset; two players reset, win or lose in your half.
        .confirmationDialog("Reset the score?", isPresented: $c.gameMenu, titleVisibility: .visible) {
            Button("Reset score", role: .destructive) { c.restart() }
            Button("Keep playing", role: .cancel) {}
        } message: {
            Text("All scores and XP go back to 0, and Undo brings them back.")
        }
        .alert("Open the event?", isPresented: $askingEvent) {
            Button("Stay here", role: .cancel) {}
            Button("Open event") {
                if let id = match?.tournamentID { riftBrowser.openEvent(id) } else if let url = match?.webURL { riftBrowser.open(url) }
            }
        } message: {
            Text("\(match?.event ?? "The event") opens in Events. Your scoreboard stays as it is.")
        }
        .sheet(item: $c.setup) { sheet in
            switch sheet {
            case .deck: DeckPickSheet(c: c)
            case .opponent: OpponentPickSheet(c: c)
            }
        }
        // The Events report sheet: the same picks, checks and confirmation as from the event.
        .sheet(item: $reporting) { target in
            RiftReportSheet(target: target, onToast: c.show) { refresh(force: true) }
        }
        .onAppear { c.attach(games: games, decks: decks, cards: cards) }
        // The legend's name comes from the card feed, which may arrive after the board.
        .onChange(of: cards.allCards.count) { _, _ in c.attach(games: games, decks: decks, cards: cards) }
        .onChange(of: playerCount, initial: true) { _, count in c.setPlayers(count) }
        // The pairing is asked for when the board shows (pairings go up between rounds), not on a timer.
        .task { refresh(force: false) }
        .onChange(of: scenePhase) { _, phase in if phase == .active { refresh(force: false) } }
        .onChange(of: currentTab) { _, tab in if tab == TabKey.score { refresh(force: false) } }
    }

    private func refresh(force: Bool) {
        guard matchModeEnabled, c.state.isDuel else { return }
        Task { await riftMatch.refresh(browser: riftBrowser, force: force) }
    }

    /// The trophy: asks PlayRiftbound now and says what came back.
    private func check() {
        Task {
            await riftMatch.refresh(browser: riftBrowser, force: true)
            c.show(MatchInfo.checked(riftMatch))
        }
    }
}

/// "You have", "Lee Sin has": the score labels VoiceOver reads.
private func haves(_ name: String) -> String { name == "You" ? "You have" : "\(name) has" }

/// The question your half's Won, Lost or Reset opened.
private enum GameConfirm { case won, lost, reset }

// MARK: - Two players

private struct DuelBoard: View {
    @ObservedObject var c: ScoreController
    let area: CGFloat
    let insets: EdgeInsets
    let match: MatchInfo?
    let checking: Bool
    let onCheck: () -> Void
    let onOpenEvent: (() -> Void)?
    let onReport: (TableLink) -> Void
    @AppStorage("legendArt") private var legendArt = false
    /// Legend art, ready to draw: loaded the moment a deck or an opponent legend is picked.
    @State private var pictures: [URL: UIImage] = [:]

    var body: some View {
        let s = c.state
        let roll = c.firstRoll
        let seats = PlayerSwatches.colors(players: 2)
        // By seat; a half without its picture keeps colour model C.
        let urls = (0..<2).map { legendArt ? c.legendArtURL($0) : nil }
        let art = urls.map { $0.flatMap { pictures[$0] } }
        // What the board draws in a seat's colour; the fields take the colour itself, deep.
        let colors = seats.map(\.lifted)
        let center = area / 2
        let line = lineTarget(s, roll, center: center)
        let leader: Int = {
            if let roll { return roll.winner }
            if s.players[Seat.you].score > s.players[Seat.opponent].score { return Seat.you }
            if s.players[Seat.opponent].score > s.players[Seat.you].score { return Seat.opponent }
            return -1
        }()
        ZStack(alignment: .top) {
            TerritoryFields(
                line: line + insets.top, middle: center + insets.top,
                seats: seats, pictures: art,
                lineColor: leader < 0 ? .white.opacity(0.7) : colors[leader]
            )
            .ignoresSafeArea()
            VStack(spacing: 0) {
                // Turned, the far half's bottom edge is the screen's top.
                Half(c: c, slot: Seat.opponent, colors: colors, art: art[Seat.opponent] != nil, extend: insets.top, cut: max(0, center - line))
                    .rotationEffect(.degrees(180))
                Half(c: c, slot: Seat.you, colors: colors, art: art[Seat.you] != nil, extend: insets.bottom, cut: max(0, line - center))
            }
            .frame(height: area)
            Seam(c: c, match: match, checking: checking, onCheck: onCheck, onOpenEvent: onOpenEvent, onReport: onReport)
                .padding(.horizontal, 10)
                .offset(y: center - 27)
        }
        .task(id: urls) { await load(urls.compactMap { $0 }) }
    }

    /// The pictures for `urls`, decoded before they show so the first reveal runs smooth; others are let go.
    private func load(_ urls: [URL]) async {
        pictures = pictures.filter { urls.contains($0.key) }
        for url in urls where pictures[url] == nil {
            guard let image = await ImageCache.shared.image(for: url) else { continue }
            let ready = await image.byPreparingForDisplay() ?? image
            // A pick in the meantime started a new load for other legends.
            if Task.isCancelled { return }
            withAnimation(.easeInOut(duration: 0.6)) { pictures[url] = ready }
        }
    }

    /// Where the line sits: toward the trailing player by 26pt per point, swept to the loser on a win.
    private func lineTarget(_ s: ScoreState, _ roll: FirstRoll?, center: CGFloat) -> CGFloat {
        if let roll {
            if roll.winner == Seat.you { return 210 }
            if roll.winner == Seat.opponent { return area - 210 }
            return center
        }
        if s.gameOver { return s.winner == Seat.you ? 64 : area - 64 }
        let leaning = center + 26 * CGFloat(s.players[Seat.opponent].score - s.players[Seat.you].score)
        return min(max(leaning, 130), max(130, area - 130))
    }
}

/// The two fields and the glowing boundary; each field is one screen tall and only moves. A half with its
/// legend's picture (Legend art) shows it under its colour at 22 %, cut at the line; the line's glow hides the cut.
private struct TerritoryFields: View {
    /// From the top of the screen.
    let line: CGFloat
    let middle: CGFloat
    let seats: [Color]
    let pictures: [UIImage?]
    let lineColor: Color

    var body: some View {
        GeometryReader { geo in
            let height = geo.size.height
            ZStack(alignment: .top) {
                LegendPicture(image: pictures[Seat.opponent], turned: true, middle: middle, line: line, screen: geo.size)
                LegendPicture(image: pictures[Seat.you], turned: false, middle: middle, line: line, screen: geo.size)
                Rectangle().fill(field(Seat.opponent)).frame(height: height).offset(y: line - height)
                Rectangle().fill(field(Seat.you)).frame(height: height).offset(y: line)
                Rectangle().fill(lineColor).frame(height: 10).blur(radius: 12).offset(y: line - 5)
                Rectangle().fill(lineColor).frame(height: 2).offset(y: line - 1)
            }
            .frame(width: geo.size.width, height: height, alignment: .top)
        }
        .allowsHitTesting(false)
        .animation(.rift(1.1), value: line)
        .animation(.easeInOut(duration: 0.6), value: lineColor)
    }

    private func field(_ slot: Int) -> Color { pictures[slot] == nil ? seats[slot].deep() : seats[slot].opacity(0.22) }
}

private struct Half: View {
    @ObservedObject var c: ScoreController
    let slot: Int
    let colors: [Color]
    /// Its legend's picture is behind it: a shade behind the number and the mock's pills for art.
    var art = false
    /// How far its field runs on past its outer edge, so the shade does too.
    var extend: CGFloat = 0
    /// How far the other field reaches into this half from the middle: the shade stops at the line there.
    var cut: CGFloat = 0
    /// A tap on the score asks the action pills to light up.
    @State private var cue = 0
    @State private var confirm: GameConfirm?

    var body: some View {
        let s = c.state
        let roll = c.firstRoll
        let accent = colors[slot]
        let dim = roll.map { $0.winner >= 0 && $0.winner != slot } ?? (s.gameOver && s.winner != slot)
        ZStack(alignment: .top) {
            // Stacked, not in a column: while they swap, the score and the roll share the half.
            ZStack {
                if let roll {
                    DuelSide(c: c, roll: roll, slot: slot, accent: accent)
                        .transition(.halfSwap)
                } else {
                    VStack(spacing: 0) {
                        TopLine(
                            legend: c.legend(slot), accent: accent, starter: s.starter == slot, xp: s.players[slot].xp,
                            onXp: { c.xp(slot, $0) }, shown: !s.gameOver, onName: { c.openSetup(slot) }
                        )
                        GeometryReader { box in
                            let n = s.players[slot].score
                            ScoreNumber(
                                value: n, accent: accent, won: s.winner == slot,
                                label: "\(haves(c.shortName(slot))) \(n) \(n == 1 ? "point" : "points")",
                                size: max(40, min(188, box.size.height / 1.1, box.size.width / 1.38))
                            )
                            .frame(width: box.size.width, height: box.size.height)
                            .shadow(color: .black.opacity(art ? 0.6 : 0), radius: 17, y: 6)
                            .contentShape(Rectangle())
                            .onTapGesture { if !s.gameOver { cue += 1 } }
                        }
                        // Only the phone's owner ends or resets the game (Okay, 2026-11-10).
                        .overlay(alignment: .trailing) {
                            if slot == Seat.you && !s.gameOver {
                                GameActions(
                                    accent: accent, lit: s.players[slot].score >= ScoreState.target, art: art,
                                    onWon: { confirm = .won }, onLost: { confirm = .lost },
                                    onReset: { if s.players.contains(where: { $0.score > 0 || $0.xp > 0 }) { confirm = .reset } }
                                )
                            }
                        }
                        bottomRow(s, accent: accent)
                    }
                    .transition(.halfSwap)
                }
            }
            .animation(.rift(0.7), value: roll != nil)
            .padding(.horizontal, 20)
            .padding(.top, 34)
            .padding(.bottom, 18)
            .opacity(dim ? 0.32 : 1)
            .animation(.rift(0.9), value: dim)

            if roll == nil && s.winner == slot {
                ResultText(title: "WIN", sub: "\(s.players[slot].score)–\(s.players[1 - slot].score)", accent: accent).padding(.top, 80)
            }
            // The phone's owner sits here, so Next game is theirs whoever won; outside the loser's dimming.
            if roll == nil && s.gameOver && slot == Seat.you {
                NextGameButton(text: "Next game", accent: accent) { c.nextGame() }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 18)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
            Group {
                if roll == nil, let confirm, !s.gameOver {
                    question(confirm, s)
                } else if roll == nil && slot == Seat.you && c.startChooser >= 0 && !s.gameOver {
                    HalfQuestion.startChoice(
                        loser: c.startChooser == Seat.you ? nil : c.shortName(Seat.opponent), accent: accent,
                        onLoserFirst: { withAnimation(.rift(0.45)) { c.pickStart(first: true) } },
                        onLoserSecond: { withAnimation(.rift(0.45)) { c.pickStart(first: false) } }
                    )
                }
            }
            .padding(12)
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if art {
                LegendShade(extend: extend)
                    .padding(.bottom, -extend)
                    .mask(alignment: .top) { Rectangle().padding(.top, cut) }
                    .animation(.rift(1.1), value: cut)
            }
        }
    }

    @ViewBuilder private func bottomRow(_ s: ScoreState, accent: Color) -> some View {
        if !s.gameOver {
            ActionRow(
                accent: accent, art: art, cue: cue,
                onConquer: { c.score(slot, .conquer) }, onHold: { c.score(slot, .hold) },
                onEffect: { c.score(slot, .effect) }, onFix: { c.fix(slot) }
            )
        } else {
            Color.clear.frame(height: 54)
        }
    }

    private func question(_ kind: GameConfirm, _ s: ScoreState) -> HalfQuestion {
        let mine = s.players[Seat.you].score
        let theirs = s.players[Seat.opponent].score
        let accent = colors[Seat.you]
        let close = { withAnimation(.rift(0.45)) { confirm = nil } }
        switch kind {
        case .won:
            return .won(score: "\(mine)–\(theirs)", accent: accent, onYes: { close(); c.end(winner: Seat.you) }, onNo: close)
        case .lost:
            return .lost(
                winner: c.shortName(Seat.opponent), score: "\(theirs)–\(mine)", accent: accent,
                onYes: { close(); c.end(winner: Seat.opponent) }, onNo: close
            )
        case .reset:
            return .reset(onYes: { close(); c.restart() }, onNo: close)
        }
    }
}

private struct DuelSide: View {
    @ObservedObject var c: ScoreController
    let roll: FirstRoll
    let slot: Int
    let accent: Color
    var dieSize: CGFloat = 190

    var body: some View {
        let die = roll.dice[slot]
        let won = roll.winner == slot
        let lost = roll.winner >= 0 && !won
        let pair = roll.dice.count == 2
        let others = pair ? c.shortName(1 - slot) : "the others"
        let hint: String? = {
            if won || roll.tie || (lost && !pair) { return nil }
            if die.rolling { return "Rolling" }
            if die.value == nil { return pair ? "Tap your half to roll" : "Tap your side to roll" }
            if roll.winner < 0 { return "Waiting for \(others)" }
            return lost ? "\(others) rolled higher" : nil
        }()
        let head: String? = roll.tie ? "Tie · roll again" : won ? "Higher roll" : nil
        let short = c.shortName(slot)
        DuelHalf(
            name: slot == Seat.you && pair && short != "You" ? "\(short) · you" : short,
            kind: roll.kind, die: die, accent: accent, hint: hint, head: head,
            headInk: roll.tie ? .white : accent, choosing: won && pair, highlight: won, dieSize: dieSize,
            onRoll: { c.roll(slot) }, onFirst: { c.choose(.first) }, onSecond: { c.choose(.second) }
        )
    }
}

// MARK: - Four players

/// Four players (no mock): a 2×2 table, the far side turned around, every corner in its own colour, the
/// leading seat's a little lighter.
private struct FourBoard: View {
    @ObservedObject var c: ScoreController
    let area: CGFloat
    /// The colours run under the status bar and the tab bar like the duel's fields.
    let insets: EdgeInsets
    /// Per seat: a tap on its score asks its action pills to light up.
    @State private var cues = [0, 0, 0, 0]

    var body: some View {
        let s = c.state
        let roll = c.firstRoll
        let seats = PlayerSwatches.colors(players: 4)
        let colors = seats.map(\.lifted)
        let top = s.players.map(\.score).max() ?? 0
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                ForEach(0..<2, id: \.self) { row in
                    // The far row is turned as a whole, so its seats keep their places for the players across.
                    HStack(spacing: 0) {
                        ForEach(row == 0 ? [1, 0] : [2, 3], id: \.self) { slot in
                            // Back to two players, SwiftUI updates these rows once more with the duel's state
                            // before it takes the table away: seats that state lacks draw nothing (it crashed).
                            if s.players.indices.contains(slot) {
                                seat(
                                    slot, s: s, roll: roll, accent: colors[slot],
                                    field: seats[slot].deep(top > 0 && s.players[slot].score == top ? 1.125 : 1),
                                    // Turned with its row, the far row's bottom edge is the screen's top.
                                    extend: row == 0 ? insets.top : insets.bottom
                                )
                            }
                        }
                    }
                    .rotationEffect(.degrees(row == 0 ? 180 : 0))
                }
            }
            .frame(height: area)
            Rectangle().fill(.white.opacity(0.08)).frame(width: 1, height: area)
            Seam(c: c).offset(y: area / 2 - 27)
            if let roll, roll.winner >= 0 {
                let starter = roll.starter()
                DuelBanner(
                    title: "\(c.shortName(starter)) starts",
                    text: "\(c.shortName(starter)) rolled \(roll.dice[starter].value ?? 0) on the \(roll.kind.label), the highest roll at the table.",
                    accent: colors[starter], onAgain: { c.rollAgain() }, onStart: { c.startGame() }
                )
                .padding(.horizontal, 16)
                .offset(y: area / 2 - 80)
            }
        }
    }

    private func seat(_ slot: Int, s: ScoreState, roll: FirstRoll?, accent: Color, field: Color, extend: CGFloat) -> some View {
        let lost = roll.map { $0.winner >= 0 && $0.winner != slot } ?? false
        return ZStack {
            if let roll {
                DuelSide(c: c, roll: roll, slot: slot, accent: accent, dieSize: 110)
                    .transition(.halfSwap)
            } else {
                VStack(spacing: 0) {
                    TopLine(legend: c.legend(slot), accent: accent, starter: s.starter == slot, xp: s.players[slot].xp, onXp: { c.xp(slot, $0) })
                    GeometryReader { box in
                        let n = s.players[slot].score
                        ScoreNumber(
                            value: n, accent: accent, won: false,
                            label: "\(haves(c.legend(slot))) \(n) \(n == 1 ? "point" : "points")",
                            size: max(32, min(112, box.size.height / 1.1, box.size.width / 1.38))
                        )
                        .frame(width: box.size.width, height: box.size.height)
                        .contentShape(Rectangle())
                        .onTapGesture { cues[slot] += 1 }
                    }
                    ActionGrid(
                        accent: accent, cue: cues[slot],
                        onConquer: { c.score(slot, .conquer) }, onHold: { c.score(slot, .hold) },
                        onEffect: { c.score(slot, .effect) }, onFix: { c.fix(slot) }
                    )
                }
                .transition(.halfSwap)
            }
        }
        .animation(.rift(0.7), value: roll != nil)
        .padding(.horizontal, 12)
        .padding(.top, 22)
        .padding(.bottom, 14)
        .opacity(lost ? 0.32 : 1)
        .animation(.rift(0.9), value: lost)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(field.padding(.bottom, -extend))
        .animation(.easeInOut(duration: 0.6), value: field)
    }
}
