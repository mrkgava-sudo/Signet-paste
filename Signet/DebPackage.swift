import Foundation
import zlib

/// A tweak ready to be injected during signing: either a plain `.dylib` or a
/// `.deb` package that was unpacked into a folder of dylibs and resources.
struct SignetTweakPackage: Hashable {
    let title: String
    let dylibs: [URL]
    let resources: [URL]

    var summary: String {
        let count = dylibs.count
        let word = count == 1 ? "1 dylib" : "\(count) dylib"
        return resources.isEmpty ? word : "\(word) + \(resources.count) ресурс."
    }
}

enum DebPackageError: LocalizedError {
    case notArchive
    case missingDataArchive
    case unsupportedCompression(String)
    case corrupt(String)
    case tooLarge
    case noTweaks

    var errorDescription: String? {
        switch self {
        case .notArchive:
            return "Файл не похож на пакет .deb (не найден ar-контейнер)."
        case .missingDataArchive:
            return "В пакете .deb нет архива data.tar."
        case .unsupportedCompression(let name):
            return "Сжатие data.tar.\(name) пока не поддерживается. Нужен .lzma, .gz или .xz."
        case .corrupt(let detail):
            return "Пакет .deb повреждён: \(detail)."
        case .tooLarge:
            return "Пакет .deb слишком большой для распаковки."
        case .noTweaks:
            return "В пакете .deb не найден ни один .dylib."
        }
    }
}

// MARK: - ar container

private struct ArMember {
    let name: String
    let bytes: [UInt8]
}

private enum ArArchive {
    static func parse(_ bytes: [UInt8]) throws -> [ArMember] {
        let magic: [UInt8] = Array("!<arch>\n".utf8)
        guard bytes.count >= 8, Array(bytes[0..<8]) == magic else { throw DebPackageError.notArchive }
        var members: [ArMember] = []
        var longNames: [UInt8]?
        var offset = 8
        while offset + 60 <= bytes.count {
            let header = offset
            let rawName = ascii(bytes, header, 16).trimmingCharacters(in: .whitespaces)
            let sizeText = ascii(bytes, header + 48, 10).trimmingCharacters(in: .whitespaces)
            guard let size = Int(sizeText), size >= 0 else { break }
            var start = header + 60
            let end = start + size
            guard end <= bytes.count else { break }
            var name = rawName
            if name == "//" {
                longNames = Array(bytes[start..<end])
            } else if name.hasPrefix("#1/") {
                let length = Int(name.dropFirst(3)) ?? 0
                guard start + length <= end else { break }
                name = String(decoding: bytes[start..<(start + length)], as: UTF8.self)
                start += length
            } else if name.hasPrefix("/"), let index = Int(name.dropFirst()), let table = longNames, index < table.count {
                var stop = index
                while stop < table.count, table[stop] != 0x2F, table[stop] != 0x0A { stop += 1 }
                name = String(decoding: table[index..<stop], as: UTF8.self)
            }
            while name.hasSuffix("/") { name.removeLast() }
            if !name.isEmpty, name != "//" {
                members.append(ArMember(name: name, bytes: Array(bytes[start..<end])))
            }
            offset = end + (size % 2)
        }
        return members
    }

    private static func ascii(_ bytes: [UInt8], _ start: Int, _ count: Int) -> String {
        let end = min(start + count, bytes.count)
        guard start < end else { return "" }
        return String(decoding: bytes[start..<end], as: UTF8.self)
    }
}

// MARK: - LZMA / LZMA2 decoder

private final class LZMADecoder {
    let limit: Int
    var output: [UInt8] = []

    private var lc = 3
    private var lp = 0
    private var pb = 2
    private var posMask = 3
    private var litPosMask = 0
    private var literalProbs = [UInt16]()

    private var isMatch = [UInt16]()
    private var isRep = [UInt16]()
    private var isRepG0 = [UInt16]()
    private var isRepG1 = [UInt16]()
    private var isRepG2 = [UInt16]()
    private var isRep0Long = [UInt16]()
    private var posSlot = [UInt16]()
    private var posDecoders = [UInt16]()
    private var align = [UInt16]()
    private var lenChoice: UInt16 = 1024
    private var lenChoice2: UInt16 = 1024
    private var lenLow = [UInt16]()
    private var lenMid = [UInt16]()
    private var lenHigh = [UInt16]()
    private var repLenChoice: UInt16 = 1024
    private var repLenChoice2: UInt16 = 1024
    private var repLenLow = [UInt16]()
    private var repLenMid = [UInt16]()
    private var repLenHigh = [UInt16]()

