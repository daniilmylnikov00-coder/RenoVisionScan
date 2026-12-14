import Foundation
import RoomPlan
import simd

/// Превращает результат RoomPlan (CapturedRoom) в наш JSON-контракт и считает сводку.
enum RoomExporter {

    // MARK: - CapturedRoom -> RoomDTO

    static func surface(_ s: CapturedRoom.Surface, category: String, isOpen: Bool = false) -> SurfaceDTO {
        let t = s.transform
        let q = simd_quatf(t)
        return SurfaceDTO(
            id: s.identifier.uuidString,
            category: category,
            isOpen: isOpen,
            position: [t.columns.3.x, t.columns.3.y, t.columns.3.z],
            rotation: [q.imag.x, q.imag.y, q.imag.z, q.real],
            dimensions: [s.dimensions.x, s.dimensions.y, s.dimensions.z]
        )
    }

    static func makeDTO(room: CapturedRoom, projectId: String, name: String) -> RoomDTO {
        let doors = room.doors.map { d -> SurfaceDTO in
            var open = false
            if case .door(let isOpen) = d.category { open = isOpen }
            return surface(d, category: "door", isOpen: open)
        }

        return RoomDTO(
            version: 1,
            projectId: projectId,
            name: name,
            walls: room.walls.map { surface($0, category: "wall") },
            doors: doors,
            windows: room.windows.map { surface($0, category: "window") },
            openings: room.openings.map { surface($0, category: "opening") },
            floorPolygon: floorPolygon(room: room)
        )
    }

    /// Контур пола (iOS 17+). Не уверены, в каких координатах приходят polygonCorners
    /// (локальных поверхности или мировых), поэтому считаем оба варианта и берём тот,
    /// чей центр ближе к центру стен.
    static func floorPolygon(room: CapturedRoom) -> [PointDTO] {
        guard let floor = room.floors.first, !floor.polygonCorners.isEmpty, !room.walls.isEmpty else { return [] }

        let wallCenter = room.walls.reduce(SIMD2<Float>(0, 0)) {
            $0 + SIMD2<Float>($1.transform.columns.3.x, $1.transform.columns.3.z)
        } / Float(room.walls.count)

        let transformed = floor.polygonCorners.map { c -> SIMD2<Float> in
            let w = floor.transform * SIMD4<Float>(c.x, c.y, c.z, 1)
            return SIMD2<Float>(w.x, w.z)
        }
        let raw = floor.polygonCorners.map { SIMD2<Float>($0.x, $0.z) }

        func distToWalls(_ pts: [SIMD2<Float>]) -> Float {
            let c = pts.reduce(SIMD2<Float>(0, 0), +) / Float(pts.count)
            return simd_distance(c, wallCenter)
        }
        let best = distToWalls(transformed) <= distToWalls(raw) ? transformed : raw
        return best.map { PointDTO(x: $0.x, z: $0.y) }
    }

    // MARK: - Сводка

    static func makeStats(room: CapturedRoom, dto: RoomDTO) -> RoomStats {
        let grossWalls = room.walls.reduce(0.0) { $0 + Double($1.dimensions.x * $1.dimensions.y) }
        let openingsArea = (room.doors + room.windows + room.openings)
            .reduce(0.0) { $0 + Double($1.dimensions.x * $1.dimensions.y) }
        let perimeter = room.walls.reduce(0.0) { $0 + Double($1.dimensions.x) }
        let height = room.walls.isEmpty ? 0.0 :
            room.walls.reduce(0.0) { $0 + Double($1.dimensions.y) } / Double(room.walls.count)

        var floorArea = polygonArea(dto.floorPolygon)
        if floorArea <= 0 { floorArea = boundingBoxArea(room.walls) }

        return RoomStats(
            wallCount: room.walls.count,
            doorCount: room.doors.count,
            windowCount: room.windows.count,
            openingCount: room.openings.count,
            floorAreaM2: floorArea,
            wallAreaM2: max(0, grossWalls - openingsArea),
            perimeterM: perimeter,
            ceilingHeightM: height
        )
    }

    /// Площадь многоугольника (формула Гаусса)
    static func polygonArea(_ pts: [PointDTO]) -> Double {
        guard pts.count >= 3 else { return 0 }
        var sum = 0.0
        for i in 0..<pts.count {
            let a = pts[i], b = pts[(i + 1) % pts.count]
            sum += Double(a.x * b.z - b.x * a.z)
        }
        return abs(sum) / 2
    }

    /// Запасной расчёт площади пола: прямоугольник по концам стен
    static func boundingBoxArea(_ walls: [CapturedRoom.Surface]) -> Double {
        guard !walls.isEmpty else { return 0 }
        var minP = SIMD2<Float>(.greatestFiniteMagnitude, .greatestFiniteMagnitude)
        var maxP = SIMD2<Float>(-.greatestFiniteMagnitude, -.greatestFiniteMagnitude)
        for w in walls {
            let right = simd_quatf(w.transform).act(SIMD3<Float>(1, 0, 0))
            let c = SIMD2<Float>(w.transform.columns.3.x, w.transform.columns.3.z)
            let half = SIMD2<Float>(right.x, right.z) * (w.dimensions.x / 2)
            for p in [c - half, c + half] {
                minP = simd_min(minP, p)
                maxP = simd_max(maxP, p)
            }
        }
        let size = maxP - minP
        return Double(size.x * size.y)
    }
}
