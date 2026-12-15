//
// File: DigiScope/Connector/ConnectorPolicy.swift
// Description: The only place a connector call is classified (Design/Mac-Local-Connector.md §4.1, following the
//              Safari Agent rule "one policy, one classifier"): unknown tool, refused class, Stop switched on,
//              arguments outside the catalogue's rules -> refused with a code and a reason; an "asks" tool -> ask
//              in the app; otherwise run, with the arguments filled in from the catalogue's defaults. The hosted
//              relay (later) applies only context-free checks and never re-derives this. Pure Foundation.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-05)
// Created: 2026-12-15
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-06): number and
//               boolean arguments, "at least one of" (apply_edit)
//

import Foundation

enum ConnectorDecision: Equatable {
    /// Runs, with these checked arguments (defaults filled in).
    case run(ConnectorArguments)
    /// Asks in the app first (Allow / Don't allow).
    case ask(ConnectorArguments)
    /// Never runs. `code` is machine-readable, `reason` is for the user.
    case refuse(code: String, reason: String)

    /// For the always-on log line and the response's _meta. An asked call's answer then says how it was
    /// answered ("asked:allowed", "asked:refused", "asked:timeout", "asked:stopped").
    var logText: String {
        switch self {
        case .run: return "ran"
        case .ask: return "asks"
        case .refuse(let code, _): return "refused:\(code)"
        }
    }
}

/// Checked arguments, by type (the catalogue's rules have no other types).
struct ConnectorArguments: Equatable {
    var strings: [String: String] = [:]
    var integers: [String: Int] = [:]
    var numbers: [String: Double] = [:]
    var booleans: [String: Bool] = [:]
}

enum ConnectorPolicy {
    /// - Parameters:
    ///   - name: the tool name as the client sent it.
    ///   - arguments: the client's "arguments" value (nil when absent).
    ///   - stopped: the app's Stop switch.
    static func decide(tool name: String, arguments: Any?, stopped: Bool) -> ConnectorDecision {
        guard let tool = ConnectorCatalog.tool(named: name) else {
            return .refuse(code: "unknown_tool", reason: "justScope has no tool named \"\(name.prefix(60))\".")
        }
        if tool.toolClass == .refused {
            return .refuse(code: "not_for_assistants", reason: tool.refusal)
        }
        if stopped {
            return .refuse(code: "stopped", reason: "Assistants are stopped in justScope. Switch them on again in justScope to continue.")
        }
        let given: [String: Any]
        if arguments == nil || arguments is NSNull {
            given = [:]
        } else if let dict = arguments as? [String: Any] {
            given = dict
        } else {
            return .refuse(code: "bad_arguments", reason: "Arguments must be an object.")
        }
        let known = Set(tool.arguments.map(\.name))
        if let extra = given.keys.sorted().first(where: { !known.contains($0) }) {
            return .refuse(code: "bad_arguments", reason: "\(tool.name) has no argument \"\(extra.prefix(40))\".")
        }
        for r in tool.required where given[r] == nil {
            return .refuse(code: "bad_arguments", reason: "\(tool.name) needs \"\(r)\".")
        }
        if !tool.requiresAnyOf.isEmpty && !tool.requiresAnyOf.contains(where: { given[$0] != nil }) {
            return .refuse(code: "bad_arguments", reason: "\(tool.name) needs at least one of: \(tool.requiresAnyOf.joined(separator: ", ")).")
        }
        var checked = ConnectorArguments()
        for a in tool.arguments {
            let value = given[a.name]
            switch a.rule {
            case .choice(let values, let d):
                guard let value else {
                    if let d { checked.strings[a.name] = d }
                    continue
                }
                guard let s = value as? String, values.contains(s) else {
                    return .refuse(code: "bad_arguments", reason: "\"\(a.name)\" must be one of: \(values.joined(separator: ", ")).")
                }
                checked.strings[a.name] = s
            case .integer(let lo, let hi, let d):
                guard let value else { checked.integers[a.name] = d; continue }
                guard let n = integer(value), n >= lo, n <= hi else {
                    return .refuse(code: "bad_arguments", reason: "\"\(a.name)\" must be a whole number from \(lo) to \(hi).")
                }
                checked.integers[a.name] = n
            case .number(let lo, let hi):
                guard let value else { continue }
                guard let x = number(value), x >= lo, x <= hi else {
                    return .refuse(code: "bad_arguments", reason: "\"\(a.name)\" must be a number from \(Self.text(lo)) to \(Self.text(hi)).")
                }
                checked.numbers[a.name] = x
            case .boolean:
                guard let value else { continue }
                guard let n = value as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() else {
                    return .refuse(code: "bad_arguments", reason: "\"\(a.name)\" must be true or false.")
                }
                checked.booleans[a.name] = n.boolValue
            case .photoID:
                guard let s = value as? String, !s.isEmpty, s.count <= 200 else {
                    return .refuse(code: "bad_arguments", reason: "\"\(a.name)\" must be a photo id from list_recent_photos.")
                }
                checked.strings[a.name] = s
            }
        }
        return tool.toolClass == .asks ? .ask(checked) : .run(checked)
    }

    /// JSON numbers arrive as NSNumber; booleans are NSNumber too and are not numbers here.
    private static func number(_ value: Any) -> Double? {
        guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return nil }
        let d = n.doubleValue
        return d.isFinite ? d : nil
    }

    private static func integer(_ value: Any) -> Int? {
        guard let d = number(value), d == d.rounded(), abs(d) < 1e9 else { return nil }
        return Int(d)
    }

    private static func text(_ x: Double) -> String { x == x.rounded() ? String(Int(x)) : String(x) }
}
