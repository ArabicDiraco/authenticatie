import Foundation

/// Reader for the AUTHENTIC Dot Code (version 3): the round dot code that "Log in with AUTHENTIC"
/// pages show instead of a QR code. Spec: docs/DOT-CODE.md. Reference implementation:
/// sdk/dotcode/authentic-dotcode.js; this file must stay bit-for-bit compatible with it.
///
/// Pure Swift with no UIKit, so it is unit-tested on Linux too. The camera hands it greyscale
/// frames (the luma plane); a successful read gives the login request's id, scan token and code.
enum DotCode {
    static let version: UInt8 = 3
    static let radius = 19
    static let marker = 12
    static let markerClear = 4.6
    /// Half the side of an anchor square (top right and bottom left).
    static let anchorHalf = 1.1
    static let rings = 16
    static let ringFirst = 4.2
    static let ringStep = 0.98
    static let payloadBytes = 53
    static let codeAlphabet = Array("ABCDEFGHJKMNPQRSTUVWXYZ23456789")
    static let markers: [(Double, Double)] = [
        (Double(-marker), Double(-marker)),
        (Double(marker), Double(-marker)),
        (Double(marker), Double(marker)),
        (Double(-marker), Double(marker)),
    ]
    /// Bullseyes top left and bottom right; anchors (solid squares) top right and bottom left.
    static let anchors: [(Double, Double)] = [markers[1], markers[3]]

    struct Login: Equatable {
        let id: String
        let token: String
        let code: String

        /// The same link the QR code carries, for the existing approval flow.
        func appLink(hash: (String, String, String) -> String) -> String {
            "authentic://login/\(hash(id, token, code))/\(id)/\(token)/\(code)"
        }
    }

    // MARK: Layout

    struct Layout {
        let cells: [(Double, Double)]
        let count: Int
        let totalBytes: Int
        let ecBytes: Int
        let stride: Int
        let whiten: [UInt8]
    }

    static let layout: Layout = {
        // Concentric rings, clockwise from the top; odd rings turned by half a dot. Same arithmetic as the JS.
        var cells: [(Double, Double)] = []
        for i in 0..<rings {
            let r = ringFirst + ringStep * Double(i)
            let n = Int((2 * Double.pi * r).rounded())
            let turn = i % 2 == 1 ? Double.pi / Double(n) : 0
            for j in 0..<n {
                let a = -Double.pi / 2 + turn + (2 * Double.pi * Double(j)) / Double(n)
                let x = r * cos(a), y = r * sin(a)
                let nearMarker = markers.contains { m in
                    let dx = x - m.0, dy = y - m.1
                    return (dx * dx + dy * dy).squareRoot() <= markerClear
                }
                if nearMarker { continue }
                cells.append((x, y))
            }
        }
        let count = cells.count
        let totalBytes = count / 8
        var stride = Int(Double(count) * 0.618)
        while gcd(stride, count) != 1 { stride += 1 }
        var whiten = [UInt8](repeating: 0, count: count)
        var state: UInt32 = 0x4155_5448 // "AUTH"
        for k in 0..<count {
            state ^= state << 13
            state ^= state >> 17
            state ^= state << 5
            whiten[k] = UInt8(state >> 31)
        }
        return Layout(cells: cells, count: count, totalBytes: totalBytes, ecBytes: totalBytes - payloadBytes,
                      stride: stride, whiten: whiten)
    }()

    private static func gcd(_ a: Int, _ b: Int) -> Int {
        var (a, b) = (a, b)
        while b != 0 { (a, b) = (b, a % b) }
        return a
    }

    // MARK: Payload

