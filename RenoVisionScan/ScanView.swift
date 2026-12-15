import SwiftUI
import RoomPlan

/// Мост между SwiftUI и RoomCaptureView: даёт кнопкам запускать и останавливать сессию.
final class ScanController: ObservableObject {
    weak var captureView: RoomCaptureView?

    func start() {
        captureView?.captureSession.run(configuration: RoomCaptureSession.Configuration())
    }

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

/// Сценарий: форма (объект, клиент) -> сканирование -> сохранение.
struct ScanFlowView: View {
    @EnvironmentObject var store: ProjectStore

    let onSaved: (String) -> Void
    let onCancel: () -> Void

    @StateObject private var controller = ScanController()
    @State private var step = 0                 // 0 — форма, 1 — скан
    @State private var name = ""
    @State private var client = ""
    @State private var scanned: CapturedRoom?
    @State private var isStopping = false
    @State private var errorText: String?

    private var nameIsEmpty: Bool {
        name.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        if step == 0 { form } else { scanScreen }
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

                    Text("Новый скан")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white)
                    Text("Укажите объект, это поможет найти скан позже.")
                        .foregroundStyle(RV.dim)

                    RVField(title: "Адрес или название объекта", icon: "mappin.and.ellipse", text: $name)
                    RVField(title: "Клиент (необязательно)", icon: "person.fill", text: $client)

                    tipsCard

                    Button {
                        Haptics.tap()
                        step = 1
                    } label: {
                        Label("Начать скан", systemImage: "viewfinder")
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
            TipRow(icon: "checkmark.circle", text: "Закончив, нажмите «Завершить скан»")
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
                        scanned = room
                        isStopping = false
                        Haptics.success()
                    },
                    onError: { message in
                        errorText = message
                        isStopping = false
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
                if scanned != nil {
                    Chip(icon: "checkmark.seal.fill", text: "Скан готов. Проверьте и сохраните")
                        .padding(.top, 8)
                }
                Spacer()

                if let errorText {
                    Text(errorText)
                        .font(.footnote)
                        .foregroundStyle(Color.white)
                        .padding(10)
                        .background(Color.red.opacity(0.85), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                HStack(spacing: 12) {
                    Button("Отмена") {
                        controller.stop()
                        onCancel()
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .frame(maxWidth: 130)

                    if scanned == nil {
                        Button {
                            isStopping = true
                            errorText = nil
                            controller.stop()
                        } label: {
                            HStack(spacing: 8) {
                                if isStopping { ProgressView().tint(Color.white) }
                                Text(isStopping ? "Обработка…" : "Завершить скан")
                            }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(isStopping || !RoomCaptureSession.isSupported)
                    } else {
                        Button(action: save) {
                            Label("Сохранить комнату", systemImage: "square.and.arrow.down")
                        }
                        .buttonStyle(PrimaryButtonStyle())
                    }
                }
                .padding(12)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }

    // MARK: Сохранение

    private func save() {
        guard let room = scanned else { return }
        let id = Self.makeID()
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let dto = RoomExporter.makeDTO(room: room, projectId: id, name: trimmed)
        let stats = RoomExporter.makeStats(room: room, dto: dto)
        let project = Project(id: id, name: trimmed, clientName: client, createdAt: Date(), stats: stats)
        do {
            try store.create(project, room: room, dto: dto)
            Haptics.success()
            onSaved(id)
        } catch {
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
