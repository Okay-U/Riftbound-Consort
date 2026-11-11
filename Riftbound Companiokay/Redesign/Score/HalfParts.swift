//
//  HalfParts.swift
//  Riftbound Companiokay
//
//  The pieces of a scoreboard half (Android `HalfParts.kt`): the top line with name, GOES FIRST and XP;
//  the four action pills; the win text; the questions that wait on a half.
//

import SwiftUI

struct TopLine: View {
    let legend: String
    let accent: Color
    let starter: Bool
    let xp: Int
    let onXp: (Int) -> Void
    var shown = true
    var onName: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                name
                if starter {
                    Text("GOES FIRST")
                        .caps(9.5, tracking: 0.1, weight: .bold)
                        .foregroundStyle(accent.ink)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(accent, in: RoundedRectangle(cornerRadius: 10))
                }
            }
            .layoutPriority(-1)
            Spacer(minLength: 0)
            XpPill(xp: xp, accent: accent, enabled: shown, onXp: onXp)
        }
        // Fades out once the game is decided, like the mock's `.ended .topline`.
        .opacity(shown ? 1 : 0)
        .animation(.easeInOut(duration: 0.5), value: shown)
    }

    @ViewBuilder private var name: some View {
        let text = Text(legend.uppercased())
            .caps(11)
            .foregroundStyle(.white.opacity(0.78))
            .lineLimit(1)
        if let onName {
            // The name opens the game setup (deck, opponent), like the classic deck pill.
            Button(action: onName) { text.padding(.vertical, 6) }
                .buttonStyle(PressScale(scale: 0.96))
                .accessibilityLabel("Change \(legend)")
        } else {
            text
        }
    }
}

/// XP as one outlined pill: spend, the count, gain (Okay, 2026-11-10: round buttons beside a stacked count sat off
/// its middle). The count is in the display face, gold and glowing once there is any.
private struct XpPill: View {
    let xp: Int
    let accent: Color
    let enabled: Bool
    let onXp: (Int) -> Void
    static let height: CGFloat = 38
    private static let gold = Color(hex: "FFD15C")
    /// A tap on either end swells the whole pill, like the action pills (Okay, 2026-11-10).
    @State private var taps = 0

    var body: some View {
        let on = xp > 0
        HStack(spacing: 0) {
            XpStep(text: "−", label: "Spend one XP", edge: .leading, enabled: enabled, accent: accent) { taps += 1; onXp(-1) }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(xp)")
                    .font(RiftFont.display(30))
                    .monospacedDigit()
                    .foregroundStyle(on ? Self.gold : .white)
                    .shadow(color: Self.gold.opacity(on ? 0.75 : 0), radius: 5)
                    .shadow(color: Self.gold.opacity(on ? 0.4 : 0), radius: 12)
                Text("XP")
                    .caps(11, tracking: 0.16, weight: .bold)
                    .foregroundStyle(on ? Self.gold.opacity(0.9) : .white.opacity(0.7))
            }
            .padding(.horizontal, 8)
            .frame(minWidth: 50)
            .overlay(alignment: .leading) { divider }
            .overlay(alignment: .trailing) { divider }
            .animation(.easeInOut(duration: 0.3), value: on)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(xp) XP")
            XpStep(text: "+", label: "Gain one XP", edge: .trailing, enabled: enabled, accent: accent) { taps += 1; onXp(1) }
        }
        .frame(height: Self.height)
        .background(Color.black.opacity(0.35), in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.24), lineWidth: 1))
        .tapSwell(taps)
    }

    private var divider: some View { Rectangle().fill(.white.opacity(0.14)).frame(width: 1, height: 16) }
}

/// One end of the XP pill: it lights in the half's colour while pressed and keeps its size, so the light fills its
/// end; the pill swells, not the end.
private struct XpStep: View {
    let text: String
    let label: String
    let edge: HorizontalEdge
    let enabled: Bool
    let accent: Color
    let action: () -> Void

    var body: some View {
        // Round on the pill's outer side only.
        let r = XpPill.height / 2
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: edge == .leading ? r : 0, bottomLeadingRadius: edge == .leading ? r : 0,
            bottomTrailingRadius: edge == .trailing ? r : 0, topTrailingRadius: edge == .trailing ? r : 0
        )
        LitButton(accessibility: label, enabled: enabled, pressedScale: 1, swells: false, action: action) { lit in
            Text(text)
                .font(RiftFont.text(18, .semibold))
                .foregroundStyle(Color.white.mix(with: accent.ink, by: lit))
                .frame(width: 34, height: XpPill.height)
                .background(accent.opacity(0.9 * lit), in: shape)
                .contentShape(shape)
        }
    }
}

