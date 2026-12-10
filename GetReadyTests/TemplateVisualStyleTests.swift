import Testing
@testable import GetReady

@Suite("Template visual styles")
struct TemplateVisualStyleTests {
    @Test("Built-in templates have stable visual identities", arguments: [
        ("Going Out", "party.popper.fill", TemplatePalette.coral),
        ("Going to Work", "briefcase.fill", TemplatePalette.cobalt),
        ("Casual Day Out", "sun.max.fill", TemplatePalette.apricot),
        ("Catching a Flight", "airplane", TemplatePalette.mint),
    ])
    func builtInTemplateStyle(
        name: String,
        expectedIcon: String,
        expectedPalette: TemplatePalette
    ) {
        let style = TemplateVisualStyle.style(for: name)

        #expect(style.iconName == expectedIcon)
        #expect(style.palette == expectedPalette)
    }

    @Test("Custom templates use a deterministic fallback")
    func customTemplateFallback() {
        let style = TemplateVisualStyle.style(for: "Weekend errands")

        #expect(style.iconName == "sparkles")
        #expect(style.palette == .berry)
    }
}
