import SwiftUI
import StreamServer

@MainActor
@Observable
final class ClientApprovals {
    struct Request: Identifiable {
        let id = UUID()
        let caller: Caller
        var reply: CheckedContinuation<String?, Never>?
    }

    let access = ClientAccess(store: KeychainGrantStore())
    @ObservationIgnored private(set) var hostApps = HostApps()
    private(set) var pending: [Request] = [] {
        didSet {
            if pending.isEmpty {
                panel?.orderOut(nil)
                panel = nil
            } else if pending.first?.id != oldValue.first?.id {
                let controller = NSHostingController(rootView: ApprovalPrompt(approvals: self))
                let window = NSPanel(contentViewController: controller)
                window.styleMask = [.titled]
                window.title = "Client Access"
                window.level = .floating
                window.hidesOnDeactivate = false
                window.center()
                panel?.orderOut(nil)
                panel = window
                NSApp.activate()
                window.makeKeyAndOrderFront(nil)
            }
        }
    }
    @ObservationIgnored private var panel: NSPanel?
    var errorMessage: String?
    @ObservationIgnored private var listener: DispatchSourceRead?

    func start() throws {
        try access.load()
        let fd = try HelperChannel.socket()
        do {
            let path = HelperChannel.url.path
            if unlink(path) != 0 && errno != ENOENT { throw POSIXError(.EACCES) }
            try HelperChannel.address { bind(fd, $0, $1) }
            guard chmod(path, 0o600) == 0, listen(fd, 8) == 0,
                  fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else { throw POSIXError(.EIO) }
        } catch {
            close(fd)
            throw error
        }
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        source.setCancelHandler { close(fd) }
        source.setEventHandler { [weak self] in
            guard let self, listener != nil else { return }
            let client = accept(fd, nil, nil)
            guard client >= 0 else { return }
            Task {
                defer { close(client) }
                guard fcntl(client, F_SETFL, 0) == 0,
                      let caller = await HelperChannel.caller(client),
                      listener != nil,
                      let header = await request(caller),
                      let data = try? JSONEncoder().encode(["Authorization": header]) else { return }
                hostApps.record(caller.hostApp, for: caller.identity)
                var enabled: Int32 = 1
                setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout.size(ofValue: enabled)))
                data.withUnsafeBytes { bytes in
                    _ = send(client, bytes.baseAddress, bytes.count, 0)
                }
            }
        }
        listener = source
        source.resume()
    }

    func stop() {
        if let listener {
            listener.cancel()
            self.listener = nil
            unlink(HelperChannel.url.path)
        }
        for item in pending { item.reply?.resume(returning: nil) }
        pending.removeAll()
        access.resetConnections()
    }

    private func request(_ caller: Caller) async -> String? {
        if caller.canRemember, let grant = access.remembered(caller.identity) { return access.header(for: grant) }
        if access.redeemPass(for: caller.identity),
           let grant = try? access.approve(caller.identity, persist: false) {
            return access.header(for: grant)
        }
        if let previous = pending.first(where: { $0.caller.identity.matches(caller.identity) }) {
            guard previous.reply == nil else { return nil }
            deny(previous.id)
        }
        guard pending.count < 8 else { return nil }
        return await withCheckedContinuation { reply in
            let item = Request(caller: caller, reply: reply)
            pending.append(item)
            Task { [weak self, id = item.id] in
                try? await Task.sleep(for: .seconds(7))
                guard let index = self?.pending.firstIndex(where: { $0.id == id }) else { return }
                self?.pending[index].reply?.resume(returning: nil)
                self?.pending[index].reply = nil
                try? await Task.sleep(for: .seconds(83))
                self?.deny(id)
            }
        }
    }

    func approve(_ id: UUID, persist: Bool) {
        guard let index = pending.firstIndex(where: { $0.id == id }) else { return }
        let item = pending[index]
        guard !persist || item.caller.canRemember else { return }
        pending.remove(at: index)
        if !persist, item.reply == nil {
            access.allowNextConnection(from: item.caller.identity)
            showReconnectAlert("Reconnect the client within 2 minutes, or it will have to ask again.")
            return
        }
        do {
            let grant = try access.approve(item.caller.identity, persist: persist)
            item.reply?.resume(returning: access.header(for: grant))
            if item.reply == nil {
                showReconnectAlert("Reconnect the client to finish. It won’t have to ask again.")
            }
        } catch {
            item.reply?.resume(returning: nil)
            errorMessage = "Could not save this approval."
        }
    }

    private func showReconnectAlert(_ instructions: String) {
        let alert = NSAlert()
        alert.messageText = "Approved, but not connected yet"
        alert.informativeText = "The client stopped waiting before you answered. \(instructions)"
        alert.runModal()
    }

    func deny(_ id: UUID) {
        guard let index = pending.firstIndex(where: { $0.id == id }) else { return }
        pending.remove(at: index).reply?.resume(returning: nil)
    }

    func revoke(_ grant: ClientGrant) {
        do { try access.revoke(grant) }
        catch { errorMessage = "Access stopped, but the saved approval could not be removed." }
    }
}
