import Foundation

/// A `multipart/form-data` body, built in memory (a report is two PNGs and some JSON, a few MB at most).
struct Multipart {
    let boundary = "literacy-" + UUID().uuidString
    private(set) var body = Data()

    var contentType: String { "multipart/form-data; boundary=\(boundary)" }

    /// A field; `filename` makes it a file part.
    mutating func add(name: String, contentType: String, data: Data, filename: String? = nil) {
        var head = "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\""
        if let filename { head += "; filename=\"\(filename)\"" }
        head += "\r\nContent-Type: \(contentType)\r\n\r\n"
        body.append(Data(head.utf8))
        body.append(data)
        body.append(Data("\r\n".utf8))
    }

    /// The finished body, closed with the final boundary.
    var finished: Data {
        var out = body
        out.append(Data("--\(boundary)--\r\n".utf8))
        return out
    }
}
