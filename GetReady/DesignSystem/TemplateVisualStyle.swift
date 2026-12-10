import SwiftUI

enum TemplatePalette: String, CaseIterable, Equatable, Sendable {
    case coral
    case cobalt
    case apricot
    case mint
    case berry

    var gradient: LinearGradient {
        let colors: [Color]
        switch self {
        case .coral:
            colors = [GetReadyTheme.coral, GetReadyTheme.coralDeep]
        case .cobalt:
            colors = [GetReadyTheme.cobalt, GetReadyTheme.cobaltDeep]
        case .apricot:
            colors = [GetReadyTheme.apricot, GetReadyTheme.orange]
        case .mint:
            colors = [GetReadyTheme.mint, GetReadyTheme.mintDeep]
        case .berry:
            colors = [GetReadyTheme.berry, GetReadyTheme.berryDeep]
        }

        return LinearGradient(
            colors: colors,
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var foregroundColor: Color {
        switch self {
        case .apricot, .mint:
            GetReadyTheme.ink
        case .coral, .cobalt, .berry:
            .white
        }
    }
}

struct TemplateVisualStyle: Equatable, Sendable {
    let iconName: String
    let palette: TemplatePalette

    static func style(for templateName: String) -> TemplateVisualStyle {
        switch templateName {
        case BuiltInTemplates.goingOut.name:
            TemplateVisualStyle(iconName: "party.popper.fill", palette: .coral)
        case BuiltInTemplates.goingToWork.name:
            TemplateVisualStyle(iconName: "briefcase.fill", palette: .cobalt)
        case BuiltInTemplates.casualDayOut.name:
            TemplateVisualStyle(iconName: "sun.max.fill", palette: .apricot)
        case BuiltInTemplates.catchingAFlight.name:
            TemplateVisualStyle(iconName: "airplane", palette: .mint)
        default:
            TemplateVisualStyle(iconName: "sparkles", palette: .berry)
        }
    }
}
