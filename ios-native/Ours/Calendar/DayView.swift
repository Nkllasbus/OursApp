import SwiftUI

/// Tagesansicht wie im iPhone-Kalender: Wochenleiste, ganztägige Termine, Zeitleiste mit Stunden und roter Jetzt-Linie
struct DayView: View {
    let store: CalStore
    let initialDay: String
    @State private var day = ""
    @State private var newEvent: NewEventRef?
    @State private var dragX: CGFloat = 0
    @State private var hourHeight: CGFloat = CGFloat(UserDefaults.standard.double(forKey: "cal.hourH") == 0 ? 54 : UserDefaults.standard.double(forKey: "cal.hourH"))
    @State private var pinchBase: CGFloat?

    var body: some View {
        let items = store.items(on: day.isEmpty ? initialDay : day)
        let allDay = items.filter(\.allDay), timed = items.filter { !$0.allDay }
        VStack(spacing: 0) {
            WeekStrip(day: $day)
            Text(Gym.date(day.isEmpty ? initialDay : day).formatted(.dateTime.weekday(.wide).day().month(.wide).year()))
                .font(.subheadline.weight(.semibold)).padding(.vertical, 6)
            Divider()
            if !allDay.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(allDay) { i in
                        NavigationLink(value: i) {
                            HStack(spacing: 6) {
                                if let done = i.reminderDone { Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.caption) }
                                Text(i.title).font(.caption.weight(.semibold)).lineLimit(1)
                                Spacer()
                            }
                            .padding(.horizontal, 6).padding(.vertical, 4)
                            .foregroundStyle(i.color)
                            .background(i.color.opacity(0.16), in: RoundedRectangle(cornerRadius: 5))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.leading, 56).padding(.trailing, 8).padding(.vertical, 6)
                Divider()
            }
            ScrollViewReader { proxy in
                ScrollView {
                    ZStack(alignment: .topLeading) {
                        // Stundenraster
                        VStack(spacing: 0) {
                            ForEach(0..<25, id: \.self) { h in
                                HStack(alignment: .top, spacing: 6) {
                                    Text(h == 24 ? "0:00" : "\(h):00").font(.caption2).foregroundStyle(.secondary)
                                        .frame(width: 44, alignment: .trailing).offset(y: -7)
                                    VStack { Divider() }
                                }
                                .frame(height: hourHeight, alignment: .top)
                                .id(h)
                                .contentShape(Rectangle())
                                .onLongPressGesture { newEvent = NewEventRef(day: day, minute: h * 60) }
                            }
                        }
                        // Termine
                        GeometryReader { geo in
                            let w = geo.size.width - 56
                            ForEach(layout(timed)) { slot in
                                NavigationLink(value: slot.item) {
                                    EventBlock(item: slot.item)
                                }
                                .buttonStyle(.plain)
                                .frame(width: max(30, w / CGFloat(slot.cols) - 2), height: max(22, slot.height))
                                .offset(x: 56 + w / CGFloat(slot.cols) * CGFloat(slot.col), y: slot.top)
                            }
                        }
                        // Jetzt-Linie
                        if Calendar.current.isDateInToday(Gym.date(day)) {
                            TimelineView(.periodic(from: .now, by: 60)) { ctx in
                                let m = Calendar.current.component(.hour, from: ctx.date) * 60 + Calendar.current.component(.minute, from: ctx.date)
                                HStack(spacing: 0) {
                                    Text(CalText.hm(ctx.date)).font(.caption2.weight(.semibold)).foregroundStyle(Color(.systemRed))
                                        .frame(width: 48, alignment: .trailing)
                                    Circle().fill(Color(.systemRed)).frame(width: 7, height: 7)
                                    Rectangle().fill(Color(.systemRed)).frame(height: 1.5)
                                }
                                .offset(y: CGFloat(m) / 60 * hourHeight - 4)
                            }
                        }
                    }
                    .padding(.top, 10)
                    .padding(.bottom, 30)
                }
                // mit zwei Fingern die Zeitleiste strecken oder stauchen (wie im iPhone-Kalender)
                .simultaneousGesture(
                    MagnifyGesture()
                        .onChanged { v in
                            if pinchBase == nil { pinchBase = hourHeight }
                            hourHeight = min(160, max(28, (pinchBase ?? hourHeight) * v.magnification))
                        }
                        .onEnded { _ in pinchBase = nil; UserDefaults.standard.set(Double(hourHeight), forKey: "cal.hourH") }
                )
                .onAppear { proxy.scrollTo(max(0, (timed.first.map { Calendar.current.component(.hour, from: $0.start) } ?? Calendar.current.component(.hour, from: Date())) - 1), anchor: .top) }
            }
        }
        .offset(x: dragX)
        .gesture(
            DragGesture(minimumDistance: 30)
                .onChanged { g in if abs(g.translation.width) > abs(g.translation.height) { dragX = g.translation.width / 3 } }
                .onEnded { g in
                    if abs(g.translation.width) > 80 && abs(g.translation.width) > abs(g.translation.height) {
                        shift(g.translation.width < 0 ? 1 : -1)
                    }
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { dragX = 0 }
                }
        )
        .navigationTitle(Gym.date(day.isEmpty ? initialDay : day).formatted(.dateTime.month(.wide)))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { newEvent = NewEventRef(day: day, minute: nil) } label: { Image(systemName: "plus") }
            }
            ToolbarItemGroup(placement: .bottomBar) {
                Button("Heute") { withAnimation { day = Gym.iso(Date()) } }
                Spacer()
            }
        }
        .sheet(item: $newEvent) { r in EventEditView(store: store, event: nil, day: r.day, minute: r.minute) }
        .onAppear { if day.isEmpty { day = initialDay } }
        .sensoryFeedback(.selection, trigger: day)
    }

    private func shift(_ n: Int) {
        withAnimation(.easeInOut(duration: 0.2)) {
            day = Gym.iso(Calendar.current.date(byAdding: .day, value: n, to: Gym.date(day))!)
        }
    }

    struct Slot: Identifiable { let item: DayItem; let top: CGFloat; let height: CGFloat; var col: Int; var cols: Int; var id: String { item.id } }

    /// Überlappende Termine nebeneinander (wie im iPhone-Kalender)
    private func layout(_ items: [DayItem]) -> [Slot] {
        let dayStart = Calendar.current.startOfDay(for: Gym.date(day))
        var slots: [Slot] = items.map { i in
            let s = max(0, i.start.timeIntervalSince(dayStart) / 60), e = min(24 * 60, max(s + 15, i.end.timeIntervalSince(dayStart) / 60))
            return Slot(item: i, top: CGFloat(s) / 60 * hourHeight, height: CGFloat(e - s) / 60 * hourHeight, col: 0, cols: 1)
        }.sorted { $0.top < $1.top }
        var group: [Int] = [], colEnds: [CGFloat] = []
        func flush() { for g in group { slots[g].cols = max(1, colEnds.count) }; group = []; colEnds = [] }
        for i in slots.indices {
            if let maxEnd = group.map({ slots[$0].top + slots[$0].height }).max(), slots[i].top >= maxEnd { flush() }
            if let c = colEnds.firstIndex(where: { $0 <= slots[i].top }) { slots[i].col = c; colEnds[c] = slots[i].top + slots[i].height }
            else { slots[i].col = colEnds.count; colEnds.append(slots[i].top + slots[i].height) }
            group.append(i)
        }
        flush()
        return slots
    }
}