    private var state = 0
    private var rep0 = 0
    private var rep1 = 0
    private var rep2 = 0
    private var rep3 = 0

    private struct RangeDecoder {
        let bytes: [UInt8]
        var pos: Int
        let end: Int
        var range: UInt32 = 0xFFFF_FFFF
        var code: UInt32 = 0

        init(bytes: [UInt8], range: Range<Int>) {
            self.bytes = bytes
            self.pos = range.lowerBound
            self.end = range.upperBound
            _ = nextByte()
            for _ in 0..<4 { code = (code << 8) | UInt32(nextByte()) }
        }

        mutating func nextByte() -> UInt8 {
            if pos < end {
                let byte = bytes[pos]
                pos += 1
                return byte
            }
            return 0
        }

        mutating func normalize() {
            if range < 0x0100_0000 {
                range = range &<< 8
                code = (code &<< 8) | UInt32(nextByte())
            }
        }

        mutating func decodeBit(_ probability: inout UInt16) -> Int {
            let bound = (range >> 11) &* UInt32(probability)
            if code < bound {
                range = bound
                probability = probability &+ ((2048 &- probability) >> 5)
                normalize()
                return 0
            } else {
                range = range &- bound
                code = code &- bound
                probability = probability &- (probability >> 5)
                normalize()
                return 1
            }
        }

        mutating func decodeDirectBits(_ bits: Int) -> Int {
            var result = 0
            for _ in 0..<bits {
                range >>= 1
                if code >= range {
                    code = code &- range
                    result = (result << 1) | 1
                } else {
                    result <<= 1
                }
                normalize()
            }
            return result
        }
    }

    init(limit: Int) {
        self.limit = limit
        isMatch = [UInt16](repeating: 1024, count: 12 * 16)
        isRep = [UInt16](repeating: 1024, count: 12)
        isRepG0 = [UInt16](repeating: 1024, count: 12)
        isRepG1 = [UInt16](repeating: 1024, count: 12)
        isRepG2 = [UInt16](repeating: 1024, count: 12)
        isRep0Long = [UInt16](repeating: 1024, count: 12 * 16)
        posSlot = [UInt16](repeating: 1024, count: 4 * 64)
        posDecoders = [UInt16](repeating: 1024, count: 115)
        align = [UInt16](repeating: 1024, count: 16)
        lenLow = [UInt16](repeating: 1024, count: 16 * 8)
        lenMid = [UInt16](repeating: 1024, count: 16 * 8)
        lenHigh = [UInt16](repeating: 1024, count: 256)
        repLenLow = [UInt16](repeating: 1024, count: 16 * 8)
        repLenMid = [UInt16](repeating: 1024, count: 16 * 8)
        repLenHigh = [UInt16](repeating: 1024, count: 256)
        literalProbs = [UInt16](repeating: 1024, count: 0x300 << 2)
    }

    func setProperties(_ byte: UInt8) throws {
        let value = Int(byte)
        guard value < 9 * 5 * 5 else { throw DebPackageError.corrupt("некорректные свойства LZMA") }
        let newLC = value % 9
        let newLP = (value / 9) % 5
        let newPB = (value / 9) / 5
        guard newLC + newLP <= 6 else { throw DebPackageError.corrupt("некорректные свойства LZMA") }
        lc = newLC
        lp = newLP
        pb = newPB
        posMask = (1 << pb) - 1
        litPosMask = (1 << lp) - 1
        literalProbs = [UInt16](repeating: 1024, count: 0x300 << (lc + lp))
        resetModels()
    }

    func resetModels() {
        state = 0
        rep0 = 0
        rep1 = 0
        rep2 = 0
        rep3 = 0
        for index in isMatch.indices { isMatch[index] = 1024 }
        for index in isRep.indices { isRep[index] = 1024 }
        for index in isRepG0.indices { isRepG0[index] = 1024 }
        for index in isRepG1.indices { isRepG1[index] = 1024 }
        for index in isRepG2.indices { isRepG2[index] = 1024 }
        for index in isRep0Long.indices { isRep0Long[index] = 1024 }
        for index in posSlot.indices { posSlot[index] = 1024 }
        for index in posDecoders.indices { posDecoders[index] = 1024 }
        for index in align.indices { align[index] = 1024 }
        for index in lenLow.indices { lenLow[index] = 1024 }
        for index in lenMid.indices { lenMid[index] = 1024 }
        for index in lenHigh.indices { lenHigh[index] = 1024 }
        for index in repLenLow.indices { repLenLow[index] = 1024 }
        for index in repLenMid.indices { repLenMid[index] = 1024 }
        for index in repLenHigh.indices { repLenHigh[index] = 1024 }
        for index in literalProbs.indices { literalProbs[index] = 1024 }
        lenChoice = 1024
        lenChoice2 = 1024
        repLenChoice = 1024
        repLenChoice2 = 1024
    }

