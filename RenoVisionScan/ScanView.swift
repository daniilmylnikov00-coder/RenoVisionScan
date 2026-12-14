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

    var body: some View {
        if step == 0 { form } else { scanScreen }
    }

    // MARK: Форма

    private var form: some View {
        NavigationStack {
            Form {
                Section("Объект") {
                    TextField("Адрес или название (ул. Ленина 5, кв. 12)", text: $name)
                    TextField("Клиент", text: $client)
                }
                Section {
                    Button("Начать скан") { step = 1 }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                } footer: {
                    Text("Обойдите комнату по периметру, направляя камеру на стены, пол и потолок. Дверные и оконные проёмы должны попасть в кадр.")
                }
            }
            .navigationTitle("Новый скан")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Отмена", action: onCancel) }
            }
        }
    }

    // MARK: Сканирование

    private var scanScreen: some View {
        ZStack(alignment: .bottom) {
            if RoomCaptureSession.isSupported {
                RoomCaptureRepresentable(
                    controller: controller,
                    onFinished: { room in
                        scanned = room
                        isStopping = false
                    },
                    onError: { message in
                        errorText = message
                        isStopping = false
                    }
                )
                .ignoresSafeArea()
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle").font(.largeTitle)
                    Text("Для сканирования нужен iPhone или iPad с LiDAR (iPhone 12 Pro и новее).")
                        .multilineTextAlignment(.center)
                }
                .padding()
                .frame(maxHeight: .infinity)
            }

            VStack(spacing: 10) {
                if let errorText {
                    Text(errorText)
                        .font(.footnote)
                        .padding(8)
                        .background(.red.opacity(0.85), in: RoundedRectangle(cornerRadius: 10))
                        .foregroundStyle(.white)
                }
                HStack(spacing: 12) {
                    Button("Отмена") {
                        controller.stop()
                        onCancel()
                    }
                    .buttonStyle(.bordered)

                    if scanned == nil {
                        Button(isStopping ? "Обработка…" : "Завершить скан") {
                            isStopping = true
                            errorText = nil
                            controller.stop()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isStopping || !RoomCaptureSession.isSupported)
                    } else {
                        Button("Сохранить комнату", action: save)
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .padding(.bottom, 24)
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
