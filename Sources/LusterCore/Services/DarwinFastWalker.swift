import Darwin
import Dispatch
import Foundation

/// High-performance parallel Darwin `getattrlistbulk(2)` APFS directory sizer and large-file walker.
///
/// Key engineering optimizations:
/// - Batched `getattrlistbulk(2)` reads filenames, types, `SF_DATALESS` flags, 64-bit file IDs,
///   mount status, hardlink counts, and physical allocated bytes for hundreds of entries per syscall.
/// - Zero Swift `String`/`URL` allocations for regular files and a reusable flat `[CChar]` arena
///   for `openat(2)` relative directory traversal (eliminating tens of thousands of heap allocations).
/// - Non-blocking, process-wide bounded work-stealing (`<= 6` concurrent APFS walkers, matching the
///   Apple Silicon APFS VFS lock sweet spot) so giant subtrees fan out across cores automatically
///   without ever oversubscribing or deadlocking sibling concurrent scans.
/// - Automatic fallback to POSIX `fts_open` on non-APFS / network filesystems returning `ENOTSUP`.
public enum DarwinFastWalker {
    /// Darwin `<sys/stat.h>` `SF_DATALESS` (0x40000000): iCloud/cloud-evicted placeholder (0 local bytes).
    private static let sfDatalessFlag: UInt32 = 0x4000_0000
    private static let vregType: UInt32 = 1 // VREG
    private static let vdirType: UInt32 = 2 // VDIR
    private static let bulkBufferSize = 131_072 // 128 KB

    /// Dedicated concurrent queue + 5 helper slots (+ calling thread = max 6 concurrent APFS walkers).
    private static let walkerQueue = DispatchQueue(
        label: "com.atelierastra.luster.fastwalker",
        qos: .userInitiated,
        attributes: .concurrent
    )
    private static let extraWorkerSlots = DispatchSemaphore(value: 5)

    private struct InodeKey: Hashable, Sendable {
        let dev: dev_t
        let fileID: UInt64
    }

    private struct ParsedEntry {
        var namePtr: UnsafePointer<CChar>?
        var nameLen: Int = 0
        var dev: dev_t
        var objType: UInt32 = 0
        var flags: UInt32 = 0
        var fileID: UInt64 = 0
        var mountStatus: UInt32 = 0
        var linkCount: UInt32 = 1
        var allocSize: Int64 = 0
    }

    @inline(__always)
    private static func makeAttrList() -> attrlist {
        var attrList = attrlist()
        attrList.bitmapcount = UInt16(ATTR_BIT_MAP_COUNT)
        attrList.commonattr = attrgroup_t(
            UInt32(ATTR_CMN_RETURNED_ATTRS)
                | UInt32(ATTR_CMN_NAME)
                | UInt32(ATTR_CMN_DEVID)
                | UInt32(ATTR_CMN_OBJTYPE)
                | UInt32(ATTR_CMN_FLAGS)
                | UInt32(ATTR_CMN_FILEID)
        )
        attrList.dirattr = attrgroup_t(UInt32(ATTR_DIR_MOUNTSTATUS))
        attrList.fileattr = attrgroup_t(
            UInt32(ATTR_FILE_LINKCOUNT)
                | UInt32(ATTR_FILE_ALLOCSIZE)
        )
        return attrList
    }

    @inline(__always)
    private static func parseEntry(
        at entryPtr: UnsafeMutableRawPointer,
        rootDev: dev_t
    ) -> (entry: ParsedEntry, entryEnd: UnsafeMutableRawPointer)? {
        let entryLen = Int(entryPtr.loadUnaligned(as: UInt32.self))
        guard entryLen >= 4 + MemoryLayout<attribute_set_t>.size else { return nil }
        let entryEnd = entryPtr + entryLen
        let returned = entryPtr.loadUnaligned(fromByteOffset: 4, as: attribute_set_t.self)
        var cursor = entryPtr + 4 + MemoryLayout<attribute_set_t>.size

        var parsed = ParsedEntry(dev: rootDev)

        // Canonical <sys/attr.h> commonattr order
        if (returned.commonattr & attrgroup_t(ATTR_CMN_NAME)) != 0 {
            let ref = cursor.loadUnaligned(as: attrreference_t.self)
            let target = cursor + Int(ref.attr_dataoffset)
            let len = Int(ref.attr_length)
            if target >= entryPtr && target + len <= entryEnd && len > 0 {
                parsed.namePtr = UnsafeRawPointer(target).assumingMemoryBound(to: CChar.self)
                parsed.nameLen = len
            }
            cursor += MemoryLayout<attrreference_t>.size
        }
        if (returned.commonattr & attrgroup_t(ATTR_CMN_DEVID)) != 0 {
            parsed.dev = cursor.loadUnaligned(as: dev_t.self)
            cursor += MemoryLayout<dev_t>.size
        }
        if (returned.commonattr & attrgroup_t(ATTR_CMN_OBJTYPE)) != 0 {
            parsed.objType = cursor.loadUnaligned(as: UInt32.self)
            cursor += MemoryLayout<UInt32>.size
        }
        if (returned.commonattr & attrgroup_t(ATTR_CMN_FLAGS)) != 0 {
            parsed.flags = cursor.loadUnaligned(as: UInt32.self)
            cursor += MemoryLayout<UInt32>.size
        }
        if (returned.commonattr & attrgroup_t(ATTR_CMN_FILEID)) != 0 {
            parsed.fileID = cursor.loadUnaligned(as: UInt64.self)
            cursor += MemoryLayout<UInt64>.size
        }

        // Canonical dirattr order
        if (returned.dirattr & attrgroup_t(ATTR_DIR_MOUNTSTATUS)) != 0 {
            parsed.mountStatus = cursor.loadUnaligned(as: UInt32.self)
            cursor += MemoryLayout<UInt32>.size
        }

        // Canonical fileattr order
        if (returned.fileattr & attrgroup_t(ATTR_FILE_LINKCOUNT)) != 0 {
            parsed.linkCount = cursor.loadUnaligned(as: UInt32.self)
            cursor += MemoryLayout<UInt32>.size
        }
        if (returned.fileattr & attrgroup_t(ATTR_FILE_ALLOCSIZE)) != 0 {
            parsed.allocSize = cursor.loadUnaligned(as: Int64.self)
            cursor += MemoryLayout<Int64>.size
        }

        return (parsed, entryEnd)
    }

