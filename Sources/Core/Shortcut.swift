import Foundation

/// The iPhone's shortcut, made here so there's nothing to build by hand. It asks for a few words and leaves the post at the address.
public enum Shortcut {
    public static func newKey() -> String { Data((0..<32).map { _ in UInt8.random(in: 0...255) }).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }

    static func plist(address: String, key: String) -> [String: Any] {
        let link = UUID().uuidString, words = UUID().uuidString, reply = UUID().uuidString, c = "\u{FFFC}"
        func whole(_ id: String, _ name: String) -> [String: Any] { ["Value": ["attachmentsByRange": ["{0, 1}": ["Type": "ActionOutput", "OutputUUID": id, "OutputName": name]], "string": c], "WFSerializationType": "WFTextTokenString"] }
        // Apple only takes the shared thing in this step when it's written as text with a placeholder. Any other way, the step stays empty.
        let shared: [String: Any] = ["Type": "ExtensionInput"]
        func text(_ s: String) -> [String: Any] { ["Value": ["string": s], "WFSerializationType": "WFTextTokenString"] }
        func field(_ k: String, _ v: [String: Any]) -> [String: Any] { ["WFItemType": 0, "WFKey": text(k), "WFValue": v] }
        func list(_ l: [[String: Any]]) -> [String: Any] { ["Value": ["WFDictionaryFieldValueItems": l], "WFSerializationType": "WFDictionaryFieldValue"] }
        return [
            "WFWorkflowMinimumClientVersion": 900, "WFWorkflowMinimumClientVersionString": "900", "WFWorkflowClientVersion": "2607.0.3", "WFWorkflowHasOutputFallback": false, "WFWorkflowHasShortcutInputVariables": true,
            "WFWorkflowIcon": ["WFWorkflowIconStartColor": 4282601983, "WFWorkflowIconGlyphNumber": 59670], "WFWorkflowImportQuestions": [Any](), "WFWorkflowOutputContentItemClasses": [Any](),
            "WFWorkflowInputContentItemClasses": ["WFURLContentItem", "WFStringContentItem", "WFSafariWebPageContentItem", "WFRichTextContentItem"], "WFWorkflowTypes": ["ActionExtension"],
            "WFWorkflowNoInputBehavior": ["Name": "WFWorkflowNoInputBehaviorGetClipboard", "Parameters": [String: Any]()],
            "WFWorkflowActions": [
                ["WFWorkflowActionIdentifier": "is.workflow.actions.detect.link", "WFWorkflowActionParameters": ["UUID": link, "WFInput": ["Value": ["attachmentsByRange": ["{0, 1}": shared], "string": c], "WFSerializationType": "WFTextTokenString"]]],
                ["WFWorkflowActionIdentifier": "is.workflow.actions.ask", "WFWorkflowActionParameters": ["UUID": words, "WFAskActionPrompt": "A few words, if you like", "WFInputType": "Text", "WFAllowsMultilineText": false]],
                ["WFWorkflowActionIdentifier": "is.workflow.actions.downloadurl", "WFWorkflowActionParameters": ["UUID": reply, "WFURL": "https://\(address)/save", "WFHTTPMethod": "POST", "WFHTTPBodyType": "JSON", "ShowHeaders": true,
                    "WFHTTPHeaders": list([field("Authorization", text("Bearer \(key)"))]), "WFJSONValues": list([field("link", ["Value": ["attachmentsByRange": ["{0, 1}": ["Type": "ActionOutput", "OutputUUID": link, "OutputName": "URLs"], "{2, 1}": shared], "string": "\(c) \(c)"], "WFSerializationType": "WFTextTokenString"]), field("words", whole(words, "Ask for Input"))])]],
                ["WFWorkflowActionIdentifier": "is.workflow.actions.notification", "WFWorkflowActionParameters": ["WFNotificationActionBody": whole(reply, "Contents of URL"), "WFNotificationActionSound": false]],
            ],
        ]
    }
    /// Writes the shortcut and has the Mac sign it, which iPhones insist on.
    public static func make(address: String, key: String) throws -> URL {
        let dir = Settings.home + "/Shortcut"; try? FileManager.default.removeItem(atPath: dir); try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let raw = dir + "/raw.shortcut", out = dir + "/XBridge.shortcut"
        try PropertyListSerialization.data(fromPropertyList: plist(address: address, key: key), format: .binary, options: 0).write(to: URL(fileURLWithPath: raw))
        let p = Process(), err = Pipe(); p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts"); p.arguments = ["sign", "--mode", "anyone", "--input", raw, "--output", out]; p.standardError = err; p.standardOutput = FileHandle.nullDevice
        try p.run(); let said = err.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit(); try? FileManager.default.removeItem(atPath: raw)
        guard p.terminationStatus == 0, FileManager.default.fileExists(atPath: out) else { throw Trouble("The Mac couldn't sign the shortcut. Sign in to iCloud, then try again. \(String(decoding: said.prefix(200), as: UTF8.self))") }
        return URL(fileURLWithPath: out)
    }
}
