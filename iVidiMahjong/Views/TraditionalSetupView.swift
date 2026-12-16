import SwiftUI

struct TraditionalSetupView: View {
    @EnvironmentObject var loc: Localization
    @Binding var humanSeats: [Bool]
    @Binding var botLevel: BotLevel
    let hasMatch: Bool
    let onBack: () -> Void
    let onContinue: () -> Void
    let onStart: () -> Void

    private let windKeys = ["windE", "windS", "windW", "windN"]

    var body: some View {
        ZStack {
            BackgroundGlow()

            GeometryReader { geo in
            ScrollView {
            VStack(spacing: 16) {
                Spacer(minLength: 0)

                Text(loc.t("tradSetupTitle"))
                    .rounded(12, .bold)
                    .tracking(2)
                    .foregroundColor(Theme.accent)

                BrandLogo(size: 40)

                Text(loc.t("tradSetupSubtitle"))
                    .rounded(15)
                    .foregroundColor(Theme.textDim)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)

                VStack(spacing: 10) {
                    Text(loc.t("humanPlayers"))
                        .rounded(13)
                        .foregroundColor(Theme.textDim)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(0..<4, id: \.self) { i in
                            Button(action: { humanSeats[i].toggle() }) {
                                VStack(spacing: 2) {
                                    Text(loc.t(windKeys[i])).rounded(15, .bold)
                                    if !humanSeats[i] {
                                        Text("(\(loc.t("bot")))").rounded(11).opacity(0.7)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(humanSeats[i] ? Theme.accent : Theme.bgPanel2)
                                )
                                .foregroundColor(humanSeats[i] ? Theme.bg : Theme.textDim)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(20)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.bgPanel).overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border, lineWidth: 1)))
                .frame(maxWidth: 340)

                VStack(spacing: 8) {
                    Text(loc.lang == .pt ? "Nível dos bots" : "Bot level").rounded(13).foregroundColor(Theme.textDim)
                    Picker("", selection: $botLevel) {
                        ForEach(BotLevel.allCases, id: \.self) { Text(levelName($0)).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden()
                    Text(levelDetail).rounded(12).foregroundColor(Theme.textDim).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: 340)
                .padding(.horizontal, 20)

                VStack(spacing: 12) {
                    if hasMatch {
                        Button(loc.lang == .pt ? "Continuar partida" : "Continue match", action: onContinue)
                            .buttonStyle(PrimaryButtonStyle())
                            .accessibilityIdentifier("continueMatch")
                        Button(loc.lang == .pt ? "Começar nova partida" : "Start a new match", action: onStart)
                            .buttonStyle(SecondaryButtonStyle())
                            .accessibilityIdentifier("startMatch")
                    } else {
                        Button(loc.t("startMatch"), action: onStart)
                            .buttonStyle(PrimaryButtonStyle())
                            .accessibilityIdentifier("startMatch")
                    }
                    Button(loc.t("back"), action: onBack)
                        .buttonStyle(GhostButtonStyle())
                }
                .padding(.top, 10)

                Spacer(minLength: 0)
            }
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
            }
        }
    }

    private func levelName(_ level: BotLevel) -> String {
        switch level {
        case .easy: return loc.t("difficultyEasy")
        case .normal: return "Normal"
        case .hard: return loc.t("difficultyHard")
        }
    }

    private var levelDetail: String {
        let pt = loc.lang == .pt
        switch botLevel {
        case .easy: return pt ? "Jogam por instinto e cometem erros." : "They play by instinct and make mistakes."
        case .normal: return pt ? "Correm para tenpai, mas não defendem." : "They race to tenpai but never defend."
        case .hard: return pt ? "Jogam como o treinador: rápidos, e defendem contra Riichi." : "They play like the coach: fast, and they defend against Riichi."
        }
    }
}
