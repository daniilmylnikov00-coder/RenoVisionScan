import Foundation

// =========================================================================
//  Контракт данных комнаты. Поля совпадают с RoomData.cs в Unity (API_CONTRACT.md).
//  Координаты — как отдаёт ARKit/RoomPlan (правая система, Y вверх, метры).
// =========================================================================

struct SurfaceDTO: Codable {
    let id: String
    let category: String        // wall | door | window | opening
    let isOpen: Bool            // только для дверей
    let position: [Float]       // [x, y, z] центр
    let rotation: [Float]       // [x, y, z, w] кватернион
    let dimensions: [Float]     // [ширина, высота, толщина]
}

struct PointDTO: Codable {
    let x: Float
    let z: Float
}

struct RoomDTO: Codable {
    let version: Int
    let projectId: String
    let name: String
    let walls: [SurfaceDTO]
    let doors: [SurfaceDTO]
    let windows: [SurfaceDTO]
    let openings: [SurfaceDTO]
    let floorPolygon: [PointDTO]
}

/// Квартира целиком: несколько комнат в ОДНОЙ системе координат
/// (скан шёл одной непрерывной AR-сессией). Это то, что лежит в room.json и уходит в облако.
/// Unity понимает и этот формат (version 2), и старый одиночный RoomDTO (version 1).
struct ApartmentDTO: Codable {
    let version: Int
    let projectId: String
    let name: String
    let rooms: [RoomDTO]
}

/// Сводка по комнате (для списка проектов, сметы и отправки в облако).
struct RoomStats: Codable {
    var wallCount: Int
    var doorCount: Int
    var windowCount: Int
    var openingCount: Int
    var floorAreaM2: Double
    var wallAreaM2: Double        // за вычетом дверей, окон и проёмов
    var perimeterM: Double
    var ceilingHeightM: Double
}

extension RoomStats {
    /// Итог по квартире: площади и количества складываются, высота потолка — средняя.
    static func combine(_ list: [RoomStats]) -> RoomStats {
        let n = Double(max(list.count, 1))
        return RoomStats(
            wallCount: list.reduce(0) { $0 + $1.wallCount },
            doorCount: list.reduce(0) { $0 + $1.doorCount },
            windowCount: list.reduce(0) { $0 + $1.windowCount },
            openingCount: list.reduce(0) { $0 + $1.openingCount },
            floorAreaM2: list.reduce(0) { $0 + $1.floorAreaM2 },
            wallAreaM2: list.reduce(0) { $0 + $1.wallAreaM2 },
            perimeterM: list.reduce(0) { $0 + $1.perimeterM },
            ceilingHeightM: list.reduce(0) { $0 + $1.ceilingHeightM } / n
        )
    }
}

/// Одна комната квартиры в списке проекта (имя + своя сводка).
struct RoomInfo: Codable, Identifiable {
    var id: String
    var name: String
    var stats: RoomStats
}

struct Project: Codable, Identifiable {
    var id: String                // локальный ID, он же имя папки
    var name: String
    var clientName: String
    var createdAt: Date
    var stats: RoomStats?         // итог по всей квартире
    var rooms: [RoomInfo]? = nil  // комнаты (nil у старых проектов с одной комнатой)
    var remoteId: String? = nil   // ID проекта в облаке (после первой отправки)
    var uploadedAt: Date? = nil

    /// Что зашивается в QR-код для клиента
    var qrPayload: String { "renovision://project/\(remoteId ?? id)" }
}
