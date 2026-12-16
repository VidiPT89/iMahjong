import SwiftUI

struct ModalOverlay<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 18) {
                content
            }
            .padding(26)
            .frame(maxWidth: 380)
            .background(
                RoundedRectangle(cornerRadius: 18)
                    .fill(Theme.bgPanel)
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.borderStrong, lineWidth: 1))
                    .shadow(color: .black.opacity(0.5), radius: 30, y: 10)
            )
            .padding(24)
        }
        .transition(.opacity.combined(with: .scale(scale: 0.95)))
    }
}

struct WinModalView: View {
    @EnvironmentObject var loc: Localization
    let time: String
    let moves: Int
    let score: Int
    var subtitle: String? = nil
    var record: String? = nil
    let onPlayAgain: () -> Void
    let onMenu: () -> Void

    var body: some View {
        ModalOverlay {
            Text("🎉").rounded(44)
            Text(loc.t("winTitle")).rounded(24, .bold).foregroundColor(Theme.text)
            Text(subtitle ?? loc.t("winSubtitle")).rounded(14).foregroundColor(Theme.textDim).multilineTextAlignment(.center)

            HStack(spacing: 20) {
                statBlock(loc.t("finalTime"), time)
                statBlock(loc.t("finalMoves"), "\(moves)")
                statBlock(loc.t("finalScore"), "\(score)")
            }
            .padding(.vertical, 6)

            if let record { Text(record).rounded(14, .semibold).foregroundColor(Theme.accent).multilineTextAlignment(.center) }

            Button(loc.t("playAgain"), action: onPlayAgain).buttonStyle(PrimaryButtonStyle())
            Button(loc.t("backToMenu"), action: onMenu).buttonStyle(GhostButtonStyle())
        }
    }

    private func statBlock(_ label: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Text(value).rounded(16, .bold).foregroundColor(Theme.accent)
            Text(label).rounded(11).foregroundColor(Theme.textFaint)
        }
    }
}

struct StuckModalView: View {
    @EnvironmentObject var loc: Localization
    let onShuffle: () -> Void
    let onUndo: () -> Void
    let onMenu: () -> Void

    var body: some View {
        ModalOverlay {
            Text("🀫").rounded(40)
            Text(loc.t("stuckTitle")).rounded(22, .bold).foregroundColor(Theme.text)
            Text(loc.t("stuckSubtitle")).rounded(14).foregroundColor(Theme.textDim).multilineTextAlignment(.center)

            Button(loc.t("shuffle"), action: onShuffle).buttonStyle(PrimaryButtonStyle())
            Button(loc.t("undo"), action: onUndo).buttonStyle(SecondaryButtonStyle())
            Button(loc.t("backToMenu"), action: onMenu).buttonStyle(GhostButtonStyle())
        }
    }
}

struct ConfirmModalView: View {
    @EnvironmentObject var loc: Localization
    let message: String
    let onYes: () -> Void
    let onCancel: () -> Void

    var body: some View {
        ModalOverlay {
            Text(message).rounded(15).foregroundColor(Theme.text).multilineTextAlignment(.center)
            Button(loc.t("confirmYes"), action: onYes).buttonStyle(PrimaryButtonStyle())
            Button(loc.t("confirmNo"), action: onCancel).buttonStyle(GhostButtonStyle())
        }
    }
}

struct ToastView: View {
    let message: String

    var body: some View {
        Text(message)
            .rounded(13, .medium)
            .foregroundColor(Theme.text)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(
                Capsule().fill(Theme.bgPanel2).overlay(Capsule().stroke(Theme.borderStrong, lineWidth: 1))
            )
            .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
            .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}