    func decodeChunk(bytes: [UInt8], range: Range<Int>, target: Int) throws {
        var rc = RangeDecoder(bytes: bytes, range: range)
        try decodeLoop(&rc, target: target)
    }

    func decodeStream(bytes: [UInt8], range: Range<Int>, target: Int?) throws {
        var rc = RangeDecoder(bytes: bytes, range: range)
        try decodeLoop(&rc, target: target)
    }

    private func decodeLoop(_ rc: inout RangeDecoder, target: Int?) throws {
        let outputStart = output.count
        while true {
            if let target, output.count - outputStart >= target { return }
            if output.count >= limit { throw DebPackageError.tooLarge }
            if target == nil, rc.pos > rc.end + 16 { throw DebPackageError.corrupt("поток LZMA обрывается") }
            let posState = output.count & posMask
            if rc.decodeBit(&isMatch[(state << 4) + posState]) == 0 {
                try decodeLiteral(&rc)
            } else if try decodeMatchOrRep(&rc, posState: posState) {
                return
            }
        }
    }

    private func decodeLiteral(_ rc: inout RangeDecoder) throws {
        let prevByte = output.last ?? 0
        let context = ((output.count & litPosMask) << lc) + (Int(prevByte) >> (8 - lc))
        let base = context * 0x300
        var symbol = 1
        if state < 7 {
            repeat {
                let bit = rc.decodeBit(&literalProbs[base + symbol])
                symbol = (symbol << 1) | bit
            } while symbol < 0x100
        } else {
            let distance = rep0 + 1
            guard distance > 0, distance <= output.count else { throw DebPackageError.corrupt("ссылка LZMA вне данных") }
            var matchByte = Int(output[output.count - distance])
            while symbol < 0x100 {
                let matchBit = (matchByte >> 7) & 1
                matchByte = (matchByte << 1) & 0xFF
                let offset = (1 + matchBit) * 0x100
                let bit = rc.decodeBit(&literalProbs[base + offset + symbol])
                symbol = (symbol << 1) | bit
                if bit != matchBit {
                    while symbol < 0x100 {
                        let plain = rc.decodeBit(&literalProbs[base + symbol])
                        symbol = (symbol << 1) | plain
                    }
                }
            }
        }
        output.append(UInt8(symbol & 0xFF))
        state = state < 4 ? 0 : (state < 10 ? state - 3 : state - 6)
    }

    /// Returns true when the end marker was reached.
    private func decodeMatchOrRep(_ rc: inout RangeDecoder, posState: Int) throws -> Bool {
        if rc.decodeBit(&isRep[state]) == 0 {
            rep3 = rep2
            rep2 = rep1
            rep1 = rep0
            let length = decodeLength(&rc, posState: posState, rep: false) + 2
            let lenToPosState = min(length - 2, 3)
            let slot = decodeBitTree(&rc, &posSlot, base: lenToPosState * 64, bits: 6)
            if slot < 4 {
                rep0 = slot
            } else {
                let directBits = (slot >> 1) - 1
                rep0 = (2 | (slot & 1)) << directBits
                if slot < 14 {
                    rep0 += decodeReverseBitTree(&rc, &posDecoders, base: rep0 - slot - 1, bits: directBits)
                } else {
                    rep0 += rc.decodeDirectBits(directBits - 4) << 4
                    rep0 += decodeReverseBitTree(&rc, &align, base: 0, bits: 4)
                }
            }
            if rep0 == 0xFFFF_FFFF { return true }
            state = state < 7 ? 7 : 10
            try copyMatch(length: length, rc: &rc)
        } else {
            var length: Int
            if rc.decodeBit(&isRepG0[state]) == 0 {
                if rc.decodeBit(&isRep0Long[(state << 4) + posState]) == 0 {
                    state = state < 7 ? 9 : 11
                    let distance = rep0 + 1
                    guard distance > 0, distance <= output.count else { throw DebPackageError.corrupt("повтор LZMA вне данных") }
                    output.append(output[output.count - distance])
                    return false
                }
            } else {
                let distance: Int
                if rc.decodeBit(&isRepG1[state]) == 0 {
                    distance = rep1
                } else {
                    if rc.decodeBit(&isRepG2[state]) == 0 {
                        distance = rep2
                    } else {
                        distance = rep3
                        rep3 = rep2
                    }
                    rep2 = rep1
                }
                rep1 = rep0
                rep0 = distance
            }
            length = decodeLength(&rc, posState: posState, rep: true) + 2
            state = state < 7 ? 8 : 11
            try copyMatch(length: length, rc: &rc)
        }
        return false
    }

