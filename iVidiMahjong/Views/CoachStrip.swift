import SwiftUI

/// One line of coaching: text, then the tiles it talks about.
struct CoachLine {
    var text: String
    var tiles: [String] = []
    var warning = false
}

/// The table coach: on your turn it suggests a discard and says why; while you wait it
/// shows how far you are, your winning tiles, furiten and hands with no yaku.
/// It only uses what that player could see, so it is safe with pass-and-play.
struct CoachStrip: View {
    @EnvironmentObject var loc: Localization
    @AppStorage("ividimahjong-coach") private var enabled = true
    @ObservedObject var match: LocalMatch
    let seatIndex: Int
    let isMyDiscardTurn: Bool

    var body: some View {
        let pt = loc.lang == .pt
        HStack(alignment: .top, spacing: 8) {
            Button(action: { enabled.toggle() }) {
                Image(systemName: enabled ? "graduationcap.fill" : "graduationcap")
                    .foregroundColor(enabled ? Theme.accent : Theme.textDim)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(pt ? (enabled ? "Esconder treinador" : "Mostrar treinador") : (enabled ? "Hide coach" : "Show coach"))
            if enabled {
                CoachLines(lines: isMyDiscardTurn ? turnAdvice : waitingAdvice)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            } else {
                Spacer()
            }
        }
        .padding(.horizontal, 12)
    }

    // MARK: - Your turn

    private var turnAdvice: [CoachLine] {
        let pt = loc.lang == .pt
        let engine = match.engine!
        let seat = engine.seats[seatIndex]
        if engine.canDeclareTsumo() {
            return [CoachLine(text: pt ? "A mão está completa: declara Tsumo." : "Your hand is complete: declare Tsumo.")]
        }
        if seat.riichi && !seat.justDeclaredRiichi {
            return [CoachLine(text: pt ? "Em Riichi só podes largar a ficha que compraste." : "In Riichi you can only discard the tile you drew.")]
        }
        let view = engine.view(for: seatIndex)
        guard let pick = recommendDiscard(view) else { return [] }

        if let fold = pick.fold {
            return [CoachLine(text: pt ? "Há Riichi e a tua mão ainda não está pronta. Joga pelo seguro:" : "There is a Riichi and your hand isn't ready. Play it safe:", tiles: [fold.tile]),
                    CoachLine(text: (pt ? "Porquê: " : "Why: ") + safetyReasonText(fold, loc.lang) + ".")]
        }

        var rest = view.hand
        rest.remove(at: rest.firstIndex(of: pick.tile)!)
        let distance = Shanten.of(rest, melds: view.melds.count)
        let count = pick.advice.live
        var lines = [CoachLine(text: pt ? "Larga" : "Drop", tiles: [pick.tile])]
        if distance == 0 {
            lines.append(CoachLine(text: pt ? "→ em tenpai, esperas (\(count) por ver):" : "→ tenpai, waiting on (\(count) unseen):", tiles: pick.advice.improving))
        } else {
            lines.append(CoachLine(text: "→ \(tenpaiDistance(distance, loc.lang)), " + (pt ? "\(count) fichas úteis:" : "\(count) useful tiles:"), tiles: pick.advice.improving))
        }
        if distance == 0 && count == 0 {
            lines.append(CoachLine(text: pt ? "Nenhuma dessas esperas pode ganhar." : "None of those waits can win.", warning: true))
        } else if pick.furiten {
            lines.append(CoachLine(text: pt ? "Ficas em furiten: só podes ganhar por Tsumo." : "This leaves you furiten: you can only win by Tsumo.", warning: true))
        } else if distance == 0 && !seat.riichi && engine.canDeclareRiichi(seatIndex) {
            lines.append(CoachLine(text: pt ? "Podes declarar Riichi antes de largar." : "You can declare Riichi before discarding."))
        }
        let open = view.melds.contains { !$0.concealed }
        if open && distance > 0 && yakuRoute(rest, view.melds, seatWind: view.seatWind, roundWind: view.roundWind) == nil {
            lines.append(CoachLine(text: pt ? "Mão aberta sem yaku à vista." : "Open hand with no yaku in sight.", warning: true))
        }
        let seen = view.hand + view.visible + view.melds.flatMap(\.tiles)
        if view.threats.contains(where: { danger(of: pick.tile, against: $0, seen: seen).level >= 5 }) {
            lines.append(CoachLine(text: pt ? "Há Riichi na mesa: é um descarte arriscado." : "There is a Riichi on the table: this discard is risky.", warning: true))
        }
        return lines
    }

    // MARK: - Waiting

    private var waitingAdvice: [CoachLine] {
        let pt = loc.lang == .pt
        let engine = match.engine!
        let seat = engine.seats[seatIndex]
        guard seat.hand.count % 3 == 1 else { return [] }
        let waits = winningTiles(seat.hand, seat.melds)
        guard !waits.isEmpty else {
            let distance = max(1, Shanten.of(seat.hand, melds: seat.melds.count))
            return [CoachLine(text: pt ? "Estás \(tenpaiDistance(distance, .pt))." : "You are \(tenpaiDistance(distance, .en)).")]
        }
        var lines = [CoachLine(text: pt ? "Tenpai! Esperas:" : "Tenpai! Waiting on:", tiles: waits)]
        let furiten = furitenTiles(waits: waits, discards: seat.discardHistory)
        if !furiten.isEmpty {
            lines.append(CoachLine(text: pt ? "Furiten: já descartaste" : "Furiten: you discarded", tiles: furiten, warning: true))
        } else if seat.furitenUntilNextDraw {
            lines.append(CoachLine(text: pt ? "Furiten temporário: deixaste passar uma ficha vencedora." : "Temporary furiten: you let a winning tile go.", warning: true))
        }
        let ronHasYaku = waits.contains { engine.evaluateWin(seat, checkWin(seat.hand + [$0], seat.melds), $0, .ron) != nil }
        if !ronHasYaku {
            let closed = seat.melds.allSatisfy(\.concealed)
            lines.append(CoachLine(text: closed
                ? (pt ? "Sem yaku para Ron: declara Riichi ou ganha por Tsumo." : "No yaku for Ron: declare Riichi or win by Tsumo.")
                : (pt ? "Sem yaku: esta mão aberta não pode ganhar." : "No yaku: this open hand cannot win."), warning: true))
        }
        return lines
    }
}

struct CoachLines: View {
    let lines: [CoachLine]
    private let shownTiles = 9

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                HStack(spacing: 4) {
                    Text(line.text).rounded(12, line.warning ? .bold : .medium)
                        .foregroundColor(line.warning ? Theme.danger : Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(line.tiles.prefix(shownTiles).enumerated()), id: \.offset) { _, t in MiniTileChip(typeId: t, width: 16) }
                    if line.tiles.count > shownTiles {
                        Text("+\(line.tiles.count - shownTiles)").rounded(12, .medium).foregroundColor(Theme.textDim)
                    }
                }
                // VoiceOver reads the advice and its tiles as one sentence.
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// What the coach says when a discard can be claimed.
func callAdviceLine(_ engine: RiichiEngine, seat: Int, options: ReactionOptions, loc: Localization) -> CoachLine {
    let pt = loc.lang == .pt
    guard !options.ron else { return CoachLine(text: pt ? "Esta ficha completa a tua mão: declara Ron." : "This tile completes your hand: declare Ron.") }
    let view = engine.view(for: seat)
    let advice = adviseCall(view, tile: engine.lastDiscard?.tile ?? "", options: options)

    if advice.recommended, let route = advice.route {
        if !view.threats.isEmpty && advice.after > 0 {
            return CoachLine(text: pt ? "Passa: há Riichi na mesa e convém guardar fichas seguras." : "Pass: there is a Riichi on the table, so keep your safe tiles.")
        }
        let name: String
        if case .chi(let a, let b) = advice.response {
            name = "Chi (\([a, b].compactMap(rankOf).map(String.init).joined(separator: "-")))"
        } else {
            name = "Pon"
        }
        return CoachLine(text: pt
            ? "Vale a pena: \(name). Ficas \(tenpaiDistance(advice.after, .pt)), com yaku: \(yakuRouteName(route, .pt))."
            : "Worth it: \(name). You'd be \(tenpaiDistance(advice.after, .en)), with a yaku: \(yakuRouteName(route, .en)).")
    }
    if advice.response != .pass && advice.after < advice.before {
        return CoachLine(text: pt ? "Passa: ficavas com a mão aberta e sem yaku à vista." : "Pass: you'd have an open hand with no yaku in sight.")
    }
    return CoachLine(text: pt ? "Passa: chamar não te aproxima de ganhar." : "Pass: calling doesn't bring you closer to winning.")
}
