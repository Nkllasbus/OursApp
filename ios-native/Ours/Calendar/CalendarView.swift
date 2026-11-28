import SwiftUI
import UIKit

struct CalDayRef: Hashable { let day: String }

/// Kalender im Stil des iPhone-Kalenders: Monatsansicht → Tag, Liste, „+“ für neue Ereignisse
struct CalendarView: View {
    @Environment(Session.self) private var session
    @Environment(GroupStore.self) private var groups
    @State private var store = CalStore()
    @State private var listMode = UserDefaults.standard.bool(forKey: "cal.list")
    @State private var newEvent: NewEventRef?
    @State private var showCalendars = false
    @State private var scrollTarget: String?
    @State private var creating = false
    @State private var yearLevel = false
    @State private var weekLevel = false
    @State private var weekFocus = Gym.iso(Date())
    @State private var focusYear = Calendar.current.component(.year, from: Date())
    @Namespace private var ns

    var body: some View {
        Group {
            if !store.loaded {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.calendars.isEmpty {
                ContentUnavailableView {
                    Label("Noch kein Kalender", systemImage: "calendar")
                } description: {
                    Text("Leg einen Kalender an oder tritt einer Gruppe bei. Termine aus deinem iPhone-Kalender kannst du danach auch anzeigen.")
                } actions: {
                    Button("Kalender anlegen") { creating = true; Task { try? await store.createPersonal(); creating = false } }
                        .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).disabled(creating)
                }
            } else if listMode {
                CalListView(store: store)
            } else if yearLevel {
                YearView(store: store, focusYear: focusYear) { m in
                    scrollTarget = String(Gym.iso(m).prefix(7))
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) { yearLevel = false }
                }
                .transition(.scale(scale: 1.6).combined(with: .opacity))
            } else if weekLevel {
                WeekView(store: store, focusDay: weekFocus, ns: ns) {
                    scrollTarget = String(weekFocus.prefix(7))
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) { weekLevel = false }
                }
                .transition(.scale(scale: 1.5).combined(with: .opacity))
            } else {
                MonthScrollView(store: store, scrollTarget: $scrollTarget, ns: ns, zoomOut: {
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) { yearLevel = true }
                }, zoomIn: { day in
                    weekFocus = day
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) { weekLevel = true }
                })
                .transition(.scale(scale: 0.55).combined(with: .opacity))
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .tint(Color(.systemRed))
        .toolbar {
            if !listMode && !yearLevel {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) {
                            if weekLevel { scrollTarget = String(weekFocus.prefix(7)); weekLevel = false } else { yearLevel = true }
                        }
                    } label: {
                        Label(weekLevel ? Gym.date(weekFocus).formatted(.dateTime.month(.wide)) : String(focusYear), systemImage: "chevron.left")
                            .labelStyle(.titleAndIcon)
                    }
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { listMode.toggle(); UserDefaults.standard.set(listMode, forKey: "cal.list") } label: {
                    Image(systemName: listMode ? "calendar" : "list.bullet")
                }
                Button { newEvent = NewEventRef(day: Gym.iso(Date()), minute: nil) } label: { Image(systemName: "plus") }
                    .disabled(store.calendars.isEmpty)
            }
            ToolbarItemGroup(placement: .bottomBar) {
                Button("Heute") {
                    listMode = false
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) { yearLevel = false; weekLevel = false }
                    scrollTarget = String(Gym.iso(Date()).prefix(7))
                }
                Spacer()
                Button("Kalender") { showCalendars = true }
            }
        }
        .navigationDestination(for: CalDayRef.self) { r in DayView(store: store, initialDay: r.day).zoomDestination(r.day, ns) }
        .navigationDestination(for: DayItem.self) { i in EventDetailView(store: store, item: i) }
        .sheet(item: $newEvent) { r in EventEditView(store: store, event: nil, day: r.day, minute: r.minute) }
        .sheet(isPresented: $showCalendars) { CalendarsSheet(store: store) }
        .task {
            if let uid = session.uid { await store.start(uid: uid, name: session.name, groups: groups.groups) }
        }
        .onChange(of: groups.groups) { store.updateCalendars(groups.groups) }
        .refreshable { try? await Task.sleep(nanoseconds: 400_000_000) }
    }
}

struct NewEventRef: Identifiable { let id = UUID(); let day: String; let minute: Int? }

// MARK: - Zoom-Hilfen (echter iOS-Zoom-Übergang ab iOS 18)

extension View {
    @ViewBuilder func zoomSource(_ id: String, _ ns: Namespace.ID) -> some View {
        if #available(iOS 18.0, *) { self.matchedTransitionSource(id: id, in: ns) } else { self }
    }
    @ViewBuilder func zoomDestination(_ id: String, _ ns: Namespace.ID) -> some View {
        if #available(iOS 18.0, *) { self.navigationTransition(.zoom(sourceID: id, in: ns)) } else { self }
    }
}