    private func copyMatch(length: Int, rc: inout RangeDecoder) throws {
        let distance = rep0 + 1
        guard distance > 0, distance <= output.count else { throw DebPackageError.corrupt("дистанция LZMA вне данных") }
        guard output.count + length <= limit else { throw DebPackageError.tooLarge }
        var index = output.count - distance
        for _ in 0..<length {
            output.append(output[index])
            index += 1
        }
    }

    private func decodeLength(_ rc: inout RangeDecoder, posState: Int, rep: Bool) -> Int {
        if rep {
            if rc.decodeBit(&repLenChoice) == 0 {
                return decodeBitTree(&rc, &repLenLow, base: posState * 8, bits: 3)
            } else if rc.decodeBit(&repLenChoice2) == 0 {
                return 8 + decodeBitTree(&rc, &repLenMid, base: posState * 8, bits: 3)
            } else {
                return 16 + decodeBitTree(&rc, &repLenHigh, base: 0, bits: 8)
            }
        } else {
            if rc.decodeBit(&lenChoice) == 0 {
                return decodeBitTree(&rc, &lenLow, base: posState * 8, bits: 3)
            } else if rc.decodeBit(&lenChoice2) == 0 {
                return 8 + decodeBitTree(&rc, &lenMid, base: posState * 8, bits: 3)
            } else {
                return 16 + decodeBitTree(&rc, &lenHigh, base: 0, bits: 8)
            }
        }
    }

    private func decodeBitTree(_ rc: inout RangeDecoder, _ probs: inout [UInt16], base: Int, bits: Int) -> Int {
        var m = 1
        for _ in 0..<bits {
            m = (m << 1) | rc.decodeBit(&probs[base + m])
        }
        return m - (1 << bits)
    }

    private func decodeReverseBitTree(_ rc: inout RangeDecoder, _ probs: inout [UInt16], base: Int, bits: Int) -> Int {
        var m = 1
        var symbol = 0
        for index in 0..<bits {
            let bit = rc.decodeBit(&probs[base + m])
            m = (m << 1) | bit
            symbol |= bit << index
        }
        return symbol
    }
}

private enum LZMAAlone {
    static func decompress(_ bytes: [UInt8], limit: Int) throws -> [UInt8] {
        guard bytes.count >= 13 else { throw DebPackageError.corrupt("заголовок LZMA обрезан") }
        var size: UInt64 = 0
        for index in 0..<8 {
            size |= UInt64(bytes[5 + index]) << (8 * UInt64(index))
        }
        let decoder = LZMADecoder(limit: limit)
        try decoder.setProperties(bytes[0])
        if size == UInt64.max {
            try decoder.decodeStream(bytes: bytes, range: 13..<bytes.count, target: nil)
        } else {
            guard size <= UInt64(limit) else { throw DebPackageError.tooLarge }
            try decoder.decodeStream(bytes: bytes, range: 13..<bytes.count, target: Int(size))
        }
        return decoder.output
    }
}

