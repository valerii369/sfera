// OpenMontageGlass.swift
// Стекло из роликов OpenMontage («матовое» и «глянцевое»), перенесённое в SwiftUI для macOS 26+.
// Файл самодостаточный: положить в проект и писать
//     .omGlass(.matte, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
//
// Откуда: OpenMontage → ClaudeMontage/library/styles/modern/
//   kit/lg.py (GLASS_JS, MATTE_CSS – матовое набора), kit/el_subs.py (PLATE – подложка субтитров),
//   разработка/стекло/liquid.py (V3, INNER, rim – основное жидкое стекло). Там это CSS/SVG для видео 1080×1920.
// Как перенесено: размытие и изгиб фона у края делает системное Liquid Glass (.glassEffect – только оно
// видит то, что позади окна); толщу, блик, вуаль, кромку и тёмные бока рисуем поверх – числа из OpenMontage.
// Чего нет: свой радиус размытия (9 / 12 / 3,2 px) и насыщенность фона (118 % / 150 %) – система не даёт
// их задать, поэтому «сколько размыто» выбирается основой: .regular (матовое) или .clear (прозрачное).

// В Sfera: только стекло (без OMGlassDemo и #Preview), за проверкой macOS 26 – приложение собирается и для macOS 14.

#if compiler(>=6.2)
import SwiftUI

// MARK: - Рецепт стекла

@available(macOS 26.0, *)
struct OMGlassRecipe: Identifiable, Sendable {
    /// Что лежит поверх толщи.
    enum Shine: Sendable {
        case glare   // блик сверху-слева – у глянцевого
        case veil    // молочная вуаль – у матового (вместо блика)
        case none
    }

    var id: String
    var title: String
    var note: String
    /// Основа – системное Liquid Glass: размывает фон и изгибает его у края.
    /// .regular – матовое (размыто сильнее), .clear – прозрачное, глянцевое.
    var glass: Glass
    /// Толща V3 (светлее сверху, темнее снизу). 1 – как в роликах, 0 – без затемнения.
    var thickness: Double = 1
    /// Ровная тёмная толща вместо V3 (подложка субтитров – 0,10). nil – обычная V3.
    var flatBody: Double? = nil
    var shine: Shine
    /// Мягкая тень у боков (у подложки субтитров её нет – только тонкая линия).
    var sideShade: Bool = true
    /// Тише / громче кромка, вуаль, блик, свечение и бока. У подложки субтитров – 0,35.
    var trim: Double = 1
}

@available(macOS 26.0, *)
extension OMGlassRecipe {
    // ── Матовое ──────────────────────────────────────────────────────────────────────────────

    /// М1. Матовое с искажением по краям – ПО УМОЛЧАНИЮ во всех элементах роликов (с 09.12.2026).
    static let matte = OMGlassRecipe(
        id: "M1", title: "М1 · Матовое",
        note: "по умолчанию в роликах",
        glass: .regular, shine: .veil)

    /// М2. Подложка под субтитрами (с 10.12.2026 – всегда): то же матовое, но тёмная толща 10 %, всё тише ×0,35.
    static let subtitlePlate = OMGlassRecipe(
        id: "M2", title: "М2 · Подложка 10 %",
        note: "как подложка субтитров",
        glass: .regular, flatBody: 0.10, shine: .veil, sideShade: false, trim: 0.35)

    // ── Глянцевое ────────────────────────────────────────────────────────────────────────────

    /// Г1. Основное жидкое стекло V3 – «глянцевое» в роликах: почти прозрачное, изгиб у края, блик, тёмные бока.
    static let glossy = OMGlassRecipe(
        id: "G1", title: "Г1 · Глянцевое",
        note: "жидкое стекло роликов",
        glass: .clear, shine: .glare)

    /// Г2. Прозрачное светлое: то же глянцевое Г1, но без тёмной толщи – светлее и прозрачнее.
    /// (Блик, кромка, свечение и тёмные бока – как у Г1.)
    static let glossyLight = OMGlassRecipe(
        id: "G2", title: "Г2 · Прозрачное светлое",
        note: "Г1 без тёмной толщи",
        glass: .clear, thickness: 0, shine: .glare)
}

// MARK: - Числа из OpenMontage (в комментариях – исходник, px на кадре 1080 px; размеры × ≈0,33 → pt)

enum OMGlassMetrics {
    // Толща V3: linear-gradient(180deg, white .06, rgb(18,16,20) .20 на 45%, .26).
    static let bodyTop = 0.06
    static let bodyMid = 0.20
    static let bodyBottom = 0.26
    static let bodyColor = Color(red: 18 / 255, green: 16 / 255, blue: 20 / 255)

