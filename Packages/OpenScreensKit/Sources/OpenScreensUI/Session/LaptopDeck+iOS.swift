#if os(iOS)
import OpenScreensCore
import QuartzCore
import SwiftUI
import UIKit

/// The lower half of a foldable stood up half open, made into the lower half
/// of a MacBook: a keyboard laid out the way a Mac's is, and a trackpad
/// under it.
///
/// Half open, the picture has stopped above the crease, the half lying on
/// the table has nothing of the desktop on it, and a hand resting there is
/// where a laptop puts its keyboard and trackpad. Held any other way, the
/// trackpad deck is what the toolbar brings out.
struct LaptopDeck: View {
    let session: RemoteSession

    /// What the keys are holding down on the remote computer.
    @State private var input: LaptopKeyboardInput

    init(session: RemoteSession) {
        self.session = session
        _input = State(initialValue: LaptopKeyboardInput(session: session))
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            // Clear of the crease, which is no place for a key: the screen
            // bends there, and a finger reaching for it lands on the other
            // half as often as not.
            let creaseMargin = max(size.height * 0.07, 28)
            // Keys about as tall as they are wide, as on a MacBook, and the
            // keyboard centred when the screen is wider than that.
            let availableWidth = max(size.width - 24, 0)
            let keyboardHeight = min(size.height * 0.5, availableWidth / 2.8)
            let keyboardWidth = min(availableWidth, keyboardHeight * 4)

            VStack(spacing: 0) {
                Spacer(minLength: 0)
                    .frame(height: creaseMargin)
                LaptopKeyboard(session: session, input: input)
                    .frame(width: keyboardWidth, height: keyboardHeight)
                // Everything under the keys is the trackpad, from one edge to
                // the other and down to the bottom of the screen, though only
                // the middle of it is drawn as one: a thumb that wanders off
                // the drawn pad should not stop moving the pointer.
                LaptopTrackpad(width: keyboardWidth * 0.5)
                    .padding(.top, 12)
                    .padding(.bottom, 16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background {
                        LaptopTrackpadSurface(session: session)
                            .ignoresSafeArea(edges: .bottom)
                    }
            }
            .frame(width: size.width, height: size.height)
        }
        .background(alignment: .top) {
            LaptopBody()
                .ignoresSafeArea(edges: .bottom)
        }
        .environment(\.colorScheme, .dark)
        // A key held as the deck goes away would stay down on the Mac.
        .onDisappear { input.releaseAll() }
    }
}

// MARK: - The body

/// The aluminium of the lower half, with the lip a lid closes onto.
private struct LaptopBody: View {
    var body: some View {
        UnevenRoundedRectangle(topLeadingRadius: 6, topTrailingRadius: 6, style: .continuous)
            .fill(LinearGradient(
                colors: [Color(white: 0.24), Color(white: 0.17)],
                startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .top) {
                // The edge catching the light along the hinge.
                Rectangle()
                    .fill(Color.white.opacity(0.12))
                    .frame(height: 1)
            }
            .accessibilityHidden(true)
    }
}

// MARK: - The keyboard

/// A MacBook's ANSI keyboard.
private struct LaptopKeyboard: View {
    let session: RemoteSession
    let input: LaptopKeyboardInput

    private static let gap: CGFloat = 5
    /// Where the keys report their places, in the terms of the view over
    /// them that takes the touches.
    nonisolated private static let space = "LaptopKeys"

    var body: some View {
        GeometryReader { geometry in
            let rows = Self.rows
            let height = (geometry.size.height - Self.gap * CGFloat(rows.count - 1))
                / CGFloat(rows.count)

            VStack(spacing: Self.gap) {
                ForEach(rows.indices, id: \.self) { index in
                    if index == rows.count - 1 {
                        bottomRow(rows[index], width: geometry.size.width, height: height)
                    } else {
                        row(rows[index], width: geometry.size.width, height: height)
                    }
                }
            }
            .coordinateSpace(.named(Self.space))
            .overlay {
                LaptopKeyTouches(input: input)
            }
        }
        .padding(6)
        .background {
            // The keys sit in a well cut a little into the body.
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.black.opacity(0.35))
                .overlay {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Color.black.opacity(0.4), lineWidth: 1)
                }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Keyboard")
    }