private enum XZContainer {
    static func decompress(_ bytes: [UInt8], limit: Int) throws -> [UInt8] {
        let magic: [UInt8] = [0xFD, 0x37, 0x7A, 0x58, 0x5A, 0x00]
        guard bytes.count >= 12, Array(bytes[0..<6]) == magic else { throw DebPackageError.corrupt("заголовок xz") }
        guard bytes[6] == 0 else { throw DebPackageError.corrupt("флаги xz") }
        let checkID = bytes[7] & 0x0F
        let checkSize: Int
        switch checkID {
        case 0: checkSize = 0
        case 1: checkSize = 4
        case 4: checkSize = 8
        case 10: checkSize = 32
        default: throw DebPackageError.corrupt("неизвестная контрольная сумма xz")
        }
        let decoder = LZMADecoder(limit: limit)
        var offset = 12
        while offset < bytes.count {
            if bytes[offset] == 0x00 { break }
            let blockStart = offset
            let headerSize = (Int(bytes[offset]) + 1) * 4
            let headerEnd = blockStart + headerSize
            guard headerSize >= 8, headerEnd <= bytes.count else { throw DebPackageError.corrupt("блок xz обрезан") }
            let flags = bytes[blockStart + 1]
            guard flags & 0x3C == 0 else { throw DebPackageError.corrupt("флаги блока xz") }
            let filterCount = Int(flags & 0x03) + 1
            var cursor = blockStart + 2
            if flags & 0x40 != 0 { _ = try readVarInt(bytes, &cursor, end: headerEnd) }
            if flags & 0x80 != 0 { _ = try readVarInt(bytes, &cursor, end: headerEnd) }
            var lzma2 = false
            for _ in 0..<filterCount {
                let id = try readVarInt(bytes, &cursor, end: headerEnd)
                let propSize = Int(try readVarInt(bytes, &cursor, end: headerEnd))
                guard propSize >= 0, cursor + propSize <= headerEnd else { throw DebPackageError.corrupt("фильтр xz") }
                if id != 0x21 || propSize != 1 { throw DebPackageError.unsupportedCompression("xz filter \(id)") }
                lzma2 = true
                cursor += propSize
            }
            guard lzma2 else { throw DebPackageError.corrupt("нет LZMA2 в блоке xz") }
            let consumed = try decodeLZMA2(bytes: bytes, start: headerEnd, decoder: decoder)
            let dataEnd = headerEnd + consumed
            let blockSize = dataEnd - blockStart
            let padding = (4 - (blockSize % 4)) % 4
            offset = dataEnd + padding + checkSize
            guard offset <= bytes.count else { throw DebPackageError.corrupt("индекс xz обрезан") }
        }
        return decoder.output
    }

    private static func decodeLZMA2(bytes: [UInt8], start: Int, decoder: LZMADecoder) throws -> Int {
        var pos = start
        while true {
            guard pos < bytes.count else { throw DebPackageError.corrupt("поток LZMA2 обрезан") }
            let control = bytes[pos]
            pos += 1
            if control == 0x00 { break }
            if control == 0x01 || control == 0x02 {
                guard pos + 2 <= bytes.count else { throw DebPackageError.corrupt("LZMA2 чанк") }
                let size = ((Int(bytes[pos]) << 8) | Int(bytes[pos + 1])) + 1
                pos += 2
                guard pos + size <= bytes.count else { throw DebPackageError.corrupt("LZMA2 данные") }
                guard decoder.output.count + size <= decoder.limit else { throw DebPackageError.tooLarge }
                decoder.output.append(contentsOf: bytes[pos..<(pos + size)])
                pos += size
            } else if control >= 0x80 {
                guard pos + 4 <= bytes.count else { throw DebPackageError.corrupt("LZMA2 заголовок") }
                let reset = Int((control >> 5) & 0x03)
                let uncompressed = ((Int(control & 0x1F) << 16) | (Int(bytes[pos]) << 8) | Int(bytes[pos + 1])) + 1
                let compressed = ((Int(bytes[pos + 2]) << 8) | Int(bytes[pos + 3])) + 1
                pos += 4
                if reset >= 2 {
                    guard pos < bytes.count else { throw DebPackageError.corrupt("LZMA2 свойства") }
                    try decoder.setProperties(bytes[pos])
                    pos += 1
                } else if reset == 1 {
                    decoder.resetModels()
                }
                guard pos + compressed <= bytes.count else { throw DebPackageError.corrupt("LZMA2 сжатый блок") }
                try decoder.decodeChunk(bytes: bytes, range: pos..<(pos + compressed), target: uncompressed)
                pos += compressed
            } else {
                throw DebPackageError.corrupt("LZMA2 управляющий байт")
            }
        }
        return pos - start
    }

    private static func readVarInt(_ bytes: [UInt8], _ cursor: inout Int, end: Int) throws -> UInt64 {
        var value: UInt64 = 0
        var shift: UInt64 = 0
        while true {
            guard cursor < end, shift < 63 else { throw DebPackageError.corrupt("xz varint") }
            let byte = bytes[cursor]
            cursor += 1
            value |= UInt64(byte & 0x7F) << shift
            if byte & 0x80 == 0 { return value }
            shift += 7
        }
    }
}

