// OpenMontageSubscribeCard.swift
// Карточка подписки из роликов OpenMontage: стеклянная капсула, аватарка с золотым кольцом, ник
// и прозрачная кнопка внутри. Нажатие – кнопка проседает, «Подписаться» → «Вы подписаны ✓» (белым).
// Нужен OpenMontageGlass.swift (стекло карточки – рецепт .matte по умолчанию).
//
// Откуда: OpenMontage → ClaudeMontage/library/styles/modern/kit/el_subscribe.py (вариант ★ 14.12.2026,
// «первое выбираем, это прям идеально»). Все размеры ниже – пиксели ролика (кадр 1080 px),
// переводятся в pt одним множителем OMSubscribeMetrics.scale.
//
// Не перенесено: комета по кромке и волна касания (в роликах – canvas и SVG-искажение), звук «звёздная пыль».
// В Sfera: без OMSubscribeDemo и #Preview; аватарка может показывать любой знак (logo) – так плашка обновления
// показывает логотип приложения. Карточка – за проверкой macOS 26, как и стекло.

#if compiler(>=6.2)
import SwiftUI

// MARK: - Размеры (px ролика)

enum OMSubscribeMetrics {
    /// Во сколько раз уменьшить пиксели ролика. 0,5 → карточка ≈ 64 pt высотой. Поменять здесь – поменяется всё.
    /// В Sfera 0,4 (на 20 % меньше образца): карточка ≈ 51 pt, по размеру панели.
    static let scale: CGFloat = 0.4

    static let cardHeight: CGFloat = 127      // плашка (CH0); скругление – половина высоты (капсула)
    static let ring: CGFloat = 107            // золотое кольцо аватарки (RING_)
    static let avatar: CGFloat = 100          // сама аватарка (AV_)
    static let avatarStroke: CGFloat = 3      // тёмный ободок вокруг фото: 0 0 0 3px rgba(20,16,12,.55)
    static let avatarToNick: CGFloat = 22     // аватар → ник (G1)
    static let buttonHeight: CGFloat = 82     // кнопка (BTNH0); скругление – половина высоты
    static let buttonPadding: CGFloat = 40    // поля кнопки слева и справа (PAD); ширина – по «Вы подписаны ✓»

    /// px ролика → pt
    static func pt(_ px: CGFloat) -> CGFloat { px * scale }
}

// MARK: - Кнопка: прозрачное стекло внутри карточки

/// Стиль кнопки из карточки подписки. Это не системное стекло, а светлая прозрачная заливка с кромкой
/// поверх стекла карточки (системное стекло не видит стекло под собой, поэтому кнопка – просто слой).
/// Использование: Button("Подписаться") { … }.buttonStyle(OMGlassButtonStyle())
struct OMGlassButtonStyle: ButtonStyle {
    var height: CGFloat = OMSubscribeMetrics.pt(OMSubscribeMetrics.buttonHeight)

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(height: height)
            .background {
                Capsule()
                    // заливка: linear-gradient(180deg, white .11, white .03)
                    .fill(LinearGradient(colors: [.white.opacity(0.11), .white.opacity(0.03)],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(edges)
                    // внешняя тень: 0 6px 14px black .14
                    .shadow(color: .black.opacity(0.14), radius: OMSubscribeMetrics.pt(7), y: OMSubscribeMetrics.pt(6))
            }
            .contentShape(Capsule())
            // нажатие: сжать до .94 и пружиной обратно (в роликах: .12 с вниз, .35 с back.out)
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(configuration.isPressed ? .easeIn(duration: 0.12) : .spring(duration: 0.35, bounce: 0.45),
                       value: configuration.isPressed)
    }

    // Кромка кнопки: светлая линия сверху .55, снизу .22, тёмные бока .28 (inset 1,6 px и 2 px).
    private var edges: some View {
        ZStack {
            Capsule().strokeBorder(LinearGradient(stops: [
                .init(color: .white.opacity(0.55), location: 0),
                .init(color: .white.opacity(0), location: 0.25),
                .init(color: .white.opacity(0), location: 0.75),
                .init(color: .white.opacity(0.22), location: 1),
            ], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            Capsule().strokeBorder(LinearGradient(stops: [
                .init(color: .black.opacity(0.28), location: 0),
                .init(color: .black.opacity(0), location: 0.08),
                .init(color: .black.opacity(0), location: 0.92),
                .init(color: .black.opacity(0.28), location: 1),
            ], startPoint: .leading, endPoint: .trailing), lineWidth: 1)
        }
    }
}

// MARK: - Аватарка с золотым кольцом

struct OMAvatarRing: View {
    var image: Image?
    /// Знак вместо фото (логотип приложения) – на тёмном круге.
    var logo: AnyView? = nil
    var turns = false           // кольцо поворачивается на 160° за 1,6 с при появлении

    @State private var angle: Double = 0
    private typealias M = OMSubscribeMetrics

    var body: some View {
        ZStack {
            // золотое кольцо: conic-gradient(#FFF3CF, #FFD670, #F2B544, #FFE7A6, #FFF3CF)
            Circle()
                .fill(AngularGradient(colors: [
                    Color(hex: 0xFFF3CF), Color(hex: 0xFFD670), Color(hex: 0xF2B544),
                    Color(hex: 0xFFE7A6), Color(hex: 0xFFF3CF),
                ], center: .center))
                .rotationEffect(.degrees(angle))
            // тёмный ободок снаружи фото (box-shadow 0 0 0 3px rgba(20,16,12,.55))
            Circle()
                .fill(Color(red: 20 / 255, green: 16 / 255, blue: 12 / 255).opacity(0.55))
                .frame(width: M.pt(M.avatar + 2 * M.avatarStroke), height: M.pt(M.avatar + 2 * M.avatarStroke))
            photo
                .frame(width: M.pt(M.avatar), height: M.pt(M.avatar))
                .clipShape(Circle())
        }
        .frame(width: M.pt(M.ring), height: M.pt(M.ring))
        .onAppear {
            guard turns else { return }
            withAnimation(.linear(duration: 1.6)) { angle = 160 }
        }
    }

    @ViewBuilder private var photo: some View {
        if let logo {
            ZStack {
                Color(white: 0.08)
                logo
            }
        } else if let image {
            image.resizable().scaledToFill()
        } else {
            // заглушка, если фото нет
            ZStack {
                Color(white: 0.12)
                Image(systemName: "person.fill")
                    .font(.system(size: M.pt(M.avatar) * 0.45))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
    }
}

// MARK: - Карточка подписки

private extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

#endif