struct ActionRow: View {
    let accent: Color
    /// Its half shows Legend art: the mock's pills for art.
    var art = false
    /// Bumped by a tap on the score: a ring runs out from all +1 pills at once (Okay, 2026-10-27).
    var cue = 0
    let onConquer: () -> Void
    let onHold: () -> Void
    let onEffect: () -> Void
    let onFix: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            ActionButton(title: "Conquer", delta: "+1", label: "Conquer, plus one point", filled: true, accent: accent, art: art, cue: cue, cued: true, action: onConquer)
            ActionButton(title: "Hold", delta: "+1", label: "Hold, plus one point", filled: false, accent: accent, art: art, cue: cue, cued: true, action: onHold)
            ActionButton(title: "Effect", delta: "+1", label: "Card effect, plus one point", filled: false, accent: accent, art: art, cue: cue, cued: true, action: onEffect)
            ActionButton(title: "Fix", delta: "−1", label: "Correct, minus one point", filled: false, accent: accent, art: art, action: onFix)
        }
    }
}

/// Four players: the same four actions as a 2×2 grid, so the labels fit a quarter of the table.
struct ActionGrid: View {
    let accent: Color
    var cue = 0
    let onConquer: () -> Void
    let onHold: () -> Void
    let onEffect: () -> Void
    let onFix: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                ActionButton(title: "Conquer", delta: "+1", label: "Conquer, plus one point", filled: true, accent: accent, height: 40, cue: cue, cued: true, action: onConquer)
                ActionButton(title: "Hold", delta: "+1", label: "Hold, plus one point", filled: false, accent: accent, height: 40, cue: cue, cued: true, action: onHold)
            }
            HStack(spacing: 6) {
                ActionButton(title: "Effect", delta: "+1", label: "Card effect, plus one point", filled: false, accent: accent, height: 40, cue: cue, cued: true, action: onEffect)
                ActionButton(title: "Fix", delta: "−1", label: "Correct, minus one point", filled: false, accent: accent, height: 40, action: onFix)
            }
        }
    }
}

/// Colour model C: Conquer is white with ink in the half's colour, the others dark with a light rim; over Legend
/// art the mock's pills: Conquer filled in the half's colour and glowing, the others black 50 %. A tapped pill
/// lights up in the half's colour for a moment. Liquid Glass on iOS 26 (Okay, 2026-10-22), the mock's
/// capsules before; plain glass, not interactive: its own touch answer lit the neighbours and answered taps on
/// the questions above (Okay, 2026-11-10). A tap on the score sends a ring of that colour out from the +1 pills at once and they give
/// a little (`cue`; Okay's pick, mock "C · Ripple", 2026-10-27): points go here, not on the number.
private struct ActionButton: View {
    let title: String
    let delta: String
    let label: String
    let filled: Bool
    let accent: Color
    var art = false
    var height: CGFloat = 54
    var cue = 0
    /// Answers the cue; Fix stays out of it.
    var cued = false
    let action: () -> Void

