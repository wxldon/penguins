import AppKit

let ZOOM = Int(ProcessInfo.processInfo.environment["ZOOM"] ?? "6")!
let PAD = 4

struct Row { let title: String; let images: [CGImage] }
var rows: [Row] = []
let sheet = SpriteFactory.makeSheet()
let filter = (ProcessInfo.processInfo.environment["ONLY"] ?? "").split(separator: ",").map(String.init)
let genusFilter = (ProcessInfo.processInfo.environment["GENUS"] ?? "").split(separator: ",").map(String.init)
for genus in Genus.allCases where genusFilter.isEmpty || genusFilter.contains(genus.rawValue) {
    let activities = genus == .classic ? Activity.allCases : genus.customActivities
    for activity in activities where filter.isEmpty || filter.contains("\(activity)") {
        let dirs = sheet[genus]![activity]!
        for (i, frames) in dirs.enumerated() {
            let dir = dirs.count > 1 ? (i == 0 ? " L" : " R") : ""
            let name = genus == .classic ? "\(activity)\(dir)" : "\(genus.rawValue) \(activity)\(dir)"
            rows.append(Row(title: name, images: frames))
        }
    }
}

let cellW = rows.map { r in r.images.map { $0.width }.max() ?? 0 }.max()! * ZOOM + PAD
let cellH = rows.map { r in r.images.map { $0.height }.max() ?? 0 }.max()! * ZOOM + PAD
let cols = rows.map { $0.images.count }.max()!
let labelW = 190
let W = labelW + cols * cellW
let H = rows.count * cellH

let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.setFillColor(CGColor(red: 0.30, green: 0.34, blue: 0.42, alpha: 1))
ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
ctx.interpolationQuality = .none

for (r, row) in rows.enumerated() {
    let y = H - (r + 1) * cellH
    if r % 2 == 0 {
        ctx.setFillColor(CGColor(red: 0.24, green: 0.27, blue: 0.34, alpha: 1))
        ctx.fill(CGRect(x: 0, y: y, width: W, height: cellH))
    }
    for (c, img) in row.images.enumerated() {
        let rect = CGRect(x: labelW + c * cellW + PAD / 2, y: y + PAD / 2,
                          width: img.width * ZOOM, height: img.height * ZOOM)
        ctx.draw(img, in: rect)
    }
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedSystemFont(ofSize: 13, weight: .semibold),
        .foregroundColor: NSColor.white,
    ]
    let line = NSAttributedString(string: row.title, attributes: attrs)
    let gc = NSGraphicsContext(cgContext: ctx, flipped: false)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = gc
    line.draw(at: NSPoint(x: 6, y: CGFloat(y + cellH / 2 - 8)))
    NSGraphicsContext.restoreGraphicsState()
}

let out = URL(fileURLWithPath: CommandLine.arguments[1])
let dest = CGImageDestinationCreateWithURL(out as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
CGImageDestinationFinalize(dest)
print("wrote \(out.path)  \(W)x\(H)")
