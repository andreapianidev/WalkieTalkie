//creato da Andrea Piani - 27/12/26 - https://www.andreapiani.com - BandStage.swift
//  Talky (iOS e Mac)
//
//  Le scene animate della guida alle bande: cosa si sente, come Talky trova
//  chi parla, come si legge lo schermo, a cosa servono i tasti. Disegnate su
//  un foglio di 320 x 200, con lo stesso nero e giallo del display.

import SwiftUI

enum BandScene: String, CaseIterable {
    case skip, truck, server
    case hunt, channels, crowd
    case screen, keys, talk
}

struct BandStage: View {
    let scene: BandScene
    @State private var began = Date()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { clock in
            // Con Riduci movimento la scena resta ferma sul momento che spiega.
            BandDrawing(scene: scene, time: reduceMotion ? 4.4 : clock.date.timeIntervalSince(began))
        }
        // Frequenze e canali crescono verso destra anche in arabo.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

struct BandDrawing: View {
    let scene: BandScene
    let time: Double

    static let lap = 6.0

    var body: some View {
        Canvas { context, size in
            var pen = context
            pen.scaleBy(x: size.width / 320, y: size.height / 200)
            let sheet = BandSheet(g: pen, p: (time / Self.lap).truncatingRemainder(dividingBy: 1), time: time)
            switch scene {
            case .skip: sheet.skip()
            case .truck: sheet.truck()
            case .server: sheet.server()
            case .hunt: sheet.hunt()
            case .channels: sheet.channels()
            case .crowd: sheet.crowd()
            case .screen: sheet.screen()
            case .keys: sheet.keys()
            case .talk: sheet.talk()
            }
        }
        .aspectRatio(320.0 / 200, contentMode: .fit)
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.15), lineWidth: 1))
    }
}

private struct BandSheet {
    let g: GraphicsContext
    let p, time: Double

    private let amber = Color(red: 1, green: 0.8, blue: 0), green = Color(red: 0.4, green: 0.85, blue: 0.45)
    private let sky = Color(red: 0.35, green: 0.62, blue: 1)

    // MARK: attrezzi

    private func seg(_ a: Double, _ b: Double) -> Double {
        let t = min(1, max(0, (p - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    private func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }

    private func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ corner: Double, _ color: Color) {
        g.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: corner), with: .color(color))
    }

