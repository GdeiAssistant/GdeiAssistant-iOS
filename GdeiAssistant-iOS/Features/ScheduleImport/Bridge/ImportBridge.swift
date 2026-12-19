import Foundation

enum ImportDialog: Equatable {
    case alert(title: String, content: String, confirm: String?, cancel: String?)
    case prompt(title: String, tip: String, initial: String, validator: String?)
    case selection(title: String, items: [String], selected: Int)

    fileprivate func validate(_ answer: BridgeValue) throws {
        switch (self, answer) {
        case (.alert, .boolean), (.prompt, .null), (.selection, .null): break
        case (.prompt, .text(let value)): try requireImport(value.utf16.count <= 4096, .tooLarge)
        case (.selection(_, let items, _), .index(let index)): try requireImport(items.indices.contains(index))
        default: throw ImportFailure.invalidArgument
        }
    }
}

enum BridgeValue: Equatable {
    case null, boolean(Bool), text(String), index(Int)
}

struct BridgeReply: Equatable {
    let id: Int
    var value: BridgeValue = .null
    var error: ImportFailure?
}

@MainActor
protocol ImportUI: AnyObject {
    func toast(_ text: String)
    func present(_ dialog: ImportDialog, answer: @escaping (BridgeValue) -> Void)
    func completed(_ session: ImportSession)
}

@MainActor
final class ImportBridge {
    private let ui: ImportUI
    private var pending: UUID?
    private(set) var session = ImportSession()

    init(ui: ImportUI) { self.ui = ui }
    nonisolated deinit {}

    func call(_ method: String, argsJSON: String, id: Int, reply: @escaping (BridgeReply) -> Void) {
        do {
            try requireImport(!session.completed, .completed)
            try requireImport(method.utf16.count <= 64 && id >= 0 && id <= Int(Int32.max))
            let qualified = method.hasPrefix("window.") ? String(method.dropFirst(7)) : method
            let name = qualified.components(separatedBy: ".").last ?? ""
            let sync = name == "showToast" || name == "notifyTaskCompletion"
            let suffix = sync ? "Bridge" : "BridgePromise"
            try requireImport(qualified == name || qualified == "Android\(suffix).\(name)" ||
                qualified == "shiguang\(suffix).\(name)", .unknownMethod)
            let args = try ImportJSON.parse(argsJSON).array(4)
            if name == "showToast" {
                try requireImport(args.count == 1)
                ui.toast(try args[0].text())
                reply(BridgeReply(id: id))
                return
            }
            try requireImport(pending == nil, .busy)
            switch name {
            case "notifyTaskCompletion":
                try requireImport(args.isEmpty)
                session.completed = true
                ui.completed(session)
                reply(BridgeReply(id: id))
            case "showAlert", "showPrompt", "showSingleSelection":
                let dialog = try request(name, args)
                let token = UUID()
                pending = token
                ui.present(dialog) { [weak self] answer in
                    guard let self, self.pending == token else { return }
                    self.pending = nil
                    do {
                        try dialog.validate(answer)
                        reply(BridgeReply(id: id, value: answer))
                    } catch {
                        reply(BridgeReply(id: id, error: error as? ImportFailure ?? .invalidArgument))
                    }
                }
            case "saveImportedCourses", "savePresetTimeSlots", "saveCourseConfig", "saveComboSchedule":
                try requireImport(args.count == 1)
                try save(name, args[0].text(ImportJSON.limit))
                reply(BridgeReply(id: id, value: .boolean(true)))
            default: throw ImportFailure.unknownMethod
            }
        } catch {
            reply(BridgeReply(id: id, error: error as? ImportFailure ?? .invalidArgument))
        }
    }

    private func save(_ name: String, _ payload: String) throws {
        switch name {
        case "saveImportedCourses":
            session.courses = try ImportParser.courses(.parse(payload))
        case "savePresetTimeSlots":
            try requireImport(session.comboSchedule == nil, .baseLocked)
            session.timeSlots = try ImportParser.slots(.parse(payload))
        case "saveCourseConfig":
            session.config = try ImportParser.config(.parse(payload), previous: session.config)
        case "saveComboSchedule":
            try requireImport(!session.timeSlots.isEmpty, .missingBase)
            session.comboSchedule = try ImportParser.combo(.parse(payload), base: session.timeSlots)
        default: throw ImportFailure.unknownMethod
        }
    }

    private func request(_ name: String, _ args: [ImportJSON]) throws -> ImportDialog {
        try requireImport(args.count >= 2)
        let title = try args[0].text()
        switch name {
        case "showAlert":
            return try .alert(title: title, content: args[1].text(),
                confirm: args.count >= 3 ? args[2].text() : nil, cancel: args.count == 4 ? args[3].text() : nil)
        case "showPrompt":
            try requireImport(args.count >= 3)
            return try .prompt(title: title, tip: args[1].text(), initial: args[2].text(),
                               validator: args.count == 4 ? args[3].optionalText() : nil)
        default:
            try requireImport(args.count <= 3)
            let items = try ImportJSON.parse(args[1].text(ImportJSON.limit)).array(256).map { try $0.text() }
            let index = try args.count == 3 ? args[2].integer() : -1
            try requireImport(!items.isEmpty && index >= -1 && index < items.count)
            return .selection(title: title, items: items, selected: index)
        }
    }
}

extension ImportBridge {
    func receive(_ wire: String, reply: @escaping (BridgeReply) -> Void) {
        guard wire.utf16.count <= ImportJSON.limit + 80 else {
            reply(BridgeReply(id: 0, error: .tooLarge))
            return
        }
        let parts = wire.split(separator: "\n", maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count == 3, let id = Int32(parts[0]) else {
            reply(BridgeReply(id: 0, error: .invalidArgument))
            return
        }
        call(String(parts[1]), argsJSON: String(parts[2]), id: Int(id), reply: reply)
    }
}
