import SwiftUI

/// Wochenansicht (Zoomstufe zwischen Monat und Tag): 7 Tage nebeneinander, wochenweise wischen.
/// Tipp auf einen Tag öffnet die Tagesansicht; zusammenziehen führt zurück in den Monat.
struct WeekView: View {
    let store: CalStore
    let focusDay: String
    let ns: Namespace.ID
    let zoomOut: () -> Void
    @State private var page: Int? = 0
    @State private var hourHeight: CGFloat = 44
    @State private var pinchBase: CGFloat?
    private let range = -260...260

    private var baseMonday: Date {
        let d = Gym.date(focusDay)
        return Calendar.current.date(byAdding: .day, value: -((Calendar.current.component(.weekday, from: d) + 5) % 7), to: d)!
    }
    private func monday(_ off: Int) -> Date { Calendar.current.date(byAdding: .day, value: off * 7, to: baseMonday)! }

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(range, id: \.self) { off in
                    WeekPage(store: store, monday: monday(off), hourHeight: hourHeight, ns: ns)
                        .containerRelativeFrame(.horizontal)
                        .id(off)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $page)
        .scrollIndicators(.hidden)
        .simultaneousGesture(
            MagnifyGesture()
                .onChanged { v in
                    if pinchBase == nil { pinchBase = hourHeight }
                    hourHeight = min(110, max(30, (pinchBase ?? hourHeight) * v.magnification))
                }
                .onEnded { v in
                    pinchBase = nil
                    if v.magnification < 0.7 { zoomOut() }
                }
        )
        .sensoryFeedback(.selection, trigger: page)
    }
}

struct WeekPage: View {
    let store: CalStore
    let monday: Date
    let hourHeight: CGFloat
    let ns: Namespace.ID
    private let labelW: CGFloat = 34

    var body: some View {
        let days = (0..<7).map { Gym.iso(Calendar.current.date(byAdding: .day, value: $0, to: monday)!) }
        let items = days.map { store.items(on: $0) }
        VStack(spacing: 0) {
            // Kopf: Wochentage, Tipp öffnet den Tag
            HStack(spacing: 0) {
                Text(monday.formatted(.dateTime.month(.abbreviated))).font(.caption2.weight(.semibold)).foregroundStyle(.secondary).frame(width: labelW)
                ForEach(days.indices, id: \.self) { i in
                    let di = days[i], today = Calendar.current.isDateInToday(Gym.date(di))
                    NavigationLink(value: CalDayRef(day: di)) {
                        VStack(spacing: 2) {
                            Text(Gym.dayShort[i]).font(.caption2.weight(.semibold)).foregroundStyle(i >= 5 ? Color.secondary : Color.primary)
                            Text(Gym.date(di).formatted(.dateTime.day()))
                                .font(.system(size: 16, weight: today ? .bold : .regular))
                                .foregroundStyle(today ? Color.white : Color.primary)
                                .frame(width: 28, height: 28)
                                .background(today ? Color(.systemRed) : Color.clear, in: Circle())
                        }
                        .frame(maxWidth: .infinity)
                        .zoomSource(di, ns)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 6)
            .background(.bar)
            // ganztägige Termine
            let allDay = items.map { $0.filter(\.allDay) }
            if allDay.contains(where: { !$0.isEmpty }) {
                HStack(alignment: .top, spacing: 0) {
                    Text("ganzt.").font(.system(size: 9)).foregroundStyle(.secondary).frame(width: labelW)
                    ForEach(days.indices, id: \.self) { i in
                        VStack(spacing: 2) {
                            ForEach(allDay[i].prefix(3)) { it in
                                NavigationLink(value: it) {
                                    Text(it.title).font(.system(size: 9, weight: .semibold)).lineLimit(1).foregroundStyle(.white)
                                        .padding(.horizontal, 2).frame(maxWidth: .infinity, alignment: .leading)
                                        .background(it.color, in: RoundedRectangle(cornerRadius: 3))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 1)
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.vertical, 4)
            }
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    ZStack(alignment: .topLeading) {
                        HourGrid(hourHeight: hourHeight, labelWidth: labelW - 6)
                        GeometryReader { geo in
                            let colW = (geo.size.width - labelW) / 7
                            ForEach(days.indices, id: \.self) { i in
                                ForEach(TimelineLayout.slots(items[i].filter { !$0.allDay }, day: days[i], hourHeight: hourHeight)) { slot in
                                    NavigationLink(value: slot.item) { EventBlock(item: slot.item, compact: true) }
                                        .buttonStyle(.plain)
                                        .frame(width: max(10, colW / CGFloat(slot.cols) - 1), height: max(16, slot.height))
                                        .offset(x: labelW + colW * CGFloat(i) + colW / CGFloat(slot.cols) * CGFloat(slot.col), y: slot.top)
                                }
                            }
                            // Spaltenlinien
                            ForEach(1..<7, id: \.self) { i in
                                Rectangle().fill(Color(.separator)).frame(width: 0.5, height: hourHeight * 24)
                                    .offset(x: labelW + colW * CGFloat(i))
                            }
                        }
                        if days.contains(where: { Calendar.current.isDateInToday(Gym.date($0)) }) {
                            NowLine(hourHeight: hourHeight, labelWidth: labelW - 4, showLabel: false)
                        }
                    }
                    .padding(.top, 8).padding(.bottom, 24)
                }
                .onAppear { proxy.scrollTo(max(0, Calendar.current.component(.hour, from: Date()) - 2), anchor: .top) }
            }
        }
    }
}
