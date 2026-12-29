import Foundation
import StreamEvents
import Testing

struct PromoMessageTests {
    private func promos(_ texts: AttributedString...) -> [PromoMessage] {
        texts.compactMap { PromoMessage(text: $0) }
    }

    private func styled(_ text: String, _ color: PromoColor? = nil, _ weight: PromoWeight? = nil) -> AttributedString {
        var styled = AttributedString(text)
        styled[PromoColorAttribute.self] = color
        styled[PromoWeightAttribute.self] = weight
        return styled
    }

    @Test func eachLineOfTextBecomesALine() {
        #expect(PromoMessage(text: "Download Mimir Now\nFree on the App Store")?.lines.map(\.text) == ["Download Mimir Now", "Free on the App Store"])
    }

    @Test func blankLinesAndOuterSpacesAreDropped() {
        #expect(PromoMessage(text: "\n  Download Mimir Now \n   \n\nLink below\n")?.lines.map(\.text) == ["Download Mimir Now", "Link below"])
    }

    @Test(arguments: ["", "   ", "\n \n"]) func textWithoutWordsIsNotAPromo(text: String) {
        #expect(PromoMessage(text: AttributedString(text)) == nil)
    }

    @Test func textWithoutAStyleIsWhiteAndBold() {
        #expect(PromoMessage(text: "Download Mimir")?.lines == [PromoLine(spans: [.init(text: "Download Mimir", color: nil, weight: .bold)])])
    }

    @Test func stylesStayOnTheirWords() {
        let promo = PromoMessage(text: styled("Download ", nil, .regular) + styled("Mimir", .purple, .semibold) + styled(" Now"))
        #expect(promo?.lines == [PromoLine(spans: [
            .init(text: "Download ", weight: .regular), .init(text: "Mimir", color: .purple, weight: .semibold), .init(text: " Now")
        ])])
    }

    @Test func aStyleAcrossLinesAppliesToEachOfThem() {
        #expect(PromoMessage(text: styled("one\ntwo", .pink))?.lines == [
            PromoLine(spans: [.init(text: "one", color: .pink)]), PromoLine(spans: [.init(text: "two", color: .pink)])
        ])
    }

    @Test func trimmingKeepsStyles() {
        #expect(PromoMessage(text: styled("  ", .red) + styled(" Mimir ", .purple) + "  ")?.lines == [
            PromoLine(spans: [.init(text: "Mimir", color: .purple)])
        ])
    }

    @Test func otherFormattingDoesNotSplitText() {
        var link = AttributedString("Mimir")
        link.link = URL(string: "https://example.com")
        #expect(PromoMessage(text: "Download " + link)?.lines == [PromoLine(spans: [.init(text: "Download Mimir")])])
    }

    @Test func editingAndSavingKeepAPromoTheSame() throws {
        let promo = try #require(PromoMessage(text: styled("Download ", nil, .regular) + styled("Mimir\nfree", .purple, .semibold) + " today"))
        #expect(PromoMessage(id: promo.id, text: promo.text) == promo)
        #expect(try JSONDecoder().decode(PromoMessage.self, from: JSONEncoder().encode(promo)) == promo)
    }

    @Test func aPromoThatIsOffStaysOffWhenEditedAndSaved() throws {
        let promo = try #require(PromoMessage(isOn: false, text: "Download Mimir"))
        #expect(PromoMessage(id: promo.id, isOn: promo.isOn, text: promo.text) == promo)
        #expect(try JSONDecoder().decode(PromoMessage.self, from: JSONEncoder().encode(promo)) == promo)
    }

    @Test func promosSavedBeforeTheyCouldBeTurnedOffAreOn() throws {
        let saved = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","lines":[{"spans":[{"text":"Download Mimir","weight":"bold"}]}]}"#
        let promo = try JSONDecoder().decode(PromoMessage.self, from: Data(saved.utf8))
        #expect(promo.isOn)
        #expect(promo.lines.map(\.text) == ["Download Mimir"])
    }

    @Test func promosThatAreOffAreSkipped() {
        var promos = promos("one", "two", "three")
        promos[0].isOn = false
        promos[1].isOn = false
        #expect(promos.next(after: nil) == promos[2])
        #expect(promos.next(after: promos[2].id) == promos[2])
    }

    @Test func turningOffTheLastPlayedPromoKeepsItsPlace() {
        var promos = promos("one", "two", "three")
        promos[1].isOn = false
        #expect(promos.next(after: promos[1].id) == promos[2])
    }

    @Test func nothingShowsWhenEveryPromoIsOff() {
        var promos = promos("one", "two")
        promos[0].isOn = false
        promos[1].isOn = false
        #expect(promos.next(after: nil) == nil)
        #expect(promos.next(after: promos[0].id) == nil)
    }

    @Test func promosTakeTurnsAndStartOver() {
        let promos = promos("one", "two", "three")
        #expect(promos.next(after: nil) == promos[0])
        #expect(promos.next(after: promos[0].id) == promos[1])
        #expect(promos.next(after: promos[2].id) == promos[0])
    }

    @Test func aSinglePromoRepeats() {
        let promos = promos("one")
        #expect(promos.next(after: promos[0].id) == promos[0])
    }

    @Test func aRemovedPromoStartsOverFromTheFirst() {
        let promos = promos("one", "two")
        #expect(promos.next(after: UUID()) == promos[0])
    }

    @Test func anEmptyListHasNothingToShow() {
        #expect([PromoMessage]().next(after: nil) == nil)
    }
}
