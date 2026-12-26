import SwiftUI
import PhotosUI
import EventKit

/// The owner approves each phone read: the dates and calendars for a calendar read, or picks photos.
struct PhoneRequestSheet: View {
    let request: PhoneRequest
    var answer: (Bool, String?, String?, [[String: String]]?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var picked: [PhotosPickerItem] = []
    @State private var busy = false
    @State private var pickingFiles = false
    @State private var files: [PickedFile] = []

    var body: some View {
        VStack(spacing: 14) {
            BadgeIcon(ic: icon).padding(.top, 8)
            VStack(spacing: 6) {
                Text(title).tkFont(22, weight: .semibold).foregroundStyle(Color.ink)
                Text(detail).tkFont(16).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
                if let small { Text(small).tkFont(14).foregroundStyle(Color.faint).fixedSize(horizontal: false, vertical: true).padding(.top, 4) }
            }
            .multilineTextAlignment(.center)
            .padding(.bottom, 10)
            VStack(spacing: 2) {
                if request.tool == "phone_photos_pick" {
                    PhotosPicker(selection: $picked, maxSelectionCount: request.limit, matching: .images) {
                        Text(picked.isEmpty ? "Pick \(request.limit == 1 ? "a photo" : "up to \(request.limit) photos")" : "\(picked.count) picked")
                    }
                    .buttonStyle(SecondaryButtonStyle()).padding(.bottom, 8)
                }
                if request.tool == "phone_files_pick" {
                    Button(files.isEmpty ? "Pick \(request.limit == 1 ? "a file" : "up to \(request.limit) files")" : files.map(\.name).joined(separator: ", ")) { pickingFiles = true }
                        .buttonStyle(SecondaryButtonStyle()).padding(.bottom, 8)
                }
                Button { Task { await share() } } label: {
                    if busy { ProgressView() } else { Text(request.tool == "phone_contacts_pick" ? "Pick contacts" : request.tool == "phone_location_now" ? "Share my location now" : "Share") }
                }
                .buttonStyle(AccentButtonStyle())
                .disabled(busy || (request.tool == "phone_photos_pick" && picked.isEmpty) || (request.tool == "phone_files_pick" && files.isEmpty))
                Button("Don't share") { answer(false, nil, "The owner said no on the phone.", nil); dismiss() }.buttonStyle(TextButtonStyle())
            }
        }
        .padding(.horizontal, 20).padding(.top, 26).padding(.bottom, 8)
        .fitSheet(scrolls: false)
        .interactiveDismissDisabled(busy)
        .filePicker(isPresented: $pickingFiles, multiple: request.limit > 1) { f in files = Array(f.prefix(request.limit)) }
    }

    private var icon: String {
        switch request.tool {
        case "phone_calendar_events": return "calendar"
        case "phone_reminders_list": return "todo"
        case "phone_contacts_pick": return "person"
        case "phone_location_now": return "place"
        case "phone_files_pick": return "folder"
        default: return "photo"
        }
    }

    /// Exactly what gets shared.
    private var small: String? {
        switch request.tool {
        case "phone_calendar_events":
            let cals = PhoneTools.store.calendars(for: .event).map(\.title)
            return (cals.isEmpty ? "" : "From \(cals.joined(separator: ", ")). ") + "Only each event's title, times and calendar name are shared."
        case "phone_contacts_pick": return request.fields.isEmpty ? "Only each contact's name is shared." : "Shared for each contact: name, \(request.fields.joined(separator: ", "))."
        case "phone_location_now": return (request.inputBools["precise"] ?? false) ? "Shares your town and your position to about 10 metres, this once." : "Shares your town and your position to about 1 km, this once."
        case "phone_photos_pick": return "Saved into the app's files, without location data."
        case "phone_files_pick": return "Saved into the app's files with their names."
        default: return nil
        }
    }

    private var title: String {
        switch request.tool {
        case "phone_calendar_events": return "Share your calendar?"
        case "phone_reminders_list": return "Share your reminders?"
        case "phone_contacts_pick": return "Pick contacts for Rocket"
        case "phone_location_now": return "Share my location now?"
        case "phone_files_pick": return "Pick files for Rocket"
        default: return "Pick photos for Rocket"
        }
    }

    /// The AI's reason as a sentence: "To invite them to the club app." or "For your app."
    private var why: String {
        let r = (request.input["reason"] ?? "your app").trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        return (r.lowercased().hasPrefix("to ") ? r.capitalizedFirst : "For \(r)") + "."
    }

    private var detail: String {
        switch request.tool {
        case "phone_calendar_events":
            guard let range = PhoneTools.calendarRange(request) else { return "Rocket wants to read your calendar." }
            let (a, b) = range
            return "Rocket wants to read your events from \(a.formatted(date: .abbreviated, time: .omitted)) to \(b.addingTimeInterval(-1).formatted(date: .abbreviated, time: .omitted))."
        case "phone_reminders_list":
            return (request.inputBools["include_done"] ?? false) ? "Rocket wants to read all your reminders, including done ones." : "Rocket wants to read the reminders you haven't done yet."
        case "phone_contacts_pick":
            return "\(why) Pick up to \(request.limit)."
        default:
            return why
        }
    }

    private func share() async {
        busy = true
        defer { busy = false }
        if request.tool == "phone_photos_pick" {
            var files: [[String: String]] = []
            var total = 0
            for (i, item) in picked.enumerated() {
                guard let raw = try? await item.loadTransferable(type: Data.self), let jpg = PhoneTools.jpeg(raw) else { continue }
                // The build computer takes up to 5 MB per message.
                if total + jpg.count * 4 / 3 > 4_500_000 { break }
                total += jpg.count * 4 / 3
                files.append(["name": "photo-\(i + 1)", "b64": jpg.base64EncodedString()])
            }
            answer(true, nil, nil, files)
        } else if request.tool == "phone_files_pick" {
            var out: [[String: String]] = []
            var total = 0
            for f in files {
                // The build computer takes up to 5 MB per answer.
                if total + f.data.count * 4 / 3 > 4_500_000 { break }
                total += f.data.count * 4 / 3
                out.append(["name": f.name, "b64": f.data.base64EncodedString()])
            }
            if out.isEmpty { answer(false, nil, files.isEmpty ? "The owner picked no files." : "Those files are too big to send (5 MB at most).", nil) }
            else { answer(true, nil, nil, out) }
        } else if request.tool == "phone_contacts_pick" {
            let chosen = Array(await ContactPicking.shared.pick().prefix(request.limit))
            if chosen.isEmpty { answer(false, nil, "The owner picked no contacts.", nil) }
            else { answer(true, PhoneTools.describe(chosen, fields: request.fields), nil, nil) }
        } else if request.tool == "phone_location_now" {
            let precise = request.inputBools["precise"] ?? false
            if let l = await LocationOnce.shared.current(precise: precise) {
                answer(true, await LocationOnce.describe(l, precise: precise), nil, nil)
            } else {
                answer(false, nil, "The iPhone couldn't get a location (Location may be off for Rocket in Settings).", nil)
            }
        } else {
            let r = await PhoneTools.run(request)
            answer(r.ok, r.result, r.error, nil)
        }
        dismiss()
    }
}
