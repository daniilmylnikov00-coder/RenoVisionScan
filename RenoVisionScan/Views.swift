import SwiftUI
import CoreImage
import CoreImage.CIFilterBuiltins

// =========================================================================
//  Главный экран: список проектов + кнопка «Записать комнату»
// =========================================================================
struct RootView: View {
    @EnvironmentObject var store: ProjectStore
    @State private var path: [String] = []
    @State private var showScan = false
    @State private var showSettings = false

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if store.projects.isEmpty {
                    Text("Сканов пока нет. Нажмите «Записать комнату» и обойдите помещение.")
                        .foregroundStyle(.secondary)
                }
                ForEach(store.projects) { project in
                    NavigationLink(value: project.id) { ProjectRow(project: project) }
                }
                .onDelete { offsets in
                    let items = offsets.map { store.projects[$0] }
                    items.forEach { store.delete($0) }
                }
            }
            .navigationTitle("RenoVision Scan")
            .navigationDestination(for: String.self) { id in ResultView(projectId: id) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button { showScan = true } label: {
                    Label("Записать комнату", systemImage: "camera.viewfinder")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .padding(.horizontal)
                .padding(.bottom, 8)
            }
        }
        .fullScreenCover(isPresented: $showScan) {
            ScanFlowView(
                onSaved: { id in
                    showScan = false
                    path.append(id)
                },
                onCancel: { showScan = false }
            )
            .environmentObject(store)
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
    }
}

struct ProjectRow: View {
    let project: Project

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(project.name).font(.headline)
            HStack(spacing: 8) {
                if !project.clientName.isEmpty { Text(project.clientName) }
                if let s = project.stats { Text(String(format: "%.1f м²", s.floorAreaM2)) }
                Image(systemName: project.uploadedAt == nil ? "icloud.slash" : "checkmark.icloud")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
    }
}

// =========================================================================
//  Результат: сводка, QR-код, отправка в облако, экспорт файлов
// =========================================================================
struct ResultView: View {
    @EnvironmentObject var store: ProjectStore
    @AppStorage("apiBaseURL") private var baseURLString = ""
    @AppStorage("apiToken") private var token = ""

    let projectId: String
    @State private var busy = false
    @State private var status = ""

    var body: some View {
        if let project = store.project(id: projectId) {
            content(project)
        } else {
            Text("Проект не найден")
        }
    }

    private func content(_ project: Project) -> some View {
        Form {
            Section("Объект") {
                LabeledContent("Название", value: project.name)
                if !project.clientName.isEmpty { LabeledContent("Клиент", value: project.clientName) }
                LabeledContent("ID", value: project.remoteId ?? project.id)
            }

            if let s = project.stats {
                Section("Комната") {
                    LabeledContent("Пол", value: String(format: "%.1f м²", s.floorAreaM2))
                    LabeledContent("Стены (без проёмов)", value: String(format: "%.1f м²", s.wallAreaM2))
                    LabeledContent("Периметр", value: String(format: "%.1f м", s.perimeterM))
                    LabeledContent("Высота потолка", value: String(format: "%.2f м", s.ceilingHeightM))
                    LabeledContent("Стен / дверей / окон", value: "\(s.wallCount) / \(s.doorCount) / \(s.windowCount)")
                }
            }

            Section("QR-код для клиента") {
                if let img = qrImage(from: project.qrPayload) {
                    Image(uiImage: img)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 220)
                        .frame(maxWidth: .infinity)
                }
                Text(project.qrPayload).font(.footnote).foregroundStyle(.secondary)
            }

            Section("Передача") {
                Button {
                    Task { await upload(project) }
                } label: {
                    HStack {
                        Text(project.uploadedAt == nil ? "Отправить в облако" : "Отправить повторно")
                        if busy { Spacer(); ProgressView() }
                    }
                }
                .disabled(busy)

                ShareLink(items: shareItems(project)) {
                    Label("Поделиться файлами (room.json, USDZ)", systemImage: "square.and.arrow.up")
                }

                if !status.isEmpty {
                    Text(status).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Скан готов")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func shareItems(_ p: Project) -> [URL] {
        var items = [store.roomJSONURL(p)]
        if FileManager.default.fileExists(atPath: store.usdzURL(p).path) { items.append(store.usdzURL(p)) }
        return items
    }

    @MainActor
    private func upload(_ project: Project) async {
        guard let base = URL(string: baseURLString.trimmingCharacters(in: .whitespaces)),
              !baseURLString.isEmpty else {
            status = "Укажите адрес сервера в настройках (шестерёнка на главном экране)."
            return
        }
        busy = true
        defer { busy = false }

        do {
            let api = APIClient(baseURL: base, token: token)
            var p = project

            let remote: String
            if let existing = p.remoteId {
                remote = existing
            } else {
                remote = try await api.createProject(name: p.name, clientName: p.clientName, stats: p.stats)
            }

            try await api.uploadRoom(projectId: remote, json: Data(contentsOf: store.roomJSONURL(p)))
            if FileManager.default.fileExists(atPath: store.usdzURL(p).path) {
                try await api.uploadModel(projectId: remote, fileURL: store.usdzURL(p))
            }

            p.remoteId = remote
            p.uploadedAt = Date()
            store.update(p)
            status = "Загружено. Клиент может открыть проект в очках по QR-коду."
        } catch {
            status = "Ошибка: \(error.localizedDescription)"
        }
    }
}

// =========================================================================
//  Настройки сервера
// =========================================================================
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("apiBaseURL") private var baseURLString = ""
    @AppStorage("apiToken") private var token = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("https://…", text: $baseURLString)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                    SecureField("Токен доступа", text: $token)
                } header: {
                    Text("Сервер (Yandex Cloud)")
                } footer: {
                    Text("Пока сервера нет — оставьте пустым. Сканы сохраняются на телефоне, их можно передать через «Поделиться файлами».")
                }
            }
            .navigationTitle("Настройки")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Готово") { dismiss() } }
            }
        }
    }
}

// =========================================================================
//  QR-код
// =========================================================================
func qrImage(from string: String) -> UIImage? {
    let filter = CIFilter.qrCodeGenerator()
    filter.message = Data(string.utf8)
    filter.correctionLevel = "M"
    guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
          let cg = CIContext().createCGImage(output, from: output.extent) else { return nil }
    return UIImage(cgImage: cg)
}
