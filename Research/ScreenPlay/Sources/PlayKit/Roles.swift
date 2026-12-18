import Foundation

/// Classify from position and role alone. A veto applies to the whole
/// ancestor chain, even if a nested icon looks like a permissible image.
package enum RoleDecision: Equatable, Sendable {
    case stop, skip, use(Surface)

    package init(_ role: String, subrole: String?) {
        if let subrole,
            [
                "AXCloseButton", "AXMinimizeButton", "AXZoomButton", "AXFullScreenButton", "AXDialog",
                "AXSystemDialog", "AXSecureTextField", "AXSearchField", "AXFloatingWindow", "AXClearButton",
                "AXIncrementArrow", "AXDecrementArrow",
            ].contains(subrole)
        {
            self = .stop
            return
        }
        switch role {
        case "AXTextField", "AXTextArea", "AXComboBox", "AXMenuBar", "AXMenu", "AXMenuItem",
            "AXSheet", "AXPopover", "AXDrawer", "AXDialog", "AXSecureTextField", "AXMenuBarItem":
            self = .stop
        case "AXButton", "AXPopUpButton", "AXMenuButton": self = .use(.button)
        case "AXCheckBox", "AXRadioButton", "AXSwitch": self = .use(.check)
        case "AXLink": self = .use(.link)
        case "AXImage": self = .use(.thumbnail)
        case "AXRow", "AXCell": self = .use(.row)
        case "AXValueIndicator": self = .use(.thumb)
        case "AXSlider": self = .use(.slider)
        case "AXScrollArea", "AXList", "AXTable", "AXOutline", "AXGrid": self = .use(.scroll)
        case "AXGroup" where subrole == "AXLandmarkRegion": self = .use(.region)
        case "AXWindow": self = .use(.window)
        default: self = .skip
        }
    }
}