// MARK: - gzip

private enum GzipDecompressor {
    static func decompress(_ input: [UInt8], limit: Int) throws -> [UInt8] {
        var stream = z_stream()
        let initResult = inflateInit2_(&stream, 16 + MAX_WBITS, zlibVersion(), Int32(MemoryLayout<z_stream>.size))
        guard initResult == Z_OK else { throw DebPackageError.corrupt("gzip") }
        defer { inflateEnd(&stream) }
        let chunkSize = 64 * 1024
        let chunk = UnsafeMutablePointer<UInt8>.allocate(capacity: chunkSize)
        defer { chunk.deallocate() }
        var output: [UInt8] = []
        try input.withUnsafeBufferPointer { buffer in
            guard let base = buffer.baseAddress else { throw DebPackageError.corrupt("gzip пустой") }
            stream.next_in = UnsafeMutablePointer(mutating: base)
            stream.avail_in = uInt(input.count)
            while true {
                stream.next_out = chunk
                stream.avail_out = uInt(chunkSize)
                let status = inflate(&stream, Z_NO_FLUSH)
                if status != Z_OK && status != Z_STREAM_END {
                    throw DebPackageError.corrupt("gzip")
                }
                let produced = chunkSize - Int(stream.avail_out)
                if produced > 0 {
                    guard output.count + produced <= limit else { throw DebPackageError.tooLarge }
                    output.append(contentsOf: UnsafeBufferPointer(start: chunk, count: produced))
                }
                if status == Z_STREAM_END { break }
                if stream.avail_in == 0 && produced == 0 {
                    throw DebPackageError.corrupt("gzip обрывается")
                }
            }
        }
        return output
    }
}

// MARK: - tar

private struct TarEntry {
    let path: String
    let type: Character
    let size: Int
    let dataStart: Int
}

private enum TarArchive {
    static func parse(_ bytes: [UInt8]) -> [TarEntry] {
        var entries: [TarEntry] = []
        var offset = 0
        var longName: String?
        var paxPath: String?
        while offset + 512 <= bytes.count {
            let header = offset
            if bytes[header] == 0 && bytes[header + 1] == 0 && bytes[header + 2] == 0 && bytes[header + 3] == 0 {
                let block = bytes[header..<(header + 512)]
                if block.allSatisfy({ $0 == 0 }) { break }
            }
            let size = readSize(bytes, header + 124)
            let dataStart = header + 512
            guard size >= 0, dataStart <= bytes.count else { break }
            let dataEnd = min(dataStart + size, bytes.count)
            let typeByte = bytes[header + 156]
            let type = Character(UnicodeScalar(typeByte == 0 ? 48 : typeByte))
            switch type {
            case "L":
                longName = cString(bytes, dataStart, dataEnd)
                paxPath = nil
            case "K":
                break
            case "x":
                if let value = paxValue(bytes, dataStart, dataEnd, key: "path") { paxPath = value }
            case "g":
                break
            default:
                var name = cString(bytes, header, header + 100)
                let magic = cString(bytes, header + 257, header + 263)
                if magic.hasPrefix("ustar") {
                    let prefix = cString(bytes, header + 345, header + 500)
                    if !prefix.isEmpty { name = prefix + "/" + name }
                }
                if let stored = longName { name = stored; longName = nil }
                if let pax = paxPath { name = pax; paxPath = nil }
                let cleaned = sanitize(name)
                if !cleaned.isEmpty {
                    entries.append(TarEntry(path: cleaned, type: type, size: size, dataStart: dataStart))
                }
            }
            offset = dataStart + ((size + 511) / 512) * 512
        }
        return entries
    }

    private static func sanitize(_ raw: String) -> String {
        var parts: [String] = []
        for component in raw.split(separator: "/") {
            if component.isEmpty || component == "." { continue }
            if component == ".." { if !parts.isEmpty { parts.removeLast() }; continue }
            parts.append(String(component))
        }
        return parts.joined(separator: "/")
    }

    private static func readSize(_ bytes: [UInt8], _ start: Int) -> Int {
        if bytes[start] & 0x80 != 0 {
            var value: Int64 = Int64(bytes[start] & 0x7F)
            for index in 1..<12 {
                value = (value << 8) | Int64(bytes[start + index])
            }
            return Int(max(value, 0))
        }
        var value = 0
        for index in 0..<12 {
            let byte = bytes[start + index]
            if byte >= 48 && byte <= 55 {
                value = value * 8 + Int(byte - 48)
            }
        }
        return value
    }