// MARK: - Jahresansicht

struct YearView: View {
    let store: CalStore
    let focusYear: Int
    let open: (Date) -> Void
    private let cols = Array(repeating: GridItem(.flexible(), spacing: 14), count: 3)

    var body: some View {
        let cal = Calendar.current, thisYear = cal.component(.year, from: Date())
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 26) {
                    ForEach((thisYear - 3)...(thisYear + 3), id: \.self) { y in
                        VStack(alignment: .leading, spacing: 12) {
                            Text(String(y)).font(.system(size: 34, weight: .bold))
                                .foregroundStyle(y == thisYear ? Color(.systemRed) : Color.primary)
                            Divider()
                            LazyVGrid(columns: cols, alignment: .leading, spacing: 18) {
                                ForEach(1...12, id: \.self) { m in
                                    let d = cal.date(from: DateComponents(year: y, month: m, day: 1))!
                                    Button { open(d) } label: { MiniMonth(month: d) }.buttonStyle(.plain)
                                }
                            }
                        }
                        .id(y)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
            }
            .onAppear { proxy.scrollTo(focusYear, anchor: .top) }
        }
    }
}

struct MiniMonth: View {
    let month: Date

    var body: some View {
        let cal = Calendar.current
        let days = cal.range(of: .day, in: .month, for: month)!.count
        let lead = (cal.component(.weekday, from: month) + 5) % 7
        let current = cal.isDate(month, equalTo: Date(), toGranularity: .month)
        VStack(alignment: .leading, spacing: 4) {
            Text(month.formatted(.dateTime.month(.wide))).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(current ? Color(.systemRed) : Color.primary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 2) {
                ForEach(0..<lead, id: \.self) { _ in Text(" ").font(.system(size: 8)) }
                ForEach(1...days, id: \.self) { d in
                    let today = current && cal.component(.day, from: Date()) == d
                    Text("\(d)").font(.system(size: 8, weight: today ? .bold : .regular))
                        .foregroundStyle(today ? Color.white : Color.primary)
                        .frame(width: 12, height: 12)
                        .background(today ? Color(.systemRed) : Color.clear, in: Circle())
                }
            }
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Monatsansicht (fortlaufend, mit zwei Fingern zoomen wie im iPhone-Kalender)

struct MonthScrollView: View {
    let store: CalStore
    @Binding var scrollTarget: String?
    let ns: Namespace.ID
    let zoomOut: () -> Void
    let zoomIn: (String) -> Void
    @State private var visibleMonth = String(Gym.iso(Date()).prefix(7))
    @State private var rowHeight: CGFloat = CGFloat(UserDefaults.standard.double(forKey: "cal.rowH") == 0 ? 58 : UserDefaults.standard.double(forKey: "cal.rowH"))
    @State private var pinchBase: CGFloat?
    private let months: [Date] = {
        let cal = Calendar.current
        let first = cal.date(from: cal.dateComponents([.year, .month], from: Date()))!
        return (-24...36).map { cal.date(byAdding: .month, value: $0, to: first)! }
    }()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(["M", "D", "M", "D", "F", "S", "S"][i]).font(.caption2.weight(.semibold))
                        .foregroundStyle(i >= 5 ? Color.secondary : Color.primary).frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 6)
            .background(.bar)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 18) {
                        ForEach(months, id: \.self) { m in
                            MonthBlock(store: store, month: m, rowHeight: rowHeight, ns: ns).id(String(Gym.iso(m).prefix(7)))
                                .onAppear { visibleMonth = String(Gym.iso(m).prefix(7)) }
                        }
                    }
                    .padding(.vertical, 10)
                }
                .onAppear { proxy.scrollTo(scrollTarget ?? String(Gym.iso(Date()).prefix(7)), anchor: .top); scrollTarget = nil }
                .onChange(of: scrollTarget) {
                    if let t = scrollTarget { withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) { proxy.scrollTo(t, anchor: .top) }; scrollTarget = nil }
                }
            }
        }
        .simultaneousGesture(
            MagnifyGesture()
                .onChanged { v in
                    let base = pinchBase ?? rowHeight
                    if pinchBase == nil { pinchBase = rowHeight }
                    rowHeight = min(150, max(46, base * v.magnification))
                }
                .onEnded { v in
                    let base = pinchBase ?? rowHeight
                    pinchBase = nil
                    UserDefaults.standard.set(Double(rowHeight), forKey: "cal.rowH")
                    // weit zusammengezogen: in die Jahresansicht; weit auseinander: in die Woche
                    if base * v.magnification < 40 { zoomOut() }
                    else if base * v.magnification > 175 {
                        let today = Gym.iso(Date())
                        zoomIn(today.hasPrefix(visibleMonth) ? today : visibleMonth + "-01")
                    }
                }
        )
        .animation(.interactiveSpring(response: 0.25, dampingFraction: 0.86), value: rowHeight)
        .sensoryFeedback(.impact(weight: .light), trigger: rowHeight > 90)
    }
}

