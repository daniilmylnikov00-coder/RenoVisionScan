import SwiftUI
import UIKit

// =========================================================================
//  Оформление RenoVision Scan: цвета, кнопки, карточки, логотип-глиф.
//  Тёмная тема с сине-бирюзовым акцентом (как иконка приложения).
// =========================================================================

enum RV {
    static let navy = Color(red: 0.04, green: 0.07, blue: 0.13)
    static let navy2 = Color(red: 0.06, green: 0.11, blue: 0.22)
    static let blue = Color(red: 0.12, green: 0.32, blue: 0.84)
    static let teal = Color(red: 0.13, green: 0.83, blue: 0.75)

    static let card = Color.white.opacity(0.06)
    static let stroke = Color.white.opacity(0.10)
    static let dim = Color.white.opacity(0.62)

    static let accentGradient = LinearGradient(
        colors: [blue, teal], startPoint: .leading, endPoint: .trailing)
}

/// Общий фон экранов: глубокий синий градиент с мягким бликом в углу
struct RVBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [RV.navy, RV.navy2], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [RV.blue.opacity(0.35), Color.clear],
                           center: .topTrailing, startRadius: 20, endRadius: 440)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Кнопки

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(RV.accentGradient, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: RV.blue.opacity(0.45), radius: 14, y: 6)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(Color.white.opacity(configuration.isPressed ? 0.14 : 0.08),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(RV.stroke, lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

// MARK: - Карточка, чипы, плитки

extension View {
    /// Полупрозрачная карточка со скруглением и тонкой рамкой
    func rvCard(padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .background(RV.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(RV.stroke, lineWidth: 1))
    }
}

struct Chip: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.caption)
            Text(text).font(.caption.weight(.semibold))
        }
        .foregroundStyle(RV.dim)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.07), in: Capsule())
    }
}

struct StatTile: View {
    let icon: String
    let value: String
    let unit: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon).font(.subheadline).foregroundStyle(RV.teal)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(unit).font(.subheadline.weight(.semibold)).foregroundStyle(RV.dim)
            }
            Text(label).font(.footnote).foregroundStyle(RV.dim)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .rvCard()
    }
}

/// Поле ввода в стиле приложения
struct RVField: View {
    let title: String
    let icon: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(RV.teal).frame(width: 24)
            TextField("", text: $text, prompt: Text(title).foregroundStyle(RV.dim))
                .foregroundStyle(Color.white)
        }
        .padding(16)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(RV.stroke, lineWidth: 1))
    }
}

// MARK: - Тактильный отклик

enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}

// MARK: - Логотип: изометрический угол комнаты (как на иконке)

/// Многоугольник по точкам в системе координат 1024x1024, масштабируется под любой размер
struct IsoFace: Shape {
    let points: [CGPoint]

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 1024
        let ox = rect.minX + (rect.width - 1024 * s) / 2
        let oy = rect.minY + (rect.height - 1024 * s) / 2
        var p = Path()
        for (i, q) in points.enumerated() {
            let pt = CGPoint(x: ox + q.x * s, y: oy + q.y * s)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

enum Iso {
    static let b = CGPoint(x: 512, y: 517)
    static let l = CGPoint(x: 262, y: 667)
    static let r = CGPoint(x: 762, y: 667)
    static let f = CGPoint(x: 512, y: 817)
    static let bt = CGPoint(x: 512, y: 207)
    static let lt = CGPoint(x: 262, y: 357)
    static let rt = CGPoint(x: 762, y: 357)
    static let band = [CGPoint(x: 587, y: 562), CGPoint(x: 707, y: 634),
                       CGPoint(x: 707, y: 324), CGPoint(x: 587, y: 252)]
}

struct RoomGlyph: View {
    var body: some View {
        ZStack {
            IsoFace(points: [Iso.b, Iso.l, Iso.f, Iso.r]).fill(Color(red: 0.84, green: 0.69, blue: 0.48))
            IsoFace(points: [Iso.b, Iso.l, Iso.lt, Iso.bt]).fill(Color(white: 0.96))
            IsoFace(points: [Iso.b, Iso.r, Iso.rt, Iso.bt]).fill(Color(red: 0.81, green: 0.84, blue: 0.91))
            IsoFace(points: Iso.band).fill(RV.teal)
            IsoFace(points: [Iso.b, Iso.l, Iso.f, Iso.r]).stroke(Color.white.opacity(0.9), lineWidth: 1.5)
            IsoFace(points: [Iso.b, Iso.l, Iso.lt, Iso.bt]).stroke(Color.white.opacity(0.9), lineWidth: 1.5)
            IsoFace(points: [Iso.b, Iso.r, Iso.rt, Iso.bt]).stroke(Color.white.opacity(0.9), lineWidth: 1.5)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// Уголки рамки сканера
struct ScanBrackets: Shape {
    var length: CGFloat = 28

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let l = length
        p.move(to: CGPoint(x: rect.minX, y: rect.minY + l))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX + l, y: rect.minY))

        p.move(to: CGPoint(x: rect.maxX - l, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + l))

        p.move(to: CGPoint(x: rect.maxX, y: rect.maxY - l))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - l, y: rect.maxY))

        p.move(to: CGPoint(x: rect.minX + l, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - l))
        return p
    }
}
