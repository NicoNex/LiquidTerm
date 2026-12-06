import SwiftUI

/// What the tab bar shows; the window controller owns it and the sessions behind it.
@Observable final class TabStrip {
    struct Item: Identifiable, Equatable {
        let id: UUID
        var title: String
    }
    var items: [Item] = []
    var selected: UUID?
    var hovered: UUID?  // here, not in view state: TabBarHost reads it for middle clicks
    var dragged: UUID?
    var dragOffset: CGFloat = 0
    var dragShift: CGFloat = 0  // translation already absorbed by swaps, so the pill stays under the pointer
    var pillWidth: CGFloat = 0
}

/// Tab pills under the titlebar. Only the selected pill is glass, and it shares one glass identity,
/// so switching tabs makes the glass slide and melt from pill to pill instead of blinking.
struct TabBar: View {
    let strip: TabStrip
    let select: (UUID) -> Void
    let close: (UUID) -> Void
    let add: () -> Void
    let move: (UUID, Int) -> Void
    let tearOff: (UUID) -> Void
    @Namespace private var glass

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 2) {
                // A lone tab needs no pill, as in Terminal.app; the + stays to open a second one.
                if strip.items.count > 1 {
                    ForEach(strip.items) { item in
                        TabPill(title: item.title, isSelected: item.id == strip.selected,
                                isHovered: item.id == strip.hovered,
                                select: { select(item.id) }, close: { close(item.id) },
                                hover: { strip.hovered = $0 ? item.id : nil }, glass: glass)
                        .offset(x: item.id == strip.dragged ? strip.dragOffset : 0)
                        .zIndex(item.id == strip.dragged ? 1 : 0)
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { strip.pillWidth = $0 }
                        // Simultaneous, so a short click still reaches the title and close buttons.
                        .simultaneousGesture(DragGesture(minimumDistance: 6, coordinateSpace: .named("bar"))
                            .onChanged { drag(item.id, $0) }
                            .onEnded { endDrag(item.id, $0) })
                    }
                }
                Button(action: add) {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .glassEffect(.clear.interactive(), in: .circle)
                .padding(.leading, 6)
                .help("New Tab (⌘T)")
                .accessibilityLabel("New Tab")
            }
            .frame(maxWidth: .infinity, alignment: .trailing)  // pills share the row; a lone + sits right
            .coordinateSpace(.named("bar"))
        }
        .animation(.bouncy(duration: 0.4, extraBounce: 0.1), value: strip.selected)
        .animation(.bouncy(duration: 0.4), value: strip.items.map(\.id))  // titles change often: only add, close, reorder animate
    }

    /// Follows the pointer and swaps with a neighbour once past half of it, as Safari does.
    private func drag(_ id: UUID, _ value: DragGesture.Value) {
        if strip.dragged != id { strip.dragged = id; strip.dragShift = 0; select(id) }
        guard let index = strip.items.firstIndex(where: { $0.id == id }) else { return }
        let step = strip.pillWidth + 2  // HStack spacing
        let offset = value.translation.width - strip.dragShift
        if offset > step / 2, index + 1 < strip.items.count {
            strip.dragShift += step; move(id, index + 1)
        } else if offset < -step / 2, index > 0 {
            strip.dragShift -= step; move(id, index - 1)
        }
        strip.dragOffset = value.translation.width - strip.dragShift
    }

    private func endDrag(_ id: UUID, _ value: DragGesture.Value) {
        withAnimation(.bouncy(duration: 0.3)) { strip.dragged = nil; strip.dragOffset = 0 }
        // Pills are 28pt tall; well above or below the bar detaches the tab into its own window.
        if value.location.y < -50 || value.location.y > 28 + 50 { tearOff(id) }
    }
}

private struct TabPill: View {
    let title: String
    let isSelected: Bool
    let isHovered: Bool
    let select: () -> Void
    let close: () -> Void
    let hover: (Bool) -> Void
    let glass: Namespace.ID

    var body: some View {
        HStack(spacing: 6) {
            Button(action: select) {
                Text(title)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity)
                    .padding(.leading, 20)  // balances the close button, so the title is centred
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelected ? .isSelected : [])

            // Always laid out, so showing it never shifts the other pills.
            let showsClose = isHovered || isSelected
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .frame(width: 14, height: 14)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .opacity(showsClose ? (isHovered ? 1 : 0.5) : 0)
            .allowsHitTesting(showsClose)
            .accessibilityHidden(!showsClose)
            .accessibilityLabel("Close Tab")
        }
        .padding(.horizontal, 12)
        .frame(height: 28)
        .frame(maxWidth: .infinity)  // equal widths filling the row, as in Terminal.app
        .foregroundStyle(isSelected ? .primary : .secondary)
        .contentShape(.capsule)
        .onTapGesture(perform: select)
        .onHover(perform: hover)
        .modifier(SelectionGlass(isSelected: isSelected, glass: glass))
    }
}

private struct SelectionGlass: ViewModifier {
    let isSelected: Bool
    let glass: Namespace.ID

    func body(content: Content) -> some View {
        if isSelected {
            content
                .glassEffect(.regular.interactive(), in: .capsule)
                .glassEffectID("selection", in: glass)
        } else {
            content
        }
    }
}

/// Hosts the tab bar and closes the pill under the pointer on a middle click, as browsers do.
/// SwiftUI has no middle-click gesture; the hovered pill is already tracked in the strip.
final class TabBarHost: NSHostingView<TabBar> {
    /// Beside a lone + (28pt, at the right) the bar is empty: clicks there belong to the titlebar.
    override func hitTest(_ point: NSPoint) -> NSView? {
        rootView.strip.items.count < 2 && point.x < frame.maxX - 28 ? nil : super.hitTest(point)
    }

    override func otherMouseUp(with event: NSEvent) {
        // A lone tab shows no pill, so a stale hover must not close it.
        if event.buttonNumber == 2, rootView.strip.items.count > 1, let id = rootView.strip.hovered {
            rootView.close(id)
        } else {
            super.otherMouseUp(with: event)
        }
    }
}