struct EventBlock: View {
    let item: DayItem

    var body: some View {
        HStack(spacing: 0) {
            Rectangle().fill(item.color).frame(width: 3)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(.caption.weight(.semibold)).lineLimit(2)
                if let l = item.location, !l.isEmpty { Text(l).font(.caption2).lineLimit(1).opacity(0.8) }
                Text("\(CalText.hm(item.start))–\(CalText.hm(item.end))").font(.caption2).opacity(0.8)
            }
            .padding(.horizontal, 5).padding(.vertical, 3)
            Spacer(minLength: 0)
        }
        .foregroundStyle(item.color)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(item.color.opacity(0.16))
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
    }
}

/// Wochenleiste über der Tagesansicht
struct WeekStrip: View {
    @Binding var day: String

    var body: some View {
        let d = Gym.date(day.isEmpty ? Gym.iso(Date()) : day)
        let wd = (Calendar.current.component(.weekday, from: d) + 5) % 7
        let mon = Calendar.current.date(byAdding: .day, value: -wd, to: d)!
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                let x = Calendar.current.date(byAdding: .day, value: i, to: mon)!
                let di = Gym.iso(x), sel = di == day, today = Calendar.current.isDateInToday(x)
                Button { withAnimation(.easeInOut(duration: 0.2)) { day = di } } label: {
                    VStack(spacing: 4) {
                        Text(Gym.dayShort[i].prefix(1)).font(.caption2.weight(.semibold)).foregroundStyle(i >= 5 ? Color.secondary : Color.primary)
                        Text(x.formatted(.dateTime.day()))
                            .font(.system(size: 18, weight: sel || today ? .semibold : .regular))
                            .foregroundStyle(sel ? Color.white : (today ? Color(.systemRed) : Color.primary))
                            .frame(width: 34, height: 34)
                            .background(sel ? (today ? Color(.systemRed) : Color.primary) : Color.clear, in: Circle())
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 6)
        .background(.bar)
    }
}
