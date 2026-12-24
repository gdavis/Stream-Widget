import Foundation
import StreamEvents
import Testing

struct PromoMessageTests {
    private func promos(_ texts: String...) -> [PromoMessage] {
        texts.compactMap { PromoMessage(text: $0) }
    }

    @Test func eachLineOfTextBecomesALine() {
        #expect(PromoMessage(text: "Download Mimir Now\nFree on the App Store")?.lines == ["Download Mimir Now", "Free on the App Store"])
    }

    @Test func blankLinesAndOuterSpacesAreDropped() {
        #expect(PromoMessage(text: "\n  Download Mimir Now \n   \n\nLink below\n")?.lines == ["Download Mimir Now", "Link below"])
    }

    @Test(arguments: ["", "   ", "\n \n"]) func textWithoutWordsIsNotAPromo(text: String) {
        #expect(PromoMessage(text: text) == nil)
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
