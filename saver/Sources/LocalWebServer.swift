import Foundation
import Darwin

/// A tiny loopback-only HTTP server for the bundled web app. WKWebView needs a
/// real http origin so that localStorage/IndexedDB and media playback behave the
/// way they do in Safari. The server only exposes files below `root`.
final class LocalWebServer {

    enum ServerError: Error, CustomStringConvertible {
        case socket(Int32)
        case bind(Int32)
        case listen(Int32)
        case getsockname(Int32)

        var description: String {
            switch self {
            case .socket(let e): return "socket() failed: \(e)"
            case .bind(let e): return "bind() failed: \(e)"
            case .listen(let e): return "listen() failed: \(e)"
            case .getsockname(let e): return "getsockname() failed: \(e)"
            }
        }
    }

    private let root: URL
    private var listenFD: Int32 = -1
    private var running = false
    private var acceptThread: Thread?
    private(set) var port: UInt16 = 0

    init(root: URL) {
        self.root = root.standardizedFileURL
    }

    deinit {
        stop()
    }

    func start() throws -> UInt16 {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { throw ServerError.socket(errno) }

        var one: Int32 = 1
        _ = setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, socklen_t(MemoryLayout<Int32>.size))
        _ = setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = 0
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))

        let bindResult = withUnsafePointer(to: &addr) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0 else {
            let code = errno
            close(fd)
            throw ServerError.bind(code)
        }
        guard listen(fd, 24) == 0 else {
            let code = errno
            close(fd)
            throw ServerError.listen(code)
        }

        var bound = sockaddr_in()
        var boundLength = socklen_t(MemoryLayout<sockaddr_in>.size)
        let nameResult = withUnsafeMutablePointer(to: &bound) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getsockname(fd, $0, &boundLength)
            }
        }
        guard nameResult == 0 else {
            let code = errno
            close(fd)
            throw ServerError.getsockname(code)
        }

        listenFD = fd
        port = UInt16(bigEndian: bound.sin_port)
        running = true

        let thread = Thread { [weak self] in
            self?.acceptLoop()
        }
        thread.name = "Johnny Castaway local web server"
        thread.stackSize = 512 * 1024
        thread.start()
        acceptThread = thread
        return port
    }

    func stop() {
        guard running else { return }
        running = false
        let fd = listenFD
        listenFD = -1
        if fd >= 0 {
            shutdown(fd, SHUT_RDWR)
            close(fd)
        }
        acceptThread = nil
    }

    // MARK: - Serving

    private func acceptLoop() {
        while running {
            let client = accept(listenFD, nil, nil)
            if client < 0 { break }
            DispatchQueue.global(qos: .utility).async { [weak self] in
                self?.handle(client: client)
            }
        }
    }

    private func handle(client: Int32) {
        defer { close(client) }

        var one: Int32 = 1
        _ = setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
        var timeout = timeval(tv_sec: 5, tv_usec: 0)
        _ = setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        _ = setsockopt(client, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

        guard let request = readRequest(client: client) else { return }
        guard let (method, path) = parseRequestLine(request) else {
            sendResponse(client: client, status: 400, reason: "Bad Request", mime: "text/plain", body: Data("Bad request".utf8))
            return
        }
        guard method == "GET" || method == "HEAD" else {
            sendResponse(client: client, status: 405, reason: "Method Not Allowed", mime: "text/plain", body: Data("Method not allowed".utf8))
            return
        }

        let pathOnly = path.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? path
        let decoded = (pathOnly.removingPercentEncoding ?? pathOnly)
        guard !decoded.contains(".."), !decoded.contains("\0") else {
            sendResponse(client: client, status: 403, reason: "Forbidden", mime: "text/plain", body: Data("Forbidden".utf8))
            return
        }

        var relative = decoded.hasPrefix("/") ? String(decoded.dropFirst()) : decoded
        if relative.isEmpty { relative = "index.html" }
        if relative.hasSuffix("/") { relative += "index.html" }

        let fileURL = root.appendingPathComponent(relative).standardizedFileURL
        guard fileURL.path == root.path || fileURL.path.hasPrefix(root.path + "/") else {
            sendResponse(client: client, status: 403, reason: "Forbidden", mime: "text/plain", body: Data("Forbidden".utf8))
            return
        }

        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: fileURL.path, isDirectory: &isDirectory), !isDirectory.boolValue else {
            sendResponse(client: client, status: 404, reason: "Not Found", mime: "text/plain", body: Data("Not found".utf8))
            return
        }

        guard let data = try? Data(contentsOf: fileURL, options: .mappedIfSafe) else {
            sendResponse(client: client, status: 500, reason: "Internal Server Error", mime: "text/plain", body: Data("Could not read file".utf8))
            return
        }

        sendResponse(client: client, status: 200, reason: "OK", mime: mimeType(for: fileURL.pathExtension), body: data, headOnly: method == "HEAD")
    }

    private func readRequest(client: Int32) -> Data? {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        let limit = 32 * 1024
        while data.count < limit {
            let count = recv(client, &buffer, buffer.count, 0)
            if count <= 0 { break }
            data.append(buffer, count: count)
            if data.range(of: Data("\r\n\r\n".utf8)) != nil { break }
        }
        guard !data.isEmpty else { return nil }
        return data
    }

    private func parseRequestLine(_ data: Data) -> (String, String)? {
        guard let text = String(data: data, encoding: .utf8) else { return nil }
        guard let line = text.components(separatedBy: "\r\n").first else { return nil }
        let parts = line.split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count >= 2 else { return nil }
        return (String(parts[0]), String(parts[1]))
    }

    private func sendResponse(client: Int32, status: Int, reason: String, mime: String, body: Data, headOnly: Bool = false) {
        var header = "HTTP/1.1 \(status) \(reason)\r\n"
        header += "Content-Type: \(mime)\r\n"
        header += "Content-Length: \(body.count)\r\n"
        header += "Cache-Control: no-cache, no-store, must-revalidate\r\n"
        header += "Pragma: no-cache\r\n"
        header += "Connection: close\r\n"
        header += "X-Content-Type-Options: nosniff\r\n"
        header += "\r\n"

        var payload = Data(header.utf8)
        if !headOnly { payload.append(body) }

        payload.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            var written = 0
            while written < payload.count {
                let result = Darwin.send(client, base.advanced(by: written), payload.count - written, 0)
                if result <= 0 { break }
                written += result
            }
        }
    }

    private func mimeType(for pathExtension: String) -> String {
        switch pathExtension.lowercased() {
        case "html", "htm": return "text/html; charset=utf-8"
        case "js", "mjs": return "text/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "json", "map": return "application/json; charset=utf-8"
        case "webp": return "image/webp"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif": return "image/gif"
        case "svg": return "image/svg+xml"
        case "ico": return "image/x-icon"
        case "woff2": return "font/woff2"
        case "woff": return "font/woff"
        case "ttf": return "font/ttf"
        case "txt", "md", "notice": return "text/plain; charset=utf-8"
        default: return "application/octet-stream"
        }
    }
}