    static func unpack(_ bytes: [UInt8]) -> Login? {
        guard bytes.count == payloadBytes, bytes[0] == version else { return nil }
        let hex = bytes[1..<17].map { String(format: "%02x", $0) }.joined()
        let h = Array(hex)
        let id = String(h[0..<8]) + "-" + String(h[8..<12]) + "-" + String(h[12..<16]) + "-" + String(h[16..<20]) + "-" + String(h[20..<32])
        let token = Data(bytes[17..<49]).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        var packed = UInt32(bytes[49]) << 24 | UInt32(bytes[50]) << 16 | UInt32(bytes[51]) << 8 | UInt32(bytes[52])
        guard packed < 887_503_681 else { return nil } // 31^6
        var code = ""
        for _ in 0..<6 {
            code = String(codeAlphabet[Int(packed % 31)]) + code
            packed /= 31
        }
        return Login(id: id, token: token, code: code)
    }

    // MARK: Reed–Solomon (GF(256), polynomial 0x11d, generator 2, first root α⁰)

    private static let tables: (exp: [UInt8], log: [Int]) = {
        var exp = [UInt8](repeating: 0, count: 512)
        var log = [Int](repeating: 0, count: 256)
        var x = 1
        for i in 0..<255 {
            exp[i] = UInt8(x)
            log[x] = i
            x <<= 1
            if x & 0x100 != 0 { x ^= 0x11d }
        }
        for i in 255..<512 { exp[i] = exp[i - 255] }
        return (exp, log)
    }()

    private static func mul(_ a: UInt8, _ b: UInt8) -> UInt8 {
        a == 0 || b == 0 ? 0 : tables.exp[tables.log[Int(a)] + tables.log[Int(b)]]
    }
    private static func div(_ a: UInt8, _ b: UInt8) -> UInt8 {
        a == 0 ? 0 : tables.exp[(tables.log[Int(a)] + 255 - tables.log[Int(b)]) % 255]
    }
    private static func pow2(_ n: Int) -> UInt8 { tables.exp[((n % 255) + 255) % 255] }
    private static func inv(_ a: UInt8) -> UInt8 { tables.exp[255 - tables.log[Int(a)]] }

    private static func polyScale(_ p: [UInt8], _ s: UInt8) -> [UInt8] { p.map { mul($0, s) } }
    private static func polyAdd(_ p: [UInt8], _ q: [UInt8]) -> [UInt8] {
        var r = [UInt8](repeating: 0, count: max(p.count, q.count))
        for i in 0..<p.count { r[i + r.count - p.count] = p[i] }
        for i in 0..<q.count { r[i + r.count - q.count] ^= q[i] }
        return r
    }
    private static func polyMul(_ p: [UInt8], _ q: [UInt8]) -> [UInt8] {
        var r = [UInt8](repeating: 0, count: p.count + q.count - 1)
        for j in 0..<q.count { for i in 0..<p.count { r[i + j] ^= mul(p[i], q[j]) } }
        return r
    }
    private static func polyEval(_ p: [UInt8], _ x: UInt8) -> UInt8 {
        var y = p[0]
        for i in 1..<p.count { y = mul(y, x) ^ p[i] }
        return y
    }

