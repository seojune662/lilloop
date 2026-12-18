import Foundation

/// How one Accessibility role is treated. Role and subrole names are a fixed
/// system vocabulary, not something the user typed.
struct RoleRule {
    var kind: Kind?
    var flags: Flags = []
    /// Follow the children.
    var descend = true
    /// The children cannot be seen outside this element's frame.
    var clips = false
    /// The element can have thousands of children that are not on screen.
    var sparse = false

    static func of(_ role: String, _ subrole: String?) -> RoleRule {
        switch role {
        case "AXWindow", "AXSheet", "AXDrawer", "AXPopover", "AXDialog":
            return RoleRule(kind: .window, clips: true)
        case "AXButton":
            switch subrole {
            case "AXCloseButton", "AXMinimizeButton", "AXZoomButton", "AXFullScreenButton":
                return RoleRule(kind: .button, flags: .windowControl, descend: false)
            case "AXSwitch", "AXToggle": return RoleRule(kind: .toggle, descend: false)
            // Parts of a scroll bar that are not drawn as buttons.
            case "AXIncrementArrow", "AXDecrementArrow", "AXIncrementPage", "AXDecrementPage":
                return RoleRule(kind: nil, descend: false)
            default:
                return RoleRule(kind: .button, descend: false)
            }
        case "AXCheckBox", "AXRadioButton", "AXSwitch", "AXToggle", "AXDisclosureTriangle":
            if subrole == "AXTabButton" { return RoleRule(kind: .tab, descend: false) }
            return RoleRule(kind: .toggle, descend: false)
        case "AXTab": return RoleRule(kind: .tab, descend: false)
        case "AXLink": return RoleRule(kind: .link)
        case "AXMenuButton", "AXPopUpButton", "AXMenuBarItem", "AXMenuItem", "AXDockItem", "AXComboBox":
            return RoleRule(kind: role == "AXComboBox" ? .field : .menu, descend: false)
        case "AXTextField", "AXTextArea":
            if subrole == "AXSecureTextField" { return RoleRule(kind: .field, flags: .secure, descend: false) }
            return RoleRule(kind: .field, descend: false, clips: true)
        case "AXSecureTextField": return RoleRule(kind: .field, flags: .secure, descend: false)
        case "AXSearchField": return RoleRule(kind: .field, descend: false)
        case "AXStaticText": return RoleRule(kind: .text, descend: false)
        case "AXHeading": return RoleRule(kind: .heading)
        case "AXImage": return RoleRule(kind: .image, descend: false)
        case "AXSlider": return RoleRule(kind: .slider)
        case "AXValueIndicator", "AXHandle": return RoleRule(kind: .knob, descend: false)
        case "AXIncrementor", "AXColorWell", "AXDateField", "AXTimeField":
            return RoleRule(kind: .button, descend: false)
        case "AXScrollBar": return RoleRule(kind: .scrollbar)
        case "AXProgressIndicator", "AXBusyIndicator", "AXLevelIndicator", "AXRelevanceIndicator":
            return RoleRule(kind: .progress, descend: false)
        case "AXSplitter", "AXGrowArea", "AXRuler":
            return RoleRule(kind: .separator, descend: false)
        case "AXToolbar", "AXMenuBar": return RoleRule(kind: .toolbar)
        case "AXTable", "AXOutline": return RoleRule(kind: .table, clips: true, sparse: true)
        case "AXList", "AXBrowser", "AXGrid", "AXCollection", "AXContentList":
            return RoleRule(kind: .table, clips: true, sparse: true)
        case "AXRow": return RoleRule(kind: .row)
        case "AXCell": return RoleRule(kind: .cell)
        // A column repeats the cells its rows already hold.
        case "AXColumn": return RoleRule(kind: nil, descend: false)
        // The bullet or number in front of a list item.
        case "AXListMarker": return RoleRule(kind: nil, descend: false)
        case "AXScrollArea": return RoleRule(kind: .group, clips: true)
        case "AXWebArea": return RoleRule(kind: .group, flags: .web, clips: true)
        // A menu that is not open still lists every item.
        case "AXMenu": return RoleRule(kind: .group, clips: true)
        case "AXGroup", "AXSplitGroup", "AXTabGroup", "AXRadioGroup", "AXLayoutArea", "AXLayoutItem",
            "AXGenericElement", "AXUnknown", "AXApplication", "AXSystemWide", "AXMatte", "AXPage":
            return RoleRule(kind: .group)
        default:
            return RoleRule(kind: .other)
        }
    }
}