    var body: some View {
        button
            // Once per cue, 0.85 s: the ring runs out 20 % wider and 60 % taller and fades, the pill dips and springs.
            .keyframeAnimator(initialValue: Ripple(), trigger: cued ? cue : 0) { content, r in
                content
                    .scaleEffect(r.press)
                    .background {
                        Capsule()
                            .stroke(accent, lineWidth: 2.5)
                            .shadow(color: accent, radius: 9)
                            .scaleEffect(x: 1 + 0.2 * r.ring, y: 1 + 0.6 * r.ring)
                            .opacity(r.ring > 0 ? 1 - r.ring : 0)
                    }
            } keyframes: { _ in
                let give = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.2, y: 0.7), endControlPoint: UnitPoint(x: 0.2, y: 1))
                KeyframeTrack(\.ring) { LinearKeyframe(1, duration: 0.85, timingCurve: give) }
                KeyframeTrack(\.press) {
                    LinearKeyframe(0.965, duration: 0.136, timingCurve: give)
                    LinearKeyframe(1.03, duration: 0.272, timingCurve: give)
                    LinearKeyframe(1, duration: 0.442, timingCurve: give)
                }
            }
    }

    @ViewBuilder private var button: some View {
        let ink = art ? accent.ink : accent.deep(0.75)
        if #available(iOS 26, *) {
            LitButton(accessibility: label, pressedScale: 1, action: action) { pressed in
                face(color: filled ? ink : .white)
                    .glassEffect(.regular.tint(fill(pressed)), in: Capsule())
                    .shadow(color: accent.opacity(glow(pressed)), radius: 13 + 6 * pressed)
            }
        } else {
            LitButton(accessibility: label, action: action) { pressed in
                face(color: filled ? ink : Color.white.mix(with: accent.ink, by: pressed))
                    .background {
                        Capsule()
                            .fill(fill(pressed))
                            .shadow(color: accent.opacity(glow(pressed)), radius: 13 + 6 * pressed)
                    }
                    .overlay {
                        if !filled { Capsule().stroke(Color.white.opacity(art ? 0.2 : 0.28).mix(with: accent, by: pressed), lineWidth: 1) }
                    }
            }
        }
    }

    private func fill(_ lit: CGFloat) -> Color {
        if filled { return art ? accent.mix(with: .white, by: 0.3 * lit) : Color.white.mix(with: accent, by: 0.3 * lit) }
        return Color.black.opacity(art ? 0.5 : 0.24).mix(with: accent, by: 0.9 * lit)
    }

    /// Art's Conquer glows at rest like the mock; any pill glows while pressed.
    private func glow(_ pressed: CGFloat) -> Double { art && filled ? 0.45 + 0.35 * pressed : 0.5 * pressed }

    private func face(color: Color) -> some View {
        VStack(spacing: 0) {
            Text(title).font(RiftFont.text(13, .semibold))
            Text(delta).font(RiftFont.text(10, .medium)).opacity(filled ? 0.62 : 0.66)
        }
        .foregroundStyle(color)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .contentShape(Capsule())
    }
}

/// The cue's two values: the ring's way out (0 to 1) and the pill's scale.
private struct Ripple {
    var ring: CGFloat = 0
    var press: CGFloat = 1
}

/// "WIN · 8–3" over the winner's half, softly in after the line has swept.
struct ResultText: View {
    let title: String
    let sub: String
    let accent: Color

    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(RiftFont.display(52)).tracking(52 * 0.16).foregroundStyle(accent)
            Text(sub).font(RiftFont.text(13)).foregroundStyle(.white.opacity(0.82))
        }
        .softIn(delay: 0.25, duration: 1.3)
    }
}

/// Your half's game actions beside the score, plain words that each ask first: Won and Lost end the game,
/// Reset zeroes it (Okay, 2026-11-10: no stop at 8, 2v2 plays to 11). Each word's target is a row as wide as the
/// widest word and 48pt tall where three fit, running on to the screen's edge; a tap between the words does
/// nothing (Okay, 2026-11-11: Won was easy to miss and to hit by mistake).
struct GameActions: View {
    /// From 8 WON shows in Riftcount's green, whatever the seat's colour (Okay, 2026-11-10).
    let lit: Bool
    /// Over Legend art the words get a dark shade to stay readable.
    let art: Bool
    /// The height beside the number that the rows share.
    let room: CGFloat
    let onWon: () -> Void
    let onLost: () -> Void
    let onReset: () -> Void

    private static let gap: CGFloat = 10
    /// `Half`'s side margin: the targets run on through it.
    private static let margin: CGFloat = 20

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            item("WON", label: "I won", color: lit ? RiftColor.you : .white.opacity(0.85), weight: lit ? .bold : .semibold, action: onWon)
            rule
            item("LOST", label: "I lost", color: .white.opacity(0.85), weight: .semibold, action: onLost)
            rule
            item("RESET", label: "Reset score", color: RiftColor.danger, weight: .semibold, action: onReset)
        }
        .fixedSize(horizontal: true, vertical: false)
        // The gaps take their taps, so these reach neither a word nor the number.
        .background { Color.clear.contentShape(Rectangle()).onTapGesture {} }
        .padding(.trailing, -Self.margin)
        .shadow(color: .black.opacity(art ? 0.85 : 0), radius: 4, y: 1)
        .animation(.easeInOut(duration: 0.3), value: lit)
    }

    private var row: CGFloat { max(32, min(48, (room - 2 * Self.gap) / 3)) }

    private var rule: some View {
        Rectangle().fill(.white.opacity(0.3)).frame(width: 26, height: 1)
            .frame(height: Self.gap)
            .padding(.trailing, Self.margin)
    }

    private func item(_ title: String, label: String, color: Color, weight: Font.Weight, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .caps(13, tracking: 0.14, weight: weight)
                .foregroundStyle(color)
                .padding(.leading, 12)
                .padding(.trailing, Self.margin)
                .frame(height: row)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScale(scale: 0.96))
        .accessibilityLabel(label)
    }
}