    /// Corrects up to nsym/2 byte errors; returns the data bytes, or nil.
    static func rsDecode(_ codeword: [UInt8], nsym: Int) -> [UInt8]? {
        var msg = codeword
        var synd: [UInt8] = [0]
        for i in 0..<nsym { synd.append(polyEval(msg, pow2(i))) }
        if synd.allSatisfy({ $0 == 0 }) { return Array(msg[0..<(msg.count - nsym)]) }

        // Berlekamp–Massey.
        var errLoc: [UInt8] = [1]
        var oldLoc: [UInt8] = [1]
        for i in 0..<nsym {
            let k = i + 1
            var delta = synd[k]
            if errLoc.count > 1 {
                for j in 1..<errLoc.count { delta ^= mul(errLoc[errLoc.count - 1 - j], synd[k - j]) }
            }
            oldLoc.append(0)
            if delta != 0 {
                if oldLoc.count > errLoc.count {
                    let newLoc = polyScale(oldLoc, delta)
                    oldLoc = polyScale(errLoc, inv(delta))
                    errLoc = newLoc
                }
                errLoc = polyAdd(errLoc, polyScale(oldLoc, delta))
            }
        }
        while let first = errLoc.first, first == 0 { errLoc.removeFirst() }
        let errs = errLoc.count - 1
        if errs * 2 > nsym { return nil }

        // Chien search.
        let rev = Array(errLoc.reversed())
        var errPos: [Int] = []
        for i in 0..<msg.count where polyEval(rev, pow2(i)) == 0 { errPos.append(msg.count - 1 - i) }
        if errPos.count != errs { return nil }

        // Forney.
        let coefPos = errPos.map { msg.count - 1 - $0 }
        var locator: [UInt8] = [1]
        for c in coefPos { locator = polyMul(locator, polyAdd([1], [pow2(c), 0])) }
        let product = polyMul(Array(synd.reversed()), locator)
        let remainder = Array(product[(product.count - locator.count)...])
        let xs = coefPos.map { pow2($0) }
        for i in 0..<xs.count {
            let xiInv = inv(xs[i])
            var prime: UInt8 = 1
            for j in 0..<xs.count where j != i { prime = mul(prime, 1 ^ mul(xiInv, xs[j])) }
            if prime == 0 { return nil }
            let y = mul(xs[i], polyEval(remainder, xiInv))
            msg[errPos[i]] ^= div(y, prime)
        }
        for i in 0..<nsym where polyEval(msg, pow2(i)) != 0 { return nil }
        return Array(msg[0..<(msg.count - nsym)])
    }

    // MARK: Reading

    /// Reads the cells' sampled bits (dark = 1) back into the login.
    static func decodeBits(_ darkByCell: [UInt8]) -> Login? {
        let l = layout
        var codeword = [UInt8](repeating: 0, count: l.totalBytes)
        for k in 0..<(l.totalBytes * 8) {
            let bit = darkByCell[(k * l.stride) % l.count] ^ l.whiten[k]
            if bit != 0 { codeword[k >> 3] |= 1 << (7 - (k & 7)) }
        }
        guard let data = rsDecode(codeword, nsym: l.ecBytes) else { return nil }
        return unpack(data)
    }

    /// Finds and reads a Dot Code in a greyscale image (one byte per pixel, `bytesPerRow` apart).
    static func read(gray: UnsafeBufferPointer<UInt8>, width: Int, height: Int, bytesPerRow: Int) -> Login? {
        let dark = binarize(gray: gray, width: width, height: height, bytesPerRow: bytesPerRow)
        let found = Array(findMarkers(dark: dark, width: width, height: height).prefix(6))
        if found.count < 2 { return nil }
        let blobs = findBlobs(dark: dark, width: width, height: height)
        for pair in combinations(found.count, 2) {
            // Either bullseye may be the top-left one.
            for (tl, br) in [(found[pair[0]], found[pair[1]]), (found[pair[1]], found[pair[0]])] {
                let (tr, bl) = findAnchors(blobs: blobs, tl: tl, br: br)
                for a in tr {
                    for b in bl {
                        guard let map = homography(from: markers, to: [(tl.x, tl.y), a, (br.x, br.y), b]),
                              let bits = sample(map: map, dark: dark, width: width, height: height),
                              let login = decodeBits(bits)
                        else { continue }
                        return login
                    }
                }
            }
        }
        return nil
    }

    static func read(gray: [UInt8], width: Int, height: Int) -> Login? {
        gray.withUnsafeBufferPointer { read(gray: $0, width: width, height: height, bytesPerRow: width) }
    }

