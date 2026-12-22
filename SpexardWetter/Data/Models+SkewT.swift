import Foundation

// MARK: - /api/v1/profil/sonde, the parts for the Skew-T diagram

/// Way of a lifted air parcel: one temperature per pressure.
struct SoundingPath: Decodable {
    let pHpa: [Double?]
    let tC: [Double?]
}

/// Background lines of the diagram, computed by the server on one grid of pressures.
struct SkewBackground: Decodable {
    struct Line: Decodable {
        let tC: [Double?]
    }

    struct MixingLine: Decodable {
        /// Water vapour of saturated air in g/kg.
        @Lenient var wGKg: Double?
        let tC: [Double?]
    }

    struct Mixing: Decodable {
        let pHpa: [Double?]
        let linien: [MixingLine]
    }

    let pHpa: [Double?]
    let trockenadiabaten: [Line]
    let feuchtadiabaten: [Line]
    let mischungsverhaeltnis: Mixing
}

/// One measured layer with everything the diagram needs.
struct SoundingPoint: Identifiable, Equatable {
    let id: Int
    let pressure: Double
    let height: Double
    let heightMsl: Double?
    let temperature: Double
    let dewPoint: Double?
    let humidity: Double?
    let windKmh: Double?
    let windFrom: Double?
}

extension SoundingResponse {
    /// Measured layers from the ground upwards.
    var points: [SoundingPoint] {
        let levels: [Level] = ebenen ?? []
        var out: [SoundingPoint] = []
        for (i, level) in levels.enumerated() {
            guard let p = level.pHpa, p > 0, let t = level.tC, let z = level.zM else { continue }
            out.append(SoundingPoint(
                id: i,
                pressure: p,
                height: z,
                heightMsl: level.zMslM,
                temperature: t,
                dewPoint: level.tdC,
                humidity: level.rhPct,
                windKmh: level.windKmh,
                windFrom: level.windDirDeg
            ))
        }
        return out.sorted { $0.pressure > $1.pressure }
    }
}