    private func row(_ keys: [LaptopKey], width: CGFloat, height: CGFloat) -> some View {
        let unit = Self.unitWidth(for: keys, in: width)
        return HStack(spacing: Self.gap) {
            ForEach(keys) { key in
                keyView(key)
                    .frame(width: unit * key.width, height: height)
            }
        }
        .frame(width: width, alignment: .leading)
    }

    /// The last row, which ends in the arrows with Up and Down sharing one
    /// key's height between them.
    private func bottomRow(_ keys: [LaptopKey], width: CGFloat, height: CGFloat) -> some View {
        // Three arrow keys wide, made of Left, a column of Up over Down, and
        // Right.
        let arrowColumns: CGFloat = 3
        let unit = Self.unitWidth(for: keys, extra: arrowColumns, extraGaps: 3, in: width)
        let half = (height - 2) / 2
        return HStack(spacing: Self.gap) {
            ForEach(keys) { key in
                keyView(key)
                    .frame(width: unit * key.width, height: height)
            }
            HStack(alignment: .bottom, spacing: Self.gap) {
                keyView(Self.left)
                    .frame(width: unit, height: half)
                VStack(spacing: 2) {
                    keyView(Self.up)
                        .frame(width: unit, height: half)
                    keyView(Self.down)
                        .frame(width: unit, height: half)
                }
                keyView(Self.right)
                    .frame(width: unit, height: half)
            }
            .frame(height: height, alignment: .bottom)
        }
        .frame(width: width, alignment: .leading)
    }

    /// The width of an ordinary key, so that the keys of a row and the gaps
    /// between them fill it end to end.
    private static func unitWidth(
        for keys: [LaptopKey], extra: CGFloat = 0, extraGaps: Int = 0, in width: CGFloat
    ) -> CGFloat {
        let weights = keys.reduce(extra) { $0 + $1.width }
        let gaps = CGFloat(keys.count - 1 + extraGaps)
        return max((width - gap * gaps) / weights, 1)
    }

