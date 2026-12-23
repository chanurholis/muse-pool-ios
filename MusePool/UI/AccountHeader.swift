import SwiftUI
import MusePoolCore

/// Always-visible header: avatar + label + status of the active account.
/// Long-press opens the switcher (FR-20); horizontal swipe moves to the next/previous account (FR-21).
struct AccountHeader: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let account = model.activeAccount {
            let state = account.displayState()
            HStack(spacing: 12) {
                AvatarView(account: account, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(account.label).font(.headline).lineLimit(1)
                    StatusBadge(state: state)
                }
                Spacer(minLength: 8)
                PageDots(total: model.switchable.count,
                         current: model.switchable.firstIndex { $0.id == account.id } ?? 0)
                Button {
                    model.openSwitcher()
                } label: {
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.body.weight(.semibold))
                        .padding(8)
                }
                .accessibilityLabel("Switch account")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(AccountPalette.color(account.colorIndex).opacity(0.14))
            .overlay(alignment: .bottom) { Divider() }
            .contentShape(Rectangle())
            .onLongPressGesture(minimumDuration: 0.4) {
                model.openSwitcher()
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 30).onEnded { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    guard abs(dx) > abs(dy) * 1.5 else { return }
                    model.switchNeighbor(dx < 0 ? 1 : -1)
                }
            )
            .animation(.easeInOut(duration: 0.2), value: account.colorIndex)
            .accessibilityElement(children: .contain)
            .accessibilityHint("Long-press to open the account list, swipe sideways for the next account")
        }
    }
}

struct AvatarView: View {
    let account: Account
    var size: CGFloat = 36
    var showStatus = true

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Circle()
                .fill(AccountPalette.color(account.colorIndex))
                .frame(width: size, height: size)
                .overlay {
                    Text(account.initials)
                        .font(.system(size: size * 0.42, weight: .bold))
                        .foregroundStyle(.white)
                }
            if showStatus {
                Circle()
                    .fill(account.displayState().tint)
                    .frame(width: size * 0.3, height: size * 0.3)
                    .overlay(Circle().stroke(Color(.systemBackground), lineWidth: 2))
            }
        }
        .opacity(account.enabled ? 1 : 0.45)
        .accessibilityHidden(true)
    }
}

struct StatusBadge: View {
    let state: AccountState
    var detail: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: state.symbol)
            Text(detail ?? state.label)
        }
        .font(.caption)
        .foregroundStyle(state.tint)
    }
}

struct PageDots: View {
    let total: Int
    let current: Int

    var body: some View {
        if total > 1 && total <= 10 {
            HStack(spacing: 4) {
                ForEach(0..<total, id: \.self) { i in
                    Circle()
                        .fill(i == current ? Color.primary : Color.secondary.opacity(0.35))
                        .frame(width: 6, height: 6)
                }
            }
            .accessibilityHidden(true)
        }
    }
}

struct ColorPickerRow: View {
    let selected: Int
    let onSelect: (Int) -> Void

    var body: some View {
        HStack(spacing: 12) {
            ForEach(0..<PoolStore.colorCount, id: \.self) { i in
                Button {
                    onSelect(i)
                } label: {
                    Circle()
                        .fill(AccountPalette.color(i))
                        .frame(width: 30, height: 30)
                        .overlay {
                            if i == selected {
                                Image(systemName: "checkmark")
                                    .font(.caption.bold())
                                    .foregroundStyle(.white)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(AccountPalette.names[i])
                .accessibilityAddTraits(i == selected ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }
}