    // Блик глянцевого (::after): эллипс 60%×40% в точке (22%, 0) white .28 → 0 на 70%; второй 50%×30% в (80%, 100%) .10.
    static let glareTop = 0.28
    static let glareBottom = 0.10

    // Вуаль матового (MATTE_CSS): white .15 → .09 на 50% → .07.
    static let veilTop = 0.15
    static let veilMid = 0.09
    static let veilBottom = 0.07

    // Кромка (rim .34 / .34 / бока .03, толщина 1,6 px ≈ 1 pt).
    static let rimTop = 0.34
    static let rimBottom = 0.34
    static let rimSide = 0.03
    static let rimWidth: CGFloat = 1          // 1,6 px × 0,33 ≈ 0,5 pt – тоньше не видно, оставлено 1 pt

    // Свечение у верхнего и нижнего края (INNER: inset 0 ±20px 30px −14px white .17 / .15).
    static let glowTop = 0.17
    static let glowBottom = 0.15
    static let glowDepth: CGFloat = 7         // pt внутрь (≈ 21 px × 0,33)

    // Тёмные бока (INNER: линия 1,8 px black .40 + мягкая тень 26 px black .26).
    static let sideLine = 0.40
    static let sideShade = 0.26
    static let sideDepth: CGFloat = 9         // pt внутрь (≈ 27 px × 0,33)
    static let sideLineWidth: CGFloat = 1     // 1,8 px × 0,33 ≈ 0,6 pt

    // Текст на стекле: белый, text-shadow 0 1px 6px black .32 (в роликах .32–.50 – светлее фон, сильнее тень).
    static let textShadow = 0.32
}

// MARK: - Подложка-стекло

/// Фон из стекла. Ставится под содержимое: .background(OMGlassSurface(recipe: .matte, shape: …))
/// или короче – .omGlass(.matte, in: …).
@available(macOS 26.0, *)
struct OMGlassSurface<S: InsettableShape>: View {
    var recipe: OMGlassRecipe
    var shape: S
    /// false – только слои поверх (толща, свечение, бока, блик, кромка), без
    /// системного стекла: когда основу уже рисует кто-то другой (Dynamic Island).
    var includesBase = true
    /// Отдельно тише кромка (1 – как в рецепте). Dynamic Island: кромка видна
    /// поверх края системного стекла и читалась яркой белой линией.
    var rimScale: Double = 1
    /// Отдельно тише свечение у нижнего края (1 – как в рецепте).
    var bottomGlowScale: Double = 1
    /// The glossy glare's second spot, at the bottom right (1 = as in the videos, 0 = none).
    var cornerGlareScale: Double = 1
    /// The glossy glare's main spot, at the top left (1 = as in the videos).
    /// The side panel's tall page stretched it into a wide light patch.
    var glareScale: Double = 1
    /// Глубже свечение у краёв и тёмные бока (1 – как в рецепте). Окно
    /// настроек: на большой площади 7–9 pt почти не видно.
    var edgeScale: CGFloat = 1
    /// Отдельно тише тёмные бока (1 – как в рецепте). Окно настроек: бока по
    /// краю окна читались чёрной обводкой.
    var sideScale: Double = 1

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private typealias M = OMGlassMetrics
    private var t: Double { recipe.trim }

    var body: some View {
        ZStack {
            if includesBase { base }               // 1. размытие фона (+ изгиб у края у Liquid Glass)
            thicknessLayer                         // 2. толща
            innerGlow                              // 3. свечение у верхнего и нижнего края
            sides                                  // 4. тёмные бока
            switch recipe.shine {                  // 5. блик или вуаль
            case .glare: glare
            case .veil: veil
            case .none: EmptyView()
            }
            rim                                    // 6. кромка
        }
        .clipShape(shape)
        .allowsHitTesting(false)
    }

    // 1. «Уменьшить прозрачность» в системе – стекло становится непрозрачным, как просит система.
    @ViewBuilder private var base: some View {
        if reduceTransparency {
            shape.fill(Color(white: 0.18))
        } else {
            shape.fill(Color.clear).glassEffect(recipe.glass, in: shape)   // ← здесь системное стекло
        }
    }

    @ViewBuilder private var thicknessLayer: some View {
        if let flat = recipe.flatBody {
            shape.fill(M.bodyColor.opacity(flat))
        } else if recipe.thickness > 0 {
            shape.fill(LinearGradient(stops: [
                .init(color: .white.opacity(M.bodyTop * recipe.thickness), location: 0),
                .init(color: M.bodyColor.opacity(M.bodyMid * recipe.thickness), location: 0.45),
                .init(color: M.bodyColor.opacity(M.bodyBottom * recipe.thickness), location: 1),
            ], startPoint: .top, endPoint: .bottom))
        }
    }

