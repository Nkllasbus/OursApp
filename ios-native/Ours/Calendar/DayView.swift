import SwiftUI

/// Termine einer Spalte nebeneinander anordnen, wenn sie sich überschneiden (wie im iPhone-Kalender)
enum TimelineLayout {
    struct Slot: Identifiable { let item: DayItem; let top: CGFloat; let height: CGFloat; var col: Int; var cols: Int; var id: String { item.id } }

    static func slots(_ items: [DayItem], day: String, hourHeight: CGFloat) -> [Slot] {
        let dayStart = Calendar.current.startOfDay(for: Gym.date(day))
        var slots: [Slot] = items.map { i in
            let s = max(0, i.start.timeIntervalSince(dayStart) / 60)
            let e = min(24 * 60, max(s + 15, i.end.timeIntervalSince(dayStart) / 60))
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

/// Tagesansicht wie im iPhone-Kalender: Wochenleiste, Tage seitenweise wischen, Zeitleiste mit roter Jetzt-Linie
struct DayView: View {
    let store: CalStore
    let initialDay: String
    @State private var page: Int? = 0
    @State private var newEvent: NewEventRef?
    @State private var hourHeight: CGFloat = CGFloat(UserDefaults.standard.double(forKey: "cal.hourH") == 0 ? 54 : UserDefaults.standard.double(forKey: "cal.hourH"))
    private let range = -730...730

    private func dayFor(_ off: Int) -> String { Gym.iso(Calendar.current.date(byAdding: .day, value: off, to: Gym.date(initialDay))!) }
    private var current: String { dayFor(page ?? 0) }

    var body: some View {
        VStack(spacing: 0) {
            WeekStrip(day: Binding(get: { current }, set: { d in
                withAnimation(.snappy) { page = Gym.dayNumber(d) - Gym.dayNumber(initialDay) }
            }))
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(range, id: \.self) { off in
                        DayPage(store: store, day: dayFor(off), hourHeight: $hourHeight) { m in if !store.editableCalendars.isEmpty { newEvent = NewEventRef(day: dayFor(off), minute: m) } }
                            .containerRelativeFrame(.horizontal)
                            .id(off)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $page)
            .scrollIndicators(.hidden)
        }
        .navigationTitle(Gym.date(current).formatted(.dateTime.month(.wide)))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { newEvent = NewEventRef(day: current, minute: nil) } label: { Image(systemName: "plus") }
                    .disabled(store.editableCalendars.isEmpty)
            }
            ToolbarItemGroup(placement: .bottomBar) {
                Button("Heute") { withAnimation(.snappy) { page = Gym.dayNumber(Gym.iso(Date())) - Gym.dayNumber(initialDay) } }
                Spacer()
            }
        }
        .sheet(item: $newEvent) { r in EventEditView(store: store, event: nil, day: r.day, minute: r.minute) }
        .sensoryFeedback(.selection, trigger: page)
    }
}

/// Ein Tag: Datum, ganztägige Termine, Zeitleiste (mit zwei Fingern strecken)
struct DayPage: View {
    let store: CalStore
    let day: String
    @Binding var hourHeight: CGFloat
    let newAt: (Int) -> Void
    @State private var pinchBase: CGFloat?

    var body: some View {
        let items = store.items(on: day)
        let allDay = items.filter(\.allDay), timed = items.filter { !$0.allDay }
        VStack(spacing: 0) {
            Text(Gym.date(day).formatted(.dateTime.weekday(.wide).day().month(.wide).year()))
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
                        HourGrid(hourHeight: hourHeight, onLongPress: newAt)
                        GeometryReader { geo in
                            let w = geo.size.width - 56
                            ForEach(TimelineLayout.slots(timed, day: day, hourHeight: hourHeight)) { slot in
                                NavigationLink(value: slot.item) { EventBlock(item: slot.item) }
                                    .buttonStyle(.plain)
                                    .frame(width: max(30, w / CGFloat(slot.cols) - 2), height: max(22, slot.height))
                                    .offset(x: 56 + w / CGFloat(slot.cols) * CGFloat(slot.col), y: slot.top)
                            }
                        }
                        if Calendar.current.isDateInToday(Gym.date(day)) { NowLine(hourHeight: hourHeight, labelWidth: 48) }
                    }
                    .padding(.top, 10).padding(.bottom, 30)
                }
                .onAppear {
                    let h = timed.first.map { Calendar.current.component(.hour, from: $0.start) } ?? Calendar.current.component(.hour, from: Date())
                    proxy.scrollTo(max(0, h - 1), anchor: .top)
                }
            }
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { v in
                        if pinchBase == nil { pinchBase = hourHeight }
                        hourHeight = min(160, max(28, (pinchBase ?? hourHeight) * v.magnification))
                    }
                    .onEnded { _ in pinchBase = nil; UserDefaults.standard.set(Double(hourHeight), forKey: "cal.hourH") }
            )
        }
    }
}

