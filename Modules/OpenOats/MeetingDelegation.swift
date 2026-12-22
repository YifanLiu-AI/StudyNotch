import AppKit
import Foundation
import OatsCore

struct DelegationTarget: Codable, Identifiable, Sendable {
    let id: String
    let environment: String
    let project: String
    let reason: String?
}

struct MeetingDelegationResult: Decodable, Sendable {
    let state: String
    let candidates: [DelegationTarget]?
    let target: DelegationTarget?
    let url: String?
    let threadId: String?
}

private struct DelegationFailure: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

enum MeetingDelegationCLI {
    static func run(_ arguments: [String]) throws -> MeetingDelegationResult {
        let process = Process()
        process.executableURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/cli-anything-openoats")
        process.arguments = ["--json", "t3"] + arguments
        let output = Pipe()
        let error = Pipe()
        process.standardOutput = output
        process.standardError = error
        // GUI launches do not inherit the user's interactive PATH.
        var environment = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        environment["PATH"] = "\(home)/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        process.environment = environment
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        let errorData = error.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let message = String(data: errorData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            throw DelegationFailure(message: message?.isEmpty == false ? message! : "T3 委派失败")
        }
        return try JSONDecoder().decode(MeetingDelegationResult.self, from: data)
    }
}

