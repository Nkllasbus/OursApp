import SwiftUI
import UIKit
import UserNotifications

// MARK: - Ereignis ansehen (wie im iPhone-Kalender)

struct EventDetailView: View {
    let store: CalStore
    let item: DayItem
    @Environment(\.dismiss) private var dismiss
    @State private var edit = false
    @State private var confirmDelete = false

    private var event: CalEvent? {
        guard let e = item.ours, !item.hidden else { return nil }
        return store.events[e.sid]?[e.id] ?? e
    }
    private var day: String { Gym.iso(item.start) }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        if let e = event, e.isReminder {
                            Button { store.toggleDone(e, on: day) } label: {
                                Image(systemName: e.doneOn.contains(day) ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(item.color)
                            }
                            .buttonStyle(.plain)
                        }
                        Text(event?.title ?? item.title).font(.title2.bold())
                    }
                    if let l = event?.loc ?? item.location, !l.isEmpty { Text(l).foregroundStyle(.secondary) }
                    Text(dateText).padding(.top, 6)
                    if let r = event?.rep { Text(r.text + (r.until.map { " bis \(Gym.date($0).formatted(.dateTime.day().month().year()))" } ?? "")).foregroundStyle(.secondary) }
                }
                .padding(.vertical, 4)
            }
            Section {
                HStack {
                    Text("Kalender")
                    Spacer()
                    Circle().fill(item.color).frame(width: 10, height: 10)
                    Text(item.calendarName).foregroundStyle(.secondary)
                }
                if let e = event {
                    let mine = e.alerts[store.uid] ?? []
                    HStack { Text("Hinweis"); Spacer(); Text(mine.isEmpty ? "Ohne" : CalText.alertText(mine[0], allDay: !e.timed)).foregroundStyle(.secondary) }
                    if mine.count > 1 { HStack { Text("Zweiter Hinweis"); Spacer(); Text(CalText.alertText(mine[1], allDay: !e.timed)).foregroundStyle(.secondary) } }
                }
            }
            if let e = event, let g = store.calendar(e.sid)?.family, !e.who.isEmpty || e.bring != nil || e.fetch != nil {
                Section("Familie") {
                    if !e.who.isEmpty {
                        HStack {
                            Text("Für")
                            Spacer()
                            ForEach(e.who.compactMap { g.person($0) }) { p in
                                HStack(spacing: 4) { PersonDot(name: p.name, color: p.color, size: 22); Text(p.name).foregroundStyle(.secondary) }
                            }
                        }
                    }
                    if let b = e.bring.flatMap({ g.person($0) }) { LabeledContent("Bringt hin", value: b.id == store.uid ? "Du" : b.name) }
                    if let f = e.fetch.flatMap({ g.person($0) }) { LabeledContent("Holt ab", value: f.id == store.uid ? "Du" : f.name) }
                    if e.priv { Label("Privat – Kinder sehen nur „Belegt“", systemImage: "lock.fill").font(.subheadline).foregroundStyle(.secondary) }
                }
            }
            if let u = event?.url, let url = URL(string: u.hasPrefix("http") ? u : "https://" + u) {
                Section("URL") { Link(u, destination: url) }
            }
            if let n = event?.note, !n.isEmpty {
                Section("Notizen") { Text(n) }
            }
            if item.hidden {
                Section { Label("Privater Termin", systemImage: "lock.fill").foregroundStyle(.secondary) }
            } else if item.holiday {
                Section { Text(item.calendarName.hasPrefix("Feiertag") ? "Gesetzlicher Feiertag" : "Schulferien").foregroundStyle(.secondary) }
            } else if event == nil {
                Section {
                    Button("Im Kalender öffnen") {
                        if let url = URL(string: "calshow:\(item.start.timeIntervalSinceReferenceDate)") { UIApplication.shared.open(url) }
                    }
                } footer: { Text("Dieses Ereignis stammt aus deinem iPhone-Kalender.") }
            } else if let e = event, store.canEdit(e.sid) {
                Section {
                    Button(e.isReminder ? "Erinnerung löschen" : "Ereignis löschen", role: .destructive) { confirmDelete = true }
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .navigationTitle(event?.isReminder == true ? "Erinnerung" : "Ereignisdetails")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let e = event, store.canEdit(e.sid) {
                ToolbarItem(placement: .topBarTrailing) { Button("Bearbeiten") { edit = true } }
            }
        }
        .sheet(isPresented: $edit) { if let e = event { EventEditView(store: store, event: e, day: day, minute: nil) } }
        .confirmationDialog(event?.rep != nil ? "Dies ist ein wiederholtes Ereignis." : "Möchtest du dieses Ereignis wirklich löschen?",
                            isPresented: $confirmDelete, titleVisibility: .visible) {
            if let e = event {
                if e.rep != nil {
                    Button("Nur dieses Ereignis löschen", role: .destructive) { store.delete(e, mode: "one", on: day); dismiss() }
                    Button("Alle zukünftigen Ereignisse löschen", role: .destructive) { store.delete(e, mode: "future", on: day); dismiss() }
                } else {
                    Button("Ereignis löschen", role: .destructive) { store.delete(e, mode: "all", on: day); dismiss() }
                }
            }
        }
    }

    private var dateText: String {
        let d = item.start.formatted(.dateTime.weekday(.wide).day().month(.wide).year())
        if item.allDay {
            let last = Calendar.current.date(byAdding: .day, value: -1, to: item.end)!
            return Calendar.current.isDate(last, inSameDayAs: item.start) ? "\(d)\nganztägig"
                : "ganztägig von \(item.start.formatted(.dateTime.day().month().year()))\nbis \(last.formatted(.dateTime.day().month().year()))"
        }
        if Calendar.current.isDate(item.start, inSameDayAs: item.end) { return "\(d)\nvon \(CalText.hm(item.start)) bis \(CalText.hm(item.end))" }
        return "von \(CalText.hm(item.start)), \(item.start.formatted(.dateTime.day().month()))\nbis \(CalText.hm(item.end)), \(item.end.formatted(.dateTime.day().month()))"
    }
}

