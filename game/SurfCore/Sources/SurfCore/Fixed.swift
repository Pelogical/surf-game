// Integer helpers. Every simulation value is an Int; these mirror prototype/sim/fixed.js exactly.

public let Q10 = 1024      // fractions: 1024 == 1.0
public let UNIT = 65536    // lengths: 65536 units == 1 metre

/// Division truncating toward zero.
@inline(__always) public func idiv(_ a: Int, _ b: Int) -> Int { a / b }

/// Division rounding half away from zero.
public func rdiv(_ a: Int, _ b: Int) -> Int {
    let neg = (a < 0) != (b < 0)
    let q = (2 * abs(a) + abs(b)) / (2 * abs(b))
    return neg ? -q : q
}

@inline(__always) public func clampi(_ v: Int, _ lo: Int, _ hi: Int) -> Int { v < lo ? lo : (v > hi ? hi : v) }

/// Smoothstep on Q10: 0..1024 -> 0..1024.
public func smoothQ(_ x: Int) -> Int {
    let t = clampi(x, 0, Q10)
    return idiv(t * t * (3 * Q10 - 2 * t), Q10 * Q10)
}

/// Piecewise-linear keyframes [[x, y], ...] with ascending x. Holds the end values.
public func keysAt(_ keys: [[Int]], _ x: Int) -> Int {
    let n = keys.count
    if x <= keys[0][0] { return keys[0][1] }
    if x >= keys[n - 1][0] { return keys[n - 1][1] }
    for i in 1..<n where x <= keys[i][0] {
        let x0 = keys[i - 1][0], y0 = keys[i - 1][1]
        let x1 = keys[i][0], y1 = keys[i][1]
        return y0 + idiv((y1 - y0) * (x - x0), x1 - x0)
    }
    return keys[n - 1][1]
}

public func mmToUnits(_ mm: Int) -> Int { idiv(mm * UNIT, 1000) }
public func unitsToMm(_ u: Int) -> Int { idiv(u * 1000, UNIT) }

/// Signed heading in -512..511 (0 = down the line, 256 = straight up the face).
public func normAng(_ a: Int) -> Int { ((((a + 512) % 1024) + 1024) % 1024) - 512 }

// FNV-1a 32-bit. Integers are hashed as: sign byte, then |v| as 8 little-endian bytes.
public func hashInit() -> UInt32 { 0x811C_9DC5 }

@inline(__always) func mixByte(_ h: UInt32, _ b: Int) -> UInt32 { (h ^ UInt32(b & 255)) &* 16_777_619 }

public func hashInt(_ h0: UInt32, _ v: Int) -> UInt32 {
    var h = mixByte(h0, v < 0 ? 1 : 0)
    var a = v < 0 ? -v : v
    for _ in 0..<8 { h = mixByte(h, a % 256); a /= 256 }
    return h
}
