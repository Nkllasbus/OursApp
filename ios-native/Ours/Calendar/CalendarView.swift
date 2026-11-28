import SwiftUI
import UIKit

struct CalDayRef: Hashable { let day: String }

/// Kalender wie der iPhone-Kalender: Jahr ⇄ Monat (Zoom), Monat → Tag (Push), Liste mit Suche
struct CalendarView: View {
    @Environment(Session.self) private var session
    @Environment(GroupStore.self) private var groups
    @State private var store = CalStore()
    @State private var listMode = false
    @State private var newEvent: NewEventRef?
    @State private var showCalendars = false
    @State private var scrollTarget: String?
    @State private var creating = false
    @State private var yearLevel = false
    @State private var focusMonth = String(Gym.iso(Date()).prefix(7))
    @State private var visibleMonth = String(Gym.iso(Date()).prefix(7))
    @Namespace private var ns
    private let zoom = Animation.spring(response: 0.5, dampingFraction: 0.88)

    private var visibleYear: String { String(visibleMonth.prefix(4)) }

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
            } else {
                ZStack {
                    if yearLevel {
                        YearView(store: store, focusYear: Int(visibleYear) ?? Calendar.current.component(.year, from: Date()), ns: ns, focusMonth: focusMonth) { m in
                            focusMonth = String(Gym.iso(m).prefix(7))
                            scrollTarget = focusMonth
                            withAnimation(zoom) { yearLevel = false }
                        }
                        .transition(.opacity)
                    } else {
                        MonthScrollView(store: store, scrollTarget: $scrollTarget, visibleMonth: $visibleMonth, ns: ns, focusMonth: focusMonth) {
                            focusMonth = visibleMonth
                            withAnimation(zoom) { yearLevel = true }
                        }
                        .transition(.opacity)
                    }
                }
            }
        }
        // Titel nur für den Zurück-Knopf der Tagesansicht („‹ November“), oben steht er wie im iPhone nicht
        .navigationTitle(Gym.date(visibleMonth + "-01").formatted(.dateTime.month(.wide)))
        .navigationBarTitleDisplayMode(.inline)
        .tint(Color(.systemRed))
        .toolbar {
            ToolbarItem(placement: .principal) { Text("") }
            if !listMode && !yearLevel {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        focusMonth = visibleMonth
                        withAnimation(zoom) { yearLevel = true }
                    } label: {
                        HStack(spacing: 3) { Image(systemName: "chevron.left").fontWeight(.semibold); Text(visibleYear) }
                    }
                }
            }
            if listMode {
                ToolbarItem(placement: .topBarLeading) {
                    Button { withAnimation { listMode = false } } label: { HStack(spacing: 3) { Image(systemName: "chevron.left").fontWeight(.semibold); Text("Monat") } }
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let fam = store.families.first {
                    // Familie: nur die Termine einer Person
                    Menu {
                        Picker("Person", selection: Binding(get: { store.personFilter }, set: { store.personFilter = $0 })) {
                            Label("Alle", systemImage: "person.3").tag(String?.none)
                            ForEach(fam.persons) { p in
                                Label(p.id == store.uid ? "\(p.name) (ich)" : p.name, systemImage: "circle.fill").tag(Optional(p.id))
                            }
                        }
                    } label: {
                        if let p = store.personFilter.flatMap({ fam.person($0) }) {
                            PersonDot(name: p.name, color: p.color, size: 26)
                        } else { Image(systemName: "person.2.circle") }
                    }
                }
                if !listMode {
                    Button { withAnimation { listMode = true } } label: { Image(systemName: "magnifyingglass") }
                }
                Button { newEvent = NewEventRef(day: Gym.iso(Date()), minute: nil) } label: { Image(systemName: "plus") }
                    .disabled(store.editableCalendars.isEmpty)
            }
            ToolbarItemGroup(placement: .bottomBar) {
                Button("Heute") {
                    listMode = false
                    let t = String(Gym.iso(Date()).prefix(7))
                    if yearLevel { focusMonth = t; withAnimation(zoom) { yearLevel = false } }
                    scrollTarget = t
                }
                Spacer()
                Button("Kalender") { showCalendars = true }
                Spacer()
                Button("Eingang") { listMode = true }.disabled(true).opacity(0)
            }
        }
        .navigationDestination(for: CalDayRef.self) { r in DayView(store: store, initialDay: r.day) }
        .navigationDestination(for: DayItem.self) { i in EventDetailView(store: store, item: i) }
        .sheet(item: $newEvent) { r in EventEditView(store: store, event: nil, day: r.day, minute: r.minute) }
        .sheet(isPresented: $showCalendars) { CalendarsSheet(store: store) }
        .task {
            if let uid = session.uid { await store.start(uid: uid, name: session.name, groups: groups.groups) }
        }
        .onChange(of: groups.groups) { store.updateCalendars(groups.groups) }
    }
}

