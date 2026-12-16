import SwiftUI

/// The strategy questions (way to tenpai, yaku, defence) and the answer controls they share.
extension QuestionView {
    // MARK: - Way to tenpai

    @ViewBuilder func pathBody(_ drill: PathDrill) -> some View {
        instruction(pt ? "Ainda não estás em tenpai. Que descarte te aproxima mais e deixa mais fichas úteis por sair?"
                       : "You are not tenpai yet. Which discard gets you closest and leaves the most useful tiles to come?")
        pickRow(drill.hand, best: drill.best)
        if checked {
            AcademyCard {
                verdict
                ForEach(shownOptions(drill), id: \.tile) { option in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(pt ? "Larga" : "Drop").rounded(12).foregroundColor(Theme.textDim)
                            StudyTile(typeId: option.tile, width: 28, outline: drill.best.contains(option.tile) ? Theme.ok : Theme.danger)
                            Text("\(tenpaiDistance(option.shanten, loc.lang)) · " + (pt ? "\(option.live) fichas úteis" : "\(option.live) useful tiles"))
                                .rounded(12, .semibold).foregroundColor(Theme.text)
                        }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 22, maximum: 22), spacing: 3)], alignment: .leading, spacing: 3) {
                            ForEach(option.improving, id: \.self) { StudyTile(typeId: $0, width: 22) }
                        }
                    }
                }
                instruction(pt ? "Primeiro conta a distância a tenpai; em caso de empate, ganha o descarte que aceita mais fichas."
                               : "Distance to tenpai comes first; on a tie, the discard that accepts more tiles wins.")
            }
        }
    }

    /// The right answers, plus the player's own pick when it was not one of them.
    private func shownOptions(_ drill: PathDrill) -> [DiscardAdvice] {
        drill.options.filter { drill.best.contains($0.tile) } + drill.options.filter { $0.tile == tilePick && !drill.best.contains($0.tile) }
    }

    // MARK: - Yaku

    @ViewBuilder func yakuBody(_ drill: YakuDrill) -> some View {
        let winIndex = drill.hand.lastIndex(of: drill.winTile)
        let wind = loc.t(windLabelKey(drill.seatWind))
        instruction(pt ? "A mão está completa com a ficha marcada. Por Ron e sem Riichi, pode ganhar?"
                       : "The marked tile completes this hand. By Ron and without Riichi, can it win?")
        chipRow([pt ? "Ronda Este" : "East round", pt ? "O teu vento: \(wind)" : "Your wind: \(wind)",
                 drill.melds.isEmpty ? (pt ? "Mão fechada" : "Closed hand") : (pt ? "Mão aberta" : "Open hand")])
        HandWithMelds(hand: drill.hand, melds: drill.melds, outline: { $0 == winIndex ? Theme.accent : nil })
        HStack(spacing: 10) {
            answerButton(pt ? "Tem yaku" : "It has a yaku", value: 1, right: drill.canWin ? 1 : 0, identifier: "yaku-yes")
            answerButton(pt ? "Não tem" : "No yaku", value: 0, right: drill.canWin ? 1 : 0, identifier: "yaku-no")
        }
        if checked {
            AcademyCard {
                verdict
                if drill.canWin {
                    YakuExplanationList(yakuList: drill.yaku, lang: loc.lang)
                } else if drill.melds.isEmpty {
                    instruction(pt ? "A forma está completa, mas não dá nenhum yaku. Com a mão fechada, bastava declarar Riichi ou ganhar por Tsumo."
                                   : "The shape is complete but gives no yaku. With a closed hand, declaring Riichi or winning by Tsumo would fix it.")
                } else {
                    instruction(pt ? "A forma está completa, mas não dá nenhum yaku. Com a mão aberta já não podes declarar Riichi: pensa no yaku antes de chamar."
                                   : "The shape is complete but gives no yaku. An open hand can't declare Riichi: think of the yaku before you call.")
                }
            }
        }
    }

    // MARK: - Defence

    @ViewBuilder func safetyBody(_ drill: SafetyDrill) -> some View {
        instruction(pt ? "Um adversário declarou Riichi e a tua mão está longe. Que ficha é mais segura?"
                       : "An opponent declared Riichi and your hand is far away. Which tile is the safest?")
        AcademyCard {
            Text(pt ? "Descartes de quem está em Riichi" : "Discards of the player in Riichi").rounded(12, .semibold).foregroundColor(Theme.accent)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 34, maximum: 34), spacing: 4)], alignment: .leading, spacing: 4) {
                ForEach(Array(drill.river.enumerated()), id: \.offset) { _, t in StudyTile(typeId: t, width: 34) }
            }
        }
        pickRow(drill.hand, best: drill.best)
        if checked {
            AcademyCard {
                verdict
                ForEach(drill.options.filter { drill.best.contains($0.tile) || $0.tile == tilePick }, id: \.tile) { option in
                    HStack(spacing: 8) {
                        StudyTile(typeId: option.tile, width: 28, outline: drill.best.contains(option.tile) ? Theme.ok : Theme.danger)
                        Text(safetyReasonText(option, loc.lang)).rounded(13).foregroundColor(Theme.text)
                    }
                }
                instruction(pt ? "Ordem: primeiro as que esse jogador já descartou, depois honras de que já viste várias cópias, suji e pontas. As do meio ficam para o fim."
                               : "Order: first what that player already discarded, then honors you have seen several copies of, suji and terminals. Middle tiles come last.")
            }
        }
    }

    // MARK: - Shared controls

    /// A hand to answer by tapping one tile.
    func pickRow(_ hand: [String], best: Set<String>) -> some View {
        TileRow(tiles: hand, maxTile: 46, outline: { i in
            guard checked else { return nil }
            if best.contains(hand[i]) { return Theme.ok }
            return hand[i] == tilePick ? Theme.danger : nil
        }, onTap: { i in
            guard !checked else { return }
            tilePick = hand[i]
            finish(best.contains(hand[i]))
        })
    }

    func chipRow(_ chips: [String]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 6)], alignment: .leading, spacing: 6) {
            ForEach(chips, id: \.self) { chip in
                Text(chip).rounded(11, .semibold).foregroundColor(Theme.text).multilineTextAlignment(.center)
                    .padding(.horizontal, 9).padding(.vertical, 5).frame(maxWidth: .infinity).background(RoundedRectangle(cornerRadius: 12).fill(Theme.bgPanel2))
            }
        }
    }

    func answerButton(_ label: String, value: Int, right: Int, identifier: String) -> some View {
        let outline: Color? = !checked ? nil : value == right ? Theme.ok : value == valuePick ? Theme.danger : nil
        return Button(action: {
            guard !checked else { return }
            valuePick = value
            finish(value == right)
        }) {
            Text(label).rounded(17, .bold).foregroundColor(Theme.text).frame(maxWidth: .infinity).padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.bgPanel2))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(outline ?? .clear, lineWidth: 2.5))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}
