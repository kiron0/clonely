import Foundation

enum FolderWalk {
    static func visit(_ folder: URL, _ body: (UnsafePointer<CChar>, FTSENT) -> Void) {
        guard let root = strdup(folder.path) else { return }
        defer { free(root) }
        var roots: [UnsafeMutablePointer<CChar>?] = [root, nil]
        guard let walk = fts_open(&roots, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else { return }
        defer { fts_close(walk) }
        while let item = fts_read(walk) {
            if Int32(item.pointee.fts_info) != FTS_DP, let path = item.pointee.fts_accpath { body(path, item.pointee) }
        }
    }

    static func allocatedSize(of folder: URL) -> Int64 {
        var total: Int64 = 0
        visit(folder) { _, item in
            if Int32(item.fts_info) == FTS_F, let details = item.fts_statp { total += Int64(details.pointee.st_blocks) * 512 }
        }
        return total
    }
}