// MARK: - Neues Ereignis / bearbeiten (wie im iPhone-Kalender)

struct EventEditView: View {
    let store: CalStore
    let event: CalEvent?
    let day: String
    let minute: Int?
    @Environment(\.dismiss) private var dismiss
    @State private var filled = false
    @State private var reminder = false
    @State private var title = ""
    @State private var loc = ""
    @State private var allDay = false
    @State private var start = Date()
    @State private var end = Date()
    @State private var repeatKey = "none"
    @State private var hasUntil = false
    @State private var until = Date()
    @State private var calSid = ""
    @State private var alert1: Int? = nil
    @State private var alert2: Int? = nil
    @State private var url = ""
    @State private var note = ""
    @State private var confirmDelete = false
    @State private var who: Set<String> = []
    @State private var bring: String? = nil
    @State private var fetch: String? = nil
    @State private var priv = false

    private var family: OursGroup? { store.calendar(calSid)?.family }
    private static let repeats: [(String, String)] = [("none", "Nie"), ("day", "Jeden Tag"), ("week", "Jede Woche"), ("week2", "Alle 2 Wochen"),
                                                      ("month", "Jeden Monat"), ("year", "Jedes Jahr")]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Art", selection: $reminder) {
                        Text("Ereignis").tag(false)
                        Text("Erinnerung").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                Section {
                    TextField("Titel", text: $title)
                    if !reminder { TextField("Ort oder Videoanruf", text: $loc) }
                }
                Section {
                    Toggle("Ganztägig", isOn: $allDay)
                    DatePicker(reminder ? "Datum" : "Beginn", selection: $start, displayedComponents: allDay ? [.date] : [.date, .hourAndMinute])
                    if !reminder {
                        DatePicker("Ende", selection: $end, in: start..., displayedComponents: allDay ? [.date] : [.date, .hourAndMinute])
                    }
                }
                Section {
                    Picker("Wiederholen", selection: $repeatKey) {
                        ForEach(Array(Self.repeats.enumerated()), id: \.offset) { _, r in Text(r.1).tag(r.0) }
                        if !Self.repeats.contains(where: { $0.0 == repeatKey }) { Text(event?.rep?.text ?? "Eigene").tag(repeatKey) }
                    }
                    .pickerStyle(.navigationLink)
                    if repeatKey != "none" {
                        Toggle("Wiederholung beenden", isOn: $hasUntil)
                        if hasUntil { DatePicker("Am", selection: $until, in: start..., displayedComponents: .date) }
                    }
                }
                Section {
                    Picker("Kalender", selection: $calSid) {
                        ForEach(store.editableCalendars) { c in
                            Label { Text(c.name) } icon: { Image(systemName: "circle.fill").foregroundStyle(c.color) }.tag(c.sid)
                        }
                    }
                    .pickerStyle(.navigationLink)
                }
                if let g = family {
                    Section {
                        ForEach(g.persons) { p in
                            Button {
                                if who.contains(p.id) { who.remove(p.id) } else { who.insert(p.id) }
                            } label: {
                                HStack(spacing: 10) {
                                    PersonDot(name: p.name, color: p.color, size: 28)
                                    Text(p.id == store.uid ? "\(p.name) (ich)" : p.name).foregroundStyle(.primary)
                                    Spacer()
                                    if who.contains(p.id) { Image(systemName: "checkmark").foregroundStyle(.tint).fontWeight(.semibold) }
                                }
                            }
                        }
                    } header: { Text("Für wen?") } footer: {
                        Text("Bei einer Person bekommt der Termin ihre Farbe. Oben im Kalender kannst du nach Person filtern.")
                    }
                    if !reminder && !allDay {
                        Section {
                            personPicker("Wer bringt hin?", $bring, g)
                            personPicker("Wer holt ab?", $fetch, g)
                        } footer: { Text("Diese Person wird 30 Minuten vorher (Abholen: 15 Minuten vor Ende) erinnert.") }
                    }
                    if g.role(of: store.uid) != .child {
                        Section {
                            Toggle("Privat", isOn: $priv)
                        } footer: { Text("Kinder sehen dann nur „Belegt“ – z. B. für Geschenke-Kauf oder Elternabend.") }
                    }
                }
                Section {
                    alertPicker("Hinweis", $alert1)
                    if alert1 != nil { alertPicker("Zweiter Hinweis", $alert2) }
                }
                Section {
                    TextField("URL", text: $url).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Notizen", text: $note, axis: .vertical).lineLimit(3...8)
                }
                if event != nil {
                    Section {
                        Button(reminder ? "Erinnerung löschen" : "Ereignis löschen", role: .destructive) { confirmDelete = true }.frame(maxWidth: .infinity)
                    }
                }
            }
            .navigationTitle(event == nil ? (reminder ? "Neue Erinnerung" : "Neues Ereignis") : (reminder ? "Erinnerung bearbeiten" : "Ereignis bearbeiten"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(event == nil ? "Hinzufügen" : "Fertig") { save() }.bold()
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty || calSid.isEmpty)
                }
            }
            .onChange(of: start) { old, new in
                // Ende mitverschieben wie im iPhone-Kalender
                let dur = end.timeIntervalSince(old)
                end = new.addingTimeInterval(max(allDay ? 0 : 900, dur))
            }
            .confirmationDialog("Löschen?", isPresented: $confirmDelete, titleVisibility: .hidden) {
                if let e = event {
                    if e.rep != nil {
                        Button("Nur dieses Ereignis löschen", role: .destructive) { store.delete(e, mode: "one", on: day); dismiss() }
                        Button("Alle zukünftigen Ereignisse löschen", role: .destructive) { store.delete(e, mode: "future", on: day); dismiss() }
                    }
                    Button(e.rep != nil ? "Alle Ereignisse löschen" : "Löschen", role: .destructive) { store.delete(e, mode: "all", on: day); dismiss() }
                }
            }
            .onAppear(perform: fill)
        }
        .tint(Color(.systemRed))
    }

    private func personPicker(_ title: String, _ sel: Binding<String?>, _ g: OursGroup) -> some View {
        Picker(title, selection: sel) {
            Text("Niemand").tag(String?.none)
            ForEach(g.persons.filter { $0.role != .child || ($0.age ?? 0) >= 14 }) { p in
                Text(p.id == store.uid ? "\(p.name) (ich)" : p.name).tag(Optional(p.id))
            }
        }
    }

    private func alertPicker(_ title: String, _ sel: Binding<Int?>) -> some View {
        Picker(title, selection: sel) {
            ForEach(Array((allDay ? CalText.alertsDay : CalText.alertsTimed).enumerated()), id: \.offset) { _, a in Text(a.1).tag(a.0) }
        }
        .pickerStyle(.navigationLink)
    }

    /// nur beim ersten Öffnen füllen (nach einer Auswahl-Liste erscheint das Formular erneut)
    private func fill() {
        guard !filled else { return }
        filled = true
        let ed = store.editableCalendars
        calSid = event?.sid ?? ed.first(where: { !store.hidden.contains($0.sid) && $0.family != nil })?.sid
            ?? ed.first(where: { !store.hidden.contains($0.sid) })?.sid ?? ed.first?.sid ?? ""
        if event == nil, let p = store.personFilter { who = [p] }
        if let e = event {
            reminder = e.isReminder; title = e.title; loc = e.loc ?? ""; allDay = !e.timed
            let st = e.occurrenceStart(touching: day)
            start = e.startDate(on: e.rep == nil ? e.date : st)
            end = e.timed ? e.endDate(on: e.rep == nil ? e.date : st) : Calendar.current.date(byAdding: .day, value: -1, to: e.endDate(on: e.rep == nil ? e.date : st))!
            if let r = e.rep {
                repeatKey = r.f == "week" && r.n == 2 && r.days.count <= 1 ? "week2" : (r.n == 1 && (r.f != "week" || r.days.count <= 1) ? r.f : "custom")
                if let u = r.until { hasUntil = true; until = Gym.date(u) }
            }
            let mine = e.alerts[store.uid] ?? []
            alert1 = mine.first; alert2 = mine.count > 1 ? mine[1] : nil
            url = e.url ?? ""; note = e.note ?? ""
            who = Set(e.who); bring = e.bring; fetch = e.fetch; priv = e.priv
        } else {
            let base = Gym.date(day)
            let m = minute ?? {
                let now = Calendar.current.dateComponents([.hour], from: Date())
                return Calendar.current.isDateInToday(base) ? min(23, (now.hour ?? 9) + 1) * 60 : 9 * 60
            }()
            start = Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: base) ?? base
            end = start.addingTimeInterval(3600)
            until = Calendar.current.date(byAdding: .month, value: 3, to: start) ?? start
        }
    }

    private func save() {
        let hm: (Date) -> String = { d in
            let c = Calendar.current.dateComponents([.hour, .minute], from: d)
            return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
        }
        var e = event ?? CalEvent(id: CalStore.newID(), sid: calSid, title: "", loc: nil, date: "", end: nil, allDay: false, start: nil,
                                  endTime: nil, rep: nil, col: nil, note: nil, url: nil, skip: [], by: store.uid, at: DB.nowMs,
                                  isReminder: false, doneOn: [], alerts: [:], raw: [:])
        let keepOldStart = event?.rep != nil
        e.title = title.trimmingCharacters(in: .whitespaces)
        e.isReminder = reminder
        e.loc = reminder ? nil : loc.trimmingCharacters(in: .whitespaces)
        e.allDay = allDay
        // bei Wiederholungen bleibt der Anfang der Serie, nur Uhrzeiten ändern sich
        if !keepOldStart || event == nil { e.date = Gym.iso(start) }
        e.start = allDay ? nil : hm(start)
        let endDay = Gym.iso(reminder ? start : end)
        e.end = (!reminder && endDay > Gym.iso(start)) ? Gym.iso(Calendar.current.date(byAdding: .day, value: Gym.dayNumber(endDay) - Gym.dayNumber(Gym.iso(start)), to: Gym.date(e.date))!) : nil
        e.endTime = (allDay || reminder) ? nil : hm(end)
        switch repeatKey {
        case "none": e.rep = nil
        case "week2": e.rep = CalRepeat(f: "week", n: 2, days: [Gym.weekday(e.date)], until: hasUntil ? Gym.iso(until) : nil)
        case "custom": var r = event?.rep; r?.until = hasUntil ? Gym.iso(until) : nil; e.rep = r
        default: e.rep = CalRepeat(f: repeatKey, n: 1, days: repeatKey == "week" ? [Gym.weekday(e.date)] : [], until: hasUntil ? Gym.iso(until) : nil)
        }
        var mine: [Int] = []
        if let a = alert1 { mine.append(a); if let b = alert2 { mine.append(b) } }
        e.alerts[store.uid] = mine.isEmpty ? nil : mine
        e.url = url.trimmingCharacters(in: .whitespaces)
        e.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        e.who = family == nil ? [] : who.sorted()
        e.bring = family == nil || allDay || reminder ? nil : bring
        e.fetch = family == nil || allDay || reminder ? nil : fetch
        e.priv = family != nil && priv
        store.save(e, newSid: calSid, isNew: event == nil)
        if !mine.isEmpty { UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in } }
        dismiss()
    }
}