    private static func cString(_ bytes: [UInt8], _ start: Int, _ end: Int) -> String {
        let upper = min(end, bytes.count)
        guard start < upper else { return "" }
        var stop = start
        while stop < upper, bytes[stop] != 0 { stop += 1 }
        return String(decoding: bytes[start..<stop], as: UTF8.self)
    }

    private static func paxValue(_ bytes: [UInt8], _ start: Int, _ end: Int, key: String) -> String? {
        var cursor = start
        while cursor < end {
            var length = 0
            var probe = cursor
            while probe < end, bytes[probe] >= 48, bytes[probe] <= 57 {
                length = length * 10 + Int(bytes[probe] - 48)
                probe += 1
            }
            guard length > 0, cursor + length <= end, probe < end, bytes[probe] == 32 else { break }
            let recordEnd = cursor + length
            let text = String(decoding: bytes[(probe + 1)..<max(probe + 1, recordEnd - 1)], as: UTF8.self)
            if let equals = text.firstIndex(of: "=") {
                let recordKey = String(text[text.startIndex..<equals])
                let recordValue = String(text[text.index(after: equals)...])
                if recordKey == key { return recordValue }
            }
            cursor = recordEnd
        }
        return nil
    }
}

// MARK: - Debian package

enum DebPackage {
    private struct Control {
        var package = ""
        var name = ""
        var version = ""
    }

    /// Unpacks a `.deb` into `destination` and returns the dylibs to inject.
    static func unpack(debURL: URL, into destination: URL) throws -> SignetTweakPackage {
        let data = try Data(contentsOf: debURL, options: .mappedIfSafe)
        let title = debURL.lastPathComponent
        return try unpack(bytes: [UInt8](data), into: destination, fallbackTitle: title)
    }

    static func unpack(bytes: [UInt8], into destination: URL, fallbackTitle: String) throws -> SignetTweakPackage {
        let members = try ArArchive.parse(bytes)
        guard let dataMember = members.first(where: { $0.name.hasPrefix("data.tar") }) else {
            throw DebPackageError.missingDataArchive
        }
        let control = members.first(where: { $0.name.hasPrefix("control.tar") }).flatMap { member -> Control? in
            guard let tar = try? decompress(member: member, limit: 4 * 1024 * 1024) else { return nil }
            return parseControl(tar)
        } ?? Control()

        let tarBytes = try decompress(member: dataMember, limit: 320 * 1024 * 1024)
        let entries = TarArchive.parse(tarBytes)
        let regularFiles = entries.filter { $0.type == "0" }
        let dylibs = regularFiles.filter { $0.path.lowercased().hasSuffix(".dylib") }
        guard !dylibs.isEmpty else { throw DebPackageError.noTweaks }

        let dynamic = dylibs.filter { isDynamicLibraryPath($0.path) }
        let mainDylibs = dynamic.isEmpty ? dylibs : dynamic
        let mainPaths = Set(mainDylibs.map { $0.path })
        let extraDylibs = dylibs.filter { !mainPaths.contains($0.path) }

        let fm = FileManager.default
        if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
        try fm.createDirectory(at: destination, withIntermediateDirectories: true)
        var written = 0
        do {
            var dylibURLs: [URL] = []
            var resourceURLs: [URL] = []
            var usedNames = Set<String>()
            for entry in mainDylibs {
                let name = uniqueName(entry.path, used: &usedNames)
                let url = destination.appendingPathComponent(name)
                let slice = tarBytes[entry.dataStart..<min(entry.dataStart + entry.size, tarBytes.count)]
                try Data(slice).write(to: url, options: .atomic)
                written += slice.count
                dylibURLs.append(url)
                if written > 250 * 1024 * 1024 { throw DebPackageError.tooLarge }
            }
            for entry in extraDylibs {
                let name = uniqueName(entry.path, used: &usedNames)
                let url = destination.appendingPathComponent(name)
                let slice = tarBytes[entry.dataStart..<min(entry.dataStart + entry.size, tarBytes.count)]
                try Data(slice).write(to: url, options: .atomic)
                written += slice.count
                resourceURLs.append(url)
            }

            let bundles = bundleFiles(entries)
            for (bundleName, files) in bundles {
                if usedNames.contains(bundleName) { continue }
                usedNames.insert(bundleName)
                let bundleRoot = destination.appendingPathComponent(bundleName, isDirectory: true)
                try fm.createDirectory(at: bundleRoot, withIntermediateDirectories: true)
                for file in files {
                    let relative = file.relative
                    let target = bundleRoot.appendingPathComponent(relative)
                    let parent = target.deletingLastPathComponent()
                    try fm.createDirectory(at: parent, withIntermediateDirectories: true)
                    let slice = tarBytes[file.entry.dataStart..<min(file.entry.dataStart + file.entry.size, tarBytes.count)]
                    try Data(slice).write(to: target, options: .atomic)
                    written += slice.count
                    if written > 250 * 1024 * 1024 { throw DebPackageError.tooLarge }
                }
                resourceURLs.append(bundleRoot)
            }
            let title = packageTitle(control: control, fallback: fallbackTitle)
            return SignetTweakPackage(title: title, dylibs: dylibURLs, resources: resourceURLs)
        } catch {
            try? fm.removeItem(at: destination)
            throw error
        }
    }