    /// Adaptive threshold: dark when 15% below the mean of the neighbourhood.
    static func binarize(gray: UnsafeBufferPointer<UInt8>, width: Int, height: Int, bytesPerRow: Int) -> [UInt8] {
        let w1 = width + 1
        var integral = [Double](repeating: 0, count: w1 * (height + 1))
        for y in 0..<height {
            var row = 0.0
            for x in 0..<width {
                row += Double(gray[y * bytesPerRow + x])
                integral[(y + 1) * w1 + x + 1] = integral[y * w1 + x + 1] + row
            }
        }
        let half = max(8, max(width, height) / 16)
        var out = [UInt8](repeating: 0, count: width * height)
        for y in 0..<height {
            let y0 = max(0, y - half), y1 = min(height, y + half + 1)
            for x in 0..<width {
                let x0 = max(0, x - half), x1 = min(width, x + half + 1)
                let sum = integral[y1 * w1 + x1] - integral[y0 * w1 + x1] - integral[y1 * w1 + x0] + integral[y0 * w1 + x0]
                let mean = sum / Double((x1 - x0) * (y1 - y0))
                out[y * width + x] = Double(gray[y * bytesPerRow + x]) * 100 < mean * 85 ? 1 : 0
            }
        }
        return out
    }

    struct Marker {
        var x: Double
        var y: Double
        var size: Double
        var n: Int
    }

    private static func ratioOK(_ runs: [Int]) -> Bool {
        let total = runs.reduce(0, +)
        if total < 7 { return false }
        let u = Double(total) / 7
        let tol = u * 0.7
        return abs(Double(runs[0]) - u) < tol && abs(Double(runs[1]) - u) < tol
            && abs(Double(runs[2]) - 3 * u) < tol * 2
            && abs(Double(runs[3]) - u) < tol && abs(Double(runs[4]) - u) < tol
    }

    private static func crossCheck(_ dark: [UInt8], _ width: Int, _ height: Int, x: Int, y: Int,
                                   dx: Int, dy: Int, maxTotal: Int) -> (offset: Double, total: Int)? {
        func at(_ i: Int) -> Int {
            let px = x + dx * i, py = y + dy * i
            return px >= 0 && py >= 0 && px < width && py < height ? Int(dark[py * width + px]) : -1
        }
        if at(0) != 1 { return nil }
        var runs = [0, 0, 0, 0, 0]
        var i = 0
        while at(i) == 1 && i < maxTotal { runs[2] += 1; i += 1 }
        let centreEnd = i
        for (slot, colour) in [(3, 0), (4, 1)] {
            while at(i) == colour && i < maxTotal { runs[slot] += 1; i += 1 }
        }
        i = -1
        while at(i) == 1 && -i < maxTotal { runs[2] += 1; i -= 1 }
        let centreStart = i + 1
        for (slot, colour) in [(1, 0), (0, 1)] {
            while at(i) == colour && -i < maxTotal { runs[slot] += 1; i -= 1 }
        }
        if runs.contains(0) || !ratioOK(runs) { return nil }
        return (Double(centreStart + centreEnd - 1) / 2, runs.reduce(0, +))
    }