// MARK: - Kalender auswählen (Ours + iPhone)

struct CalendarsSheet: View {
    let store: CalStore
    @Environment(GroupStore.self) private var groups
    @Environment(\.dismiss) private var dismiss
    @State private var asking = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(store.calendars) { c in
                        Button {
                            if store.hidden.contains(c.sid) { store.hidden.remove(c.sid) } else { store.hidden.insert(c.sid) }
                        } label: {
                            HStack {
                                Image(systemName: store.hidden.contains(c.sid) ? "circle" : "checkmark.circle.fill").foregroundStyle(c.color).font(.title3)
                                Text(c.name).foregroundStyle(.primary)
                            }
                        }
                    }
                } header: {
                    Text("Ours")
                } footer: {
                    Text("Jede Gruppe (Paar, Familie, WG) hat ihren eigenen Kalender in ihrer Farbe. Gruppen verwaltest du unter Du → Gruppen.")
                }
                if let fam = store.families.first {
                    Section {
                        if fam.canManage(store.uid) {
                            Picker("Bundesland", selection: Binding(get: { fam.state ?? "" }, set: { groups.setState(fam, $0.isEmpty ? nil : $0) })) {
                                Text("Keins").tag("")
                                ForEach(Holidays.states, id: \.0) { Text($0.1).tag($0.0) }
                            }
                        }
                        if let st = fam.state {
                            Button {
                                if store.hidden.contains("holidays") { store.hidden.remove("holidays") } else { store.hidden.insert("holidays") }
                            } label: {
                                HStack {
                                    Image(systemName: store.holidaysShown ? "checkmark.circle.fill" : "circle").foregroundStyle(Color(hex: 0x3F9467)).font(.title3)
                                    Text("Feiertage & Schulferien (\(Holidays.name(st)))").foregroundStyle(.primary)
                                }
                            }
                        }
                    } header: { Text("Familie") } footer: {
                        Text("Feiertage und Schulferien für „\(fam.name)“. Das Bundesland legen Eltern fest; es gilt für die ganze Familie.")
                    }
                }
                if store.ekAccess {
                    Section {
                        Toggle("Ours-Termine im iPhone-Kalender", isOn: Binding(get: { store.exportOn }, set: { store.exportOn = $0 }))
                    } footer: {
                        Text("Legt im iPhone-Kalender je Ours-Kalender einen eigenen Kalender „Ours · …“ in seiner Farbe an und hält ihn aktuell. Hinweise kommen dann vom iPhone-Kalender.")
                    }
                    let sources = Dictionary(grouping: store.ekCalendars, by: { $0.source.title }).sorted { $0.key < $1.key }
                    ForEach(sources, id: \.key) { src, cals in
                        Section(src) {
                            ForEach(cals, id: \.calendarIdentifier) { c in
                                Button {
                                    if store.ekShown.contains(c.calendarIdentifier) { store.ekShown.remove(c.calendarIdentifier) } else { store.ekShown.insert(c.calendarIdentifier) }
                                    store.ekVersion += 1
                                } label: {
                                    HStack {
                                        Image(systemName: store.ekShown.contains(c.calendarIdentifier) ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(Color(cgColor: c.cgColor)).font(.title3)
                                        Text(c.title).foregroundStyle(.primary)
                                    }
                                }
                            }
                        }
                    }
                } else {
                    Section {
                        Button {
                            asking = true
                            Task { _ = await store.requestEK(); asking = false }
                        } label: {
                            Label("iPhone-Kalender verbinden", systemImage: "calendar.badge.plus")
                        }
                        .disabled(asking)
                    } footer: {
                        Text("Zeigt Termine aus iCloud, Google oder deinem Arbeitskalender in Ours an, und auf Wunsch deine Ours-Termine im iPhone-Kalender.")
                    }
                }
            }
            .navigationTitle("Kalender")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
        .tint(Color(.systemRed))
    }
}
