import SwiftUI

/// Reads the path data of the server's weather chart: straight lines only (M, L, H, V and Z in both
/// cases), numbers with or without a separator before a minus sign.
struct SVGPath {
    let path: Path
    /// The last two points (direction of an arrow head), nil for an empty path.
    let end: (from: CGPoint, to: CGPoint)?

    init(_ data: String) {
        var reader = NumberReader(bytes: Array(data.utf8))
        var out = Path()
        var current = CGPoint.zero
        var start = CGPoint.zero
        var previous = CGPoint.zero
        var drawn = false
        var command: Character = "M"

        reading: while let token = reader.next() {
            switch token {
            case .command(let letter):
                command = letter
                if letter == "Z" || letter == "z" {
                    out.closeSubpath()
                    current = start
                }
            case .number(let first):
                var target = current
                switch command {
                case "H": target.x = first
                case "h": target.x += first
                case "V": target.y = first
                case "v": target.y += first
                default:
                    guard case .number(let second)? = reader.next() else { break reading }
                    if command == "M" || command == "L" {
                        target = CGPoint(x: first, y: second)
                    } else {
                        target = CGPoint(x: current.x + first, y: current.y + second)
                    }
                }
                if command == "M" || command == "m" {
                    out.move(to: target)
                    start = target
                    // further pairs after a move are lines
                    command = command == "M" ? "L" : "l"
                } else {
                    out.addLine(to: target)
                    previous = current
                    drawn = true
                }
                current = target
            }
        }
        path = out
        end = drawn ? (from: previous, to: current) : nil
    }

    private enum Token {
        case command(Character)
        case number(CGFloat)
    }

    private struct NumberReader {
        let bytes: [UInt8]
        var position = 0

        init(bytes: [UInt8]) {
            self.bytes = bytes
        }

        mutating func next() -> Token? {
            // blanks and commas
            while position < bytes.count, bytes[position] == 32 || bytes[position] == 44 || bytes[position] == 10 {
                position += 1
            }
            guard position < bytes.count else { return nil }
            let byte = bytes[position]
            let isLetter = (byte >= 65 && byte <= 90) || (byte >= 97 && byte <= 122)
            if isLetter {
                position += 1
                return .command(Character(UnicodeScalar(byte)))
            }
            return number()
        }

        private mutating func number() -> Token? {
            var negative = false
            if bytes[position] == 45 {
                negative = true
                position += 1
            }
            var value: Double = 0
            var digits = 0
            while position < bytes.count, bytes[position] >= 48, bytes[position] <= 57 {
                value = value * 10 + Double(bytes[position] - 48)
                position += 1
                digits += 1
            }
            if position < bytes.count, bytes[position] == 46 {
                position += 1
                var factor = 0.1
                while position < bytes.count, bytes[position] >= 48, bytes[position] <= 57 {
                    value += Double(bytes[position] - 48) * factor
                    factor /= 10
                    position += 1
                    digits += 1
                }
            }
            guard digits > 0 else { return nil }
            return .number(CGFloat(negative ? -value : value))
        }
    }
}
