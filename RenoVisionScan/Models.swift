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

struct Project: Codable, Identifiable {
    var id: String                // локальный ID, он же имя папки
    var name: String
    var clientName: String
    var createdAt: Date
    var stats: RoomStats?
    var remoteId: String? = nil   // ID проекта в облаке (после первой отправки)
    var uploadedAt: Date? = nil

    /// Что зашивается в QR-код для клиента
    var qrPayload: String { "renovision://project/\(remoteId ?? id)" }
}
