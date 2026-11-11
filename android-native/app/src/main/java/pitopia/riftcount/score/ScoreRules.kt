package pitopia.riftcount.score

import kotlinx.serialization.Serializable
import pitopia.riftcount.data.ScoreEvent

/** A duel's victory score: from here the number glows. The game still ends by hand. */
const val TARGET = 8
/** How long after a game its loser is asked who starts the next one; later the question is stale. */
const val START_CHOICE_MS = 10 * 60_000L
private const val UNDO_DEPTH = 50
private const val XP_MAX = 99

/** 2 players: slot 0 is the opponent (top, rotated), slot 1 is you. 4 players: slots 0-1 top, 2-3 bottom. */
const val YOU = 1
const val OPPONENT = 0

enum class PointKind(val eventType: String) { Conquer("conquer"), Hold("hold"), Effect("manual") }

@Serializable
data class Player(val score: Int = 0, val xp: Int = 0)

@Serializable
data class Snapshot(val scores: List<Int>, val xps: List<Int>, val events: List<ScoreEvent>)

/**
 * The scoreboard, immutable: every action returns a new state. Rules follow the iOS app (undo of
 * 50 steps including XP, a score never below 0, unchanged scores are not recorded). Scores count on past 8
 * (2v2 plays to 11) and a game ends by hand, Won or Lost (Okay, 2026-11-10). Every game stands alone, also at
 * a PlayRiftbound event: the seam's Report sends the match (Okay, 2026-10-26).
 */
@Serializable
data class ScoreState(
    val players: List<Player> = List(2) { Player() },
    val events: List<ScoreEvent> = emptyList(),
    val history: List<Snapshot> = emptyList(),
    val winner: Int = -1,
    val starter: Int = -1,
    val clock: MatchClock = MatchClock(),
    val lastGameEndSeconds: Int = 0,
    /** The last game's loser, who picks who starts this one (Riftbound's rule); -1 once picked or played. */
    val chooser: Int = -1,
    /** When [chooser] was asked (wall clock); a state saved without it never asks again. */
    val chooserSinceMs: Long = 0,
) {
    val isDuel get() = players.size == 2
    val gameOver get() = winner >= 0
    /** A result too, until the next game: Won is easy to hit by mistake (Okay, 2026-11-11). */
    val canUndo get() = gameOver || history.isNotEmpty()

    /**
     * Who is asked who starts, or -1: only within [START_CHOICE_MS] of the last game, so coming back to the
     * board hours later does not find the question still open (Okay, 2026-10-22).
     */
    fun startChooser(nowMs: Long): Int = if (chooser >= 0 && nowMs - chooserSinceMs < START_CHOICE_MS) chooser else -1

    /** Conquer, Hold or a card effect for [slot]: a point, also the last one (the players agreed on it). */
    fun score(slot: Int, kind: PointKind, nowMs: Long): ScoreState = commit(slot, 1, kind.eventType, nowMs)

    /** "Fix": take a point back by hand. */
    fun fix(slot: Int, nowMs: Long): ScoreState = commit(slot, -1, "manual", nowMs)

    /**
     * Won or lost (your half's Won and Lost): the only way a game ends. The scores stay as they are, and so does an
     * open start question (the board hides it while the game is over), so undo brings the game back as it was.
     */
    fun end(winner: Int): ScoreState =
        if (!isDuel || gameOver || winner !in players.indices) this else copy(winner = winner)

    private fun commit(slot: Int, delta: Int, type: String, nowMs: Long): ScoreState {
        if (gameOver && delta > 0) return this
        val old = players[slot].score
        val new = maxOf(0, old + delta)
        if (new == old) return this
        // A game is timed from its own first point: the board (and its clock) is saved, so a game played a day
        // after the last one would count the wait.
        val fresh = events.isEmpty()
        val clockNow = when {
            fresh -> MatchClock(runningSinceMs = nowMs)
            clock.isRunning || clock.elapsedSeconds(nowMs) > 0 -> clock
            else -> clock.start(nowMs)
        }
        val event = ScoreEvent(elapsedSeconds = clockNow.elapsedSeconds(nowMs), slot = slot, type = type, delta = new - old)
        return copy(
            players = players.mapIndexed { i, p -> if (i == slot) p.copy(score = new) else p },
            events = events + event,
            history = pushed(),
            chooser = -1,
            clock = clockNow,
            lastGameEndSeconds = if (fresh) 0 else lastGameEndSeconds,
        )
    }

    fun xp(slot: Int, delta: Int): ScoreState {
        val new = (players[slot].xp + delta).coerceIn(0, XP_MAX)
        return copy(players = players.mapIndexed { i, p -> if (i == slot) p.copy(xp = new) else p }, history = pushed())
    }

    fun undo(): ScoreState {
        // A result first: the game comes back as it was.
        if (gameOver) return copy(winner = -1)
        if (!canUndo) return this
        val last = history.last()
        if (last.scores.size != players.size) return copy(history = emptyList())
        return copy(
            players = players.mapIndexed { i, p -> p.copy(score = last.scores[i], xp = last.xps[i]) },
            events = last.events,
            history = history.dropLast(1),
        )
    }

    /** Scores and XP back to 0 in the same game; undoable like the iOS reset. The match clock keeps running. */
    fun restart(): ScoreState {
        if (gameOver) return this
        return copy(players = players.map { Player() }, events = emptyList(), history = pushed())
    }

    /** After a won game: the next one; the clock runs on (iOS). */
    fun nextGame(nowMs: Long): ScoreState {
        if (!gameOver) return this
        return copy(
            players = players.map { Player() }, events = emptyList(), history = emptyList(),
            winner = -1, starter = -1, chooser = if (isDuel) 1 - winner else -1, chooserSinceMs = nowMs,
            lastGameEndSeconds = clock.elapsedSeconds(nowMs),
        )
    }

    fun withPlayerCount(count: Int): ScoreState {
        val n = if (count == 4) 4 else 2
        if (n == players.size) return this
        return ScoreState(players = List(n) { players.getOrNull(it) ?: Player() }, clock = clock)
    }

    fun withStarter(slot: Int, nowMs: Long): ScoreState =
        copy(starter = slot, chooser = -1, clock = if (clock.isRunning) clock else clock.start(nowMs))

    /** Seconds this game took: match clock minus the end of the previous game (iOS `lastGameEnd`). */
    fun gameSeconds(nowMs: Long): Int {
        val now = clock.elapsedSeconds(nowMs)
        return if (now >= lastGameEndSeconds) now - lastGameEndSeconds else now
    }

    private fun pushed(): List<Snapshot> =
        (history + Snapshot(players.map { it.score }, players.map { it.xp }, events)).takeLast(UNDO_DEPTH)
}

/** Stopwatch of the board that survives restarts: accumulated time plus the running stretch. */
@Serializable
data class MatchClock(val accumulatedMs: Long = 0, val runningSinceMs: Long? = null) {
    val isRunning get() = runningSinceMs != null
    fun elapsedMs(nowMs: Long): Long = accumulatedMs + (runningSinceMs?.let { (nowMs - it).coerceAtLeast(0) } ?: 0)
    fun elapsedSeconds(nowMs: Long): Int = (elapsedMs(nowMs) / 1000).toInt()
    fun start(nowMs: Long) = if (isRunning) this else copy(runningSinceMs = nowMs)
}

fun clockText(seconds: Int): String = "%02d:%02d".format(seconds / 60, seconds % 60)