    private static func packageTitle(control: Control, fallback: String) -> String {
        let label = control.name.isEmpty ? control.package : control.name
        guard !label.isEmpty else { return fallback }
        return control.version.isEmpty ? label : "\(label) \(control.version)"
    }

    private static func isDynamicLibraryPath(_ path: String) -> Bool {
        let lower = path.lowercased()
        return lower.contains("/dynamiclibraries/") || lower.contains("/tweakinject/")
    }

    private static func uniqueName(_ path: String, used: inout Set<String>) -> String {
        let base = (path as NSString).lastPathComponent
        let stem = (base as NSString).deletingPathExtension
        let ext = (base as NSString).pathExtension
        var candidate = base
        var counter = 2
        while used.contains(candidate) {
            candidate = ext.isEmpty ? "\(stem)-\(counter)" : "\(stem)-\(counter).\(ext)"
            counter += 1
        }
        used.insert(candidate)
        return candidate
    }

    private struct BundleFile {
        let entry: TarEntry
        let relative: String
    }

    private static func bundleFiles(_ entries: [TarEntry]) -> [String: [BundleFile]] {
        var result: [String: [BundleFile]] = [:]
        for entry in entries where entry.type == "0" {
            let components = entry.path.split(separator: "/").map(String.init)
            guard let bundleIndex = components.firstIndex(where: { $0.lowercased().hasSuffix(".bundle") }) else { continue }
            let bundleName = components[bundleIndex]
            guard bundleName.count > 7, !bundleName.contains("..") else { continue }
            let tail = components[(bundleIndex + 1)...]
            guard !tail.isEmpty else { continue }
            let relative = tail.joined(separator: "/")
            result[bundleName, default: []].append(BundleFile(entry: entry, relative: relative))
        }
        return result
    }

    private static func decompress(member: ArMember, limit: Int) throws -> [UInt8] {
        let name = member.name
        if name.hasSuffix(".tar") { return member.bytes }
        if name.hasSuffix(".tar.gz") || name.hasSuffix(".tgz") {
            return try GzipDecompressor.decompress(member.bytes, limit: limit)
        }
        if name.hasSuffix(".tar.xz") {
            return try XZContainer.decompress(member.bytes, limit: limit)
        }
        if name.hasSuffix(".tar.lzma") {
            return try LZMAAlone.decompress(member.bytes, limit: limit)
        }
        let ext = (name as NSString).pathExtension
        throw DebPackageError.unsupportedCompression(ext.isEmpty ? "?" : ext)
    }

    private static func parseControl(_ tar: [UInt8]) -> Control {
        let entries = TarArchive.parse(tar)
        guard let entry = entries.first(where: { $0.type == "0" && ($0.path == "control" || $0.path.hasSuffix("/control")) }) else {
            return Control()
        }
        let slice = tar[entry.dataStart..<min(entry.dataStart + entry.size, tar.count)]
        let text = String(decoding: slice, as: UTF8.self)
        var control = Control()
        for line in text.split(whereSeparator: { $0 == "\n" || $0 == "\r\n" }) {
            if line.hasPrefix("Package: ") {
                control.package = String(line.dropFirst(9)).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("Name: ") {
                control.name = String(line.dropFirst(6)).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("Version: ") {
                control.version = String(line.dropFirst(9)).trimmingCharacters(in: .whitespaces)
            }
        }
        return control
    }
}
