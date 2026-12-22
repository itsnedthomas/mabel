import Foundation
import Testing
@testable import Mabel

struct ScreensReadingTests {
    @Test(arguments: [
        (320, "5½ hours"),
        (57, "1 hour"),
        (56, "59 minutes"),
        (40, "42 minutes"),
        (1, "1 minute"),
        (90, "1½ hours")
    ])
    func readingTime(pages: Int, text: String) {
        #expect(ReadingTime.text(pages: pages) == text)
    }

    @Test(arguments: [
        ("2018-10-18", "Oct 2018"), ("2018-10", "Oct 2018"), ("2018", "2018"), ("2018-13", "2018"),
        ("", nil), ("soon", nil), (nil, nil)
    ] as [(String?, String?)])
    func releaseDate(date: String?, text: String?) {
        #expect(ReleaseDate.text(date) == text)
    }

    @Test func figuresAddUp() {
        let figures = ReadingFigures(pages: [320, 400, 224, 336, 256, 336, 528, 304, 288])
        #expect(figures.books == 9)
        #expect(figures.pages == 2992)
        #expect(figures.hours == 52)
        let missing = ReadingFigures(pages: [320, nil])
        #expect(missing.books == 2)
        #expect(missing.pages == 320)
        #expect(ReadingFigures(pages: []).hours == 0)
    }

    @Test func summaryBecomesAParagraphAndBullets() {
        let blocks = TextBlock.parse(SampleService.summary)
        #expect(blocks.count == 2)
        guard case .paragraph(let words) = blocks[0], case .bullets(let points) = blocks[1] else { Issue.record("Wrong shape"); return }
        #expect(words.hasPrefix("Tiny habits") && words.hasSuffix("willpower."))
        #expect(points.count == 4)
        #expect(points[1] == "Systems matter more than goals.")
    }

    @Test func halfWrittenTextReadsWell() {
        #expect(TextBlock.parse("") == [])
        #expect(TextBlock.parse("One.\n\n-") == [.paragraph("One.")])
        #expect(TextBlock.parse("One\ntwo.\n\n- A\n\n- B\n\nEnd - not a bullet") == [.paragraph("One two."), .bullets(["A", "B"]), .paragraph("End - not a bullet")])
        #expect(TextBlock.parse("Self-help works.\r\n- Yes") == [.paragraph("Self-help works."), .bullets(["Yes"])])
    }
}
