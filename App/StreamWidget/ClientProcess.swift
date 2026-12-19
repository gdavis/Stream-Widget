import Darwin
import Foundation
import Security
import StreamServer

struct ClientProcess: Sendable {
    let pid: pid_t
    let parent: pid_t
    let path: String
    let signingID: String?
    let team: String?

    var name: String { URL(filePath: path).lastPathComponent }

    var identity: ClientIdentity {
        ClientIdentity(path: path, signingID: signingID, team: team)
    }

    var isShell: Bool {
        ["/bin/sh", "/bin/bash", "/bin/zsh", "/bin/dash", "/usr/bin/env"].contains(path)
    }

    var isInterpreter: Bool {
        ["node", "bun", "deno", "ruby", "perl", "osascript"].contains(name) || name.hasPrefix("python")
    }

    init?(_ pid: pid_t) {
        var info = proc_bsdinfo()
        let length = Int32(MemoryLayout.size(ofValue: info))
        guard pid > 1, proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, length) == length,
              info.pbi_uid == getuid() else { return nil }
        var bytes = [UInt8](repeating: 0, count: 4096)
        let count = proc_pidpath(pid, &bytes, UInt32(bytes.count))
        guard count > 0 else { return nil }
        self.pid = pid
        parent = pid_t(info.pbi_ppid)
        path = String(decoding: bytes.prefix(Int(count)).prefix { $0 != 0 }, as: UTF8.self)
        let signer = Self.signer(pid)
        signingID = signer?.id
        team = signer?.team
    }

    private static func signer(_ pid: pid_t) -> (id: String, team: String)? {
        var guest: SecCode?
        var code: SecStaticCode?
        var requirement: SecRequirement?
        var details: CFDictionary?
        let attributes = [kSecGuestAttributePid as String: NSNumber(value: pid)]
        guard SecCodeCopyGuestWithAttributes(nil, attributes as CFDictionary, [], &guest) == errSecSuccess,
              let guest,
              SecRequirementCreateWithString("anchor apple generic" as CFString, [], &requirement) == errSecSuccess,
              let requirement, SecCodeCheckValidity(guest, [], requirement) == errSecSuccess,
              SecCodeCopyStaticCode(guest, [], &code) == errSecSuccess, let code,
              SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &details) == errSecSuccess,
              let details = details as? [String: Any],
              let id = details[kSecCodeInfoIdentifier as String] as? String,
              let team = details[kSecCodeInfoTeamIdentifier as String] as? String else { return nil }
        return (id, team)
    }

    static func ancestry(from pid: pid_t) -> [ClientProcess] {
        var chain = [ClientProcess]()
        var current = pid
        while chain.count < 6, let process = ClientProcess(current) {
            chain.append(process)
            current = process.parent
        }
        return chain
    }
}
