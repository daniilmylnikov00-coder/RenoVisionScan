import SwiftUI
import RoomPlan

/// Мост между SwiftUI и RoomCaptureView: даёт кнопкам запускать и останавливать сессию.
final class ScanController: ObservableObject {
    weak var captureView: RoomCaptureView?

    func start() {
        captureView?.captureSession.run(configuration: RoomCaptureSession.Configuration())
    }

    /// Конец комнаты, но НЕ конец AR-сессии: пока она идёт без пауз, следующие комнаты
    /// ложатся в те же координаты (так делает Apple для многокомнатных сканов).
    func stopKeepingSession() {
        captureView?.captureSession.stop(pauseARSession: false)
    }

    /// Полная остановка (выход из сканирования).
    func stop() {
        captureView?.captureSession.stop()
    }
}

/// Обёртка над RoomCaptureView (готовый UI сканирования от Apple).
struct RoomCaptureRepresentable: UIViewRepresentable {
    let controller: ScanController
    let onFinished: (CapturedRoom) -> Void
    let onError: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onFinished: onFinished, onError: onError)
    }

    func makeUIView(context: Context) -> RoomCaptureView {
        let view = RoomCaptureView(frame: .zero)
        view.delegate = context.coordinator
        controller.captureView = view
        controller.start()
        return view
    }

    func updateUIView(_ uiView: RoomCaptureView, context: Context) {}

    static func dismantleUIView(_ uiView: RoomCaptureView, coordinator: Coordinator) {
        uiView.captureSession.stop()
    }

    // RoomCaptureViewDelegate наследует NSCoding, поэтому нужны две заглушки.
    @objc(RenoVisionRoomCaptureCoordinator)
    final class Coordinator: NSObject, RoomCaptureViewDelegate {
        let onFinished: (CapturedRoom) -> Void
        let onError: (String) -> Void

        init(onFinished: @escaping (CapturedRoom) -> Void, onError: @escaping (String) -> Void) {
            self.onFinished = onFinished
            self.onError = onError
            super.init()
        }

        required init?(coder: NSCoder) { nil }
        func encode(with coder: NSCoder) {}

        func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: Error?) -> Bool {
            true
        }

        func captureView(didPresent processedResult: CapturedRoom, error: Error?) {
            DispatchQueue.main.async {
                if let error {
                    self.onError(error.localizedDescription)
                } else {
                    self.onFinished(processedResult)
                }
            }
        }
    }
}

/// Одна записанная, но ещё не сохранённая комната
struct PendingRoom: Identifiable {
    let id = UUID()
    var name: String
    let room: CapturedRoom
}

enum ScanPhase {
    case scanning     // идёт скан комнаты
    case processing   // RoomPlan обрабатывает результат
    case review       // комната готова: назвать, «Записать ещё» или «Сохранить квартиру»
    case between      // комната записана, идём в следующую
}

/// Сценарий: форма (адрес, клиент) -> комната 1 -> «Записать ещё» -> комната 2 -> ... -> «Сохранить квартиру».
struct ScanFlowView: View {
    @EnvironmentObject var store: ProjectStore

    let onSaved: (String) -> Void
    let onCancel: () -> Void

    @StateObject private var controller = ScanController()
    @State private var step = 0                 // 0 — форма, 1 — скан
    @State private var name = ""
    @State private var client = ""

    @State private var phase: ScanPhase = .scanning
    @State private var rooms: [PendingRoom] = []   // уже записанные комнаты
    @State private var current: CapturedRoom?      // комната, которую только что досканировали
    @State private var roomName = ""
    @State private var errorText: String?
    @State private var saving = false
    @State private var confirmCancel = false

    static let roomPresets = ["Гостиная", "Спальня", "Кухня", "Прихожая", "Коридор",
                              "Ванная", "Санузел", "Детская", "Кабинет", "Балкон"]