struct NewEventRef: Identifiable { let id = UUID(); let day: String; let minute: Int? }

// MARK: - Jahresansicht

struct YearView: View {
    let store: CalStore
    let focusYear: Int
    let ns: Namespace.ID
    let focusMonth: String
    let open: (Date) -> Void
    private let cols = Array(repeating: GridItem(.flexible(), spacing: 16), count: 3)

    var body: some View {
        let cal = Calendar.current, thisYear = cal.component(.year, from: Date())
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    ForEach((thisYear - 5)...(thisYear + 5), id: \.self) { y in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(String(y)).font(.system(size: 34, weight: .bold))
                                .foregroundStyle(y == thisYear ? Color(.systemRed) : Color.primary)
                            Divider()
                            LazyVGrid(columns: cols, alignment: .leading, spacing: 20) {
                                ForEach(1...12, id: \.self) { m in
                                    let d = cal.date(from: DateComponents(year: y, month: m, day: 1))!
                                    let key = String(Gym.iso(d).prefix(7))
                                    Button { open(d) } label: {
                                        MiniMonth(month: d)
                                            .matchedGeometryEffect(id: "m-" + key, in: ns, isSource: true)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .id(y)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 8)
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
        VStack(alignment: .leading, spacing: 5) {
            Text(month.formatted(.dateTime.month(.wide))).font(.system(size: 17, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(current ? Color(.systemRed) : Color.primary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 3) {
                ForEach(0..<lead, id: \.self) { _ in Text(" ").font(.system(size: 9)) }
                ForEach(1...days, id: \.self) { d in
                    let today = current && cal.component(.day, from: Date()) == d
                    Text("\(d)").font(.system(size: 9, weight: today ? .bold : .medium))
                        .foregroundStyle(today ? Color.white : Color.primary)
                        .frame(width: 13, height: 13)
                        .background(today ? Color(.systemRed) : Color.clear, in: Circle())
                }
            }
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Monatsansicht (fortlaufend wie im iPhone-Kalender)

struct MonthScrollView: View {
    let store: CalStore
    @Binding var scrollTarget: String?
    @Binding var visibleMonth: String
    let ns: Namespace.ID
    let focusMonth: String
    let zoomOut: () -> Void
    @State private var pinch: CGFloat = 1
    /// Zoomstufe der Monatsansicht: 0 = Punkte, 1 = Termine kurz, 2 = groß (2–3 Wochen auf dem Bildschirm)
    @AppStorage("cal.density") private var density = 0
    private let months: [Date] = {
        let cal = Calendar.current
        let first = cal.date(from: cal.dateComponents([.year, .month], from: Date()))!
        return (-36...48).map { cal.date(byAdding: .month, value: $0, to: first)! }
    }()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(["M", "D", "M", "D", "F", "S", "S"][i]).font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(i >= 5 ? Color.secondary : Color.primary).frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 5)
            .background(.bar)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 22) {
                        ForEach(months, id: \.self) { m in
                            let key = String(Gym.iso(m).prefix(7))
                            MonthBlock(store: store, month: m, density: density)
                                .matchedGeometryEffect(id: "m-" + key, in: ns, isSource: false)
                                .id(key)
                                .onAppear { visibleMonth = key }
                        }
                    }
                    .padding(.top, 8).padding(.bottom, 30)
                }
                .onAppear { proxy.scrollTo(scrollTarget ?? focusMonth, anchor: .top); scrollTarget = nil }
                .onChange(of: scrollTarget) {
                    if let t = scrollTarget { withAnimation(.spring(response: 0.45, dampingFraction: 0.9)) { proxy.scrollTo(t, anchor: .top) }; scrollTarget = nil }
                }
            }
            .scaleEffect(pinch, anchor: .center)
        }
        // zwei Finger auseinander: größer, Termine mit Namen (bis 2–3 Wochen pro Bildschirm)
        // zusammen: kleiner, ganz klein → Jahresansicht
        .simultaneousGesture(
            MagnifyGesture()
                .onChanged { v in pinch = min(1.08, max(0.85, v.magnification)) }
                .onEnded { v in
                    let anim = Animation.spring(response: 0.4, dampingFraction: 0.86)
                    if v.magnification > 1.12 && density < 2 { withAnimation(anim) { density += 1 } }
                    else if v.magnification < 0.88 { if density > 0 { withAnimation(anim) { density -= 1 } } else { zoomOut() } }
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { pinch = 1 }
                }
        )
        .sensoryFeedback(.impact(weight: .light), trigger: density)
    }
}

struct MonthBlock: View {
    let store: CalStore
    let month: Date
    var density = 0
    private var rowH: CGFloat {
        switch density {
        case 1: return 112
        case 2: return max(150, (UIScreen.main.bounds.height - 260) / 2.4)
        default: return 64
        }
    }

    var body: some View {
        let cal = Calendar.current
        let days = cal.range(of: .day, in: .month, for: month)!.count
        let lead = (cal.component(.weekday, from: month) + 5) % 7
        let isThisYear = cal.component(.year, from: month) == cal.component(.year, from: Date())
        let isThisMonth = cal.isDate(month, equalTo: Date(), toGranularity: .month)
        let colW = UIScreen.main.bounds.width / 7
        VStack(alignment: .leading, spacing: 4) {
            // Monatsname über dem 1., immer einzeilig
            Text(month.formatted(isThisYear ? .dateTime.month(.wide) : .dateTime.month(.wide).year()))
                .font(.system(size: 22, weight: .bold))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(isThisMonth ? Color(.systemRed) : Color.primary)
                .padding(.leading, max(8, min(CGFloat(lead) * colW + colW / 2 - 10, UIScreen.main.bounds.width - 190)))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                ForEach(0..<lead, id: \.self) { _ in Color.clear.frame(height: rowH) }
                ForEach(1...days, id: \.self) { d in
                    let date = cal.date(byAdding: .day, value: d - 1, to: month)!
                    let di = Gym.iso(date)
                    NavigationLink(value: CalDayRef(day: di)) {
                        DayCell(day: d, isToday: cal.isDateInToday(date), weekend: (lead + d - 1) % 7 >= 5,
                                items: density == 0 ? [] : store.items(on: di), count: density == 0 ? store.count(on: di) : 0,
                                density: density, height: rowH)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// Tag im Monat: Linie oben, Zahl; klein graue Punkte, größer die Termine mit Namen (wie im iPhone-Kalender)
struct DayCell: View {
    let day: Int
    let isToday: Bool
    let weekend: Bool
    var items: [DayItem] = []
    var count = 0
    var density = 0
    var height: CGFloat = 64

    var body: some View {
        VStack(spacing: density == 0 ? 4 : 2) {
            Rectangle().fill(Color(.separator)).frame(height: 0.5)
            Text("\(day)")
                .font(.system(size: density == 0 ? 19 : 16, weight: isToday ? .semibold : .regular))
                .foregroundStyle(isToday ? Color.white : (weekend ? Color.secondary : Color.primary))
                .frame(width: density == 0 ? 34 : 28, height: density == 0 ? 34 : 28)
                .background(isToday ? Color(.systemRed) : Color.clear, in: Circle())
            if density == 0 {
                HStack(spacing: 3) {
                    ForEach(0..<min(3, count), id: \.self) { _ in Circle().fill(Color(.systemGray3)).frame(width: 6, height: 6) }
                }
                .frame(height: 6)
            } else {
                let room = max(1, Int((height - 36) / (density == 2 ? 17 : 15)))
                let shown = items.count > room ? room - 1 : room
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(items.prefix(shown)) { i in chip(i) }
                    if items.count > shown { Text("+\(items.count - shown)").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary).padding(.leading, 3) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 1)
            }
            Spacer(minLength: 0)
        }
        .frame(height: height)
        .clipped()
        .contentShape(Rectangle())
    }

    /// ganztägig: farbiger Balken; mit Uhrzeit: Punkt + Name (bei groß mit Uhrzeit)
    @ViewBuilder private func chip(_ i: DayItem) -> some View {
        let fs: CGFloat = density == 2 ? 11 : 10
        if i.allDay {
            Text(i.title).font(.system(size: fs, weight: .semibold)).lineLimit(1)
                .foregroundStyle(i.color.opacity(1)).padding(.horizontal, 3).padding(.vertical, 1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(i.color.opacity(0.18), in: RoundedRectangle(cornerRadius: 3))
        } else {
            HStack(spacing: 2) {
                Circle().fill(i.color).frame(width: 5, height: 5)
                Text(i.title).font(.system(size: fs, weight: .medium)).lineLimit(1).foregroundStyle(.primary)
            }
            .strikethrough(i.reminderDone == true)
            .padding(.leading, 2)
            if density == 2 { Text(CalText.hm(i.start)).font(.system(size: 9)).foregroundStyle(.secondary).padding(.leading, 9).padding(.top, -2) }
        }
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
