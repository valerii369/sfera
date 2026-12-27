import AppKit
// logo <out.png> <A|B|C|D> [mono]: a mark for Sfera, 2048 px, transparent
let a = CommandLine.arguments, B: CGFloat = 2048, mode = a[2], mono = a.count > 3
let cs = CGColorSpaceCreateDeviceRGB()
let c = CGContext(data: nil, width: 2048, height: 2048, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let o = CGPoint(x: 1024, y: 1024), R: CGFloat = 940
func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGColor { mono ? CGColor(red: 0, green: 0, blue: 0, alpha: 1) : CGColor(red: r/255, green: g/255, blue: b/255, alpha: 1) }
func grad(_ p: CGPath, _ x: CGColor, _ y: CGColor, _ s: CGPoint, _ e: CGPoint) {
    c.saveGState(); c.addPath(p); c.clip(); c.drawLinearGradient(CGGradient(colorsSpace: cs, colors: [x, y] as CFArray, locations: [0, 1])!, start: s, end: e, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]); c.restoreGState() }
func disc(_ r: CGFloat, _ p: CGPoint = o) -> CGPath { CGPath(ellipseIn: CGRect(x: p.x-r, y: p.y-r, width: 2*r, height: 2*r), transform: nil) }
func at(_ deg: CGFloat, _ r: CGFloat) -> CGPoint { CGPoint(x: o.x + r*cos(deg * .pi/180), y: o.y + r*sin(deg * .pi/180)) }
switch mode {
case "A": // the wheel of spheres: eight lit parts round a warm core
    let cols: [(CGFloat, CGFloat, CGFloat)] = [(255,92,92), (255,150,60), (255,205,70), (90,215,120), (60,205,215), (75,155,255), (130,110,255), (205,105,245)]
    let w: CGFloat = 300, mid = R - w/2
    for i in 0..<8 { let s = 90 - CGFloat(i)*45 - 7.5 - 6, e = 90 - CGFloat(i+1)*45 + 7.5 + 6 - 0
        let p = CGMutablePath(); p.addArc(center: o, radius: mid, startAngle: s * .pi/180, endAngle: e * .pi/180, clockwise: true)
        c.addPath(p.copy(strokingWithWidth: w - 90, lineCap: .round, lineJoin: .round, miterLimit: 1)); c.setFillColor(rgb(cols[i].0, cols[i].1, cols[i].2)); c.fillPath() }
    grad(disc(400), rgb(255,196,110), rgb(255,122,40), CGPoint(x: 800, y: 1350), CGPoint(x: 1250, y: 700))
case "B": // the sphere cut by an S: letting go and choosing
    var t = CGAffineTransform(translationX: o.x, y: o.y).rotated(by: -0.5).translatedBy(x: -o.x, y: -o.y)
    let top = CGPoint(x: o.x, y: o.y + R + 140), end = CGPoint(x: o.x, y: o.y - R - 140), c1 = CGPoint(x: o.x - 1330, y: o.y + 330), c2 = CGPoint(x: o.x + 1330, y: o.y - 330)
    let s = CGMutablePath(); s.move(to: top); s.addCurve(to: end, control1: c1, control2: c2)
    let left = CGMutablePath(); left.addPath(s); left.addLine(to: CGPoint(x: -1500, y: end.y)); left.addLine(to: CGPoint(x: -1500, y: top.y)); left.closeSubpath()
    grad(disc(R), rgb(125,200,255), rgb(60,110,245), CGPoint(x: 1700, y: 1700), CGPoint(x: 1100, y: 300))
    c.saveGState(); c.addPath(disc(R)); c.clip(); grad(left.copy(using: &t)!, rgb(255,195,95), rgb(255,105,40), CGPoint(x: 500, y: 1700), CGPoint(x: 900, y: 300)); c.restoreGState()
    c.addPath(s.copy(using: &t)!); c.setBlendMode(.clear); c.setLineWidth(120); c.setLineCap(.round); c.strokePath()
case "C": // the flame of one's state in an open ring
    let ring = CGMutablePath(); ring.addArc(center: o, radius: R - 75, startAngle: 118 * .pi/180, endAngle: 62 * .pi/180, clockwise: false)
    grad(ring.copy(strokingWithWidth: 150, lineCap: .round, lineJoin: .round, miterLimit: 1), rgb(255,190,95), rgb(255,105,45), CGPoint(x: 400, y: 1900), CGPoint(x: 1500, y: 150))
    let f = CGMutablePath(); f.move(to: CGPoint(x: 1050, y: 1790))
    f.addCurve(to: CGPoint(x: 1450, y: 830), control1: CGPoint(x: 1090, y: 1420), control2: CGPoint(x: 1450, y: 1230))
    f.addCurve(to: CGPoint(x: 1024, y: 420), control1: CGPoint(x: 1450, y: 590), control2: CGPoint(x: 1265, y: 420))
    f.addCurve(to: CGPoint(x: 598, y: 830), control1: CGPoint(x: 783, y: 420), control2: CGPoint(x: 598, y: 590))
    f.addCurve(to: CGPoint(x: 800, y: 1230), control1: CGPoint(x: 598, y: 1010), control2: CGPoint(x: 700, y: 1110))
    f.addCurve(to: CGPoint(x: 1050, y: 1790), control1: CGPoint(x: 930, y: 1390), control2: CGPoint(x: 1010, y: 1560)); f.closeSubpath()
    grad(f, rgb(255,120,45), rgb(255,222,140), CGPoint(x: 1024, y: 1700), CGPoint(x: 1024, y: 480))
default: // three open orbits nested round a core: no planet, no tilt
    for (i, r) in [CGFloat(870), 610].enumerated() { let g = CGFloat(i == 0 ? 34 : 205), p = CGMutablePath(); p.addArc(center: o, radius: r, startAngle: (g + 34) * .pi/180, endAngle: (g - 34 + 360) * .pi/180, clockwise: false)
        grad(p.copy(strokingWithWidth: 140, lineCap: .round, lineJoin: .round, miterLimit: 1), i == 0 ? rgb(255,170,80) : rgb(150,205,255), i == 0 ? rgb(235,90,120) : rgb(95,130,255), CGPoint(x: 300, y: 1800), CGPoint(x: 1800, y: 300)) }
    grad(disc(350), rgb(255,240,215), rgb(255,175,90), CGPoint(x: 850, y: 1300), CGPoint(x: 1200, y: 750))
}
try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[1]))
