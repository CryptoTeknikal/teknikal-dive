import CWindows
import Foundation

public enum Link {
    public static func carry(to path: String) -> Bool {
        let link = link_connect(path)
        guard link >= 0 else { return false }
        Thread.detachNewThread {
            while case let data = FileHandle.standardInput.availableData, !data.isEmpty {
                guard write(data, to: link) else { break }
            }
            link_shut(link)
        }
        var chunk = [UInt8](repeating: 0, count: 65536)
        while case let count = link_read(link, &chunk, Int32(chunk.count)), count > 0 {
            FileHandle.standardOutput.write(Data(chunk[0..<Int(count)]))
        }
        return true
    }

    static func write(_ data: Data, to link: Int64) -> Bool {
        data.withUnsafeBytes { bytes in
            var sent = 0
            while sent < bytes.count {
                let count = link_write(link, bytes.baseAddress! + sent, Int32(bytes.count - sent))
                guard count > 0 else { return false }
                sent += Int(count)
            }
            return true
        }
    }
}