    /// A key as it is drawn. Touches go to the view over all of them, which
    /// finds the key from the place each one reports here.
    private func keyView(_ key: LaptopKey) -> some View {
        let isPressed = input.pressedKeys.contains(key.id)
        let lit: (isLit: Bool, isLocked: Bool, title: String) = switch key.action {
        case .modifier(let modifier):
            (input.isOn(modifier),
             input.isOn(modifier) && input.modifiersAreLocked
                && session.latchedModifiers.contains(modifier.modifier),
             modifier.modifier.title(of: modifier.modifier, on: session.computer.kind))
        case .fn: (input.fnIsOn, false, String(localized: "Function (key)", defaultValue: "Function", comment: "The fn key of a keyboard, as VoiceOver names it."))
        case .capsLock: (input.capsLockIsOn, false, String(localized: "Caps Lock"))
        default: (false, false, title(of: key))
        }
        return LaptopKeyCap(key: key, isPressed: isPressed, isLit: lit.isLit, isLocked: lit.isLocked)
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .named(Self.space))
            } action: { frame in
                input.setFrame(frame, for: key)
            }
            .accessibilityElement()
            .accessibilityLabel(lit.title)
            .accessibilityAddTraits(lit.isLit ? [.isKeyboardKey, .isSelected] : .isKeyboardKey)
            .accessibilityAction {
                input.tap(key.id)
            }
    }

    private func title(of key: LaptopKey) -> String {
        guard let stroke = LaptopKeyboardInput.stroke(
            for: key, fn: input.fnIsOn, shift: false, capsLock: false) else { return "" }
        if let special = stroke.special,
           let named = SpecialKey.allCases.first(where: { $0.keysym == special }) {
            return named.title
        }
        if let special = stroke.special, special >= Keysym.function(1), special <= Keysym.function(12) {
            return "F\(special - Keysym.function(1) + 1)"
        }
        return stroke.text == " " ? SpecialKey.space.title : RemoteKey.character(stroke.text).title
    }

    // MARK: Layout

    private static let left = LaptopKey(
        id: "left", legend: .single("◀︎"), action: .layered(.left, fn: .home))
    private static let right = LaptopKey(
        id: "right", legend: .single("▶︎"), action: .layered(.right, fn: .end))
    private static let up = LaptopKey(
        id: "up", legend: .single("▲"), action: .layered(.up, fn: .pageUp))
    private static let down = LaptopKey(
        id: "down", legend: .single("▼"), action: .layered(.down, fn: .pageDown))

    private static let rows: [[LaptopKey]] = [
        [.pair("`", "~"), .pair("1", "!"), .pair("2", "@"), .pair("3", "#"), .pair("4", "$"),
         .pair("5", "%"), .pair("6", "^"), .pair("7", "&"), .pair("8", "*"), .pair("9", "("),
         .pair("0", ")"), .pair("-", "_"), .pair("=", "+"),
         LaptopKey(
            id: "delete", legend: .single("delete"), action: .layered(.delete, fn: .forwardDelete),
            width: 1.5, alignment: .bottomTrailing)],
        [LaptopKey(id: "tab", legend: .single("tab"), action: .special(.tab), width: 1.5, alignment: .bottomLeading)]
            + "qwertyuiop".map { .letter(String($0)) }
            + [.pair("[", "{"), .pair("]", "}"), .pair("\\", "|")],
        [LaptopKey(
            id: "caps", legend: .single("caps lock"), action: .capsLock,
            width: 1.8, alignment: .bottomLeading)]
            + "asdfghjkl".map { .letter(String($0)) }
            + [.pair(";", ":"), .pair("'", "\""),
               LaptopKey(
                id: "return", legend: .single("return"), action: .special(.returnKey),
                width: 1.7, alignment: .bottomTrailing)],
        [.modifier("shiftLeft", .leftShift, "⇧", "shift", width: 2.3, alignment: .bottomLeading)]
            + "zxcvbnm".map { .letter(String($0)) }
            + [.pair(",", "<"), .pair(".", ">"), .pair("/", "?"),
               .modifier("shiftRight", .rightShift, "⇧", "shift", width: 2.2, alignment: .bottomTrailing)],
        [LaptopKey(id: "fn", legend: .symbol("globe", caption: "fn"), action: .fn),
         .modifier("controlLeft", .leftControl, "⌃", "control", width: 1, alignment: .center),
         .modifier("optionLeft", .leftOption, "⌥", "option", width: 1, alignment: .center),
         .modifier("commandLeft", .leftCommand, "⌘", "command", width: 1.25, alignment: .center),
         LaptopKey(id: "space", legend: .single(""), action: .character(" "), width: 5),
         .modifier("commandRight", .rightCommand, "⌘", "command", width: 1.25, alignment: .center),
         .modifier("optionRight", .rightOption, "⌥", "option", width: 1, alignment: .center)],
    ]
}

/// The view over the keys that every finger on the keyboard goes to.
///
/// One view for all of them, in UIKit, rather than a gesture on each key:
/// a gesture on one view is not reliably told about a second finger on
/// another while the first is still down, and that second finger is the
/// whole of a shortcut. ⌘ held under one finger and C tapped with another
/// were two gestures, one of which could end the other; here they are two
/// touches on the same view, each followed to its key and back.
private struct LaptopKeyTouches: UIViewRepresentable {
    let input: LaptopKeyboardInput

    func makeUIView(context: Context) -> LaptopKeyTouchView {
        LaptopKeyTouchView(input: input)
    }

    func updateUIView(_ view: LaptopKeyTouchView, context: Context) {}
}

private final class LaptopKeyTouchView: UIView {
    private let input: LaptopKeyboardInput
    /// The key each finger came down on. A finger that slides off its key
    /// keeps it down, as on a real keyboard, until it is lifted.
    private var touchedKeys: [ObjectIdentifier: String] = [:]
    private let feedback = UIImpactFeedbackGenerator(style: .rigid)

