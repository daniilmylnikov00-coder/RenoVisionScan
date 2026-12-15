import SwiftUI
import CoreImage
import CoreImage.CIFilterBuiltins

// =========================================================================
//  Главный экран: заголовок, карточки сканов, кнопка «Записать комнату»
// =========================================================================
struct RootView: View {
    @EnvironmentObject var store: ProjectStore
    @State private var path: [String] = []
    @State private var showScan = false
    @State private var showSettings = false

    var body: some View {
        NavigationStack(path: $path) {
            ZStack(alignment: .bottom) {
                RVBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        header

                        if store.projects.isEmpty {
                            EmptyState()
                        } else {
                            Text("Ваши сканы")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(RV.dim)
                                .textCase(.uppercase)

                            ForEach(store.projects) { project in
                                NavigationLink(value: project.id) {
                                    ProjectCard(project: project)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button(role: .destructive) {
                                        store.delete(project)
                                    } label: {
                                        Label("Удалить", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 120)
                }

                bottomBar
            }
            .navigationDestination(for: String.self) { id in ResultView(projectId: id) }
            .toolbar(.hidden, for: .navigationBar)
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

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("RenoVision")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white)
                Text("SCAN")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .tracking(6)
                    .foregroundStyle(RV.teal)
            }
            Spacer()
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.title3)
                    .foregroundStyle(Color.white)
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.08), in: Circle())
            }
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Button {
                Haptics.tap()
                showScan = true
            } label: {
                Label("Записать комнату", systemImage: "camera.viewfinder")
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity)
        .background(LinearGradient(colors: [RV.navy.opacity(0), RV.navy],
                                   startPoint: .top, endPoint: .bottom))
    }
}

struct EmptyState: View {
    var body: some View {
        VStack(spacing: 16) {
            RoomGlyph()
                .frame(width: 120, height: 120)
                .opacity(0.92)
            Text("Сканов пока нет")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.white)
            Text("Нажмите «Записать комнату» и обойдите помещение с телефоном. Нужна вся квартира? После каждой комнаты нажимайте «Записать ещё».")
                .font(.subheadline)
                .foregroundStyle(RV.dim)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .rvCard(padding: 28)
    }
}

struct ProjectCard: View {
    let project: Project

