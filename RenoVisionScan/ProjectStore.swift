import Foundation
import RoomPlan

/// Локальное хранилище проектов: Documents/Projects/<id>/{room.json, room.usdz} + index.json.
/// Работает без сервера, поэтому приложение можно тестировать до готовности облака.
final class ProjectStore: ObservableObject {
    @Published private(set) var projects: [Project] = []

    private let fm = FileManager.default

    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private var rootURL: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Projects", isDirectory: true)
    }
    private var indexURL: URL { rootURL.appendingPathComponent("index.json") }

    init() {
        try? fm.createDirectory(at: rootURL, withIntermediateDirectories: true)
        load()
    }

    // MARK: - Пути

    func folder(for p: Project) -> URL { rootURL.appendingPathComponent(p.id, isDirectory: true) }
    func roomJSONURL(_ p: Project) -> URL { folder(for: p).appendingPathComponent("room.json") }
    func usdzURL(_ p: Project) -> URL { folder(for: p).appendingPathComponent("room.usdz") }

    /// Все USDZ проекта (по одному на комнату; у старых проектов — room.usdz)
    func usdzURLs(_ p: Project) -> [URL] {
        let files = (try? fm.contentsOfDirectory(at: folder(for: p), includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "usdz" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    func project(id: String) -> Project? { projects.first { $0.id == id } }

    // MARK: - Операции

    func create(_ p: Project, room: CapturedRoom, dto: RoomDTO) throws {
        try fm.createDirectory(at: folder(for: p), withIntermediateDirectories: true)
        try encoder.encode(dto).write(to: roomJSONURL(p), options: .atomic)
        // USDZ — вспомогательный файл (для просмотра/визуальной точности). Ошибка экспорта не должна терять скан.
        try? room.export(to: usdzURL(p), exportOptions: .parametric)
        projects.insert(p, at: 0)
        persist()
    }

    /// Сохраняет квартиру: room.json (ApartmentDTO) + по одному room_N.usdz на комнату.
    func createApartment(_ p: Project, apartment: ApartmentDTO, captured: [CapturedRoom]) throws {
        try fm.createDirectory(at: folder(for: p), withIntermediateDirectories: true)
        try encoder.encode(apartment).write(to: roomJSONURL(p), options: .atomic)
        for (i, room) in captured.enumerated() {
            let url = folder(for: p).appendingPathComponent("room_\(i + 1).usdz")
            try? room.export(to: url, exportOptions: .parametric)   // ошибка экспорта не должна терять скан
        }
        projects.insert(p, at: 0)
        persist()
    }

    func update(_ p: Project) {
        guard let i = projects.firstIndex(where: { $0.id == p.id }) else { return }
        projects[i] = p
        persist()
    }

    func delete(_ p: Project) {
        try? fm.removeItem(at: folder(for: p))
        projects.removeAll { $0.id == p.id }
        persist()
    }

    // MARK: - Индекс

    private func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let list = try? decoder.decode([Project].self, from: data) else { return }
        projects = list
    }

    private func persist() {
        if let data = try? encoder.encode(projects) {
            try? data.write(to: indexURL, options: .atomic)
        }
    }
}
