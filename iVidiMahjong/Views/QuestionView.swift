import SwiftUI

/// One Academy question with its answer and explanation. It is rebuilt from its seed, so
/// practice, review and the challenge of the day all share it. Every answer is computed by
/// the same engine that runs the Riichi table.
struct QuestionView: View {
    @EnvironmentObject var loc: Localization
    let question: DrillQuestion
    let onAnswer: (Bool) -> Void

    @State private var picked: Set<String> = []
    @State var tilePick: String?
    @State var valuePick: Int?
    @State var checked = false
    @State private var wasRight = false

    var pt: Bool { loc.lang == .pt }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch question {
            case .waits(let drill): waitsBody(drill)
            case .discard(let drill): discardBody(drill)
            case .path(let drill): pathBody(drill)
            case .yaku(let drill): yakuBody(drill)
            case .safety(let drill): safetyBody(drill)
            case .score(let drill): scoreBody(drill)
            }
        }
    }

    func finish(_ right: Bool) {
        wasRight = right
        checked = true
        onAnswer(right)
    }

    var verdict: some View {
        Text(wasRight ? (pt ? "Certo!" : "Correct!") : (pt ? "Ainda não. Vê porquê:" : "Not quite. Here's why:"))
            .rounded(17, .bold).foregroundColor(wasRight ? Theme.ok : Theme.danger)
    }

    func instruction(_ text: String) -> some View {
        Text(text).rounded(15).foregroundColor(Theme.textDim).fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Waits

    @ViewBuilder func waitsBody(_ drill: WaitDrill) -> some View {
        Group {
            instruction(pt ? "Esta mão está em tenpai. Toca em todas as fichas que a completam e verifica."
                           : "This hand is tenpai. Tap every tile that completes it, then check.")
            TileRow(tiles: drill.hand, maxTile: 46)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 46), spacing: 6)], spacing: 8) {
                ForEach(drill.choices, id: \.self) { tile in
                    Button(action: { if !checked { picked.formSymmetricDifference([tile]) } }) {
                        StudyTile(typeId: tile, width: 42, outline: waitOutline(tile, drill), dimmed: checked && !drill.waits.contains(tile) && !picked.contains(tile))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(picked.contains(tile) ? .isSelected : [])
                    .accessibilityIdentifier("wait-choice")
                }
            }
            if !checked {
                Button(pt ? "Verificar" : "Check") { finish(picked == Set(drill.waits)) }
                    .accessibilityIdentifier("check")
                    .buttonStyle(PrimaryButtonStyle()).frame(maxWidth: .infinity)
                    .disabled(picked.isEmpty).opacity(picked.isEmpty ? 0.5 : 1)
            } else {
                AcademyCard {
                    verdict
                    Text(pt ? "Esperas (\(acceptance(drill.waits, visible: drill.hand)) fichas por ver):" : "Waits (\(acceptance(drill.waits, visible: drill.hand)) tiles unseen):")
                        .rounded(13, .semibold).foregroundColor(Theme.text)
                    HStack(spacing: 4) { ForEach(drill.waits, id: \.self) { StudyTile(typeId: $0, width: 34) } }
                    instruction(pt ? "Verde: espera certa. Vermelho: escolhida mas não completa a mão. Dourado: espera que faltou."
                                   : "Green: correct wait. Red: picked but doesn't complete the hand. Gold: a wait you missed.")
                }
            }
        }
    }

    func waitOutline(_ tile: String, _ drill: WaitDrill) -> Color? {
        let isWait = drill.waits.contains(tile)
        let isPicked = picked.contains(tile)
        if !checked { return isPicked ? Theme.accent : nil }
        if isWait { return isPicked ? Theme.ok : Theme.accent }
        return isPicked ? Theme.danger : nil
    }

    // MARK: - Discard

    @ViewBuilder func discardBody(_ drill: DiscardDrill) -> some View {
        Group {
            instruction(pt ? "Compraste a 14.ª ficha. Que descarte te deixa em tenpai com mais fichas vencedoras?"
                           : "You just drew your 14th tile. Which discard leaves you tenpai with the most winning tiles?")
            pickRow(drill.hand, best: drill.best)
            if checked {
                AcademyCard {
                    verdict
                    ForEach(drill.options.filter { $0.acceptance > 0 }.sorted { $0.acceptance > $1.acceptance }, id: \.tile) { option in
                        HStack(spacing: 6) {
                            Text(pt ? "Larga" : "Drop").rounded(12).foregroundColor(Theme.textDim)
                            StudyTile(typeId: option.tile, width: 28, outline: drill.best.contains(option.tile) ? Theme.ok : nil)
                            Image(systemName: "arrow.right").font(.system(size: 11)).foregroundColor(Theme.textDim)
                            ForEach(option.waits, id: \.self) { StudyTile(typeId: $0, width: 24) }
                            Spacer()
                            Text(pt ? "\(option.acceptance) fichas" : "\(option.acceptance) tiles")
                                .rounded(12, .semibold).foregroundColor(Theme.text)
                        }
                    }
                    if let pick = tilePick, !(drill.options.first { $0.tile == pick }.map { $0.acceptance > 0 } ?? false) {
                        instruction(pt ? "Largar \(tileAccessibilityName(pick, loc)) não te deixa em tenpai."
                                       : "Dropping \(tileAccessibilityName(pick, loc)) doesn't leave you tenpai.")
                    }
                    instruction(pt ? "Conta as fichas que ainda podem sair: uma espera de dois lados quase sempre vale mais do que uma de ponta ou do meio."
                                   : "Count the tiles that can still come: a two-sided wait almost always beats an edge or middle wait.")
                }
            }
        }
    }

    // MARK: - Score

    @ViewBuilder func scoreBody(_ drill: ScoreDrill) -> some View {
        Group {
            let chips = [
                drill.winType == .ron ? "Ron" : "Tsumo",
                drill.isDealer ? (pt ? "És o dealer (Este)" : "You are dealer (East)") : (pt ? "Não és dealer · vento \(loc.t(windLabelKey(drill.seatWind)))" : "Not dealer · \(loc.t(windLabelKey(drill.seatWind))) seat"),
                pt ? "Ronda Este" : "East round",
            ] + (drill.riichi ? ["Riichi"] : []) + (drill.doraCount > 0 ? ["Dora × \(drill.doraCount)"] : [])
            instruction(pt ? "Ganhaste com a ficha marcada. Quantos pontos recebes ao todo?" : "You won on the marked tile. How many points do you collect in total?")
            chipRow(chips)
            let winIndex = drill.hand.lastIndex(of: drill.winTile)
            HandWithMelds(hand: drill.hand, melds: drill.melds, outline: { $0 == winIndex ? Theme.accent : nil })
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(drill.choices, id: \.self) { value in
                    answerButton("\(value)", value: value, right: drill.payment.total, identifier: "score-choice")
                }
            }
            if checked { scoreExplanation(drill) }
        }
    }

    func scoreExplanation(_ drill: ScoreDrill) -> some View {
        let r = drill.evaluation.result
        let base = drill.payment.base
        let p = drill.payment.payments
        let payment: String
        if drill.winType == .ron {
            payment = pt ? "Ron: quem descartou paga tudo, base × \(drill.isDealer ? 6 : 4) = \(drill.payment.total)."
                         : "Ron: the discarder pays it all, base × \(drill.isDealer ? 6 : 4) = \(drill.payment.total)."
        } else if drill.isDealer {
            payment = pt ? "Tsumo do dealer: cada um paga \(p.fromEachNonDealer ?? 0) (base × 2)." : "Dealer tsumo: everyone pays \(p.fromEachNonDealer ?? 0) (base × 2)."
        } else {
            payment = pt ? "Tsumo: o dealer paga \(p.fromDealer ?? 0) e os outros \(p.fromEachNonDealer ?? 0) cada."
                         : "Tsumo: the dealer pays \(p.fromDealer ?? 0), the others \(p.fromEachNonDealer ?? 0) each."
        }
        return AcademyCard {
            verdict
            SectionLabel(text: "Yaku")
            YakuExplanationList(yakuList: r.yakuList, lang: loc.lang)
            if drill.doraCount > 0 {
                Text("Dora × \(drill.doraCount) · +\(drill.doraCount) han").rounded(13, .semibold).foregroundColor(Theme.text)
            }
            Text("= \(r.han) han").rounded(14, .bold).foregroundColor(Theme.accent)
            SectionLabel(text: "Fu")
            ForEach(Array(drill.fuParts.enumerated()), id: \.offset) { _, part in
                Text(fuPartLabel(part, loc)).rounded(13).foregroundColor(Theme.textDim)
            }
            Text(pt ? "= \(r.fu) fu (arredondado à dezena)" : "= \(r.fu) fu (rounded up to 10)")
                .rounded(14, .bold).foregroundColor(Theme.accent)
            SectionLabel(text: pt ? "Pontos" : "Points")
            Text(limitName(han: r.han, base: base) ?? "\(r.fu) × 2^(\(r.han) + 2) = \(base)")
                .rounded(13).foregroundColor(Theme.text)
            instruction(payment)
        }
    }

    func limitName(han: Int, base: Int) -> String? {
        let name: String
        switch han {
        case 13...: name = "Yakuman"
        case 11...12: name = "Sanbaiman"
        case 8...10: name = "Baiman"
        case 6...7: name = "Haneman"
        default:
            guard han >= 5 || base == 2000 else { return nil }
            name = "Mangan"
        }
        return pt ? "\(han) han: \(name), base fixa \(base)" : "\(han) han: \(name), fixed base \(base)"
    }
}