    var body: some View {
        HStack(spacing: 14) {
            RoomGlyph()
                .frame(width: 52, height: 52)
                .padding(8)
                .background(Color.white.opacity(0.06),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            VStack(alignment: .leading, spacing: 8) {
                Text(project.name)
                    .font(.headline)
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                if !project.clientName.isEmpty {
                    Text(project.clientName)
                        .font(.subheadline)
                        .foregroundStyle(RV.dim)
                        .lineLimit(1)
                }
                HStack(spacing: 8) {
                    if let r = project.rooms, r.count > 1 {
                        Chip(icon: "house.fill", text: "Комнат: \(r.count)")
                    }
                    if let s = project.stats {
                        Chip(icon: "square.dashed", text: String(format: "%.1f м²", s.floorAreaM2))
                    }
                    Chip(icon: project.uploadedAt == nil ? "icloud.slash" : "checkmark.icloud",
                         text: project.uploadedAt == nil ? "Локально" : "В облаке")
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").foregroundStyle(RV.dim)
        }
        .rvCard()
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
    @State private var statusIsError = false

    var body: some View {
        ZStack {
            RVBackground()
            if let project = store.project(id: projectId) {
                content(project)
            } else {
                Text("Проект не найден").foregroundStyle(RV.dim)
            }
        }
        .navigationTitle("Скан готов")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private func content(_ project: Project) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                headerCard(project)
                if let s = project.stats { statsSection(s, total: (project.rooms?.count ?? 0) > 1) }
                if let rooms = project.rooms, rooms.count > 1 { roomsCard(rooms) }
                qrCard(project)
                actions(project)
            }
            .padding(20)
        }
    }

    // MARK: Блоки

    private func headerCard(_ project: Project) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(project.name)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white)
            if !project.clientName.isEmpty {
                Label(project.clientName, systemImage: "person.fill")
                    .font(.subheadline)
                    .foregroundStyle(RV.dim)
            }
            HStack(spacing: 8) {
                Chip(icon: "number", text: project.remoteId ?? project.id)
                Chip(icon: "calendar",
                     text: project.createdAt.formatted(.dateTime.day().month().year()))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .rvCard()
    }

    private func roomsCard(_ rooms: [RoomInfo]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Комнаты")
                .font(.headline)
                .foregroundStyle(Color.white)
            ForEach(rooms) { room in
                HStack(spacing: 12) {
                    Image(systemName: "house.fill")
                        .foregroundStyle(RV.teal)
                        .frame(width: 24)
                    Text(room.name)
                        .foregroundStyle(Color.white)
                    Spacer()
                    Text(String(format: "%.1f м²", room.stats.floorAreaM2))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(RV.dim)
                }
                if room.id != rooms.last?.id {
                    Divider().overlay(RV.stroke)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .rvCard()
    }

    private func statsSection(_ s: RoomStats, total: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if total {
                Text("Всего по квартире")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(RV.dim)
                    .textCase(.uppercase)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                      spacing: 12) {
                StatTile(icon: "square.dashed", value: String(format: "%.1f", s.floorAreaM2),
                         unit: "м²", label: "Пол")
                StatTile(icon: "rectangle.split.3x1", value: String(format: "%.1f", s.wallAreaM2),
                         unit: "м²", label: "Стены без проёмов")
                StatTile(icon: "ruler", value: String(format: "%.1f", s.perimeterM),
                         unit: "м", label: "Периметр")
                StatTile(icon: "arrow.up.and.down", value: String(format: "%.2f", s.ceilingHeightM),
                         unit: "м", label: total ? "Средняя высота потолка" : "Высота потолка")
            }
            HStack(spacing: 8) {
                Chip(icon: "square.split.2x2", text: "Стен: \(s.wallCount)")
                Chip(icon: "door.left.hand.closed", text: "Дверей: \(s.doorCount)")
                Chip(icon: "window.vertical.closed", text: "Окон: \(s.windowCount)")
                Spacer(minLength: 0)
            }
        }
    }

    private func qrCard(_ project: Project) -> some View {
        VStack(spacing: 14) {
            Text("QR-код для клиента")
                .font(.headline)
                .foregroundStyle(Color.white)
            if let img = qrImage(from: project.qrPayload) {
                Image(uiImage: img)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 190, height: 190)
                    .padding(14)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            Text(project.qrPayload)
                .font(.caption)
                .foregroundStyle(RV.dim)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity)
        .rvCard()
    }

    private func actions(_ project: Project) -> some View {
        VStack(spacing: 12) {
            Button {
                Task { await upload(project) }
            } label: {
                HStack(spacing: 10) {
                    if busy {
                        ProgressView().tint(Color.white)
                    } else {
                        Image(systemName: "icloud.and.arrow.up")
                    }
                    Text(project.uploadedAt == nil ? "Отправить в облако" : "Отправить повторно")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(busy)

            ShareLink(items: shareItems(project)) {
                Label("Поделиться файлами", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(SecondaryButtonStyle())

            if !status.isEmpty {
                Text(status)
                    .font(.footnote)
                    .foregroundStyle(statusIsError ? Color.red.opacity(0.9) : RV.teal)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: Логика (без изменений по смыслу)

    private func shareItems(_ p: Project) -> [URL] {
        [store.roomJSONURL(p)] + store.usdzURLs(p)
    }

    @MainActor
    private func upload(_ project: Project) async {
        guard let base = URL(string: baseURLString.trimmingCharacters(in: .whitespaces)),
              !baseURLString.isEmpty else {
            status = "Укажите адрес сервера в настройках (шестерёнка на главном экране)."
            statusIsError = true
            return
        }
        busy = true
        status = ""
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
            statusIsError = false
            status = "Загружено. Клиент может открыть проект в очках по QR-коду."
            Haptics.success()
        } catch {
            statusIsError = true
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
            .scrollContentBackground(.hidden)
            .background(RVBackground())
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