    /// Bullseye markers, strongest first: rows, columns and both diagonals read 1:1:3:1:1.
    static func findMarkers(dark: [UInt8], width: Int, height: Int) -> [Marker] {
        var hits: [Marker] = []
        for y in 0..<height {
            var runs: [Int] = []
            var colour = Int(dark[y * width])
            var length = 0
            for x in 0...width {
                let c = x < width ? Int(dark[y * width + x]) : -1
                if c == colour { length += 1; continue }
                runs.append(length)
                if runs.count > 5 { runs.removeFirst() }
                if colour == 1 && runs.count == 5 && ratioOK(runs) {
                    let total = runs.reduce(0, +)
                    // Same rounding as the reference (JavaScript Math.round: halves go up).
                    var cx = Double(x - runs[4] - runs[3]) - Double(runs[2]) / 2
                    let rcx = Int((cx + 0.5).rounded(.down))
                    if let v = crossCheck(dark, width, height, x: rcx, y: y, dx: 0, dy: 1, maxTotal: total * 2),
                       abs(Double(v.total - total)) < Double(total) * 0.5 {
                        let cy = Double(y) + v.offset
                        let rcy = Int((cy + 0.5).rounded(.down))
                        if let h = crossCheck(dark, width, height, x: rcx, y: rcy, dx: 1, dy: 0, maxTotal: total * 2) {
                            cx = Double(rcx) + h.offset
                            let rx = Int((cx + 0.5).rounded(.down))
                            if crossCheck(dark, width, height, x: rx, y: rcy, dx: 1, dy: 1, maxTotal: total * 2) != nil,
                               crossCheck(dark, width, height, x: rx, y: rcy, dx: 1, dy: -1, maxTotal: total * 2) != nil {
                                hits.append(Marker(x: cx, y: cy, size: Double(h.total + v.total) / 2, n: 1))
                            }
                        }
                    }
                }
                colour = c
                length = 1
            }
        }
        var clusters: [Marker] = []
        for hit in hits {
            if let i = clusters.firstIndex(where: { hypot($0.x - hit.x, $0.y - hit.y) < $0.size * 0.3 }) {
                var c = clusters[i]
                let n = Double(c.n)
                c.x = (c.x * n + hit.x) / (n + 1)
                c.y = (c.y * n + hit.y) / (n + 1)
                c.size = (c.size * n + hit.size) / (n + 1)
                c.n += 1
                clusters[i] = c
            } else {
                clusters.append(hit)
            }
        }
        // Stable, like the reference's Array.sort.
        return clusters.enumerated().sorted { a, b in
            a.element.n != b.element.n ? a.element.n > b.element.n : a.offset < b.offset
        }.map(\.element)
    }

    private static func combinations(_ n: Int, _ k: Int) -> [[Int]] {
        var result: [[Int]] = []
        func walk(_ start: Int, _ picked: [Int]) {
            if picked.count == k { result.append(picked); return }
            if start >= n { return }
            for i in start..<n { walk(i + 1, picked + [i]) }
        }
        walk(0, [])
        return result
    }

    struct Blob {
        let x: Double
        let y: Double
        let area: Int
    }

    /// Solid dark blobs that could be anchors (every 4-connected dark region, compact enough).
    static func findBlobs(dark: [UInt8], width: Int, height: Int) -> [Blob] {
        var label = [UInt8](repeating: 0, count: width * height)
        var blobs: [Blob] = []
        var stack: [Int] = []
        for start in 0..<(width * height) {
            if dark[start] == 0 || label[start] != 0 { continue }
            label[start] = 1
            stack.append(start)
            var area = 0, sx = 0, sy = 0
            var minX = width, maxX = 0, minY = height, maxY = 0
            while let i = stack.popLast() {
                let x = i % width, y = i / width
                area += 1; sx += x; sy += y
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
                if x + 1 < width && dark[i + 1] != 0 && label[i + 1] == 0 { label[i + 1] = 1; stack.append(i + 1) }
                if x > 0 && dark[i - 1] != 0 && label[i - 1] == 0 { label[i - 1] = 1; stack.append(i - 1) }
                if y + 1 < height && dark[i + width] != 0 && label[i + width] == 0 { label[i + width] = 1; stack.append(i + width) }
                if y > 0 && dark[i - width] != 0 && label[i - width] == 0 { label[i - width] = 1; stack.append(i - width) }
            }
            if area < 12 { continue }
            let bw = Double(maxX - minX + 1), bh = Double(maxY - minY + 1)
            if bw > bh * 2.5 || bh > bw * 2.5 || Double(area) < bw * bh * 0.4 { continue }
            blobs.append(Blob(x: Double(sx) / Double(area), y: Double(sy) / Double(area), area: area))
        }
        return blobs
    }

