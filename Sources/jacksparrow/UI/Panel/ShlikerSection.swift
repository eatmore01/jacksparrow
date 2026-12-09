import SwiftUI

struct ShlikerSection: View {
    @ObservedObject var service: ScrollService
    @ObservedObject var mouse: MouseService

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MenuStatusLine(text: service.statusTitle, tint: statusTint)

            MenuDivider()

            MenuSectionHeader(title: "Scroll")

            MenuItemRow(
                title: "Invert wheel scroll",
                isChecked: service.isEnabled,
                tooltip: "Flip the scroll direction for mice with a classic wheel",
                action: { service.setEnabled(!service.isEnabled) }
            )

            MenuCaption(text: "Trackpad and Magic Mouse keep their own direction")

            MenuDivider()

            pointerSection

            if service.needsAttention {
                MenuItemRow(
                    title: "Re-check access",
                    tooltip: "Try to install the scroll tap again right now",
                    action: { service.recheckAccess() }
                )

                MenuItemRow(
                    title: "Open Accessibility settings",
                    tooltip: "System Settings → Privacy & Security → Accessibility",
                    action: { service.requestPermission() }
                )

                MenuCaption(text: accessDiagnostics)

                MenuCaption(text: "If the checkbox is already on, the entry went stale after a rebuild")
                MenuCaption(text: "Remove jacksparrow from the list, then add it again")
                MenuCaption(text: "Retrying every second — starts by itself once access lands")
            }
        }
    }

    @ViewBuilder
    private var pointerSection: some View {
        MenuSectionHeader(title: "Pointer")

        MenuItemRow(
            title: "Custom pointer speed",
            isChecked: mouse.customSpeed,
            tooltip: "Override the tracking speed for every external mouse",
            action: { mouse.setCustomSpeed(!mouse.customSpeed) }
        )

        if mouse.customSpeed {
            sliderRow(
                symbol: "cursorarrow.motionlines",
                label: "Pointer speed",
                value: Binding(get: { mouse.speed }, set: { mouse.setSpeed($0) }),
                range: MouseService.speedRange,
                text: mouse.speedLabel
            )
        }

        if mouse.cursorSizeAvailable {
            MenuItemRow(
                title: "Custom pointer size",
                isChecked: mouse.customCursorSize,
                tooltip: "Make the pointer bigger, like Accessibility → Display → Pointer size",
                action: { mouse.setCustomCursorSize(!mouse.customCursorSize) }
            )

            if mouse.customCursorSize {
                sliderRow(
                    symbol: "cursorarrow.rays",
                    label: "Pointer size",
                    value: Binding(get: { mouse.cursorSize }, set: { mouse.setCursorSize($0) }),
                    range: CursorScale.range,
                    text: mouse.cursorSizeLabel
                )
            }
        }

        MenuItemRow(
            title: "Disable acceleration",
            isChecked: mouse.disableAcceleration,
            tooltip: "Linear pointer: the cursor moves exactly as far as the mouse does, at any speed",
            action: { mouse.setDisableAcceleration(!mouse.disableAcceleration) }
        )

        if mouse.isOverriding {
            MenuItemRow(
                title: "Reset to system",
                tooltip: "Put back the speed and acceleration from before jacksparrow touched them",
                action: { mouse.resetToSystem() }
            )
        }

        if let error = mouse.lastError {
            MenuCaption(text: error)
        } else {
            MenuCaption(text: "Speed: all mouse, trackpad untouched · size: whole system")
        }
    }

    private func sliderRow(
        symbol: String,
        label: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        text: String
    ) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 9))
                .foregroundStyle(MenuTheme.dimmedText)
                .frame(width: MenuTheme.checkColumn, alignment: .leading)

            Slider(value: value, in: range)
            .controlSize(.mini)
            .tint(MenuTheme.highlight)

            Text(text)
                .font(MenuTheme.captionFont)
                .monospacedDigit()
                .foregroundStyle(MenuTheme.secondaryText)
                .frame(width: 38, alignment: .trailing)
        }
        .padding(.horizontal, MenuTheme.contentInset)
        .padding(.vertical, 3)
        .padding(.horizontal, MenuTheme.outerInset)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label)
        .accessibilityValue(text)
    }

    private var accessDiagnostics: String {
        "System reports access: \(service.systemReportsAccess ? "yes" : "no") · attempts: \(service.attempts)"
    }

    private var statusTint: Color {
        switch service.state {
        case .running:                     return MenuTheme.running
        case .paused:                      return MenuTheme.secondaryText
        case .needsPermission, .refused:   return MenuTheme.danger
        case .stopped:                     return MenuTheme.dimmedText
        }
    }
}
