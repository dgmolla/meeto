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
        // iOS 17's recognizer found no text in a crop as tight as the smallest text size's "to" (64 x 52 px on a 3x screen)
        // and read the same pixels once they had a margin around them, as text has on the screen.
        guard let framed = framed(crop, margin: Int((8 * scale).rounded())) else { XCTFail("the crop could not be framed"); return [] }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false   // nicknames are not dictionary words
        request.recognitionLanguages = ["en-US"]   // left open, it once read "Ma" in Cyrillic letters
        do { try VNImageRequestHandler(cgImage: framed).perform([request]) } catch {
            XCTFail("text recognition failed: \(error)"); return []
        }
        // Vision's boxes have their origin at the bottom left, so the top line has the largest y.
        return (request.results ?? [])
            .sorted { $0.boundingBox.midY > $1.boundingBox.midY }
            .compactMap { $0.topCandidates(1).first?.string }
    }

    /// `crop` in the middle of a border `margin` pixels wide, in the colour of its top-left pixel. That pixel lies in the
    /// margin beside the element, so the border is the background the element sits on and adds no other view's words.
    private static func framed(_ crop: CGImage, margin: Int) -> CGImage? {
        let width = crop.width + 2 * margin, height = crop.height + 2 * margin
        guard let corner = crop.cropping(to: CGRect(x: 0, y: 0, width: 1, height: 1)),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        // One pixel drawn over the whole canvas fills it with that pixel's colour.
        context.interpolationQuality = .none
        context.draw(corner, in: CGRect(x: 0, y: 0, width: width, height: height))
        context.draw(crop, in: CGRect(x: margin, y: margin, width: crop.width, height: crop.height))
        return context.makeImage()
    }
}
