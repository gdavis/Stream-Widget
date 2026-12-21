import AppKit
import Foundation
import Darwin
import StreamServer

struct Caller: Sendable {
    let process: ClientProcess
    let chain: [ClientProcess]

    var identity: ClientIdentity { process.identity }

    var canRemember: Bool { !process.isInterpreter }

    /// The bundle identifier of the nearest app with a Dock icon that the client runs inside.
    var hostApp: String? {
        chain.lazy.compactMap { process -> String? in
            guard let app = NSRunningApplication(processIdentifier: process.pid), app.activationPolicy == .regular else { return nil }
            return app.bundleIdentifier
        }.first
    }
}

enum HelperChannel {
    static let url = FileManager.default.temporaryDirectory.appending(path: "local.streamwidget.StreamWidget.sock")

    static func socket() throws -> Int32 {
        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw POSIXError(.EIO) }
        var enabled: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout.size(ofValue: enabled)))
        return fd
    }

    static func address(_ operation: (UnsafePointer<sockaddr>, socklen_t) -> Int32) throws {
        var address = sockaddr_un()
        let path = Array(url.path.utf8) + [UInt8(0)]
        let size = MemoryLayout<sockaddr_un>.size
        guard path.count <= MemoryLayout.size(ofValue: address.sun_path) else { throw POSIXError(.ENAMETOOLONG) }
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(size)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path) }
        let status = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { operation($0, socklen_t(size)) }
        }
        guard status == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }

    /// Returns the process at the other end only if it is a signed copy of this app run by the same user.
    static func peer(_ fd: Int32) -> ClientProcess? {
        var uid: uid_t = 0
        var gid: gid_t = 0
        var pid: pid_t = 0
        var length = socklen_t(MemoryLayout.size(ofValue: pid))
        guard getpeereid(fd, &uid, &gid) == 0, uid == getuid(),
              getsockopt(fd, SOL_LOCAL, LOCAL_PEERPID, &pid, &length) == 0,
              let own = ClientProcess(getpid()), own.team != nil,
              let peer = ClientProcess(pid), peer.identity.matches(own.identity) else { return nil }
        return peer
    }

    static func printHeaders() throws {
        let fd = try socket()
        defer { close(fd) }
        try address { connect(fd, $0, $1) }
        guard peer(fd) != nil else { throw POSIXError(.EACCES) }
        var timeout = timeval(tv_sec: 8, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout.size(ofValue: timeout)))
        var buffer = [UInt8](repeating: 0, count: 256)
        let count = recv(fd, &buffer, buffer.count, MSG_WAITALL)
        guard count > 0 else { throw POSIXError(.EACCES) }
        let data = Data(buffer.prefix(count))
        let headers = try JSONDecoder().decode([String: String].self, from: data)
        guard headers.count == 1, headers["Authorization"]?.hasPrefix("Bearer ") == true else {
            throw POSIXError(.EINVAL)
        }
        FileHandle.standardOutput.write(data)
    }

    @concurrent
    static func caller(_ fd: Int32) async -> Caller? {
        guard let helper = peer(fd) else { return nil }
        let chain = ClientProcess.ancestry(from: helper.parent)
        guard let process = chain.first(where: { !$0.isShell }) else { return nil }
        return Caller(process: process, chain: chain)
    }
}