struct HourGrid: View {
    let hourHeight: CGFloat
    var labelWidth: CGFloat = 44
    var onLongPress: ((Int) -> Void)? = nil

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<25, id: \.self) { h in
                HStack(alignment: .top, spacing: 6) {
                    Text(h == 24 ? "0:00" : "\(h):00").font(.caption2).foregroundStyle(.secondary)
                        .frame(width: labelWidth, alignment: .trailing).offset(y: -7)
                    VStack { Divider() }
                }
                .frame(height: hourHeight, alignment: .top)
                .id(h)
                .contentShape(Rectangle())
                .onLongPressGesture { onLongPress?(h * 60) }
            }
        }
    }
}

struct NowLine: View {
    let hourHeight: CGFloat
    let labelWidth: CGFloat
    var showLabel = true

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { ctx in
            let m = Calendar.current.component(.hour, from: ctx.date) * 60 + Calendar.current.component(.minute, from: ctx.date)
            HStack(spacing: 0) {
                Text(showLabel ? CalText.hm(ctx.date) : "").font(.caption2.weight(.semibold)).foregroundStyle(Color(.systemRed))
                    .frame(width: labelWidth, alignment: .trailing)
                Circle().fill(Color(.systemRed)).frame(width: 7, height: 7)
                Rectangle().fill(Color(.systemRed)).frame(height: 1.5)
            }
            .offset(y: CGFloat(m) / 60 * hourHeight - 4)
        }
    }
}

struct EventBlock: View {
    let item: DayItem
    var compact = false

    var body: some View {
        HStack(spacing: 0) {
            Rectangle().fill(item.color).frame(width: 3)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(compact ? .system(size: 10, weight: .semibold) : .caption.weight(.semibold)).lineLimit(compact ? 3 : 2)
                if !compact, let l = item.location, !l.isEmpty { Text(l).font(.caption2).lineLimit(1).opacity(0.8) }
                if !compact { Text("\(CalText.hm(item.start))–\(CalText.hm(item.end))").font(.caption2).opacity(0.8) }
            }
            .padding(.horizontal, compact ? 2 : 5).padding(.vertical, 3)
            Spacer(minLength: 0)
        }
        .foregroundStyle(item.color)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(item.color.opacity(0.16))
        .clipShape(RoundedRectangle(cornerRadius: compact ? 3 : 5, style: .continuous))
    }
}

/// Wochenleiste über der Tagesansicht – lässt sich wie im iPhone wochenweise wischen
struct WeekStrip: View {
    @Binding var day: String
    @State private var page: Int? = 0
    @State private var anchor = Date()

    private func monday(of d: Date) -> Date {
        Calendar.current.date(byAdding: .day, value: -((Calendar.current.component(.weekday, from: d) + 5) % 7), to: Calendar.current.startOfDay(for: d))!
    }
    private func weekOffset(_ di: String) -> Int {
        Int((monday(of: Gym.date(di)).timeIntervalSince(monday(of: anchor)) / 86400 / 7).rounded())
    }

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(-260...260, id: \.self) { off in
                    week(Calendar.current.date(byAdding: .day, value: off * 7, to: monday(of: anchor))!)
                        .containerRelativeFrame(.horizontal)
                        .id(off)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $page)
        .scrollIndicators(.hidden)
        .frame(height: 62)
        .background(.bar)
        .onAppear { anchor = Gym.date(day.isEmpty ? Gym.iso(Date()) : day); page = 0 }
        .onChange(of: page) { _, p in
            // gewischt: gleichen Wochentag in der neuen Woche wählen
            guard let p, p != weekOffset(day) else { return }
            let wd = (Calendar.current.component(.weekday, from: Gym.date(day)) + 5) % 7
            let m = Calendar.current.date(byAdding: .day, value: p * 7, to: monday(of: anchor))!
            day = Gym.iso(Calendar.current.date(byAdding: .day, value: wd, to: m)!)
        }
        .onChange(of: day) { _, d in
            let w = weekOffset(d)
            if w != page { withAnimation(.snappy) { page = w } }
        }
    }

    private func week(_ mon: Date) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                let x = Calendar.current.date(byAdding: .day, value: i, to: mon)!
                let di = Gym.iso(x), sel = di == day, today = Calendar.current.isDateInToday(x)
                Button { day = di } label: {
                    VStack(spacing: 4) {
                        Text(Gym.dayShort[i].prefix(1)).font(.system(size: 11, weight: .semibold)).foregroundStyle(i >= 5 ? Color.secondary : Color.primary)
                        Text(x.formatted(.dateTime.day()))
                            .font(.system(size: 19, weight: sel || today ? .semibold : .regular))
                            .foregroundStyle(sel ? Color.white : (today ? Color(.systemRed) : Color.primary))
                            .frame(width: 34, height: 34)
                            .background(sel ? (today ? Color(.systemRed) : Color.primary) : Color.clear, in: Circle())
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }
}
