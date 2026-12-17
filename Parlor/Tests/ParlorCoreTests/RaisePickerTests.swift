import Testing
@testable import ParlorCore

@Suite("Poker: choosing a bet size")
struct RaisePickerTests {
    private func opened() -> RaisePicker {
        var picker = RaisePicker()
        _ = picker.tapRaise()
        return picker
    }

    @Test("Opening the sizes places nothing and picks nothing")
    func opening() {
        var picker = RaisePicker()
        let placed = picker.tapRaise()
        #expect(placed == nil)
        #expect(picker.isOpen)
        #expect(picker.selected == nil)
    }

    @Test("Tapping a size only picks it")
    func picking() {
        var picker = opened()
        picker.tapSize(80)
        #expect(picker.isOpen)
        #expect(picker.selected == 80)
    }

    @Test("Bet places the size that was picked last, once")
    func placing() {
        var picker = opened()
        picker.tapSize(80)
        picker.tapSize(40)
        let placed = picker.tapRaise()
        #expect(placed == 40)
        #expect(picker == RaisePicker())
    }

    @Test("Bet with nothing picked closes the sizes")
    func closing() {
        var picker = opened()
        let placed = picker.tapRaise()
        #expect(placed == nil)
        #expect(!picker.isOpen)
    }

    @Test("Tapping the picked size again unpicks it")
    func unpicking() {
        var picker = opened()
        picker.tapSize(80)
        picker.tapSize(80)
        let placed = picker.tapRaise()
        #expect(placed == nil)
    }

    @Test("A pick doesn't survive the sizes closing")
    func reopening() {
        var picker = opened()
        picker.tapSize(80)
        picker.close()
        let placed = picker.tapRaise()
        #expect(placed == nil)
        #expect(picker.isOpen)
        #expect(picker.selected == nil)
    }

    @Test("A size can't be picked while the sizes are closed")
    func closed() {
        var picker = RaisePicker()
        picker.tapSize(80)
        #expect(picker.selected == nil)
    }
}
