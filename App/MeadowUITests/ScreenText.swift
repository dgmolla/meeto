import XCTest
import Vision

/// Reads the words drawn inside an element, the way a person looking at the screen would, with on-device text recognition.
/// An element's label keeps its whole text even when the screen cuts it ("M…") or breaks it across lines; the pixels do not.
enum ScreenText {
    /// The lines of text drawn inside `element`, top to bottom.
    static func lines(in element: XCUIElement, of app: XCUIApplication) -> [String] {
        let shot = app.screenshot()
        // Kept on success too: the picture is the only record of what the reading saw.
        XCTContext.runActivity(named: "Read \(element.identifier)") { activity in
            let attachment = XCTAttachment(screenshot: shot)
            attachment.name = element.identifier
            attachment.lifetime = .keepAlways
            activity.add(attachment)
        }
        guard let image = shot.image.cgImage else { XCTFail("the screenshot has no image"); return [] }
        // Only the element's own pixels: recognition joins words that share a line, even across neighbouring elements.
        // The 4 pt margin keeps the first and last letters whole and stays inside the 8 pt gap between views in a row.
        let scale = CGFloat(image.width) / app.frame.width
        let area = element.frame.insetBy(dx: -4, dy: 0)
        let pixels = CGRect(x: area.minX * scale, y: area.minY * scale, width: area.width * scale, height: area.height * scale)
        guard let crop = image.cropping(to: pixels.integral) else { XCTFail("\(element.identifier) is off the screen"); return [] }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false   // nicknames are not dictionary words
        request.recognitionLanguages = ["en-US"]   // left open, it once read "Ma" in Cyrillic letters
        do { try VNImageRequestHandler(cgImage: crop).perform([request]) } catch {
            XCTFail("text recognition failed: \(error)"); return []
        }
        // Vision's boxes have their origin at the bottom left, so the top line has the largest y.
        return (request.results ?? [])
            .sorted { $0.boundingBox.midY > $1.boundingBox.midY }
            .compactMap { $0.topCandidates(1).first?.string }
    }
}
