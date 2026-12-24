import Testing
@testable import Dots

struct MenuBeatTests {
    @Test func titleStandsBeforeTheGiantRoars() {
        // He finds his voice 1.5 s after the first picture at the earliest.
        #expect(MenuBeat.titleLength < 1.6)
        #expect(MenuBeat.ringRun(MenuBeat.ringClosed) == 1)
        #expect(MenuBeat.lettersReach(MenuBeat.titleLength) == 1)
        #expect(MenuBeat.lettersHeat(MenuBeat.titleLength) == 0)
        #expect(MenuBeat.eyesOpen(MenuBeat.titleLength) == 1)
        #expect(MenuBeat.eyesLight(MenuBeat.titleLength) == 0)
    }

    /// What moves has to end exactly where the resting view stands, or it would jump.
    @Test func everythingComesToRest() {
        #expect(MenuBeat.releaseSize(MenuBeat.releaseSize.end) == 1)
        #expect(MenuBeat.releaseSize(0) == MenuBeat.pressedSize)
        #expect(MenuBeat.releaseLight(MenuBeat.releaseLight.end) == 0)
        #expect(MenuBeat.lockTurn(MenuBeat.lockHeat.end) == 0)
        #expect(MenuBeat.lockSize(MenuBeat.lockHeat.end) == 1)
        #expect(MenuBeat.stampSize(1) == 1)
        #expect(MenuBeat.stampFlash(1) == 0)
        #expect(MenuBeat.tremble(MenuBeat.trembleHeat.end) == 0)
        #expect(MenuBeat.roadBurn(MenuBeat.roadSpark.end) == 1)
        #expect(MenuBeat.fallRoad(MenuBeat.fallLength) == 1)
        #expect(MenuBeat.fallCrack(MenuBeat.fallLength) == 1)
        #expect(MenuBeat.fallLife(MenuBeat.fallLength) == 0)
        #expect(MenuBeat.fallHeat(MenuBeat.fallLength) == 0)
    }

    /// Everyday things take half a second at most.
    @Test func everydayThingsAreQuick() {
        #expect(MenuBeat.screenDelay + MenuBeat.screenComes <= 0.5)
        #expect(MenuBeat.lockTurn.end <= 0.5)
        #expect(MenuBeat.stampSize.end <= 0.5)
        #expect(MenuBeat.releaseLight.end <= 0.5)
    }
}
