import XCTest

/// Dedo a sério no simulador: manter, deslizar pela barra e largar; depois o ecrã bloqueado.
final class Toque: XCTestCase {
    func foto(_ n: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = n
        a.lifetime = .keepAlways
        add(a)
    }

    func testBarra() {
        let app = XCUIApplication()
        app.launchEnvironment["LEITOR_TESTE"] = """
        await new Promise(r=>setTimeout(r,5000));document.querySelector('#nvs [data-n="songs"]').click();
        await new Promise(r=>setTimeout(r,900));[...document.querySelectorAll('#main .row')].find(r=>/Tr/.test(r.innerText)).click();return 'ok'
        """
        app.launch()
        sleep(12)
        foto("1-inicio")
        // Manter o dedo numa música, deslizar até uma opção e largar
        do {
            let c = app.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.357))
            c.press(forDuration: 1.2)
            sleep(1)
            foto("1b-menu")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.1)).tap()
            sleep(1)
            foto("1c-fechou")
        }
        do {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.853)).tap()
            sleep(3)
            foto("1d-a-tocar")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.3)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.3)))
            sleep(2)
            foto("1e-seguinte")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)))
            sleep(2)
            foto("1f-fechado")
        }
        // Leitor pequeno: para o lado muda de música, para cima abre
        func ponto(_ x: Double, _ y: Double) -> XCUICoordinate { app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
        ponto(0.6, 0.853).press(forDuration: 0.03, thenDragTo: ponto(0.42, 0.853), withVelocity: 260, thenHoldForDuration: 0.6)
        sleep(2)
        foto("1g-mini-lado")
        ponto(0.3, 0.853).press(forDuration: 0.03, thenDragTo: ponto(0.7, 0.853))
        sleep(2)
        foto("1h-mini-anterior")
        ponto(0.4, 0.853).press(forDuration: 0.03, thenDragTo: ponto(0.4, 0.6))
        sleep(2)
        foto("1i-mini-abriu")
        ponto(0.5, 0.2).press(forDuration: 0.05, thenDragTo: ponto(0.5, 0.9))
        sleep(2)
        // iPhone deitado, a tocar: abre sozinho com capa e letra; ao endireitar volta
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(3)
        foto("1j-deitado")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.945, dy: 0.09)).tap()
        sleep(1)
        foto("1k-deitado-outro")
        sleep(5)
        foto("1l-deitado-parado")
        XCUIDevice.shared.orientation = .portrait
        sleep(3)
        foto("1m-em-pe")
        let b = app.tabBars.firstMatch
        XCTAssertTrue(b.waitForExistence(timeout: 10))
        print("BARRA", b.frame, app.frame)
        b.buttons["Home"].tap()
        sleep(2)
        let de = b.buttons["Home"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let ate = b.buttons["Search"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        de.press(forDuration: 0.8, thenDragTo: ate, withVelocity: 90, thenHoldForDuration: 1)
        sleep(1)
        foto("2-largou")
        XCTAssertTrue(b.buttons["Search"].isSelected)
        b.buttons["Library"].tap()
        sleep(2)
        foto("3-biblioteca")
        XCTAssertTrue(b.buttons["Library"].isSelected)
        let d = XCUIDevice.shared, s = NSSelectorFromString("pressLockButton")
        if d.responds(to: s) {
            d.perform(s)
            sleep(3)
            d.perform(s)
            sleep(4)
            foto("4-bloqueado")
            sleep(4)
            foto("5-bloqueado")
        }
    }

    /// Com a app fechada: a ação aparece em Atalhos e põe música a tocar sem abrir a app?
    /// Põe o widget no ecrã principal e usa os botões, como uma pessoa faria.
    func testWidget() {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchEnvironment["LEITOR_TESTE"] = """
        await new Promise(r=>setTimeout(r,6000));document.querySelector('#nvs [data-n="songs"]').click();
        await new Promise(r=>setTimeout(r,900));document.querySelectorAll('#main .row')[1].click();return 'ok'
        """
        app.launch()
        sleep(14)
        foto("w0-app")
        // Num simulador acabado de criar, a galeria demora a conhecer os widgets.
        sleep(75)
        let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCUIDevice.shared.press(.home)
        sleep(2)
        XCUIDevice.shared.press(.home)
        sleep(2)
        func ponto(_ x: Double, _ y: Double) -> XCUICoordinate { sb.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
        ponto(0.5, 0.72).press(forDuration: 2.5)
        sleep(2)
        foto("w1-editar")
        for n in ["Edit", "Editar"] where sb.buttons[n].exists { sb.buttons[n].tap(); break }
        sleep(2)
        foto("w2-menu")
        for n in ["Add Widget", "Adicionar widget"] where sb.buttons[n].exists { sb.buttons[n].firstMatch.tap(); break }
        sleep(4)
        foto("w3-galeria")
        let q = sb.searchFields.firstMatch
        if q.waitForExistence(timeout: 5) {
            sleep(20)
            q.tap(); sleep(2)
            if sb.buttons["Continue"].exists { sb.buttons["Continue"].tap(); sleep(1) }
            q.typeText("Player")
            for _ in 0..<10 {
                sleep(8)
                if !sb.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'No Results'")).firstMatch.exists { break }
                q.typeText(XCUIKeyboardKey.delete.rawValue); sleep(1); q.typeText("r")
            }
        }
        foto("w4-procura")
        let c = sb.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Player' AND elementType IN %@", [XCUIElement.ElementType.cell.rawValue, XCUIElement.ElementType.button.rawValue, XCUIElement.ElementType.staticText.rawValue]))
        for i in 0..<min(6, c.count) { print("WIDGET linha", c.element(boundBy: i).elementType.rawValue, c.element(boundBy: i).label, c.element(boundBy: i).frame) }
        if c.count > 0 { c.element(boundBy: 0).coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5)).tap() }
        sleep(4)
        foto("w5-pequeno")
        sb.swipeLeft()
        sleep(3)
        foto("w6-medio")
        let mais = sb.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).firstMatch
        print("WIDGET juntar", mais.exists, sb.buttons.allElementsBoundByIndex.prefix(12).map(\.label))
        if mais.exists { mais.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        sleep(3)
        XCUIDevice.shared.press(.home)
        sleep(5)
        foto("w7-no-ecra")
        for n in ["Next song", "Pause", "Play"] {
            let b = sb.buttons[n].firstMatch
            print("WIDGET botao", n, b.exists)
            if b.exists { b.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); sleep(6); foto("w8-\(n)") }
        }
        for n in ["Play", "Next song", "Pause", "Shuffle favourites"] {
            let b = sb.buttons[n].firstMatch
            print("WIDGET outra vez", n, b.exists)
            if b.exists { b.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); sleep(5); foto("w8b-\(n)") }
        }
        app.terminate()
        sleep(2)
        let b = sb.buttons["Play"].firstMatch.exists ? sb.buttons["Play"].firstMatch : sb.buttons["Pause"].firstMatch
        if b.exists { b.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); sleep(8); print("WIDGET app depois de fechada", app.state.rawValue); foto("w9-app-fechada") }
    }

    func testAtalhos() {
        let app = XCUIApplication()
        app.terminate()
        let at = XCUIApplication(bundleIdentifier: "com.apple.shortcuts")
        at.launch()
        sleep(6)
        for n in ["Continue", "Get Started", "Not Now", "OK"] where at.buttons[n].exists { at.buttons[n].tap(); sleep(2) }
        foto("s1-atalhos")
        func corre(_ nome: String, _ f: String) {
            let m = at.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", nome)).firstMatch
            print("ATALHO", nome, m.exists)
            guard m.exists else { return }
            m.tap()
            sleep(7)
            foto(f)
            print("ATALHO app", app.state.rawValue)
            for n in ["OK", "Done", "Cancel"] where at.buttons[n].exists { at.buttons[n].tap(); sleep(1) }
        }
        corre("Shuffle All", "s2-baralhar")
        sleep(6)
        corre("Play Favourites", "s3-favoritas")
        app.activate()
        sleep(7)
        foto("s4-app")
    }

    /// Um atalho criado à mão com a ação da app, e a app fechada.
    func testAcao() {
        XCUIApplication().terminate()
        let at = XCUIApplication(bundleIdentifier: "com.apple.shortcuts")
        at.launch()
        sleep(5)
        at.coordinate(withNormalizedOffset: CGVector(dx: 0.904, dy: 0.096)).tap()
        sleep(3)
        for n in ["Continue", "Not Now"] where at.buttons[n].exists { at.buttons[n].tap(); sleep(1) }
        foto("a1-novo")
        let c = at.searchFields.firstMatch
        if c.waitForExistence(timeout: 4) { c.tap(); sleep(1); c.typeText("Shuffle All Songs"); sleep(3) }
        for n in ["Continue"] where at.buttons[n].exists { at.buttons[n].tap(); sleep(1) }
        foto("a2-procura")
        let m = at.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'Shuffle All Songs' AND elementType != 49 AND elementType != 45")).allElementsBoundByIndex.filter { $0.isHittable }
        print("ATALHO acao", m.count)
        m.last?.tap()
        sleep(2)
        foto("a3-posta")
        for n in ["Run", "Play", "play.fill", "Run Shortcut"] where at.buttons[n].exists && at.buttons[n].isHittable { at.buttons[n].tap(); break }
        sleep(8)
        foto("a4-correu")
        print("ATALHO app", XCUIApplication().state.rawValue)
        XCUIApplication().activate()
        sleep(6)
        foto("a5-app")
    }
}
