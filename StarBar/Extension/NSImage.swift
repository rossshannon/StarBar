
import Cocoa

extension NSImage {
    /// https://gist.github.com/usagimaru/c0a03ef86b5829fb9976b650ec2f1bf4
    func withTintColor(_ tintColor: NSColor) -> NSImage {
        if self.isTemplate == false {
            return self
        }
        
        let image = self.copy() as! NSImage
        image.lockFocus()
        
        tintColor.set()
        
        let imageRect = NSRect(origin: .zero, size: image.size)
        imageRect.fill(using: .sourceAtop)
        
        image.unlockFocus()
        image.isTemplate = false
        
        return image
    }

    /// This image drawn at `opacity`, at its own size, so a button places it where it places
    /// the image itself. Template if this image is, so the menu bar keeps its colour.
    func withOpacity(_ opacity: CGFloat) -> NSImage {
        let faded = NSImage(size: size, flipped: false) { rect in
            if opacity > 0 {
                self.draw(in: rect, from: .zero, operation: .sourceOver, fraction: min(1, opacity))
            }
            return true
        }
        faded.isTemplate = isTemplate
        return faded
    }
}