    /// Anchor candidates (top right, bottom left) for bullseyes taken as top left and bottom right:
    /// blobs of about an anchor's size on each side of the line between the bullseyes, nearest first
    /// to where the bullseyes predict them. Up to 4 each. Same rules as the reference.
    static func findAnchors(blobs: [Blob], tl: Marker, br: Marker) -> ([(Double, Double)], [(Double, Double)]) {
        let dx = br.x - tl.x, dy = br.y - tl.y
        let span = Double(2 * marker)
        let sr = (dx + dy) / (2 * span), si = (dy - dx) / (2 * span)
        let unit = (sr * sr + si * si).squareRoot()
        if unit < 1 { return ([], []) }
        let expected = (2 * anchorHalf * unit) * (2 * anchorHalf * unit)
        let mx = (tl.x + br.x) / 2, my = (tl.y + br.y) / 2
        let fits = blobs.filter { (b: Blob) -> Bool in
            let area = Double(b.area)
            if area <= expected * 0.2 || area >= expected * 3 { return false }
            let fromTL: Double = hypot(b.x - tl.x, b.y - tl.y)
            let fromBR: Double = hypot(b.x - br.x, b.y - br.y)
            let fromMid: Double = hypot(b.x - mx, b.y - my)
            return fromTL > 4 * unit && fromBR > 4 * unit && fromMid > 6 * unit
        }
        func candidates(_ k: Int) -> [(Double, Double)] {
            let ox = anchors[k].0 + Double(marker), oy = anchors[k].1 + Double(marker)
            let px = tl.x + sr * ox - si * oy, py = tl.y + si * ox + sr * oy
            let sign: Double = k == 0 ? -1 : 1
            var picked: [(offset: Int, x: Double, y: Double, d: Double)] = []
            for (offset, b) in fits.enumerated() {
                let side: Double = dx * (b.y - tl.y) - dy * (b.x - tl.x)
                if side * sign <= 0 { continue }
                picked.append((offset, b.x, b.y, hypot(b.x - px, b.y - py)))
            }
            picked.sort { $0.d != $1.d ? $0.d < $1.d : $0.offset < $1.offset }
            return picked.prefix(4).map { ($0.x, $0.y) }
        }
        return (candidates(0), candidates(1))
    }

    /// Grid → image perspective transform from four point pairs.
    static func homography(from: [(Double, Double)], to: [(Double, Double)]) -> ((Double, Double) -> (Double, Double))? {
        var a: [[Double]] = []
        var b: [Double] = []
        for i in 0..<4 {
            let (x, y) = from[i], (u, v) = to[i]
            a.append([x, y, 1, 0, 0, 0, -u * x, -u * y]); b.append(u)
            a.append([0, 0, 0, x, y, 1, -v * x, -v * y]); b.append(v)
        }
        for col in 0..<8 {
            var pivot = col
            for r in (col + 1)..<8 where abs(a[r][col]) > abs(a[pivot][col]) { pivot = r }
            if abs(a[pivot][col]) < 1e-9 { return nil }
            a.swapAt(col, pivot)
            b.swapAt(col, pivot)
            for r in 0..<8 where r != col {
                let f = a[r][col] / a[col][col]
                for c in col..<8 { a[r][c] -= f * a[col][c] }
                b[r] -= f * b[col]
            }
        }
        let h = (0..<8).map { b[$0] / a[$0][$0] }
        return { x, y in
            let w = h[6] * x + h[7] * y + 1
            return ((h[0] * x + h[1] * y + h[2]) / w, (h[3] * x + h[4] * y + h[5]) / w)
        }
    }

    private static func sample(map: (Double, Double) -> (Double, Double), dark: [UInt8], width: Int, height: Int) -> [UInt8]? {
        let cells = layout.cells
        var out = [UInt8](repeating: 0, count: cells.count)
        let offsets: [(Double, Double)] = [(0, 0), (0.15, 0), (-0.15, 0), (0, 0.15), (0, -0.15)]
        for (i, cell) in cells.enumerated() {
            var votes = 0
            for (ox, oy) in offsets {
                let (x, y) = map(cell.0 + ox, cell.1 + oy)
                let px = Int((x + 0.5).rounded(.down)), py = Int((y + 0.5).rounded(.down))
                if px < 0 || py < 0 || px >= width || py >= height { return nil }
                votes += Int(dark[py * width + px])
            }
            out[i] = votes >= 3 ? 1 : 0
        }
        return out
    }
}
