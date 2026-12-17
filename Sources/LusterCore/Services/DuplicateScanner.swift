import CryptoKit
import Darwin
import Foundation

/// Parallel 3-stage CryptoKit exact duplicate file detector:
/// 1. POSIX `fts_open` size bucketing (skipping symlinks, hardlink aliases, iCloud dataless files, `.git`, `node_modules`).
/// 2. Bounded parallel partial SHA-256 (first 8 KB + last 8 KB via `pread`) across Apple Silicon cores.
/// 3. Bounded parallel streaming full-file SHA-256 on hardware crypto units for surviving collisions only.
public enum DuplicateScanner {
    private static let sfDatalessFlag: UInt32 = 0x4000_0000

    private struct InodeKey: Hashable {
        let dev: dev_t
        let ino: ino_t
    }

    private struct CandidateFile: Sendable {
        let path: String
        let size: Int64
        let modifiedAt: Date?
    }

    public static func scan(
        at rootURL: URL,
        minBytes: Int64 = 1_000_000,
        maxDepth: Int = 8,
        maxFiles: Int = 100_000,
        keepOldestByDefault: Bool = true
    ) async -> [DuplicateGroup] {
        let normalizedRoot = rootURL.standardizedFileURL
        let rootPath = normalizedRoot.path
        let rootPrefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"

        // Stage 1: Group regular, non-hardlinked, local files by exact byte size
        var bySize: [Int64: [CandidateFile]] = [:]
        var seenInodes = Set<InodeKey>()

        rootPath.withCString { cPath in
            let mutable = strdup(cPath)
            defer { free(mutable) }
            var paths: [UnsafeMutablePointer<CChar>?] = [mutable, nil]
            guard let fts = fts_open(&paths, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else { return }
            defer { fts_close(fts) }

            var visited = 0
            while let entry = fts_read(fts) {
                visited += 1
                if (visited & 255) == 0 && Task.isCancelled { break }
                if visited > maxFiles { break }

                let info = Int32(entry.pointee.fts_info)
                let level = Int(entry.pointee.fts_level)
                if info == FTS_D {
                    if level > maxDepth {
                        fts_set(fts, entry, FTS_SKIP)
                        continue
                    }
                    if level >= 1, let pPtr = entry.pointee.fts_path {
                        let full = String(cString: pPtr)
                        let name = (full as NSString).lastPathComponent
                        if name.hasPrefix(".") || name == "node_modules" || name == "Library" || name == ".build" || name == "target" {
                            fts_set(fts, entry, FTS_SKIP)
                            continue
                        }
                    }
                } else if info == FTS_F, let statPtr = entry.pointee.fts_statp, let pPtr = entry.pointee.fts_path {
                    let st = statPtr.pointee
                    if (st.st_flags & sfDatalessFlag) != 0 { continue }
                    let logicalSize = Int64(st.st_size)
                    let physicalSize = Int64(st.st_blocks) * 512
                    guard logicalSize >= minBytes, physicalSize > 0 else { continue }

                    if st.st_nlink > 1 {
                        let key = InodeKey(dev: st.st_dev, ino: st.st_ino)
                        if !seenInodes.insert(key).inserted { continue }
                    }

                    let full = String(cString: pPtr)
                    let mtime = Date(timeIntervalSince1970: TimeInterval(st.st_mtimespec.tv_sec))
                    bySize[logicalSize, default: []].append(
                        CandidateFile(path: full, size: logicalSize, modifiedAt: mtime)
                    )
                }
            }
        }

        if Task.isCancelled { return [] }

        // Stage 2: Bounded parallel partial SHA-256 (head 8 KB + tail 8 KB) across Apple Silicon cores
        let sizeColliders = bySize.values.filter { $0.count >= 2 }.flatMap { $0 }
        let byPartial = await hashInParallel(files: sizeColliders, maxConcurrency: 6) { file -> (String, CandidateFile)? in
            guard let partial = partialDigest(path: file.path, size: file.size) else { return nil }
            return ("\(file.size):\(partial)", file)
        }

        if Task.isCancelled { return [] }

        // Stage 3: Bounded parallel streaming full SHA-256 on surviving partial-hash collisions
        let partialColliders = byPartial.values.filter { $0.count >= 2 }.flatMap { $0 }
        let byFull = await hashInParallel(files: partialColliders, maxConcurrency: 6) { file -> (String, CandidateFile)? in
            guard let fullHash = fullDigest(path: file.path) else { return nil }
            return (fullHash, file)
        }

        if Task.isCancelled { return [] }

        var groups: [DuplicateGroup] = []
        for (digest, bucket) in byFull where bucket.count >= 2 {
            let sortedFiles: [CandidateFile] = bucket.sorted { lhs, rhs in
                let lDate = lhs.modifiedAt ?? .distantPast
                let rDate = rhs.modifiedAt ?? .distantPast
                if lDate != rDate {
                    return keepOldestByDefault ? (lDate < rDate) : (lDate > rDate)
                }
                return lhs.path < rhs.path
            }

            let items: [DuplicateFileItem] = sortedFiles.enumerated().map { idx, file in
                let name = (file.path as NSString).lastPathComponent
                let parent = (file.path as NSString).deletingLastPathComponent
                let relParent: String
                if parent == rootPath {
                    relParent = ByteFormat.abbreviateHome(rootPath)
                } else if parent.hasPrefix(rootPrefix) {
                    relParent = String(parent.dropFirst(rootPrefix.count))
                } else {
                    relParent = ByteFormat.abbreviateHome(parent)
                }
                return DuplicateFileItem(
                    name: name,
                    path: file.path,
                    relativeParent: relParent,
                    sizeBytes: file.size,
                    modifiedAt: file.modifiedAt,
                    isSelected: idx > 0
                )
            }
            groups.append(DuplicateGroup(id: digest, fileSizeBytes: sortedFiles[0].size, files: items))
        }

        groups.sort { $0.reclaimableBytes > $1.reclaimableBytes }
        return groups
    }

    private static func hashInParallel(
        files: [CandidateFile],
        maxConcurrency: Int,
        hasher: @escaping @Sendable (CandidateFile) -> (String, CandidateFile)?
    ) async -> [String: [CandidateFile]] {
        guard !files.isEmpty else { return [:] }
        return await withTaskGroup(of: (String, CandidateFile)?.self) { group in
            var buckets: [String: [CandidateFile]] = [:]
            var nextIdx = 0

            while nextIdx < min(maxConcurrency, files.count) {
                let file = files[nextIdx]
                group.addTask {
                    guard !Task.isCancelled else { return nil }
                    return hasher(file)
                }
                nextIdx += 1
            }

            for await result in group {
                if let (key, file) = result {
                    buckets[key, default: []].append(file)
                }
                if !Task.isCancelled && nextIdx < files.count {
                    let file = files[nextIdx]
                    group.addTask {
                        guard !Task.isCancelled else { return nil }
                        return hasher(file)
                    }
                    nextIdx += 1
                }
            }
            return buckets
        }
    }

    public static func applySelectionPreset(to groups: inout [DuplicateGroup], keepOldest: Bool) {
        for gIdx in groups.indices {
            groups[gIdx].files.sort { lhs, rhs in
                let lDate = lhs.modifiedAt ?? .distantPast
                let rDate = rhs.modifiedAt ?? .distantPast
                if lDate != rDate {
                    return keepOldest ? (lDate < rDate) : (lDate > rDate)
                }
                return lhs.path < rhs.path
            }
            for fIdx in groups[gIdx].files.indices {
                groups[gIdx].files[fIdx].isSelected = (fIdx > 0)
            }
        }
    }

    private static func partialDigest(path: String, size: Int64) -> String? {
        let fd = open(path, O_RDONLY)
        guard fd >= 0 else { return nil }
        defer { close(fd) }

        let sampleLen = min(8_192, Int(size))
        var buf = [UInt8](repeating: 0, count: sampleLen)
        var hasher = SHA256()

        let headRead = pread(fd, &buf, sampleLen, 0)
        guard headRead > 0 else { return nil }
        hasher.update(data: buf.prefix(headRead))

        if size > Int64(sampleLen) {
            let tailOffset = off_t(max(0, size - Int64(sampleLen)))
            let tailRead = pread(fd, &buf, sampleLen, tailOffset)
            if tailRead > 0 {
                hasher.update(data: buf.prefix(tailRead))
            }
        }
        return hexString(hasher.finalize())
    }

    private static func fullDigest(path: String) -> String? {
        let fd = open(path, O_RDONLY)
        guard fd >= 0 else { return nil }
        defer { close(fd) }

        let chunkSize = 262_144
        var buf = [UInt8](repeating: 0, count: chunkSize)
        var hasher = SHA256()

        while true {
            if Task.isCancelled { return nil }
            let n = read(fd, &buf, chunkSize)
            if n < 0 { return nil }
            if n == 0 { break }
            hasher.update(data: buf.prefix(n))
        }
        return hexString(hasher.finalize())
    }

    private static func hexString(_ digest: SHA256.Digest) -> String {
        digest.map { String(format: "%02x", $0) }.joined()
    }
}