    @inline(__always)
    private static func isDotOrDotDot(_ ptr: UnsafePointer<CChar>, length: Int) -> Bool {
        ptr[0] == 46 && (length == 1 || ptr[1] == 0 || (ptr[1] == 46 && (length == 2 || ptr[2] == 0)))
    }

    /// Skips macOS APFS volume-group mounts and virtual root directories that would double-count
    /// `/System/Volumes/Data` or traverse external drives/devfs when scanning `/` or `/System`.
    @inline(__always)
    private static func shouldSkipSystemVirtualDir(parentPath: String, name: String) -> Bool {
        if parentPath == "/" {
            return name == "Volumes"
                || name == "dev"
                || name == "net"
                || name == "home"
                || name == ".vol"
        }
        if parentPath == "/System" {
            return name == "Volumes"
        }
        return false
    }

    @inline(__always)
    private static func shouldSkipSystemVirtualPath(_ fullPath: String) -> Bool {
        fullPath == "/System/Volumes"
            || fullPath == "/Volumes"
            || fullPath == "/dev"
            || fullPath == "/net"
            || fullPath == "/home"
            || fullPath == "/.vol"
    }

    @inline(__always)
    private static func shouldSkipLargeFileDir(
        namePtr: UnsafePointer<CChar>,
        nameLen: Int,
        includeHidden: Bool,
        decodedName: inout String?
    ) -> Bool {
        if isDotOrDotDot(namePtr, length: nameLen) { return true }
        if !includeHidden && namePtr[0] == 46 { return true } // Fast C-byte check for hidden dotfiles
        let name = decodeName(namePtr, length: nameLen)
        if name == ".git" || name == ".Trash" { return true }
        if !includeHidden && (name == "node_modules" || name == "Library") { return true }
        decodedName = name
        return false
    }

    // MARK: - APFS Physical Directory Sizing