    private var nameIsEmpty: Bool {
        name.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var hasAnyRoom: Bool { !rooms.isEmpty || current != nil }

    var body: some View {
        Group {
            if step == 0 { form } else { scanScreen }
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }     // экран не гаснет: AR-сессия должна идти без пауз
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    // MARK: Форма

    private var form: some View {
        ZStack {
            RVBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        Button(action: onCancel) {
                            Image(systemName: "xmark")
                                .font(.headline)
                                .foregroundStyle(Color.white)
                                .frame(width: 40, height: 40)
                                .background(Color.white.opacity(0.08), in: Circle())
                        }
                        Spacer()
                    }

                    Text("Новый объект")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white)
                    Text("Одна квартира, любое количество комнат. Комнаты записываются одна за другой.")
                        .foregroundStyle(RV.dim)

                    RVField(title: "Адрес или название объекта", icon: "mappin.and.ellipse", text: $name)
                    RVField(title: "Клиент (необязательно)", icon: "person.fill", text: $client)

                    tipsCard

                    Button {
                        Haptics.tap()
                        step = 1
                    } label: {
                        Label("Записать первую комнату", systemImage: "viewfinder")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(nameIsEmpty)
                    .opacity(nameIsEmpty ? 0.5 : 1)
                }
                .padding(20)
            }
        }
    }

    private var tipsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Как сканировать")
                .font(.headline)
                .foregroundStyle(Color.white)
            TipRow(icon: "figure.stand", text: "Встаньте в центре комнаты")
            TipRow(icon: "camera.metering.matrix", text: "Медленно ведите камеру по стенам, полу и потолку")
            TipRow(icon: "door.left.hand.open", text: "Двери и окна должны попасть в кадр целиком")
            TipRow(icon: "plus.rectangle.on.rectangle", text: "Закончили комнату — «Записать ещё» и идите в следующую")
            TipRow(icon: "iphone.gen3", text: "Между комнатами не закрывайте приложение и не блокируйте телефон")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .rvCard()
    }

    // MARK: Сканирование

    private var scanScreen: some View {
        ZStack {
            if RoomCaptureSession.isSupported {
                RoomCaptureRepresentable(
                    controller: controller,
                    onFinished: { room in
                        current = room
                        if roomName.isEmpty { roomName = suggestedName() }
                        phase = .review
                        Haptics.success()
                    },
                    onError: { message in
                        errorText = message
                        phase = .scanning
                    }
                )
                .ignoresSafeArea()
            } else {
                ZStack {
                    RVBackground()
                    VStack(spacing: 14) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.largeTitle)
                            .foregroundStyle(RV.teal)
                        Text("Для сканирования нужен iPhone или iPad с LiDAR (iPhone 12 Pro и новее).")
                            .multilineTextAlignment(.center)
                            .foregroundStyle(Color.white)
                    }
                    .padding(32)
                }
            }

            VStack(spacing: 12) {
                topChips
                Spacer()

                if let errorText {
                    Text(errorText)
                        .font(.footnote)
                        .foregroundStyle(Color.white)
                        .padding(10)
                        .background(Color.red.opacity(0.85), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                controlPanel
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .confirmationDialog("Выйти из сканирования?", isPresented: $confirmCancel, titleVisibility: .visible) {
            Button("Выйти без сохранения", role: .destructive) {
                controller.stop()
                onCancel()
            }
            Button("Продолжить", role: .cancel) {}
        } message: {
            Text("Записанные комнаты (\(rooms.count + (current == nil ? 0 : 1))) не сохранятся.")
        }
    }

    private var topChips: some View {
        HStack(spacing: 8) {
            Chip(icon: "house.fill", text: "Комната \(rooms.count + 1)")
            if !rooms.isEmpty {
                Chip(icon: "checkmark.circle.fill", text: "Записано: \(rooms.count)")
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private var controlPanel: some View {
        VStack(spacing: 12) {
            switch phase {
            case .scanning, .processing: scanningControls
            case .review: reviewControls
            case .between: betweenControls
            }
        }
        .padding(12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private var scanningControls: some View {
        HStack(spacing: 12) {
            Button("Отмена") {
                if hasAnyRoom { confirmCancel = true } else {
                    controller.stop()
                    onCancel()
                }
            }
            .buttonStyle(SecondaryButtonStyle())
            .frame(maxWidth: 130)

            Button {
                phase = .processing
                errorText = nil
                controller.stopKeepingSession()
            } label: {
                HStack(spacing: 8) {
                    if phase == .processing { ProgressView().tint(Color.white) }
                    Text(phase == .processing ? "Обработка…" : "Завершить скан")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(phase == .processing || !RoomCaptureSession.isSupported)
        }
    }

    private var reviewControls: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Какая это комната?")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.white)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Self.roomPresets, id: \.self) { preset in
                            Button {
                                roomName = preset
                                Haptics.tap()
                            } label: {
                                Text(preset)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(roomName == preset ? Color.white : RV.dim)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(roomName == preset ? RV.blue : Color.white.opacity(0.08), in: Capsule())
                            }
                        }
                    }
                }
                RVField(title: "Или своё название", icon: "pencil", text: $roomName)
            }

            HStack(spacing: 12) {
                Button(action: rescan) {
                    Image(systemName: "arrow.counterclockwise")
                }
                .buttonStyle(SecondaryButtonStyle())
                .frame(width: 64)

                Button(action: addAnother) {
                    Label("Записать ещё", systemImage: "plus.circle.fill")
                }
                .buttonStyle(SecondaryButtonStyle())
            }

            Button(action: saveApartment) {
                HStack(spacing: 8) {
                    if saving { ProgressView().tint(Color.white) } else { Image(systemName: "square.and.arrow.down") }
                    Text(rooms.isEmpty ? "Сохранить" : "Сохранить квартиру (\(rooms.count + 1))")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(saving)
        }
    }

    private var betweenControls: some View {
        VStack(spacing: 12) {
            VStack(spacing: 6) {
                Label("«\(rooms.last?.name ?? "")» записана", systemImage: "checkmark.circle.fill")
                    .font(.headline)
                    .foregroundStyle(RV.teal)
                Text("Пройдите в следующую комнату медленно, камерой вперёд. Не закрывайте приложение. Когда будете на месте, нажмите кнопку ниже.")
                    .font(.footnote)
                    .foregroundStyle(RV.dim)
                    .multilineTextAlignment(.center)
            }

            Button(action: startNext) {
                Label("Сканировать комнату \(rooms.count + 1)", systemImage: "viewfinder")
            }
            .buttonStyle(PrimaryButtonStyle())

            Button(action: saveApartment) {
                HStack(spacing: 8) {
                    if saving { ProgressView().tint(Color.white) }
                    Text("Сохранить квартиру (\(rooms.count))")
                }
            }
            .buttonStyle(SecondaryButtonStyle())
            .disabled(saving)
        }
    }

    // MARK: Действия

    /// Подсказывает первое ещё не использованное название
    private func suggestedName() -> String {
        let used = Set(rooms.map { $0.name })
        return Self.roomPresets.first { !used.contains($0) } ?? "Комната \(rooms.count + 1)"
    }

    /// Переносит только что отсканированную комнату в список записанных
    private func commitCurrent() {
        guard let room = current else { return }
        var n = roomName.trimmingCharacters(in: .whitespaces)
        if n.isEmpty { n = "Комната \(rooms.count + 1)" }
        rooms.append(PendingRoom(name: n, room: room))
        current = nil
        roomName = ""
    }

    private func addAnother() {
        Haptics.tap()
        commitCurrent()
        errorText = nil
        phase = .between
    }

    private func startNext() {
        Haptics.tap()
        errorText = nil
        phase = .scanning
        controller.start()
    }

    private func rescan() {
        Haptics.tap()
        current = nil
        errorText = nil
        phase = .scanning
        controller.start()
    }

    // MARK: Сохранение квартиры

    private func saveApartment() {
        commitCurrent()
        guard !rooms.isEmpty, !saving else { return }
        saving = true
        errorText = nil

        // Небольшая пауза, чтобы успел показаться индикатор: экспорт нескольких USDZ занимает пару секунд.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { performSave() }
    }

    private func performSave() {
        let id = Self.makeID()
        let trimmed = name.trimmingCharacters(in: .whitespaces)

        var dtos: [RoomDTO] = []
        var infos: [RoomInfo] = []
        for pending in rooms {
            let dto = RoomExporter.makeDTO(room: pending.room, projectId: id, name: pending.name)
            let stats = RoomExporter.makeStats(room: pending.room, dto: dto)
            dtos.append(dto)
            infos.append(RoomInfo(id: UUID().uuidString, name: pending.name, stats: stats))
        }

        let apartment = ApartmentDTO(version: 2, projectId: id, name: trimmed, rooms: dtos)
        let project = Project(id: id, name: trimmed, clientName: client, createdAt: Date(),
                              stats: RoomStats.combine(infos.map { $0.stats }), rooms: infos)
        do {
            try store.createApartment(project, apartment: apartment, captured: rooms.map { $0.room })
            Haptics.success()
            saving = false
            onSaved(id)
        } catch {
            saving = false
            errorText = "Не удалось сохранить: \(error.localizedDescription)"
        }
    }

    private static func makeID() -> String {
        let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        let tail = (0..<6).map { _ in String(alphabet.randomElement()!) }.joined()
        return "RV-" + tail
    }
}

/// Строка подсказки со значком
struct TipRow: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(RV.teal)
                .frame(width: 28)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(RV.dim)
        }
    }
}