    private func disc(_ c: CGPoint, _ r: Double, _ color: Color) {
        g.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(color))
    }

    private func line(_ points: [CGPoint], _ color: Color, _ width: Double = 2, dash: [CGFloat] = []) {
        var path = Path()
        path.addLines(points)
        g.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: dash))
    }

    private func symbol(_ name: String, _ c: CGPoint, _ height: Double, _ color: Color) {
        var image = g.resolve(Image(systemName: name))
        image.shading = .color(color)
        guard image.size.height > 0 else { return }
        let width = height * image.size.width / image.size.height
        g.draw(image, in: CGRect(x: c.x - width / 2, y: c.y - height / 2, width: width, height: height))
    }

    private func label(_ text: String, _ c: CGPoint, _ size: Double, _ color: Color) {
        g.draw(Text(verbatim: text).font(.system(size: size, weight: .heavy, design: .monospaced)).foregroundColor(color), at: c)
    }

    private func waves(_ c: CGPoint, _ color: Color, reach: Double, from a: Double, to b: Double) {
        for i in 0 ..< 3 {
            let r = reach * ((time / 1.4).truncatingRemainder(dividingBy: 1) + Double(i)) / 3
            var arc = Path()
            arc.addArc(center: c, radius: r, startAngle: .degrees(a), endAngle: .degrees(b), clockwise: false)
            g.stroke(arc, with: .color(color.opacity(1 - r / reach)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
    }

    /// Una voce che corre su una spezzata.
    private func beads(_ points: [CGPoint], _ color: Color) {
        line(points, color.opacity(0.35), 2, dash: [2, 6])
        let lengths = zip(points, points.dropFirst()).map { hypot($1.x - $0.x, $1.y - $0.y) }
        let total = lengths.reduce(0, +)
        for i in 0 ..< 6 {
            var way = (time * 0.35 + Double(i) / 6).truncatingRemainder(dividingBy: 1) * total
            for (k, length) in lengths.enumerated() {
                if way <= length {
                    let t = way / length
                    disc(at(points[k].x + (points[k + 1].x - points[k].x) * t, points[k].y + (points[k + 1].y - points[k].y) * t), 3.4, color)
                    break
                }
                way -= length
            }
        }
    }

    private func phone(_ c: CGPoint, _ height: Double, hearing: Bool, talking: Bool = false) {
        let w = height * 0.52
        box(c.x - w / 2, c.y - height / 2, w, height, w * 0.2, .white)
        box(c.x - w / 2 + 3, c.y - height / 2 + 3, w - 6, height - 6, w * 0.15, Color(white: 0.12))
        disc(c, w * 0.3, talking ? amber : hearing ? green : .white.opacity(0.15))
        symbol(talking ? "mic.fill" : "speaker.wave.2.fill", c, w * 0.26, talking || hearing ? .black : .white.opacity(0.5))
    }

    private func antenna(_ base: CGPoint, _ height: Double, _ color: Color) {
        line([at(base.x - 9, base.y), at(base.x, base.y - height), at(base.x + 9, base.y)], color, 2.5)
        line([at(base.x - 5, base.y - height * 0.45), at(base.x + 5, base.y - height * 0.45)], color, 2)
        disc(at(base.x, base.y - height), 3.5, color)
    }

    /// La voce come onda, dentro un riquadro.
    private func voice(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ color: Color) {
        let bars = 22
        for i in 0 ..< bars {
            let h = height * (0.18 + 0.82 * abs(sin(time * 5 + Double(i) * 0.9) * sin(time * 2.1 + Double(i) * 0.37)))
            box(x + width * Double(i) / Double(bars), y - h / 2, width / Double(bars) * 0.55, h, 1.5, color)
        }
    }

    // MARK: cosa si sente

    /// HF: la voce rimbalza fra il cielo e la terra e arriva da lontano.
    func skip() {
        var ground = Path()
        ground.move(to: at(0, 176))
        ground.addQuadCurve(to: at(320, 176), control: at(160, 140))
        ground.addLine(to: at(320, 200))
        ground.addLine(to: at(0, 200))
        g.fill(ground, with: .color(Color(red: 0.16, green: 0.34, blue: 0.22)))
        var layer = Path()
        layer.move(to: at(-10, 58))
        layer.addQuadCurve(to: at(330, 58), control: at(160, 12))
        g.stroke(layer, with: .color(sky.opacity(0.35 + 0.15 * sin(time * 2))), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        for i in 0 ..< 14 { disc(at(Double(i * 53 % 317) + 4, Double(i * 29 % 34) + 4), 1, .white.opacity(0.5)) }
        beads([at(46, 122), at(104, 38), at(160, 158), at(216, 38), at(262, 118)], amber)
        symbol("person.wave.2.fill", at(34, 148), 30, .white)
        antenna(at(56, 166), 44, .white)
        phone(at(278, 142), 66, hearing: true)
    }

    /// CB: chi guida parla dal camion, un ricevitore vicino lo sente e lo manda qui.
    func truck() {
        box(0, 168, 320, 32, 0, Color(white: 0.16))
        for i in 0 ..< 6 {
            let x = 320 - (time * 46 + Double(i) * 64).truncatingRemainder(dividingBy: 384)
            box(x, 182, 30, 3, 1.5, amber.opacity(0.7))
        }
        let bounce = sin(time * 9) * 0.8
        box(20, 112 + bounce, 62, 46, 5, .white)
        box(85, 126 + bounce, 30, 32, 6, amber)
        box(95, 131 + bounce, 15, 12, 3, .black)
        for x in [36.0, 66, 101] { disc(at(x, 162), 9, Color(white: 0.45)); disc(at(x, 162), 4, .black) }
        line([at(90, 126 + bounce), at(86 + sin(time * 4) * 2, 92 + bounce)], .white, 2)
        waves(at(87, 92), amber, reach: 88, from: -46, to: 30)
        label("CH 19", at(52, 135 + bounce), 14, .black)
        antenna(at(192, 168), 92, .white)
        waves(at(192, 76), green.opacity(0.9), reach: 60, from: -20, to: 60)
        phone(at(276, 126), 78, hearing: true)
    }

    /// POC: telefoni collegati allo stesso canale su un server.
    func server() {
        let spots = [at(48, 56), at(48, 146), at(272, 56), at(272, 146)], hub = at(160, 100), speaker = Int(p * 4) % 4
        for (i, spot) in spots.enumerated() {
            if i == speaker { beads([spot, hub], amber) } else { beads([hub, spot], green) }
        }
        box(126, 70, 68, 60, 12, Color(white: 0.22))
        for y in [84.0, 100, 116] {
            box(136, y - 5, 48, 10, 3, .black)
            disc(at(143, y), 2.2, green)
            line([at(152, y), at(178, y)], .white.opacity(0.4), 2)
        }
        for (i, spot) in spots.enumerated() { phone(spot, 66, hearing: i != speaker, talking: i == speaker) }
    }

    // MARK: come si trova chi parla

    /// HF: la lente corre sulla banda e si ferma sulla voce.
    func hunt() {
        let stop = 214.0, found = p > 0.56
        let lens = found ? stop : 30 + (stop - 30) * seg(0.04, 0.56)
        box(16, 22, 288, 96, 8, Color(white: 0.08))
        var clipped = g
        clipped.clip(to: Path(CGRect(x: 16, y: 22, width: 288, height: 96)))
        for row in 0 ..< 24 {
            let y = 22 + Double(row) * 4, moment = time * 3 - Double(row) * 0.5
            // Una riga sottile e' un segnale fisso, una larga che va e viene e' una voce.
            clipped.fill(Path(CGRect(x: 86, y: y, width: 2, height: 4)), with: .color(amber.opacity(0.75)))
            clipped.fill(Path(CGRect(x: 132, y: y, width: 3, height: 4)), with: .color(amber.opacity(0.4)))
            let loud = abs(sin(moment) * sin(moment * 0.43 + 1))
            clipped.fill(Path(CGRect(x: stop - 13, y: y, width: 26, height: 4)), with: .color(amber.opacity(0.12 + 0.85 * loud)))
        }
        box(lens - 19, 18, 38, 104, 8, (found ? green : Color.white).opacity(0.16))
        g.stroke(Path(roundedRect: CGRect(x: lens - 19, y: 18, width: 38, height: 104), cornerRadius: 8),
                 with: .color(found ? green : .white), lineWidth: 2.5)
        if found {
            box(16, 134, 288, 46, 12, green.opacity(0.16))
            symbol("person.wave.2.fill", at(42, 157), 24, green)
            voice(70, 157, 220, 34, green)
        } else {
            symbol("magnifyingglass", at(lens, 150), 26, .white)
        }
    }

    /// CB: i quaranta canali, uno dopo l'altro, finche' uno risponde.
    func channels() {
        let target = 18, found = p > 0.56
        let here = found ? target : Int(Double(target) * min(1, max(0, (p - 0.04) / 0.5)))
        for i in 0 ..< 40 {
            let x = 18 + Double(i % 10) * 28.6, y = 18 + Double(i / 10) * 27
            let lit = i == here, done = i < here
            box(x, y, 26, 23, 5, lit ? (found ? green : amber) : Color(white: done ? 0.13 : 0.24))
            label("\(i + 1)", at(x + 13, y + 11.5), 11, lit ? .black : .white.opacity(done ? 0.35 : 0.85))
        }
        if found {
            box(16, 136, 288, 46, 12, green.opacity(0.16))
            label("CH 19", at(52, 159), 17, green)
            voice(92, 159, 200, 34, green)
        } else {
            box(16, 136, 288, 46, 12, Color(white: 0.1))
            symbol("ear", at(42, 159), 24, .white.opacity(0.8))
            line([at(70, 159), at(288, 159)], .white.opacity(0.35), 2.5)
        }
    }

    /// POC: nell'elenco si sceglie il server dove c'e' piu' gente.
    func crowd() {
        let people = [24, 11, 3], chosen = p > 0.5
        for (i, n) in people.enumerated() {
            let y = 20 + Double(i) * 54, picked = chosen && i == 0
            box(22, y, 276, 44, 10, picked ? amber : Color(white: 0.17))
            let tint: Color = picked ? .black : .white
            symbol("antenna.radiowaves.left.and.right", at(46, y + 22), 18, tint)
            box(68, y + 18, [96.0, 74, 110][i], 8, 4, tint.opacity(0.45))
            symbol("person.2.fill", at(226, y + 22), 17, tint)
            label("\(n)", at(264, y + 22), 17, tint)
        }
        let tap = seg(0.2, 0.46)
        symbol("hand.point.up.left.fill", at(210 - 50 * tap, 176 - 118 * tap + (chosen ? 0 : 6)), 34, .white)
    }

    // MARK: come si legge e si comanda

    /// Lo schermo del ricevitore: sopra quanto e' forte adesso, sotto gli ultimi secondi.
    func screen() {
        let dial = 160.0, step = Int(p * 3)
        box(10, 10, 300, 180, 10, Color(white: 0.07))
        var trace: [CGPoint] = []
        for x in stride(from: 14.0, through: 306, by: 3) {
            let noise = 3 * sin(x * 1.7 + time * 8) + 2 * sin(x * 0.61 - time * 5)
            let talk = 46 * exp(-pow((x - dial) / 15, 2)) * (0.45 + 0.55 * abs(sin(time * 4)))
            let other = 24 * exp(-pow((x - 60) / 6, 2))
            trace.append(at(x, 74 - noise - talk - other))
        }
        box(dial - 21, 12, 42, 176, 0, amber.opacity(step == 2 ? 0.34 : 0.13))
        line(trace, amber.opacity(step == 0 ? 1 : 0.55), step == 0 ? 3 : 1.8)
        for row in 0 ..< 24 {
            let y = 92 + Double(row) * 4, moment = time * 4 - Double(row) * 0.45
            let bright = step == 1 ? 1.0 : 0.55
            box(dial - 14, y, 28, 4, 0, amber.opacity(bright * (0.1 + 0.9 * abs(sin(moment)))))
            box(57, y, 6, 4, 0, amber.opacity(bright * 0.6))
        }
        line([at(dial, 12), at(dial, 188)], Color(red: 1, green: 0.4, blue: 0.25), 1.5)
        // Il numero dice di quale riga del testo si sta parlando.
        let mark = [at(276, 40), at(276, 138), at(dial + 44, 28)][min(2, step)]
        disc(mark, 14, .white)
        label("\(min(2, step) + 1)", mark, 16, .black)
    }

    /// I tasti della CB, accesi uno alla volta con quello che fanno.
    func keys() {
        let names = ["SQL", "AM", "DX", "SCAN"], step = min(3, Int(p * 4))
        for (i, name) in names.enumerated() {
            let on = i == step
            box(14 + Double(i) * 74.5, 18, 68, 38, 19, on ? amber : Color(white: 0.2))
            label(name, at(48 + Double(i) * 74.5, 37), 15, on ? .black : .white)
        }
        box(14, 74, 292, 108, 12, Color(white: 0.1))
        switch step {
        case 0:
            // Il fruscio si spegne, poi arriva una voce e si sente solo quella.
            let moment = p * 4, quiet = moment > 0.35
            if moment > 0.62 {
                voice(26, 128, 268, 62, green)
                break
            }
            for i in 0 ..< 46 {
                let hiss = quiet ? 1.5 : 10 + 16 * abs(sin(Double(i) * 12.9 + time * 31))
                box(26 + Double(i) * 5.9, 128 - hiss / 2, 3, hiss, 1, .white.opacity(quiet ? 0.3 : 0.6))
            }
            if quiet { symbol("speaker.slash.fill", at(160, 100), 20, amber) }
        case 1:
            for (i, mode) in ["AM", "FM", "LSB", "USB"].enumerated() {
                let on = Int((p * 4).truncatingRemainder(dividingBy: 1) * 4) == i
                box(28 + Double(i) * 68, 108, 60, 40, 9, on ? amber : Color(white: 0.22))
                label(mode, at(58 + Double(i) * 68, 128), 17, on ? .black : .white)
            }
        case 2:
            var globe = Path()
            globe.addArc(center: at(160, 236), radius: 112, startAngle: .degrees(200), endAngle: .degrees(340), clockwise: false)
            g.stroke(globe, with: .color(sky), lineWidth: 3)
            beads([at(76, 156), at(118, 90), at(160, 126), at(202, 90), at(244, 156)], amber)
            label("27.555", at(160, 166), 17, .white)
        default:
            let at19 = Int(time * 5) % 9
            for i in 0 ..< 9 { box(28 + Double(i) * 30, 112, 24, 32, 5, i == at19 ? amber : Color(white: 0.22)) }
            symbol("arrow.right", at(160, 94), 14, .white.opacity(0.7))
        }
    }

    /// POC: si tiene premuto e si parla, uno alla volta.
    func talk() {
        let mine = p > 0.1 && p < 0.48, theirs = p > 0.58 && p < 0.94
        let me = at(82, 100), you = at(238, 100)
        if mine { beads([at(112, 100), at(208, 100)], amber) }
        if theirs { beads([at(208, 100), at(112, 100)], amber) }
        phone(me, 132, hearing: theirs, talking: mine)
        phone(you, 132, hearing: mine, talking: theirs)
        symbol("hand.point.up.left.fill", at(98, mine ? 128 : 146), 34, .white.opacity(mine ? 1 : 0.45))
    }
}
