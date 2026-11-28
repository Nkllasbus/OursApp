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
                MonthScrollView(store: store, scrollTarget: $scrollTarget)
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .tint(Color(.systemRed))
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { listMode.toggle(); UserDefaults.standard.set(listMode, forKey: "cal.list") } label: {
                    Image(systemName: listMode ? "calendar" : "list.bullet")
                }
                Button { newEvent = NewEventRef(day: Gym.iso(Date()), minute: nil) } label: { Image(systemName: "plus") }
                    .disabled(store.calendars.isEmpty)
            }
            ToolbarItemGroup(placement: .bottomBar) {
                Button("Heute") { listMode = false; scrollTarget = String(Gym.iso(Date()).prefix(7)) }
                Spacer()
                Button("Kalender") { showCalendars = true }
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
        .refreshable { try? await Task.sleep(nanoseconds: 400_000_000) }
    }
}

struct NewEventRef: Identifiable { let id = UUID(); let day: String; let minute: Int? }

// MARK: - Monatsansicht (fortlaufend wie im iPhone-Kalender)

struct MonthScrollView: View {
    let store: CalStore
    @Binding var scrollTarget: String?
    private let months: [Date] = {
        let cal = Calendar.current
        let first = cal.date(from: cal.dateComponents([.year, .month], from: Date()))!
        return (-12...24).map { cal.date(byAdding: .month, value: $0, to: first)! }
    }()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(["M", "D", "M", "D", "F", "S", "S"].indices, id: \.self) { i in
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
                            MonthBlock(store: store, month: m).id(Gym.iso(m).prefix(7).description)
                        }
                    }
                    .padding(.vertical, 10)
                }
                .onAppear { proxy.scrollTo(String(Gym.iso(Date()).prefix(7)), anchor: .top) }
                .onChange(of: scrollTarget) {
                    if let t = scrollTarget { withAnimation { proxy.scrollTo(t, anchor: .top) }; scrollTarget = nil }
                }
            }
        }
    }
}

struct MonthBlock: View {
    let store: CalStore
    let month: Date

    var body: some View {
        let cal = Calendar.current
        let days = cal.range(of: .day, in: .month, for: month)!.count
        let lead = (cal.component(.weekday, from: month) + 5) % 7
        let isThisYear = cal.component(.year, from: month) == cal.component(.year, from: Date())
        let isThisMonth = cal.isDate(month, equalTo: Date(), toGranularity: .month)
        VStack(alignment: .leading, spacing: 6) {
            Text(month.formatted(isThisYear ? .dateTime.month(.wide) : .dateTime.month(.wide).year()))
                .font(.title2.bold())
                .foregroundStyle(isThisMonth ? Color(.systemRed) : Color.primary)
                .padding(.leading, CGFloat(lead) * (UIScreen.main.bounds.width / 7) + 12)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                ForEach(0..<lead, id: \.self) { _ in Color.clear.frame(height: 56) }
                ForEach(1...days, id: \.self) { d in
                    let date = cal.date(byAdding: .day, value: d - 1, to: month)!
                    let di = Gym.iso(date)
                    NavigationLink(value: CalDayRef(day: di)) {
                        DayCell(day: d, isToday: cal.isDateInToday(date), weekend: (lead + d - 1) % 7 >= 5, dots: store.hasItems(on: di))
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
    let dots: [Color]

    var body: some View {
        VStack(spacing: 4) {
            Divider()
            Text("\(day)")
                .font(.system(size: 18, weight: isToday ? .semibold : .regular))
                .foregroundStyle(isToday ? Color.white : (weekend ? Color.secondary : Color.primary))
                .frame(width: 32, height: 32)
                .background(isToday ? Color(.systemRed) : Color.clear, in: Circle())
            HStack(spacing: 3) {
                ForEach(dots.indices, id: \.self) { i in Circle().fill(dots[i]).frame(width: 6, height: 6) }
            }
            .frame(height: 6)
            Spacer(minLength: 0)
        }
        .frame(height: 56)
        .contentShape(Rectangle())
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