    public static func sizeOfItem(
        at url: URL,
        maxEntries: Int = 50_000,
        maxDepth: Int = 10,
        allowParallel: Bool = true
    ) -> (bytes: Int64, count: Int, truncated: Bool) {
        let path = url.standardizedFileURL.path
        if shouldSkipSystemVirtualPath(path) {
            return (0, 0, false)
        }
        var rootStat = stat()
        guard lstat(path, &rootStat) == 0 else {
            return (0, 0, false)
        }

        let fileType = rootStat.st_mode & S_IFMT
        if fileType != S_IFDIR {
            if fileType == S_IFREG {
                if (rootStat.st_flags & sfDatalessFlag) != 0 {
                    return (0, 1, false)
                }
                let blocks = Int64(rootStat.st_blocks)
                return (blocks > 0 ? blocks * 512 : 0, 1, false)
            }
            return (0, 1, false)
        }

        let rootFD = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard rootFD >= 0 else {
            return (0, 0, false)
        }
        defer { close(rootFD) }

        let rootDev = rootStat.st_dev
        let baseAttrList = makeAttrList()

        // Fast single-threaded path for small caps, shallow walks, or explicitly serial calls
        if !allowParallel || maxEntries < 5_000 || maxDepth <= 0 {
            let single = sizeSingleThreaded(
                rootFD: rootFD,
                rootPath: path,
                rootDev: rootDev,
                attrList: baseAttrList,
                maxEntries: maxEntries,
                maxDepth: maxDepth
            )
            if single.unsupportedFS {
                return fallbackFTSSize(at: url, maxEntries: maxEntries, maxDepth: maxDepth)
            }
            return (single.bytes, max(1, single.count), single.truncated)
        }

        // Read immediate root entries to discover depth-1 subtrees and detect unsupported FS upfront
        var rootAttr = baseAttrList
        let rootBuf = UnsafeMutableRawPointer.allocate(byteCount: bulkBufferSize, alignment: 8)
        defer { rootBuf.deallocate() }

        var totalBytes: Int64 = 0
        var fileCount = 0
        var visited = 0
        var truncated = false
        var seenHardlinks = Set<InodeKey>()
        var seedDirs: [(path: String, depth: Int)] = []
        let rootPrefix = path.hasSuffix("/") ? path : path + "/"

        while true {
            if Task.isCancelled || visited >= maxEntries {
                truncated = true
                break
            }
            let count = Int(getattrlistbulk(rootFD, &rootAttr, rootBuf, bulkBufferSize, UInt64(FSOPT_NOFOLLOW)))
            if count == 0 { break }
            if count < 0 {
                if errno == ENOTSUP || errno == EINVAL {
                    return fallbackFTSSize(at: url, maxEntries: maxEntries, maxDepth: maxDepth)
                }
                break
            }
            var entryPtr = rootBuf
            for _ in 0..<count {
                visited += 1
                if visited > maxEntries {
                    truncated = true
                    break
                }
                guard let (entry, entryEnd) = parseEntry(at: entryPtr, rootDev: rootDev) else { break }
                if entry.objType == vregType {
                    if (entry.flags & sfDatalessFlag) == 0 {
                        var shouldCount = true
                        if entry.linkCount > 1 && entry.fileID != 0 {
                            shouldCount = seenHardlinks.insert(InodeKey(dev: entry.dev, fileID: entry.fileID)).inserted
                        }
                        if shouldCount {
                            totalBytes += max(0, entry.allocSize)
                            fileCount += 1
                        }
                    }
                } else if entry.objType == vdirType {
                    let isMount = (entry.mountStatus & UInt32(DIR_MNTSTATUS_MNTPOINT)) != 0
                    if !isMount && entry.dev == rootDev, let namePtr = entry.namePtr, entry.nameLen > 0 {
                        if !isDotOrDotDot(namePtr, length: entry.nameLen) {
                            let name = decodeName(namePtr, length: entry.nameLen)
                            if !shouldSkipSystemVirtualDir(parentPath: path, name: name) {
                                seedDirs.append((rootPrefix + name, 1))
                            }
                        }
                    }
                }
                entryPtr = entryEnd
            }
        }

        if seedDirs.isEmpty || truncated || Task.isCancelled {
            return (totalBytes, max(1, fileCount), truncated)
        }

        // Multi-core work-stealing pool with dynamic non-blocking helper recruitment:
        // starts immediately on the calling thread and recruits up to 5 free APFS helper
        // slots as soon as sibling scans finish or deep subtrees fan out.
        final class SizePool: @unchecked Sendable {
            let cond = NSCondition()
            var queue: [(path: String, depth: Int)]
            var activeWorkers = 0
            var spawnedHelpers = 0
            var totalBytes: Int64
            var fileCount: Int
            var visited: Int
            var truncated: Bool
            var cancelled = false
            var seenHardlinks: Set<InodeKey>
            let maxEntries: Int

            init(
                queue: [(String, Int)],
                bytes: Int64,
                files: Int,
                visited: Int,
                hardlinks: Set<InodeKey>,
                maxEntries: Int
            ) {
                self.queue = queue
                self.totalBytes = bytes
                self.fileCount = files
                self.visited = visited
                self.truncated = false
                self.seenHardlinks = hardlinks
                self.maxEntries = maxEntries
            }

            func tryReserveHelperSlots(maxHelpers: Int = 5) -> Int {
                cond.lock()
                defer { cond.unlock() }
                guard !cancelled, visited < maxEntries else { return 0 }
                let room = maxHelpers - spawnedHelpers
                guard room > 0 else { return 0 }
                let waiting = queue.count
                let target = min(room, waiting)
                guard target > 0 else { return 0 }
                var granted = 0
                for _ in 0..<target {
                    if DarwinFastWalker.extraWorkerSlots.wait(timeout: .now()) == .success {
                        spawnedHelpers += 1
                        granted += 1
                    } else {
                        break
                    }
                }
                return granted
            }

            func popJob(isPrimary: Bool) -> (path: String, depth: Int)? {
                cond.lock()
                defer { cond.unlock() }
                while true {
                    if isPrimary && Task.isCancelled {
                        cancelled = true
                        truncated = true
                        cond.broadcast()
                        return nil
                    }
                    if cancelled || visited >= maxEntries {
                        truncated = true
                        return nil
                    }
                    if let job = queue.popLast() {
                        activeWorkers += 1
                        return job
                    }
                    if activeWorkers == 0 {
                        return nil
                    }
                    cond.wait()
                }
            }

            func pushJobs(_ jobs: [(String, Int)]) {
                guard !jobs.isEmpty else { return }
                cond.lock()
                queue.append(contentsOf: jobs)
                cond.broadcast()
                cond.unlock()
            }

            func finishJob() {
                cond.lock()
                activeWorkers -= 1
                if activeWorkers == 0 && queue.isEmpty {
                    cond.broadcast()
                }
                cond.unlock()
            }

            func flushVisited(_ delta: Int, isPrimary: Bool) -> Bool {
                cond.lock()
                defer { cond.unlock() }
                visited += delta
                if isPrimary && Task.isCancelled {
                    cancelled = true
                    truncated = true
                    cond.broadcast()
                    return false
                }
                if visited >= maxEntries {
                    truncated = true
                    cond.broadcast()
                    return false
                }
                return !cancelled
            }

            func merge(
                bytes: Int64,
                files: Int,
                unflushedVisited: Int,
                hitTruncated: Bool,
                hardlinks: [(InodeKey, Int64)]
            ) {
                cond.lock()
                totalBytes += bytes
                fileCount += files
                visited += unflushedVisited
                if hitTruncated || visited >= maxEntries {
                    truncated = true
                }
                for (key, sz) in hardlinks {
                    if seenHardlinks.insert(key).inserted {
                        totalBytes += sz
                        fileCount += 1
                    }
                }
                cond.unlock()
            }
        }

        final class WorkerLauncher: @unchecked Sendable {
            var body: (@Sendable (Bool) -> Void)?

            func launch(_ count: Int, group: DispatchGroup) {
                guard count > 0, let work = body else { return }
                for _ in 0..<count {
                    group.enter()
                    DarwinFastWalker.walkerQueue.async {
                        defer {
                            DarwinFastWalker.extraWorkerSlots.signal()
                            group.leave()
                        }
                        work(false)
                    }
                }
            }
        }

        let pool = SizePool(
            queue: seedDirs,
            bytes: totalBytes,
            files: fileCount,
            visited: visited,
            hardlinks: seenHardlinks,
            maxEntries: maxEntries
        )
        let group = DispatchGroup()
        let launcher = WorkerLauncher()

        @Sendable func runWorker(isPrimary: Bool) {
            var localAttr = makeAttrList()
            let buf = UnsafeMutableRawPointer.allocate(byteCount: bulkBufferSize, alignment: 8)
            defer { buf.deallocate() }
            var arena: [CChar] = []
            arena.reserveCapacity(32_768)

            var localBytes: Int64 = 0
            var localFiles = 0
            var localVisited = 0
            var localTruncated = false
            var localHardlinks: [(InodeKey, Int64)] = []
            var stop = false

            func walkLocal(fd: Int32, depth: Int) {
                let arenaStart = arena.count
                var offsets: [Int] = []

                while !stop {
                    let count = Int(getattrlistbulk(fd, &localAttr, buf, bulkBufferSize, UInt64(FSOPT_NOFOLLOW)))
                    if count <= 0 { break }
                    var entryPtr = buf
                    for _ in 0..<count {
                        localVisited += 1
                        if localVisited >= 256 {
                            if !pool.flushVisited(localVisited, isPrimary: isPrimary) {
                                localTruncated = true
                                stop = true
                                localVisited = 0
                                break
                            }
                            localVisited = 0
                        }
                        guard let (entry, entryEnd) = parseEntry(at: entryPtr, rootDev: rootDev) else { break }
                        if entry.objType == vregType {
                            if (entry.flags & sfDatalessFlag) == 0 {
                                if entry.linkCount > 1 && entry.fileID != 0 {
                                    localHardlinks.append((InodeKey(dev: entry.dev, fileID: entry.fileID), max(0, entry.allocSize)))
                                } else {
                                    localBytes += max(0, entry.allocSize)
                                    localFiles += 1
                                }
                            }
                        } else if entry.objType == vdirType {
                            let isMount = (entry.mountStatus & UInt32(DIR_MNTSTATUS_MNTPOINT)) != 0
                            if !isMount && entry.dev == rootDev {
                                if depth < maxDepth {
                                    if let namePtr = entry.namePtr, entry.nameLen > 0, !isDotOrDotDot(namePtr, length: entry.nameLen) {
                                        offsets.append(arena.count)
                                        arena.append(contentsOf: UnsafeBufferPointer(start: namePtr, count: entry.nameLen))
                                        if arena.last != 0 { arena.append(0) }
                                    }
                                } else {
                                    localTruncated = true
                                }
                            }
                        }
                        entryPtr = entryEnd
                    }
                }

                for off in offsets where !stop {
                    let childFD = arena.withUnsafeBufferPointer { base -> Int32 in
                        guard let ptr = base.baseAddress else { return -1 }
                        return openat(fd, ptr + off, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
                    }
                    if childFD >= 0 {
                        walkLocal(fd: childFD, depth: depth + 1)
                        close(childFD)
                    }
                }
                arena.removeSubrange(arenaStart..<arena.count)
            }

            while !stop, let (dirPath, depth) = pool.popJob(isPrimary: isPrimary) {
                defer { pool.finishJob() }
                launcher.launch(pool.tryReserveHelperSlots(), group: group)
                let fd = open(dirPath, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
                guard fd >= 0 else { continue }

                // Expand depth-1 & depth-2 directories onto the shared queue so giant subtrees
                // (e.g. /Users/astra/Library or ~/Library/Application Support) fan out across all cores!
                if depth <= 2 && depth < maxDepth {
                    var subJobs: [(String, Int)] = []
                    let dirPrefix = dirPath.hasSuffix("/") ? dirPath : dirPath + "/"
                    while !stop {
                        let count = Int(getattrlistbulk(fd, &localAttr, buf, bulkBufferSize, UInt64(FSOPT_NOFOLLOW)))
                        if count <= 0 { break }
                        var entryPtr = buf
                        for _ in 0..<count {
                            localVisited += 1
                            if localVisited >= 256 {
                                if !pool.flushVisited(localVisited, isPrimary: isPrimary) {
                                    localTruncated = true
                                    stop = true
                                    localVisited = 0
                                    break
                                }
                                localVisited = 0
                            }
                            guard let (entry, entryEnd) = parseEntry(at: entryPtr, rootDev: rootDev) else { break }
                            if entry.objType == vregType {
                                if (entry.flags & sfDatalessFlag) == 0 {
                                    if entry.linkCount > 1 && entry.fileID != 0 {
                                        localHardlinks.append((InodeKey(dev: entry.dev, fileID: entry.fileID), max(0, entry.allocSize)))
                                    } else {
                                        localBytes += max(0, entry.allocSize)
                                        localFiles += 1
                                    }
                                }
                            } else if entry.objType == vdirType {
                                let isMount = (entry.mountStatus & UInt32(DIR_MNTSTATUS_MNTPOINT)) != 0
                                if !isMount && entry.dev == rootDev, let namePtr = entry.namePtr, entry.nameLen > 0, !isDotOrDotDot(namePtr, length: entry.nameLen) {
                                    let name = decodeName(namePtr, length: entry.nameLen)
                                    if !shouldSkipSystemVirtualDir(parentPath: dirPath, name: name) {
                                        subJobs.append((dirPrefix + name, depth + 1))
                                    }
                                }
                            }
                            entryPtr = entryEnd
                        }
                    }
                    close(fd)
                    if !stop && !subJobs.isEmpty {
                        pool.pushJobs(subJobs)
                        launcher.launch(pool.tryReserveHelperSlots(), group: group)
                    }
                } else {
                    walkLocal(fd: fd, depth: depth)
                    close(fd)
                }
            }

            pool.merge(
                bytes: localBytes,
                files: localFiles,
                unflushedVisited: localVisited,
                hitTruncated: localTruncated,
                hardlinks: localHardlinks
            )
        }

        launcher.body = runWorker
        launcher.launch(pool.tryReserveHelperSlots(), group: group)
        runWorker(isPrimary: true)
        group.wait()

        return (pool.totalBytes, max(1, pool.fileCount), pool.truncated)
    }

    private static func sizeSingleThreaded(
        rootFD: Int32,
        rootPath: String,
        rootDev: dev_t,
        attrList: attrlist,
        maxEntries: Int,
        maxDepth: Int
    ) -> (bytes: Int64, count: Int, truncated: Bool, unsupportedFS: Bool) {
        var localAttr = attrList
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: bulkBufferSize, alignment: 8)
        defer { buffer.deallocate() }

        var totalBytes: Int64 = 0
        var fileCount = 0
        var visited = 0
        var truncated = false
        var seenHardlinks = Set<InodeKey>()
        var unsupportedFS = false
        var arena: [CChar] = []
        arena.reserveCapacity(16_384)

        walkSubtreeSerial(
            fd: rootFD,
            depth: 0,
            guardedParentPath: (rootPath == "/" || rootPath == "/System") ? rootPath : nil,
            rootDev: rootDev,
            attrList: &localAttr,
            buffer: buffer,
            maxEntries: maxEntries,
            maxDepth: maxDepth,
            nameArena: &arena,
            totalBytes: &totalBytes,
            fileCount: &fileCount,
            visited: &visited,
            truncated: &truncated,
            seenHardlinks: &seenHardlinks,
            unsupportedFS: &unsupportedFS
        )

        return (totalBytes, fileCount, truncated, unsupportedFS)
    }

    private static func walkSubtreeSerial(
        fd: Int32,
        depth: Int,
        guardedParentPath: String?,
        rootDev: dev_t,
        attrList: inout attrlist,
        buffer: UnsafeMutableRawPointer,
        maxEntries: Int,
        maxDepth: Int,
        nameArena: inout [CChar],
        totalBytes: inout Int64,
        fileCount: inout Int,
        visited: inout Int,
        truncated: inout Bool,
        seenHardlinks: inout Set<InodeKey>,
        unsupportedFS: inout Bool
    ) {
        let arenaStart = nameArena.count
        var offsets: [(offset: Int, nextGuard: String?)] = []

        while true {
            if Task.isCancelled || visited >= maxEntries {
                truncated = true
                return
            }

            let count = Int(getattrlistbulk(fd, &attrList, buffer, bulkBufferSize, UInt64(FSOPT_NOFOLLOW)))
            if count == 0 { break }
            if count < 0 {
                if errno == ENOTSUP || errno == EINVAL {
                    unsupportedFS = true
                }
                return
            }

            var entryPtr = buffer
            for _ in 0..<count {
                visited += 1
                if visited > maxEntries {
                    truncated = true
                    return
                }
                guard let (entry, entryEnd) = parseEntry(at: entryPtr, rootDev: rootDev) else { break }
                if entry.objType == vregType {
                    if (entry.flags & sfDatalessFlag) == 0 {
                        var shouldCount = true
                        if entry.linkCount > 1 && entry.fileID != 0 {
                            shouldCount = seenHardlinks.insert(InodeKey(dev: entry.dev, fileID: entry.fileID)).inserted
                        }
                        if shouldCount {
                            totalBytes += max(0, entry.allocSize)
                            fileCount += 1
                        }
                    }
                } else if entry.objType == vdirType {
                    let isMount = (entry.mountStatus & UInt32(DIR_MNTSTATUS_MNTPOINT)) != 0
                    if !isMount && entry.dev == rootDev {
                        if depth < maxDepth {
                            if let namePtr = entry.namePtr, entry.nameLen > 0, !isDotOrDotDot(namePtr, length: entry.nameLen) {
                                var nextGuard: String? = nil
                                if let parent = guardedParentPath {
                                    let name = decodeName(namePtr, length: entry.nameLen)
                                    if shouldSkipSystemVirtualDir(parentPath: parent, name: name) {
                                        entryPtr = entryEnd
                                        continue
                                    }
                                    if parent == "/" && name == "System" {
                                        nextGuard = "/System"
                                    }
                                }
                                offsets.append((nameArena.count, nextGuard))
                                nameArena.append(contentsOf: UnsafeBufferPointer(start: namePtr, count: entry.nameLen))
                                if nameArena.last != 0 { nameArena.append(0) }
                            }
                        } else {
                            truncated = true
                        }
                    }
                }
                entryPtr = entryEnd
            }
        }

        for (off, nextGuard) in offsets {
            if Task.isCancelled || visited >= maxEntries {
                truncated = true
                break
            }
            let childFD = nameArena.withUnsafeBufferPointer { base -> Int32 in
                guard let ptr = base.baseAddress else { return -1 }
                return openat(fd, ptr + off, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
            }
            if childFD >= 0 {
                walkSubtreeSerial(
                    fd: childFD,
                    depth: depth + 1,
                    guardedParentPath: nextGuard,
                    rootDev: rootDev,
                    attrList: &attrList,
                    buffer: buffer,
                    maxEntries: maxEntries,
                    maxDepth: maxDepth,
                    nameArena: &nameArena,
                    totalBytes: &totalBytes,
                    fileCount: &fileCount,
                    visited: &visited,
                    truncated: &truncated,
                    seenHardlinks: &seenHardlinks,
                    unsupportedFS: &unsupportedFS
                )
                close(childFD)
            }
        }
        nameArena.removeSubrange(arenaStart..<nameArena.count)
    }

    private static func walkSubtreeSerial(
        fd: Int32,
        depth: Int,
        guardedParentPath: String?,
        rootDev: dev_t,
        attrList: inout attrlist,
        buffer: UnsafeMutableRawPointer,
        maxEntries: Int,
        maxDepth: Int,
        nameArena: inout [CChar],
        totalBytes: inout Int64,
        fileCount: inout Int,
        visited: inout Int,
        truncated: inout Bool,
        seenHardlinks: inout Set<InodeKey>
    ) {
        var ignored = false
        walkSubtreeSerial(
            fd: fd,
            depth: depth,
            guardedParentPath: guardedParentPath,
            rootDev: rootDev,
            attrList: &attrList,
            buffer: buffer,
            maxEntries: maxEntries,
            maxDepth: maxDepth,
            nameArena: &nameArena,
            totalBytes: &totalBytes,
            fileCount: &fileCount,
            visited: &visited,
            truncated: &truncated,
            seenHardlinks: &seenHardlinks,
            unsupportedFS: &ignored
        )
    }

    // MARK: - Parallel Large-File Finder

    /// Parallel Darwin `getattrlistbulk(2)` large-file finder — 100% APFS-accurate (never misses
    /// unindexed Spotlight folders, never double-counts hardlinks, skips iCloud `SF_DATALESS`,
    /// allocates Swift `String` only for files `>= minBytes` and traversed directories).
    public static func findLargeFiles(
        at rootURL: URL,
        minBytes: Int64 = 50_000_000,
        includeHidden: Bool = false,
        maxDepth: Int = 6,
        maxEntries: Int = 100_000,
        limit: Int = 30
    ) -> [SpaceNode] {
        let normalizedRoot = rootURL.standardizedFileURL
        let rootPath = normalizedRoot.path
        let rootPrefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"

        var rootStat = stat()
        guard lstat(rootPath, &rootStat) == 0,
              (rootStat.st_mode & S_IFMT) == S_IFDIR
        else { return [] }

        let rootFD = open(rootPath, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard rootFD >= 0 else { return [] }
        defer { close(rootFD) }

        let rootDev = rootStat.st_dev

        struct CandidateHit: Sendable {
            let name: String
            let fullPath: String
            let relParent: String?
            let allocSize: Int64
            let hardlinkKey: InodeKey?
        }

        // Read root directory inline to seed parallel queue
        var rootAttr = makeAttrList()
        let rootBuf = UnsafeMutableRawPointer.allocate(byteCount: bulkBufferSize, alignment: 8)
        defer { rootBuf.deallocate() }

        var rootHits: [CandidateHit] = []
        var seedDirs: [(path: String, depth: Int)] = []
        var visited = 0

        while true {
            if Task.isCancelled || visited >= maxEntries { break }
            let count = Int(getattrlistbulk(rootFD, &rootAttr, rootBuf, bulkBufferSize, UInt64(FSOPT_NOFOLLOW)))
            if count <= 0 { break }
            var entryPtr = rootBuf
            for _ in 0..<count {
                visited += 1
                if visited > maxEntries { break }
                guard let (entry, entryEnd) = parseEntry(at: entryPtr, rootDev: rootDev) else { break }
                if entry.objType == vregType {
                    if entry.allocSize >= minBytes && (entry.flags & sfDatalessFlag) == 0,
                       let namePtr = entry.namePtr, entry.nameLen > 0
                    {
                        let name = decodeName(namePtr, length: entry.nameLen)
                        let key = (entry.linkCount > 1 && entry.fileID != 0)
                            ? InodeKey(dev: entry.dev, fileID: entry.fileID)
                            : nil
                        rootHits.append(
                            CandidateHit(
                                name: name,
                                fullPath: rootPrefix + name,
                                relParent: nil,
                                allocSize: entry.allocSize,
                                hardlinkKey: key
                            )
                        )
                    }
                } else if entry.objType == vdirType {
                    let isMount = (entry.mountStatus & UInt32(DIR_MNTSTATUS_MNTPOINT)) != 0
                    if !isMount && entry.dev == rootDev && maxDepth > 0,
                       let namePtr = entry.namePtr, entry.nameLen > 0
                    {
                        var dirName: String?
                        if !shouldSkipLargeFileDir(namePtr: namePtr, nameLen: entry.nameLen, includeHidden: includeHidden, decodedName: &dirName),
                           let dirName,
                           !shouldSkipSystemVirtualDir(parentPath: rootPath, name: dirName)
                        {
                            seedDirs.append((rootPrefix + dirName, 1))
                        }
                    }
                }
                entryPtr = entryEnd
            }
        }

        // Acquire up to 5 non-blocking helper slots for multi-core large-file scan
        let desiredHelpers = min(5, max(0, seedDirs.count - 1))
        var acquiredCount = 0
        for _ in 0..<desiredHelpers {
            if extraWorkerSlots.wait(timeout: .now()) == .success {
                acquiredCount += 1
            } else {
                break
            }
        }
        let acquiredHelpers = acquiredCount

        final class LargeFilePool: @unchecked Sendable {
            let cond = NSCondition()
            var queue: [(path: String, depth: Int)]
            var activeWorkers = 0
            var visited: Int
            var cancelled = false
            var hits: [CandidateHit]
            let maxEntries: Int

            init(queue: [(String, Int)], visited: Int, hits: [CandidateHit], maxEntries: Int) {
                self.queue = queue
                self.visited = visited
                self.hits = hits
                self.maxEntries = maxEntries
            }

            func popJob(isPrimary: Bool) -> (path: String, depth: Int)? {
                cond.lock()
                defer { cond.unlock() }
                while true {
                    if isPrimary && Task.isCancelled {
                        cancelled = true
                        cond.broadcast()
                        return nil
                    }
                    if cancelled || visited >= maxEntries { return nil }
                    if let job = queue.popLast() {
                        activeWorkers += 1
                        return job
                    }
                    if activeWorkers == 0 { return nil }
                    cond.wait()
                }
            }

            func pushJobs(_ jobs: [(String, Int)]) {
                guard !jobs.isEmpty else { return }
                cond.lock()
                queue.append(contentsOf: jobs)
                cond.broadcast()
                cond.unlock()
            }

            func finishJob() {
                cond.lock()
                activeWorkers -= 1
                if activeWorkers == 0 && queue.isEmpty {
                    cond.broadcast()
                }
                cond.unlock()
            }

            func flushVisited(_ delta: Int, isPrimary: Bool) -> Bool {
                cond.lock()
                defer { cond.unlock() }
                visited += delta
                if isPrimary && Task.isCancelled {
                    cancelled = true
                    cond.broadcast()
                    return false
                }
                if visited >= maxEntries {
                    cond.broadcast()
                    return false
                }
                return !cancelled
            }

            func merge(hits localHits: [CandidateHit], unflushedVisited: Int) {
                cond.lock()
                visited += unflushedVisited
                hits.append(contentsOf: localHits)
                cond.unlock()
            }
        }

        let pool = LargeFilePool(queue: seedDirs, visited: visited, hits: rootHits, maxEntries: maxEntries)

        @Sendable func runWorker(isPrimary: Bool) {
            var localAttr = makeAttrList()
            let buf = UnsafeMutableRawPointer.allocate(byteCount: bulkBufferSize, alignment: 8)
            defer { buf.deallocate() }
            var arena: [CChar] = []
            arena.reserveCapacity(16_384)

            var localHits: [CandidateHit] = []
            var localVisited = 0
            var stop = false

            func walk(fd: Int32, dirPath: String, depth: Int) {
                let arenaStart = arena.count
                var children: [(path: String, nameOffset: Int)] = []
                let dirPrefix = dirPath.hasSuffix("/") ? dirPath : dirPath + "/"

                while !stop {
                    let count = Int(getattrlistbulk(fd, &localAttr, buf, bulkBufferSize, UInt64(FSOPT_NOFOLLOW)))
                    if count <= 0 { break }
                    var entryPtr = buf
                    for _ in 0..<count {
                        localVisited += 1
                        if localVisited >= 256 {
                            if !pool.flushVisited(localVisited, isPrimary: isPrimary) {
                                stop = true
                                localVisited = 0
                                break
                            }
                            localVisited = 0
                        }
                        guard let (entry, entryEnd) = parseEntry(at: entryPtr, rootDev: rootDev) else { break }
                        if entry.objType == vregType {
                            if entry.allocSize >= minBytes && (entry.flags & sfDatalessFlag) == 0,
                               let namePtr = entry.namePtr, entry.nameLen > 0
                            {
                                let name = decodeName(namePtr, length: entry.nameLen)
                                let relParent: String? = dirPath == rootPath
                                    ? nil
                                    : (dirPath.hasPrefix(rootPrefix) ? String(dirPath.dropFirst(rootPrefix.count)) : ByteFormat.abbreviateHome(dirPath))
                                let key = (entry.linkCount > 1 && entry.fileID != 0)
                                    ? InodeKey(dev: entry.dev, fileID: entry.fileID)
                                    : nil
                                localHits.append(
                                    CandidateHit(
                                        name: name,
                                        fullPath: dirPrefix + name,
                                        relParent: relParent,
                                        allocSize: entry.allocSize,
                                        hardlinkKey: key
                                    )
                                )
                            }
                        } else if entry.objType == vdirType {
                            let isMount = (entry.mountStatus & UInt32(DIR_MNTSTATUS_MNTPOINT)) != 0
                            if !isMount && entry.dev == rootDev && depth < maxDepth,
                               let namePtr = entry.namePtr, entry.nameLen > 0
                            {
                                var dirName: String?
                                if !shouldSkipLargeFileDir(namePtr: namePtr, nameLen: entry.nameLen, includeHidden: includeHidden, decodedName: &dirName),
                                   let dirName,
                                   !shouldSkipSystemVirtualDir(parentPath: dirPath, name: dirName)
                                {
                                    let off = arena.count
                                    arena.append(contentsOf: UnsafeBufferPointer(start: namePtr, count: entry.nameLen))
                                    if arena.last != 0 { arena.append(0) }
                                    children.append((dirPrefix + dirName, off))
                                }
                            }
                        }
                        entryPtr = entryEnd
                    }
                }

                for (childPath, off) in children where !stop {
                    let childFD = arena.withUnsafeBufferPointer { base -> Int32 in
                        guard let ptr = base.baseAddress else { return -1 }
                        return openat(fd, ptr + off, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
                    }
                    if childFD >= 0 {
                        walk(fd: childFD, dirPath: childPath, depth: depth + 1)
                        close(childFD)
                    }
                }
                arena.removeSubrange(arenaStart..<arena.count)
            }

            while !stop, let (dirPath, depth) = pool.popJob(isPrimary: isPrimary) {
                defer { pool.finishJob() }
                let fd = open(dirPath, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
                guard fd >= 0 else { continue }

                if depth == 1 && maxDepth >= 2 && acquiredHelpers > 0 {
                    var subJobs: [(String, Int)] = []
                    let dirPrefix = dirPath.hasSuffix("/") ? dirPath : dirPath + "/"
                    while !stop {
                        let count = Int(getattrlistbulk(fd, &localAttr, buf, bulkBufferSize, UInt64(FSOPT_NOFOLLOW)))
                        if count <= 0 { break }
                        var entryPtr = buf
                        for _ in 0..<count {
                            localVisited += 1
                            if localVisited >= 256 {
                                if !pool.flushVisited(localVisited, isPrimary: isPrimary) {
                                    stop = true
                                    localVisited = 0
                                    break
                                }
                                localVisited = 0
                            }
                            guard let (entry, entryEnd) = parseEntry(at: entryPtr, rootDev: rootDev) else { break }
                            if entry.objType == vregType {
                                if entry.allocSize >= minBytes && (entry.flags & sfDatalessFlag) == 0,
                                   let namePtr = entry.namePtr, entry.nameLen > 0
                                {
                                    let name = decodeName(namePtr, length: entry.nameLen)
                                    let relParent: String? = dirPath == rootPath
                                        ? nil
                                        : (dirPath.hasPrefix(rootPrefix) ? String(dirPath.dropFirst(rootPrefix.count)) : ByteFormat.abbreviateHome(dirPath))
                                    let key = (entry.linkCount > 1 && entry.fileID != 0)
                                        ? InodeKey(dev: entry.dev, fileID: entry.fileID)
                                        : nil
                                    localHits.append(
                                        CandidateHit(
                                            name: name,
                                            fullPath: dirPrefix + name,
                                            relParent: relParent,
                                            allocSize: entry.allocSize,
                                            hardlinkKey: key
                                        )
                                    )
                                }
                            } else if entry.objType == vdirType {
                                let isMount = (entry.mountStatus & UInt32(DIR_MNTSTATUS_MNTPOINT)) != 0
                                if !isMount && entry.dev == rootDev,
                                   let namePtr = entry.namePtr, entry.nameLen > 0
                                {
                                    var dirName: String?
                                    if !shouldSkipLargeFileDir(namePtr: namePtr, nameLen: entry.nameLen, includeHidden: includeHidden, decodedName: &dirName),
                                       let dirName,
                                       !shouldSkipSystemVirtualDir(parentPath: dirPath, name: dirName)
                                    {
                                        subJobs.append((dirPrefix + dirName, 2))
                                    }
                                }
                            }
                            entryPtr = entryEnd
                        }
                    }
                    close(fd)
                    if !stop {
                        pool.pushJobs(subJobs)
                    }
                } else {
                    walk(fd: fd, dirPath: dirPath, depth: depth)
                    close(fd)
                }
            }

            pool.merge(hits: localHits, unflushedVisited: localVisited)
        }

        if acquiredHelpers > 0 {
            let group = DispatchGroup()
            for _ in 0..<acquiredHelpers {
                group.enter()
                walkerQueue.async {
                    defer {
                        extraWorkerSlots.signal()
                        group.leave()
                    }
                    runWorker(isPrimary: false)
                }
            }
            runWorker(isPrimary: true)
            group.wait()
        } else {
            runWorker(isPrimary: true)
        }

        // Deduplicate hardlinks deterministically and return top `limit` largest files
        var seenHardlinks = Set<InodeKey>()
        var results: [SpaceNode] = []
        results.reserveCapacity(pool.hits.count)
        for hit in pool.hits {
            if let key = hit.hardlinkKey, !seenHardlinks.insert(key).inserted {
                continue
            }
            results.append(
                SpaceNode(
                    name: hit.name,
                    path: hit.fullPath,
                    relativeParent: hit.relParent,
                    sizeBytes: hit.allocSize,
                    isDirectory: false,
                    itemCount: 1,
                    colorIndex: results.count % 6
                )
            )
        }
        results.sort { $0.sizeBytes > $1.sizeBytes }
        return Array(results.prefix(limit))
    }

    private static func decodeName(_ ptr: UnsafePointer<CChar>, length: Int) -> String {
        let bytes = UnsafeRawBufferPointer(start: ptr, count: length)
        if let nul = bytes.firstIndex(of: 0) {
            return String(decoding: bytes[..<nul], as: UTF8.self)
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    // MARK: - Fallback POSIX fts_open Sizer (Non-APFS Volumes)

    public static func fallbackFTSSize(
        at url: URL,
        maxEntries: Int = 50_000,
        maxDepth: Int = 10
    ) -> (bytes: Int64, count: Int, truncated: Bool) {
        url.path.withCString { cPath -> (Int64, Int, Bool) in
            let mutable = strdup(cPath)
            defer { free(mutable) }
            var paths: [UnsafeMutablePointer<CChar>?] = [mutable, nil]
            guard let fts = fts_open(&paths, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else {
                return (0, 0, false)
            }
            defer { fts_close(fts) }

            var totalBytes: Int64 = 0
            var fileCount = 0
            var visited = 0
            var truncated = false
            var seenHardlinks = Set<InodeKey>()

            while let entry = fts_read(fts) {
                visited += 1
                if (visited & 255) == 0 && Task.isCancelled {
                    truncated = true
                    break
                }
                if visited > maxEntries {
                    truncated = true
                    break
                }
                let info = Int32(entry.pointee.fts_info)
                if info == FTS_D {
                    if let pPtr = entry.pointee.fts_path, shouldSkipSystemVirtualPath(String(cString: pPtr)) {
                        fts_set(fts, entry, FTS_SKIP)
                        continue
                    }
                    if Int(entry.pointee.fts_level) > maxDepth {
                        truncated = true
                        fts_set(fts, entry, FTS_SKIP)
                    }
                    continue
                }
                if info == FTS_F, let statPtr = entry.pointee.fts_statp {
                    let st = statPtr.pointee
                    if (st.st_flags & sfDatalessFlag) != 0 { continue }
                    if st.st_nlink > 1 {
                        if !seenHardlinks.insert(InodeKey(dev: st.st_dev, fileID: UInt64(st.st_ino))).inserted {
                            continue
                        }
                    }
                    let blocks = Int64(st.st_blocks)
                    totalBytes += blocks > 0 ? blocks * 512 : 0
                    fileCount += 1
                }
            }
            return (totalBytes, max(1, fileCount), truncated)
        }
    }
}