struct MonthBlock: View {
    let store: CalStore
    let month: Date
    let rowHeight: CGFloat
    let ns: Namespace.ID

    var body: some View {
        let cal = Calendar.current
        let days = cal.range(of: .day, in: .month, for: month)!.count
        let lead = (cal.component(.weekday, from: month) + 5) % 7
        let isThisYear = cal.component(.year, from: month) == cal.component(.year, from: Date())
        let isThisMonth = cal.isDate(month, equalTo: Date(), toGranularity: .month)
        let colW = UIScreen.main.bounds.width / 7
        VStack(alignment: .leading, spacing: 6) {
            // Monatsname über dem 1. (wie im iPhone), aber immer einzeilig
            Text(month.formatted(isThisYear ? .dateTime.month(.wide) : .dateTime.month(.wide).year()))
                .font(.title2.bold())
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(isThisMonth ? Color(.systemRed) : Color.primary)
                .padding(.leading, min(CGFloat(lead) * colW + colW / 2 - 12, UIScreen.main.bounds.width - 190))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                ForEach(0..<lead, id: \.self) { _ in Color.clear.frame(height: rowHeight) }
                ForEach(1...days, id: \.self) { d in
                    let date = cal.date(byAdding: .day, value: d - 1, to: month)!
                    let di = Gym.iso(date)
                    NavigationLink(value: CalDayRef(day: di)) {
                        DayCell(day: d, isToday: cal.isDateInToday(date), weekend: (lead + d - 1) % 7 >= 5, height: rowHeight,
                                items: rowHeight > 84 ? store.items(on: di) : [], dots: rowHeight > 84 ? [] : store.hasItems(on: di))
                            .zoomSource(di, ns)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct DayCell: View {
    let day: Int
    let isToday: Bool
    let weekend: Bool
    let height: CGFloat
    let items: [DayItem]
    let dots: [Color]

    var body: some View {
        VStack(spacing: 3) {
            Divider()
            Text("\(day)")
                .font(.system(size: 17, weight: isToday ? .semibold : .regular))
                .foregroundStyle(isToday ? Color.white : (weekend ? Color.secondary : Color.primary))
                .frame(width: 30, height: 30)
                .background(isToday ? Color(.systemRed) : Color.clear, in: Circle())
            if items.isEmpty {
                HStack(spacing: 3) {
                    ForEach(dots.indices, id: \.self) { i in Circle().fill(dots[i]).frame(width: 6, height: 6) }
                }
                .frame(height: 6)
            } else {
                // vergrößert: Termin-Titel wie im iPhone-Kalender
                let fit = max(1, Int((height - 42) / 15))
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(items.prefix(fit)) { i in
                        Text(i.title).font(.system(size: 10, weight: .medium)).lineLimit(1)
                            .padding(.horizontal, 3).frame(maxWidth: .infinity, alignment: .leading)
                            .foregroundStyle(i.allDay ? Color.white : i.color)
                            .background(i.allDay ? i.color : i.color.opacity(0.14), in: RoundedRectangle(cornerRadius: 3))
                    }
                    if items.count > fit { Text("+\(items.count - fit)").font(.system(size: 9)).foregroundStyle(.secondary) }
                }
                .padding(.horizontal, 1)
            }
            Spacer(minLength: 0)
        }
        .frame(height: height)
        .contentShape(Rectangle())
        .transition(.opacity)
    }
}

// MARK: - Liste

struct CalListView: View {
    let store: CalStore
    @State private var query = ""

    var body: some View {
        let today = Calendar.current.startOfDay(for: Date())
        let days = (0..<120).map { Gym.iso(Calendar.current.date(byAdding: .day, value: $0, to: today)!) }
        let q = query.lowercased()
        List {
            ForEach(days, id: \.self) { di in
                let items = store.items(on: di).filter { q.isEmpty || $0.title.lowercased().contains(q) || ($0.location ?? "").lowercased().contains(q) }
                if !items.isEmpty {
                    Section(Gym.date(di).formatted(.dateTime.weekday(.wide).day().month(.wide).year())) {
                        ForEach(items) { i in
                            NavigationLink(value: i) { EventListRow(item: i) }
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .searchable(text: $query, prompt: "Suchen")
    }
}

struct EventListRow: View {
    let item: DayItem

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(item.color).frame(width: 4, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    if let done = item.reminderDone { Image(systemName: done ? "checkmark.circle.fill" : "circle").foregroundStyle(item.color) }
                    Text(item.title).font(.body.weight(.medium)).strikethrough(item.reminderDone == true)
                }
                if let l = item.location, !l.isEmpty { Text(l).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if item.allDay { Text("ganztägig").font(.caption).foregroundStyle(.secondary) }
                else {
                    Text(CalText.hm(item.start)).font(.subheadline)
                    Text(CalText.hm(item.end)).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}