/// A question that waits on a half: your Won, Lost or Reset, or who starts after a lost game.
struct HalfQuestion: View {
    let title: String
    let text: String
    let yes: String
    let no: String
    let accent: Color
    let onYes: () -> Void
    let onNo: () -> Void
    /// Yes answers only after a moment, so a tap meant for the action pills under the sheet cannot answer it
    /// (Okay, 2026-11-11).
    @State private var shown = Date.now
    private static let settle: TimeInterval = 0.4

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(RiftFont.text(16, .bold)).foregroundStyle(.white)
            Text(text)
                .font(RiftFont.text(13))
                .lineSpacing(4)
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            // No over Conquer's side, Yes on the right like a system alert.
            HStack(spacing: 8) {
                Pill(text: no, fullWidth: true, action: onNo)
                Pill(text: yes, fullWidth: true, fill: accent, ink: accent.ink) {
                    if Date.now.timeIntervalSince(shown) >= Self.settle { onYes() }
                }
            }
            .padding(.top, 14)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: "0E0E0E").opacity(0.96), in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(.white.opacity(0.14), lineWidth: 1))
        .rise()
        // Answered, it sinks away the way it rose (with the closing change animated).
        .transition(.asymmetric(insertion: .identity, removal: .opacity.combined(with: .offset(y: 24))))
    }

    /// Won, Lost and Reset ask first: a slip must not end or wipe the game.
    static func won(score: String, accent: Color, onYes: @escaping () -> Void, onNo: @escaping () -> Void) -> HalfQuestion {
        HalfQuestion(title: "You won?", text: "You win \(score).", yes: "I won", no: "Cancel", accent: accent, onYes: onYes, onNo: onNo)
    }

    static func lost(winner: String, score: String, accent: Color, onYes: @escaping () -> Void, onNo: @escaping () -> Void) -> HalfQuestion {
        HalfQuestion(title: "You lost?", text: "\(winner) wins \(score).", yes: "I lost", no: "Cancel", accent: accent, onYes: onYes, onNo: onNo)
    }

    static func reset(onYes: @escaping () -> Void, onNo: @escaping () -> Void) -> HalfQuestion {
        HalfQuestion(
            title: "Reset score?", text: "Both scores and XP go back to 0, and Undo brings them back.",
            yes: "Reset", no: "Cancel", accent: RiftColor.danger, onYes: onYes, onNo: onNo
        )
    }

    /// After a lost game Riftbound lets the loser pick who starts the next one. Asked in your half either way,
    /// the phone's owner taps it (Okay, 2026-11-10); `loser` is the opponent's name when they lost.
    static func startChoice(
        loser: String?, accent: Color, onLoserFirst: @escaping () -> Void, onLoserSecond: @escaping () -> Void
    ) -> HalfQuestion {
        guard let loser else {
            return HalfQuestion(
                title: "Go first or second?", text: "You lost the last game, so you choose who starts this one.",
                yes: "I go first", no: "I go second", accent: accent, onYes: onLoserFirst, onNo: onLoserSecond
            )
        }
        return HalfQuestion(
            title: "Who goes first?", text: "\(loser) lost the last game and chooses who starts this one.",
            yes: "I go first", no: "\(loser) goes first", accent: accent, onYes: onLoserSecond, onNo: onLoserFirst
        )
    }
}

struct NextGameButton: View {
    let text: String
    let accent: Color
    let action: () -> Void

    var body: some View {
        Pill(text: text, height: 54, fullWidth: true, fill: accent, ink: accent.ink, font: RiftFont.text(15, .bold), action: action)
            .softIn(delay: 0.6, duration: 1.0)
    }
}
