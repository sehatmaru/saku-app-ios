import SwiftUI

/// Hold 1.2 s to confirm a serious step; releasing early drains the fill back and cancels.
struct HoldToConfirmButton: View {
    var label = L("Tahan untuk konfirmasi")
    let onConfirmed: () -> Void
    @State private var progress: CGFloat = 0
    @State private var confirmed = false

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 28).fill(Color.appFill)
                GeometryReader { geo in
                    Rectangle().fill(Color.appPrimary).frame(width: geo.size.width * (confirmed ? 1 : progress))
                }
                .clipShape(RoundedRectangle(cornerRadius: 28))
                RoundedRectangle(cornerRadius: 28).strokeBorder(confirmed ? Color.appPrimary : Color.appBorder, lineWidth: 1.5)
                HStack(spacing: 8) {
                    Image(systemName: confirmed ? "checkmark" : "hand.tap").font(.system(size: 15, weight: .bold))
                    Text(confirmed ? L("Dikonfirmasi") : label)
                }
                .font(.app(16, weight: .semibold))
                .foregroundStyle(confirmed || progress > 0.55 ? Color.white : Color.appText)
            }
            .frame(height: 56)
            .contentShape(Rectangle())
            .onLongPressGesture(minimumDuration: 1.2, maximumDistance: 60, perform: fire, onPressingChanged: { pressing in
                guard !confirmed else { return }
                withAnimation(pressing ? .linear(duration: 1.2) : .settle(0.3)) { progress = pressing ? 1 : 0 }
            })
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, fire)
            Text(L("Tahan 1,2 detik. Lepas untuk membatalkan."))
                .font(.app(13)).foregroundStyle(Color.appTextSecondary)
        }
    }

    private func fire() {
        guard !confirmed else { return }
        confirmed = true
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        onConfirmed()
    }
}