    init(input: LaptopKeyboardInput) {
        self.input = input
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        // VoiceOver goes to the keys drawn underneath.
        isAccessibilityElement = false
        accessibilityElementsHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let id = input.key(at: touch.location(in: self)) else { continue }
            touchedKeys[ObjectIdentifier(touch)] = id
            if input.touchDown(id), input.hapticsEnabled {
                feedback.impactOccurred(intensity: 0.5)
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        lift(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        lift(touches)
    }

    private func lift(_ touches: Set<UITouch>) {
        for touch in touches {
            if let id = touchedKeys.removeValue(forKey: ObjectIdentifier(touch)) {
                input.touchUp(id)
            }
        }
    }
}

/// How a key looks: black, with its legend in white.
private struct LaptopKeyCap: View {
    let key: LaptopKey
    let isPressed: Bool
    var isLit = false
    var isLocked = false

    var body: some View {
        GeometryReader { geometry in
            let height = geometry.size.height
            legend(height: height)
                .foregroundStyle(isLit ? Color.accentColor : Color.white.opacity(0.88))
                .padding(.horizontal, max(height * 0.14, 3))
                .padding(.vertical, max(height * 0.1, 2))
                .frame(width: geometry.size.width, height: height, alignment: key.alignment)
        }
        .background {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color(white: isPressed ? 0.16 : 0.07))
                .overlay {
                    // A highlight along the top, as the light catches the
                    // edge of a key.
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.14), Color.white.opacity(0.02)],
                                startPoint: .top, endPoint: .bottom),
                            lineWidth: 0.75)
                }
                .shadow(color: .black.opacity(isPressed ? 0 : 0.5), radius: 0.5, y: 1)
        }
        .overlay(alignment: .topLeading) {
            if isLit {
                // The light a MacBook has in its Caps Lock key, used here to
                // say that a modifier is held for the next key.
                Capsule()
                    .fill(isLocked ? Color.orange : Color.green)
                    .frame(width: 5, height: 2.5)
                    .padding(4)
            }
        }
        .scaleEffect(isPressed ? 0.96 : 1)
        .animation(.easeOut(duration: 0.08), value: isPressed)
    }

    @ViewBuilder
    private func legend(height: CGFloat) -> some View {
        switch key.legend {
        case .single(let text):
            // Letters are printed larger than the names of wide keys.
            let isWord = text.count > 1 && key.width > 1
            Text(text)
                .font(.system(size: isWord ? height * 0.26 : height * 0.36, weight: .regular))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        case .pair(let shifted, let plain):
            VStack(spacing: 0) {
                Text(shifted)
                Text(plain)
            }
            .font(.system(size: height * 0.27))
            .minimumScaleFactor(0.5)
        case .symbol(let symbol, let caption):
            VStack(spacing: height * 0.04) {
                if key.width > 1 {
                    // A wide modifier says its name in the corner and its
                    // symbol above it.
                    Text(symbol).font(.system(size: height * 0.24))
                } else if symbol.count == 1 {
                    Text(symbol).font(.system(size: height * 0.3))
                } else {
                    Image(systemName: symbol).font(.system(size: height * 0.3))
                }
                if let caption {
                    Text(caption)
                        .font(.system(size: height * 0.2))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
            }
            .frame(maxWidth: .infinity, alignment: alignment(for: key.alignment))
        }
    }

    private func alignment(for alignment: Alignment) -> Alignment {
        switch alignment {
        case .bottomLeading: .leading
        case .bottomTrailing: .trailing
        default: .center
        }
    }
}

// MARK: - The trackpad

/// The trackpad as it is drawn, in the middle under the keyboard. It only
/// shows where the trackpad is: what is touched is the whole of the lower
/// part of the deck, behind it.
private struct LaptopTrackpad: View {
    let width: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(LinearGradient(
                colors: [Color(white: 0.27), Color(white: 0.22)],
                startPoint: .top, endPoint: .bottom))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.35), lineWidth: 1)
            }
            .frame(width: width)
            .frame(maxHeight: width * 0.7)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct LaptopTrackpadSurface: UIViewRepresentable {
    let session: RemoteSession

    func makeUIView(context: Context) -> TrackpadSurfaceView {
        TrackpadSurfaceView(session: session)
    }

    func updateUIView(_ view: TrackpadSurfaceView, context: Context) {}
}

#endif
