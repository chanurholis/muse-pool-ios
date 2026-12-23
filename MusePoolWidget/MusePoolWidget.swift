import SwiftUI
import WidgetKit
import MusePoolCore

/// Home Screen widget: the active account and the pool at a glance. Tapping an avatar opens the app
/// on that account (`musepool://switch/<id>`); the whole widget opens the active one.
@main
struct MusePoolWidgetBundle: WidgetBundle {
    var body: some Widget {
        PoolWidget()
    }
}

struct PoolEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct PoolProvider: TimelineProvider {
    func placeholder(in context: Context) -> PoolEntry {
        PoolEntry(date: Date(), snapshot: WidgetSnapshot(mode: .switchMode, rows: [
            .init(id: UUID(), label: "Personal", initials: "P", colorIndex: 0, state: .online, isActive: true),
            .init(id: UUID(), label: "Work", initials: "W", colorIndex: 1, state: .online, isActive: false),
        ]))
    }

    func getSnapshot(in context: Context, completion: @escaping (PoolEntry) -> Void) {
        completion(PoolEntry(date: Date(), snapshot: read() ?? placeholder(in: context).snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PoolEntry>) -> Void) {
        let entry = PoolEntry(date: Date(), snapshot: read())
        // Cooldowns expire on their own; refresh every 15 minutes so the states catch up.
        completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(15 * 60))))
    }

    private func read() -> WidgetSnapshot? {
        guard let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WidgetSnapshot.appGroup),
              let data = try? Data(contentsOf: base.appendingPathComponent(WidgetSnapshot.fileName)) else { return nil }
        return try? WidgetSnapshot.decode(data)
    }
}

struct PoolWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "id.musepool.pool", provider: PoolProvider()) { entry in
            PoolWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("MusePool account")
        .description("The active muse.ai account and the pool status.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

let palette: [Color] = [.blue, .green, .orange, .pink, .purple, .teal, .red, .indigo]

func tint(_ state: AccountState) -> Color {
    switch state {
    case .online: return .green
    case .authNeeded, .error: return .red
    case .cooldown, .offline: return .orange
    case .new: return .gray
    }
}

struct PoolWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PoolEntry

    var body: some View {
        if let snap = entry.snapshot, let active = snap.active ?? snap.rows.first {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    Text(active.initials).font(.title3.weight(.bold))
                }
                .widgetURL(WidgetSnapshot.switchURL(active.id))
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Text("MusePool").font(.caption2).foregroundStyle(.secondary)
                    Text(active.label).font(.headline).lineLimit(1)
                    Text(active.state.label).font(.caption2)
                }
                .widgetURL(WidgetSnapshot.switchURL(active.id))
            case .systemMedium:
                HStack(spacing: 14) {
                    ActiveBlock(row: active, mode: snap.mode, pending: snap.pendingApprovals)
                    Divider()
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(snap.rows.prefix(4)) { r in
                            Link(destination: WidgetSnapshot.switchURL(r.id)) {
                                HStack(spacing: 8) {
                                    Avatar(row: r, size: 22)
                                    Text(r.label).font(.caption).lineLimit(1)
                                    Spacer()
                                    if r.isActive { Image(systemName: "checkmark").font(.caption2) }
                                }
                            }
                        }
                        if snap.rows.count > 4 {
                            Text("+\(snap.rows.count - 4) more").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            default:
                ActiveBlock(row: active, mode: snap.mode, pending: snap.pendingApprovals)
                    .widgetURL(snap.next.map { WidgetSnapshot.switchURL($0.id) } ?? WidgetSnapshot.switchURL(active.id))
            }
        } else {
            VStack(spacing: 6) {
                Image(systemName: "person.2").font(.title2)
                Text("Open MusePool to add accounts").font(.caption2).multilineTextAlignment(.center)
            }
            .foregroundStyle(.secondary)
        }
    }
}

struct Avatar: View {
    let row: WidgetSnapshot.Row
    var size: CGFloat = 44

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Circle().fill(palette[((row.colorIndex % palette.count) + palette.count) % palette.count])
                .frame(width: size, height: size)
                .overlay { Text(row.initials).font(.system(size: size * 0.42, weight: .bold)).foregroundStyle(.white) }
            Circle().fill(tint(row.state)).frame(width: size * 0.3, height: size * 0.3)
                .overlay { Circle().stroke(.background, lineWidth: 1.5) }
        }
    }
}

struct ActiveBlock: View {
    let row: WidgetSnapshot.Row
    let mode: PoolMode
    let pending: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Avatar(row: row)
                Spacer()
                if pending > 0 {
                    Label("\(pending)", systemImage: "hand.raised.fill").font(.caption2.weight(.semibold)).foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 0)
            Text(row.label).font(.headline).lineLimit(1)
            Text(mode == .merge ? "Merge · \(row.state.label)" : row.state.label)
                .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            Text("Tap: next account").font(.caption2).foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