    private var veil: some View {
        shape.fill(LinearGradient(stops: [
            .init(color: .white.opacity(M.veilTop * t), location: 0),
            .init(color: .white.opacity(M.veilMid * t), location: 0.5),
            .init(color: .white.opacity(M.veilBottom * t), location: 1),
        ], startPoint: .top, endPoint: .bottom))
    }

    // Эллиптический блик, как CSS radial-gradient(60% 40% at 22% 0%, …).
    private var glare: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                ellipseGlare(M.glareTop * t * glareScale, center: CGPoint(x: w * 0.22, y: 0), rx: w * 0.60, ry: h * 0.40)
                ellipseGlare(M.glareBottom * t * cornerGlareScale, center: CGPoint(x: w * 0.80, y: h), rx: w * 0.50, ry: h * 0.30)
            }
        }
    }

    private func ellipseGlare(_ opacity: Double, center: CGPoint, rx: CGFloat, ry: CGFloat) -> some View {
        RadialGradient(stops: [
            .init(color: .white.opacity(opacity), location: 0),
            .init(color: .white.opacity(0), location: 0.7),
        ], center: .center, startRadius: 0, endRadius: rx)
        .frame(width: rx * 2, height: rx * 2)
        .scaleEffect(x: 1, y: ry / max(rx, 1))          // круг → эллипс rx × ry
        .position(center)
    }

    private var innerGlow: some View {
        GeometryReader { geo in
            let d = min(M.glowDepth * edgeScale / max(geo.size.height, 1), 0.5)
            shape.fill(LinearGradient(stops: [
                .init(color: .white.opacity(M.glowTop * t), location: 0),
                .init(color: .white.opacity(0), location: d),
                .init(color: .white.opacity(0), location: 1 - d),
                .init(color: .white.opacity(M.glowBottom * t * bottomGlowScale), location: 1),
            ], startPoint: .top, endPoint: .bottom))
        }
    }

    private var sides: some View {
        GeometryReader { geo in
            let d = min(M.sideDepth * edgeScale / max(geo.size.width, 1), 0.5)
            let line = min(M.sideLineWidth / max(geo.size.width, 1), 0.5)
            ZStack {
                shape.fill(LinearGradient(stops: [          // мягкая тень у боков
                    .init(color: .black.opacity(recipe.sideShade ? M.sideShade * t * sideScale : 0), location: 0),
                    .init(color: .black.opacity(0), location: d),
                    .init(color: .black.opacity(0), location: 1 - d),
                    .init(color: .black.opacity(recipe.sideShade ? M.sideShade * t * sideScale : 0), location: 1),
                ], startPoint: .leading, endPoint: .trailing))
                shape.fill(LinearGradient(stops: [          // тонкая тёмная линия по бокам
                    .init(color: .black.opacity(M.sideLine * t * sideScale), location: 0),
                    .init(color: .black.opacity(0), location: line),
                    .init(color: .black.opacity(0), location: 1 - line),
                    .init(color: .black.opacity(M.sideLine * t * sideScale), location: 1),
                ], startPoint: .leading, endPoint: .trailing))
            }
        }
    }

    private var rim: some View {
        let t = t * rimScale
        return shape.strokeBorder(LinearGradient(stops: [
            .init(color: .white.opacity(M.rimTop * t), location: 0),
            .init(color: .white.opacity(M.rimTop * 0.35 * t), location: 0.16),
            .init(color: .white.opacity(M.rimSide * t), location: 0.40),
            .init(color: .white.opacity(M.rimSide * t), location: 0.60),
            .init(color: .white.opacity(M.rimBottom * 0.35 * t), location: 0.84),
            .init(color: .white.opacity(M.rimBottom * t), location: 1),
        ], startPoint: .top, endPoint: .bottom), lineWidth: M.rimWidth)
    }
}

// MARK: - Короткая запись

extension View {
    /// Стекло OpenMontage под содержимым. Пример: .padding(16).omGlass(.matte, in: .rect(cornerRadius: 26))
    @available(macOS 26.0, *)
    func omGlass<S: InsettableShape>(_ recipe: OMGlassRecipe, in shape: S) -> some View {
        background(OMGlassSurface(recipe: recipe, shape: shape))
    }

    /// Текст на стекле как в роликах: белый с мягкой тенью.
    func omGlassText() -> some View {
        foregroundStyle(.white)
            .shadow(color: .black.opacity(OMGlassMetrics.textShadow), radius: 3, y: 1)
    }
}

#endif
